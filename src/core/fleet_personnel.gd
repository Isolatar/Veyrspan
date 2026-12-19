extends RefCounted
## Aggregate crew and named posts. Ship and fleet IDs share the world ID
## namespace, so each target identifies exactly one captain or commander post.

const RECRUIT := "recruit_crew"
const DESIGNATE := "designate_flagship"
const ASSIGN := "assign_officer"
const RELEASE := "release_officer"
const ACTIONS := [RECRUIT, DESIGNATE, ASSIGN, RELEASE]
const BASE_BONUS := 2

var _fleets: Array
var _crew := {}
var _reserve: Dictionary
var _officers: Dictionary
var _posts := {}
var _flags: Dictionary


func _init(opening: Dictionary, hulls: Dictionary, fleets: Array) -> void:
	_fleets = fleets
	_reserve = opening.reserve.duplicate()
	_officers = opening.officers.duplicate(true)
	_flags = opening.flagships.duplicate()
	for id in hulls:
		var complement: int = hulls[id].crew
		var count: int = opening.counts.get(id, 0)
		_crew[id] = {"count": count, "capacity": complement, "xp_total": count * opening.xp,
				"morale": opening.morale if count > 0 else 0}


func validate(kind: String, payload: Dictionary, customer: String, entities: Dictionary,
		condition: Dictionary, reserved: Dictionary) -> String:
	var posting := kind in [ASSIGN, RELEASE]
	if not payload.get("target_id") is String or payload.size() != (2 if posting else 1):
		return "invalid_payload"
	var id: String = payload.target_id
	var ship := _crew.has(id)
	if not ship and (not posting or id not in _fleets):
		return "invalid_target"
	var fleet: String = entities[id].fleet_id if ship else id
	if fleet.is_empty() or entities[fleet].controller_id != customer:
		return "not_controller"
	if reserved.has(id) or reserved.has(fleet):
		return "participant_reserved"
	if ship and condition.get(id, {}).get("hull", 1) == 0:
		return "ship_disabled"
	match kind:
		RECRUIT:
			if _crew[id].count >= _crew[id].capacity:
				return "crew_full"
			if _reserve.count == 0:
				return "no_recruits"
		DESIGNATE:
			if _flags.get(fleet) == id:
				return "already_flagship"
		ASSIGN, RELEASE:
			if not payload.get("officer_id") is String or not _officers.has(payload.officer_id):
				return "invalid_officer"
			if kind == RELEASE:
				if _posts.get(id) != payload.officer_id:
					return "wrong_post"
			elif _posts.has(id):
				return "post_occupied"
			elif _posts.values().has(payload.officer_id):
				return "officer_busy"
		_:
			return "invalid_payload"
	return ""


## Split a pool proportionally, leaving any fractional remainder in the
## original pool. Never round a displayed average back into persistent XP.
@warning_ignore("integer_division")
static func _take(pool: Dictionary, count: int) -> int:
	if count == 0:
		return 0
	var xp: int = pool.xp_total * count / pool.count
	pool.xp_total -= xp
	pool.count -= count
	return xp


func apply(kind: String, payload: Dictionary, entities: Dictionary) -> void:
	var id: String = payload.target_id
	match kind:
		RECRUIT:
			var crew: Dictionary = _crew[id]
			var amount := mini(crew.capacity - crew.count, _reserve.count)
			if crew.count == 0:
				crew.morale = 80
			crew.xp_total += _take(_reserve, amount)
			crew.count += amount
		DESIGNATE:
			_flags[entities[id].fleet_id] = id
		ASSIGN:
			_posts[id] = payload.officer_id
		RELEASE:
			_posts.erase(id)


func departure(id: String, fleet: String, sold: bool) -> void:
	if _flags.get(fleet) == id:
		_flags.erase(fleet)
	if sold:
		_posts.erase(id)
		var crew: Dictionary = _crew[id]
		_reserve.count += crew.count
		_reserve.xp_total += crew.xp_total
		crew.count = 0
		crew.xp_total = 0
		crew.morale = 0


## Consume a validated result exactly once, including during history replay.
@warning_ignore("integer_division")
func settle_battle(result: Dictionary, customer: String) -> void:
	for id in result.ships:
		var row: Dictionary = result.ships[id]
		if row.controller_id != customer or row.status == "reserve":
			continue
		if row.hull == 0:
			departure(id, row.fleet_id, false)
			_posts.erase(id)
		var crew: Dictionary = _crew[id]
		var losses: int = crew.count * (row.initial_hull - row.hull) / row.initial_hull
		_take(crew, losses)
		crew.xp_total += crew.count * row.xp
		crew.morale = maxi(0, crew.morale - losses) if crew.count else 0


func ship_view(id: String) -> Dictionary:
	var row: Dictionary = _crew[id].duplicate()
	row.captain_id = _posts.get(id, "")
	return row


func fleet_view(fleet: String) -> Dictionary:
	var flagship: String = _flags.get(fleet, "")
	var flag := BASE_BONUS if flagship != "" else 0
	var captain := _skill(flagship) if flag else 0
	var commander := _skill(fleet) if flag else 0
	return {"flagship_id": flagship, "commander_id": _posts.get(fleet, ""),
			"flagship_bonus": flag, "captain_bonus": captain, "commander_bonus": commander,
			"command_bonus": flag + captain + commander}


func _skill(post: String) -> int:
	return _officers[_posts[post]].skill if _posts.has(post) else 0


func roster() -> Dictionary:
	var records := _officers.duplicate(true)
	for id in records:
		records[id].target_id = ""
	for target in _posts:
		records[_posts[target]].target_id = target
	return {"officers": records, "reserve": _reserve.duplicate()}


func digest() -> String:
	return JSON.stringify([_crew, _reserve, _officers, _posts, _flags], "", true, true).sha256_text()
