extends RefCounted
## One specialist bay at Haven. Work orders reserve inputs at booking.
## Hull and fault changes are committed only when the ship is collected.

const Clock := preload("res://src/core/campaign_clock.gd")
const REPAIR := "repair_hull"
const RESTORE := "restore_fault"
const FINISH := "finish_service"
const ACTIONS := [REPAIR, RESTORE, FINISH]

var job := {}
var components: int
var opening: bool
var active: bool
var legacy_battles: int
var _rules: Dictionary
var _hulls: Dictionary
var _faults := {}
var _history := {}


func _init(rules: Dictionary, hulls: Dictionary, condition: Dictionary, fresh: bool, prior: int) -> void:
	_rules = rules
	_hulls = hulls
	components = rules.components
	opening = fresh
	active = fresh
	legacy_battles = prior
	if opening:
		for id in rules.damage:
			var damage: Dictionary = rules.damage[id]
			condition[id] = {"hull": damage.hull}
			_add_fault(id, damage.fault_id, "haven_intake")


func _add_fault(id: String, fault: String, source: String) -> void:
	var spec: Dictionary = _rules.faults[fault]
	var entries: Dictionary = _faults.get_or_add(id, {})
	entries[fault] = {"type": fault, "severity": spec.severity, "source": source, "recipe": spec.recipe}


func recover(id: String, wreck_id: String) -> void:
	if not _faults.get(id, {}).has("structural_fatigue"):
		_add_fault(id, "structural_fatigue", wreck_id)


func limit(id: String, excluded: String = "") -> int:
	var maximum: float = _hulls[id].hull_hp
	for fault in _faults.get(id, {}):
		if fault != excluded:
			maximum *= (100 - _faults[id][fault].severity) / 100.0
	return maxi(1, floori(maximum))


func busy(id: String) -> bool:
	return job.get("ship_id") == id


func accepts(result: Dictionary) -> bool:
	for id in result.ships:
		if busy(id) or result.ships[id].initial_hull > limit(id):
			return false
	return true


## Preserve historical settlements when migrating pre-service saves. Only
## surviving ships with major new hull loss can acquire a structural fault.
func settle_battle(result: Dictionary, index: int) -> void:
	if index < legacy_battles:
		return
	active = true
	for id in result.ships:
		var row: Dictionary = result.ships[id]
		var damage: int = row.initial_hull - row.hull
		if row.hull == 0 or damage * 100 < row.initial_hull * _rules.threshold_percent:
			continue
		for fault in _rules.faults:
			if not _faults.get(id, {}).has(fault):
				_add_fault(id, fault, result.result_id)
				break


func inspect(id: String, condition: Dictionary) -> Dictionary:
	var base: int = _hulls[id].hull_hp
	return {"base": base, "maximum": limit(id), "current": condition.get(id, {}).get("hull", base),
			"faults": _faults.get(id, {}).duplicate(true), "history": _history.get(id, []).duplicate(true)}


func quote(id: String, kind: String, fault: String, condition: Dictionary) -> Dictionary:
	var current: int = condition.get(id, {}).get("hull", _hulls[id].hull_hp)
	var plan := {"ship_id": id, "type": kind, "fault_id": fault, "before": current,
			"after": current, "maximum": limit(id), "price_cr": 0, "components": 0,
			"supplies": 0, "duration": 0, "error_code": ""}
	if kind == REPAIR:
		plan.after = plan.maximum
		plan.supplies = ceili(float(plan.after - plan.before) / _rules.hp_per_supply)
		plan.duration = plan.supplies * _rules.minutes_per_supply
		if plan.supplies <= 0:
			plan.error_code = "at_limit"
	elif kind == RESTORE:
		if not _faults.get(id, {}).has(fault):
			return {"error_code": "missing_fault"}
		var recipe: Dictionary = _rules.recipes[_faults[id][fault].recipe]
		plan.price_cr = recipe.price_cr
		plan.components = recipe.components
		plan.duration = recipe.minutes
		plan.maximum = limit(id, fault)
	return plan


func book(id: String, plan: Dictionary, minute: int, store: Dictionary) -> void:
	active = true
	components -= plan.components
	store.supplies -= plan.supplies
	job = plan.duplicate()
	job.id = id
	job.start_min = minute
	job.due_min = minute + plan.duration


func finish(minute: int, condition: Dictionary) -> void:
	var id: String = job.ship_id
	if job.type == RESTORE:
		_faults[id].erase(job.fault_id)
	else:
		# Never mutate an archived battle row, even while replaying a save.
		var current: Dictionary = condition[id].duplicate(true)
		current.hull = job.after
		condition[id] = current
	job.finished_min = minute
	_history.get_or_add(id, []).append(job)
	job = {}


func snapshot(stores: Dictionary) -> Dictionary:
	var state := [job, components, _faults, _history, stores]
	return {"opening": opening, "legacy_battles": str(legacy_battles),
			"digest": JSON.stringify(state, "", true, true).sha256_text()}
