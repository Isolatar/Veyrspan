extends RefCounted
## Battle-local order book and simulation driver. Only trusted code supplies
## the encounter, controller identity, group roster and live contacts.

const Motion := preload("res://src/battle/tactical_motion.gd")
const AI := preload("res://src/battle/movement_ai.gd")
const FIELDS := ["id", "expected_tick", "expected_revision", "scope", "subject_id", "order"]
const POINT := ["move", "withdraw"]

var _motion: Motion
var _frame := {}
var _arena: Rect2
var _ships := {}
var _reserves := {}
var _members := {"fleet": {}, "group": {}, "ship": {}}
var _orders := {"fleet": {}, "group": {}, "ship": {}}
var _controllers := {}
var _plans := {}
var _interruptions := {}


func start(encounter: Dictionary, spawns: Dictionary, arena: Rect2, groups: Dictionary = {},
		doctrines: Dictionary = {}, reserves: Dictionary = {}) -> String:
	if not _frame.is_empty():
		return "already_started"
	var simulation := Motion.new()
	var error := simulation.start(encounter, spawns, arena)
	if not error.is_empty():
		return error
	var frame := simulation.snapshot()
	var assigned := {}
	for group in groups:
		if (not group is String or not group.is_valid_ascii_identifier()
				or not groups[group] is Array or groups[group].is_empty()):
			return "invalid_group"
		var fleet := ""
		for id in groups[group]:
			if not id is String or not frame.ships.has(id) or assigned.has(id):
				return "invalid_group"
			var parent_fleet: String = encounter.ships[id].fleet_id
			if not fleet.is_empty() and parent_fleet != fleet:
				return "invalid_group"
			fleet = parent_fleet
			assigned[id] = group
	var spacing := {}
	var participants := spawns.duplicate()
	for id in reserves:
		if (not encounter.ships.has(id) or participants.has(id)
				or not Motion.valid_body(reserves[id], arena)):
			return "invalid_reserve"
		participants[id] = reserves[id]
	participants.sort()
	for id in participants:
		var fleet: String = encounter.ships[id].fleet_id
		var command: Dictionary = encounter.get("fleets", {}).get(fleet, {})
		if command.has("battle_groups"):
			if assigned.has(id) or groups.has(command.assignments.get(id, "")):
				return "invalid_group"
		spacing[fleet] = maxf(spacing.get(fleet, 0.0), 3.0 * participants[id].radius_m)
	for fleet in doctrines:
		if not fleet is String or not spacing.has(fleet) or not AI.valid_doctrine(doctrines[fleet]):
			return "invalid_doctrine"
	_motion = simulation
	_frame = frame
	_arena = arena
	for id in participants:
		var ship: Dictionary = encounter.ships[id]
		var fleet: String = ship.fleet_id
		var group: String = assigned.get(id, "")
		var actor: String = ship.controller_id
		var command: Dictionary = encounter.get("fleets", {}).get(fleet, {})
		var policy := AI.DEFAULTS.duplicate()
		policy.merge(doctrines.get(fleet, {}), true)
		if command.has("battle_groups"):
			# Locked campaign groups also follow reserves when they enter.
			group = command.assignments.get(id, "")
			if group != "":
				policy.stance = command.battle_groups[group].stance
		var body: Dictionary = participants[id]
		var profile := {"mass_kg": body.mass_kg, "radius_m": body.radius_m, "speed_cap_mps": body.speed_cap_mps,
				"accel": Motion.acceleration_limit(body), "spacing_m": spacing[fleet]}
		_controllers.get_or_add(actor,
				{"revision": 0, "accepted": {}, "ships": [], "contacts": [], "side": ship.side})
		var record := {"ship": id, "fleet": fleet, "group": group, "actor": actor, "side": ship.side,
				"policy": policy, "profile": profile, "period": AI.PERIOD + command.get("coordination_delay", 0),
				"default": {"kind": policy.stance, "point_m": body.position_m, "source": "doctrine", "id": ""}}
		if reserves.has(id):
			_reserves[id] = {"record": record, "spawn": body.duplicate(true)}
		else:
			_join(id, record)
	return ""


func _join(id: String, record: Dictionary) -> void:
	var controller: Dictionary = _controllers[record.actor]
	record.stagger = controller.ships.size() % record.period
	_ships[id] = record
	_members.ship[id] = [id]
	_members.fleet.get_or_add(record.fleet, []).append(id)
	if record.group != "":
		_members.group.get_or_add(record.group, []).append(id)
	controller.ships.append(id)


func reinforce(id: String) -> bool:
	if not _reserves.has(id) or not _motion.try_enter(id, _reserves[id].spawn):
		return false
	_join(id, _reserves[id].record)
	_reserves.erase(id)
	_ships.sort()
	_frame = _motion.snapshot()
	return true


func withdrawing(id: String) -> bool:
	return _effective(id).kind == "withdraw"


## Replace the complete set of live, shared observations at this boundary.
## A lost contact must invalidate guidance before the next physics step.
func set_contacts(actor: String, expected_tick: int, ids: Array) -> String:
	if not _controllers.has(actor):
		return "invalid_controller"
	if expected_tick != _frame.tick:
		return "stale_tick"
	var seen := {}
	for id in ids:
		if not id is String or not _ships.has(id) or seen.has(id):
			return "invalid_contact"
		seen[id] = true
	var contacts := seen.keys()
	contacts.sort()
	var controller: Dictionary = _controllers[actor]
	if contacts != controller.contacts:
		controller.contacts = contacts
		for id in controller.ships:
			_plans.erase(id)
	return ""


func _validate_order(actor: String, members: Array, order: Dictionary) -> String:
	var kind: Variant = order.get("kind")
	if not kind is String:
		return "invalid_order"
	if kind in ["hold", "clear", "engage"] and order.size() == 1:
		return ""
	if kind in POINT and order.size() == 2 and order.get("point_m") is Vector2:
		return "" if order.point_m.is_finite() else "invalid_destination"
	if kind not in AI.FRIENDLY and kind not in AI.HOSTILE:
		return "invalid_order"
	if order.size() != (3 if kind == "maintain_range" else 2) or not order.get("target_id") is String:
		return "invalid_order"
	if kind == "maintain_range" and not AI.positive(order.get("range_m")):
		return "invalid_range"
	var target: String = order.target_id
	var controller: Dictionary = _controllers[actor]
	if not controller.ships.has(target) and not controller.contacts.has(target):
		return "unknown_target"
	if target in members or (_ships[target].side == controller.side) != (kind in AI.FRIENDLY):
		return "invalid_target"
	return ""


## Only named orders enter here. The envelope cannot carry engine inputs,
## contact lists, authority, position changes or arbitrary steering data.
func validate_envelope(actor: String, request: Variant, allow_squadron: bool = false) -> String:
	if not _controllers.has(actor):
		return "invalid_controller"
	if (not request is Dictionary or request.size() != FIELDS.size() or not request.has_all(FIELDS)
			or not request.id is String or request.id.is_empty() or request.id.strip_edges() != request.id
			or not request.expected_tick is int or not request.expected_revision is int
			or not request.scope is String or not request.order is Dictionary):
		return "invalid_request"
	if request.scope == "selection":
		if not request.subject_id is Array or request.subject_id.is_empty():
			return "invalid_request"
	elif not request.subject_id is String or (not _members.has(request.scope)
			and not (allow_squadron and request.scope == "squadron")):
		return "invalid_request"
	var controller: Dictionary = _controllers[actor]
	if controller.accepted.has(request.id):
		return "duplicate_order"
	if request.expected_revision != controller.revision:
		return "stale_revision"
	if request.expected_tick != _frame.tick:
		return "stale_tick"
	return ""


func accept(actor: String, id: String) -> void:
	var controller: Dictionary = _controllers[actor]
	controller.accepted[id] = true
	controller.revision += 1


func submit(actor: String, request: Variant, exit_region: Rect2 = Rect2()) -> String:
	var invalid := validate_envelope(actor, request)
	if not invalid.is_empty():
		return invalid
	var scope: String = request.scope
	var members: Array
	if scope == "selection":
		var seen := {}
		for id in request.subject_id:
			if not id is String or seen.has(id):
				return "invalid_request"
			if not _ships.has(id) or _ships[id].actor != actor:
				return "not_controller"
			seen[id] = true
		members = seen.keys()
		members.sort()
	else:
		members = _members[scope].get(request.subject_id, [])
		if members.is_empty() or _ships[members[0]].actor != actor:
			return "not_controller"
	var order: Dictionary = request.order
	var exit_auto := exit_region.has_area() and order == {"kind": "withdraw"}
	var error := "" if exit_auto else _validate_order(actor, members, order)
	if not error.is_empty():
		return error
	var centre := Vector2.ZERO
	for id in members:
		centre += _frame.ships[id].position_m
	centre /= members.size()
	var batch := {}
	for index in members.size():
		var id: String = members[index]
		var entry := {}
		entry.merge(order)
		entry.source = "ship" if scope == "selection" else scope
		entry.id = request.id
		entry.slot = index - (members.size() - 1) * 0.5
		entry.anchor_m = centre
		var position: Vector2 = _frame.ships[id].position_m
		if exit_auto:
			var margin: float = _ships[id].profile.radius_m + _ships[id].policy.tolerance_m
			var inside := exit_region.grow(-margin)
			if not inside.has_area():
				return "invalid_exit"
			entry.point_m = position.clamp(inside.position, inside.end)
		elif order.kind in POINT:
			var goal: Vector2 = order.point_m + (position - centre)
			var area := _arena.grow(-_ships[id].profile.radius_m)
			if goal != goal.clamp(area.position, area.end):
				return "invalid_destination"
			if order.kind == "withdraw" and exit_region.has_area():
				var margin: float = _ships[id].profile.radius_m + _ships[id].policy.tolerance_m
				var inside := exit_region.grow(-margin)
				if not inside.has_area() or goal != goal.clamp(inside.position, inside.end):
					return "invalid_exit"
			entry.point_m = goal
		elif order.kind == "hold":
			entry.point_m = position
		batch[id] = entry
	# A free selection is one atomic batch of individual overrides. Fixed
	# groups and fleet orders retain their existing precedence.
	if scope == "selection":
		for id in members:
			if order.kind == "clear":
				_orders.ship.erase(id)
			else:
				_orders.ship[id] = {id: batch[id]}
	elif order.kind == "clear":
		_orders[scope].erase(request.subject_id)
	else:
		_orders[scope][request.subject_id] = batch
	for id in members:
		_plans.erase(id)
	accept(actor, request.id)
	return ""


func _effective(id: String) -> Dictionary:
	var ship: Dictionary = _ships[id]
	for scope in ["ship", "group", "fleet"]:
		var subject: String = ship[scope]
		if _orders[scope].has(subject) and _orders[scope][subject].has(id):
			return _orders[scope][subject][id]
	return ship.default


func _plan(id: String) -> Dictionary:
	var ship: Dictionary = _ships[id]
	var controller: Dictionary = _controllers[ship.actor]
	var friends := {}
	var enemies := {}
	for own in controller.ships:
		friends[own] = _frame.ships[own]
	for other in controller.contacts:
		if _ships[other].side == ship.side:
			friends[other] = _frame.ships[other]
		else:
			enemies[other] = _frame.ships[other]
	return AI.plan(_frame.ships[id], _effective(id), ship.policy, friends, enemies, _arena, ship.profile)


func step(expected_tick: int) -> String:
	if _frame.is_empty():
		return "not_started"
	if expected_tick != _frame.tick:
		return "stale_tick"
	var requests := {}
	for id in _ships:
		var ship: Dictionary = _ships[id]
		if not _plans.has(id) or expected_tick % ship.period == ship.stagger:
			_plans[id] = _plan(id)
		requests[id] = AI.steer(_frame.ships[id], _plans[id], ship.profile, ship.policy.tolerance_m)
	var error := _motion.step(expected_tick, requests)
	if not error.is_empty():
		return error
	_frame = _motion.snapshot()
	for id in _ships:
		var reason: String = _frame.ships[id].intervention
		if not reason.is_empty():
			var last: Dictionary = _interruptions.get(id, {})
			if last.get("reason", "") != reason or last.get("resumed_tick", -1) >= 0:
				_interruptions[id] = {"reason": reason, "tick": _frame.tick, "resumed_tick": -1}
		elif _interruptions.has(id) and _interruptions[id].resumed_tick < 0:
			_interruptions[id].resumed_tick = _frame.tick
			_plans.erase(id)
	return ""


## Expose controlled ships and their effective intent, never the other side's
## orders or raw ship registry. Keep the latest short safety event readable.
func observe(actor: String) -> Dictionary:
	if not _controllers.has(actor):
		return {}
	var controller: Dictionary = _controllers[actor]
	var rows := {}
	for id in controller.ships:
		var body: Dictionary = _frame.ships[id]
		var order := _effective(id)
		var plan: Dictionary = _plans[id] if _plans.has(id) else _plan(id)
		var reason: String = body.intervention if body.intervention != "" else plan.reason
		var state := "active"
		if body.intervention != "":
			state = "interrupted"
		elif plan.reason != "":
			state = "blocked"
		var history: Dictionary = _interruptions.get(id, {}).duplicate()
		history.make_read_only()
		var row := {"position_m": body.position_m, "velocity_mps": body.velocity_mps, "heading_rad": body.heading_rad,
				"order_id": order.id, "source": order.source, "kind": order.kind, "target_id": plan.get("target_id", ""),
				"goal_m": plan.get("goal_m"), "desired_heading_rad": plan.get("facing"),
				"group_id": _ships[id].group, "planning_ticks": _ships[id].period,
				"state": state, "reason": reason, "last_interruption": history}
		row.make_read_only()
		rows[id] = row
	rows.make_read_only()
	var view := {"tick": _frame.tick, "revision": controller.revision, "ships": rows}
	view.make_read_only()
	return view


## Only current contacts, with no private plan, condition or order data.
func contacts(actor: String) -> Dictionary:
	var visible := {}
	if _controllers.has(actor):
		var controller: Dictionary = _controllers[actor]
		for id in controller.contacts:
			if controller.ships.has(id):
				continue
			var body: Dictionary = _frame.ships[id]
			var contact := {"position_m": body.position_m, "heading_rad": body.heading_rad,
					"friendly": _ships[id].side == controller.side}
			contact.make_read_only()
			visible[id] = contact
	visible.make_read_only()
	return visible


## Trusted battle services only. Use observe() for controller feedback.
func motion_frame() -> Dictionary:
	return _frame


## Retire a disabled participant locally. The campaign reservation survives.
func retire(id: String) -> void:
	if not _ships.has(id):
		return
	var ship: Dictionary = _ships[id]
	for scope in _members:
		var subject: String = ship[scope]
		if subject.is_empty():
			continue
		_members[scope][subject].erase(id)
		if _orders[scope].has(subject):
			_orders[scope][subject].erase(id)
	_controllers[ship.actor].ships.erase(id)
	for controller in _controllers.values():
		controller.contacts.erase(id)
	_ships.erase(id)
	_interruptions.erase(id)
	_plans.clear()
	_motion.retire(id)
	_frame = _motion.snapshot()


func covers_fleet(actor: String, selection: Array) -> bool:
	for id in selection:
		if id is String and _ships.has(id) and _ships[id].actor == actor:
			var fleet: Array = _members.fleet[_ships[id].fleet]
			if fleet.all(func(member: String) -> bool: return member in selection):
				return true
	return false
