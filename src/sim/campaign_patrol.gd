extends RefCounted
## Local security for the campaign exercise. Reserve hulls exist at setup.
## Only the scheduler sees both rosters. The commander sees its own sensor.

const Galaxy := preload("res://src/core/galaxy.gd")
const World := Galaxy.World
const AI := preload("res://src/core/military_planner.gd")
const Loadout := preload("res://src/battle/delegated_loadout.gd")
const Treaty := World.Front.Diplomacy
const HOME := "alliance"
const ENEMY := "raiders"
const SYSTEM := "vs_01"
const GUARD := "picket"
const RAID := "corsair"
const SIDES := {GUARD: HOME, RAID: ENEMY}
const POOL := 10
const SORTIE_CR := 100

var relations := Treaty.new({HOME: 0, ENEMY: 0, "consortium": 0, "directorate": 0}, {})
var _front := World.Front.new(relations)
var _world: World
var _ships := Galaxy.Registry.new()
var _roster := {}
var _funds := {GUARD: 3000, RAID: 5000}
var _stores := {GUARD: 30, RAID: 12}
var _spent := {GUARD: 0, RAID: 0}


func _order(actor: String, other: String, kind: String, fields: Dictionary) -> String:
	var pair := relations.view(actor, other)
	var payload := {"other": other, "minute": _world.now_min()}
	payload.merge(fields)
	var request := {"id": "policy_%s_%s_%d" % [actor, other, pair.revision], "actor_id": actor,
			"expected_revision": pair.revision, "type": kind, "payload": payload}
	return relations.submit(actor, request, _world.now_min())


func prepare(world: World, majors: Array) -> String:
	_world = world
	if not _ships.load_file(Galaxy.SHIPS).is_empty():
		return "missing_ships"
	for actor: String in majors:
		for other: String in majors:
			if actor >= other:
				continue
			var terms := {"term": Treaty.TRADE, "amount_cr": 0}
			if _order(actor, other, Treaty.OFFER, terms) != "":
				return "trade_offer"
			var offer: Dictionary = relations.view(other, actor).offer
			if _order(other, actor, Treaty.ACCEPT, {"offer_id": offer.id}) != "":
				return "trade_accept"
	if _order(ENEMY, HOME, Treaty.WAR, {"aim": "trade_route"}) != "":
		return "war_failed"
	for fleet: String in SIDES:
		var actor: String = SIDES[fleet]
		if world.create_fleet(actor, actor, fleet) != fleet:
			return "fleet_setup"
		for i in POOL:
			var id := "%s_%02d" % [fleet, i]
			if world.create_ship(actor, id) != id:
				return "reserve_setup"
			_roster[id] = {"name": id, "surrender_percent": 0,
					"hull_id": Galaxy.HULL if fleet == GUARD else "base:frigate_scout"}
	# Use standard fits, with boarding and surrender disabled.
	if not world.configure_boarding("picket_00", 0, 0, _roster, _ships) or not world.configure_front(_front):
		return "front_setup"
	return ""


func _deploy(fleet: String) -> String:
	for member in _world.fleet_members(fleet):
		if _world.battle_state(member).get("hull", 1) > 0:
			return member
	var actor: String = SIDES[fleet]
	for i in POOL:
		var id := "%s_%02d" % [fleet, i]
		if _world.entity(id).fleet_id != "":
			continue
		var request := {"type": World.Command.ASSIGN_SHIPS, "actor_id": actor, "id": "deploy_" + id,
				"expected_revision": _world.revision(), "payload": {"fleet_id": fleet, "ship_ids": [id]}}
		return id if _world.submit(actor, request).accepted else ""
	return ""


func can_raid() -> bool:
	return _funds[RAID] >= SORTIE_CR and _stores[RAID] > 0


## A seeded local raid interrupts loading. Battle time counts toward the day.
func respond() -> Dictionary:
	var policy := {"doctrine": "base:alliance", "supplies": _stores[GUARD], "reserve": 1, "strength": 1,
			"budget_cr": _funds[GUARD], "floor_cr": 100, "sortie_cr": SORTIE_CR}
	if not can_raid():
		return {"error_code": "raid_exhausted"}
	var guard := _deploy(GUARD)
	var scout := _deploy(RAID)
	if guard == "" or scout == "":
		return {"error_code": "no_reinforcement"}
	var distance := 50 + _world.draw_random("events") % 51
	_front.sample({
		GUARD: {"actor": HOME, "system": SYSTEM, "point": Vector2i.ZERO, "size_estimate": 1},
		RAID: {"actor": ENEMY, "system": SYSTEM, "point": Vector2i(distance, 0), "size_estimate": 1},
	}, _world.now_min())
	var plan := AI.objective(_front.view(HOME, GUARD, _world.now_min()), policy)
	if plan.kind != AI.INTERCEPT:
		return {"error_code": "no_intercept"}
	var id := "intercept_%d" % _world.battle_count()
	var sides := {"attack": [GUARD], "defend": [plan.id]}
	var issue := _world.reserve_encounter(id, SYSTEM, Vector2i.ZERO, sides, _world.revision(), _world.now_min())
	if issue != "":
		return {"error_code": issue}
	for phase in [World.Encounter.DEPLOYMENT, World.Encounter.ACTIVE]:
		issue = _world.advance_encounter(id, id + "_" + phase, _world.revision(), phase)
		if issue != "":
			return {"error_code": issue}
	var doctrine := {"distance_m": 200, "retreat_percent": 0}
	var result := Loadout.resolve(_world.encounter(id), _ships, _roster, {GUARD: doctrine, RAID: doctrine})
	var receipt := _world.commit_battle(result, id + "_commit", _world.revision())
	if receipt.error_code != "":
		return receipt
	for fleet in SIDES:
		_funds[fleet] -= SORTIE_CR
		_stores[fleet] -= 1
		_spent[fleet] += SORTIE_CR
	_front.sample({}, _world.now_min())
	return {"error_code": "", "guard": guard, "scout": scout, "range_km": distance,
			"guard_hp": _world.battle_state(guard).hull, "scout_hp": _world.battle_state(scout).hull,
			"result_id": receipt.result_id, "minutes": result.record().minutes}


func snapshot() -> Dictionary:
	return {"funds_cr": _funds.duplicate(), "supplies": _stores.duplicate(), "spent_cr": _spent.duplicate()}


func audit() -> String:
	var battles := _world.battle_count()
	for fleet in SIDES:
		var opening := 3000 if fleet == GUARD else 5000
		var stores := 30 if fleet == GUARD else 12
		if (_funds[fleet] < 0 or _stores[fleet] < 0 or _funds[fleet] + _spent[fleet] != opening
				or _spent[fleet] != battles * SORTIE_CR or _stores[fleet] + battles != stores):
			return "sortie_budget"
		if _world.encounter_for(fleet) != "":
			return "unreleased_battle"
	return ""
