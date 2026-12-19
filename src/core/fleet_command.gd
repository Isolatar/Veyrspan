extends RefCounted
## Fleet organisation lives outside the tactical order book. Each edit builds
## a detached candidate so preview and commit use the same eligibility rules.

const ASSIGN := "assign_group"
const EDIT := "edit_group"
const STORE := "store_fleet_template"
const APPLY := "apply_fleet_template"
const ACTIONS := [ASSIGN, EDIT, STORE, APPLY]
const SLOTS := ["alpha", "beta"]
const UNGROUPED := ""
const BASE_PERIOD := 6
const MAX_DELAY := 3

var stores: Dictionary
var _rules: Dictionary
var _hulls: Dictionary
var _fits: Dictionary
var _plans := {}


func _init(rules: Dictionary, hulls: Dictionary, fits: Dictionary) -> void:
	stores = rules.stores.duplicate(true)
	_rules = rules
	_hulls = hulls
	_fits = fits
	for fleet in rules.stores:
		var groups := {}
		for key in rules.groups:
			groups[fleet + "_" + key] = rules.groups[key].duplicate()
		_plans[fleet] = {"groups": groups, "assignments": {}, "templates": {}}


func departure(fleet: String, id: String) -> void:
	if _plans.has(fleet):
		_plans[fleet].assignments.erase(id)


func digest() -> String:
	return JSON.stringify(_plans, "", true, true).sha256_text()


func _live(fleet: String, entities: Dictionary, condition: Dictionary) -> Array:
	var ids := []
	for id in _hulls:
		if entities[id].fleet_id == fleet and condition.get(id, {}).get("hull", 1) > 0:
			ids.append(id)
	ids.sort()
	return ids


## Identical fits are matched in stable ship ID order. The template stores
## content IDs and slot maps only, never an owned ship or equipment instance.
func _layout(ids: Array, plan: Dictionary) -> Dictionary:
	var layout := {}
	for id in ids:
		var key: String = _hulls[id].id
		var positions: Array = layout.get_or_add(key, [])
		positions.append({"slots": _fits[id].duplicate(), "group": plan.assignments.get(id, UNGROUPED)})
	return layout


func _restore(ids: Array, layout: Dictionary) -> Dictionary:
	var offsets := {}
	var assigned := {}
	var required := 0
	for hull in layout:
		required += layout[hull].size()
	if ids.size() != required:
		return {"error_code": "roster_changed"}
	for id in ids:
		var key: String = _hulls[id].id
		var index: int = offsets.get(key, 0)
		if index >= layout.get(key, []).size() or layout[key][index].slots != _fits[id]:
			return {"error_code": "incompatible_fit"}
		var group: String = layout[key][index].group
		if group != UNGROUPED:
			assigned[id] = group
		offsets[key] = index + 1
	return {"error_code": "", "assignments": assigned}


func _change(plan: Dictionary, kind: String, payload: Dictionary, ids: Array) -> String:
	var group: Variant = payload.get("group_id")
	match kind:
		ASSIGN:
			if (payload.size() != 3 or not group is String or not payload.get("ship_ids") is Array
					or payload.ship_ids.is_empty()):
				return "invalid_payload"
			if group != UNGROUPED and not plan.groups.has(group):
				return "invalid_group"
			var seen := {}
			for id in payload.ship_ids:
				if not id is String or id not in ids:
					return "ship_unavailable"
				if seen.has(id):
					return "duplicate_ship"
				seen[id] = true
				if group == UNGROUPED:
					plan.assignments.erase(id)
				else:
					plan.assignments[id] = group
		EDIT:
			if (payload.size() != 4 or not group is String or not plan.groups.has(group)
					or payload.get("stance") not in ["hold", "engage"] or not payload.get("name") is String):
				return "invalid_group"
			var title: String = payload.name
			if title.is_empty() or title.length() > 14 or title != title.strip_edges():
				return "invalid_name"
			for i in title.length():
				if title.unicode_at(i) < 32:
					return "invalid_name"
			for other in plan.groups:
				if other != group and plan.groups[other].name.nocasecmp_to(title) == 0:
					return "duplicate_name"
			plan.groups[group] = {"name": title, "stance": payload.stance}
		STORE, APPLY:
			if payload.size() != 2 or payload.get("slot") not in SLOTS:
				return "invalid_slot"
			if ids.is_empty():
				return "empty_fleet"
			if kind == STORE:
				plan.templates[payload.slot] = {"groups": plan.groups.duplicate(true), "layout": _layout(ids, plan)}
			else:
				if not plan.templates.has(payload.slot):
					return "empty_template"
				var saved: Dictionary = plan.templates[payload.slot]
				var match_result := _restore(ids, saved.layout)
				if match_result.error_code != "":
					return match_result.error_code
				plan.groups = saved.groups.duplicate(true)
				plan.assignments = match_result.assignments
		_:
			return "unknown_command"
	return ""


func prepare(kind: String, payload: Dictionary, actor: String, entities: Dictionary,
		condition: Dictionary, reserved: Dictionary) -> Dictionary:
	if not payload.get("fleet_id") is String or not _plans.has(payload.fleet_id):
		return {"error_code": "invalid_fleet"}
	var fleet: String = payload.fleet_id
	if entities[fleet].controller_id != actor:
		return {"error_code": "not_controller"}
	if reserved.has(fleet):
		return {"error_code": "participant_reserved"}
	var ids := _live(fleet, entities, condition)
	for id in ids:
		if reserved.has(id):
			return {"error_code": "participant_reserved"}
	var plan: Dictionary = _plans[fleet].duplicate(true)
	var error := _change(plan, kind, payload, ids)
	if error != "":
		return {"error_code": error}
	return {"error_code": "", "plan": plan, "ids": ids}


func commit(fleet: String, plan: Dictionary) -> void:
	_plans[fleet] = plan


func view(fleet: String, ids: Array, officers: Dictionary, candidate: Dictionary = {}) -> Dictionary:
	var plan: Dictionary = _plans[fleet] if candidate.is_empty() else candidate
	var weights := {}
	var hull_load := 0
	var burn := 0
	var upkeep := 0
	var active := {}
	for id in ids:
		var profile: Dictionary = _hulls[id]
		weights[id] = _rules.weights[profile.hull_class]
		hull_load += weights[id]
		burn += profile.fuel_per_ly
		upkeep += profile.supplies_per_day
		if plan.assignments.has(id):
			active[plan.assignments[id]] = true
	var group_cost: int = active.size() * _rules.group_cost
	var load_points := hull_load + group_cost
	var capacity: int = _rules.base + officers.command_bonus
	var excess := maxi(0, load_points - capacity)
	var overload := float(excess) / maxi(1, capacity)
	var delay := mini(MAX_DELAY, ceili(overload * BASE_PERIOD))
	var stock: Dictionary = stores[fleet]
	var templates := {}
	for slot in plan.templates:
		templates[slot] = _restore(ids, plan.templates[slot].layout).error_code
	return {"groups": plan.groups.duplicate(true), "assignments": plan.assignments.duplicate(),
			"weights": weights, "templates": templates, "base": _rules.base, "hull_load": hull_load,
			"group_cost": group_cost, "load": load_points, "capacity": capacity, "overload": overload,
			"delay": delay, "period": BASE_PERIOD + delay, "fuel": stock.fuel, "supplies": stock.supplies,
			"fuel_per_ly": burn, "supplies_per_day": upkeep,
			"range_ly": float(stock.fuel) / burn if burn else 0.0,
			"days": float(stock.supplies) / upkeep if upkeep else 0.0}
