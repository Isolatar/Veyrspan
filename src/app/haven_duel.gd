extends RefCounted
## A delegated one-on-one engagement in the existing Haven exercise.
## Stage on a verified copy so no failure can strand a live reservation.

const Resolver := preload("res://src/battle/auto_resolver.gd")
const Codec := preload("res://src/persistence/save_codec.gd")
const Scenario := preload("res://src/sim/shipyard_scenario.gd")
const World := Scenario.World
const POLICY := {"distance_m": 200, "retreat_percent": 40}
const ARMOUR := 20
const SHIELD := 20
const AMMO := 60


static func preview(view: Dictionary, id: String) -> Dictionary:
	if view.is_empty() or not view.ships.has(id):
		return {"error_code": "ship_unavailable"}
	var row: Dictionary = view.ships[id]
	if row.owner_id != "player" or row.controller_id != "player":
		return {"error_code": "not_owner"}
	var fleet: Dictionary = view.fleets[row.fleet_id]
	if fleet.reserved:
		return {"error_code": "participant_reserved"}
	if not view.service.job.is_empty():
		return {"error_code": "in_service"}
	if row.hull_hp <= 0:
		return {"error_code": "ship_disabled"}
	if row.personnel.count < row.crew:
		return {"error_code": "crew_required"}
	if fleet.flagship_id != id:
		return {"error_code": "flagship_required"}
	if not row.armed:
		return {"error_code": "weapon_required"}
	for rival in ["kite", "lumen"]:
		if rival in view.fleets.stock.ships and view.ships[rival].hull_hp > 0 and view.ships[rival].armed:
			return {"error_code": "", "ship_id": id, "fleet_id": row.fleet_id, "rival": rival}
	return {"error_code": "no_opponent"}


static func _catalogue(weapons: Dictionary) -> Dictionary:
	var effects := {}
	for id in weapons:
		var item: Dictionary = weapons[id]
		# Delegation samples one phase per second. PD has no ship target.
		effects[id] = {"style": "beam", "range_m": item.range_m, "speed_mps": 0,
				"cooldown_ticks": ceili(item.cycle_ms * 0.06), "power": item.power,
				"points": item.damage, "damage_id": "haven:standard"}
	return {"effects": effects, "damage": {"haven:standard": {"shield": 1, "armour": 1, "hull": 1}}}


static func _fit(ship: Dictionary, hp: int, weapons: Dictionary) -> Dictionary:
	var prior: Dictionary = ship.get("condition", {})
	var mounts := {}
	var shield: bool = ship.installed.has("shield")
	var power := 0
	for slot in ship.installed:
		var key: String = ship.installed[slot]
		if not weapons.has(key):
			continue
		var item: Dictionary = weapons[key]
		power += item.power
		var ammo: int = prior.get("ammo", {}).get(slot, AMMO)
		mounts[slot] = {"effect_id": key, "ammo": ammo, "offset_m": Vector2.ZERO, "bearing_deg": 0,
				"arc_deg": 180}
	return {"hull": hp, "armour": prior.get("armour", ARMOUR), "power": power, "recovery": power,
			"shield": {"mode": "directional" if shield else "none", "capacity": SHIELD if shield else 0,
					"arc_deg": 120 if shield else 360, "delay_ticks": 0, "recharge": 0}, "mounts": mounts}


static func run(world: World, id: String, revision: int) -> Dictionary:
	if revision != world.revision():
		return {"error_code": "stale_revision"}
	var view := world.yard_view("player")
	var plan := preview(view, id)
	if plan.error_code != "":
		return plan
	var saved := Codec.encode(world, Scenario.ID)
	if saved.error_code != "":
		return saved
	var loaded := Codec.decode(saved.text)
	if loaded.error_code != "":
		return loaded
	var candidate: World = loaded.world
	var key := "haven_duel_%d" % revision
	var sides := {"dawn": [plan.fleet_id], "dusk": ["stock"]}
	var error := candidate.reserve_encounter(key, "reach", Vector2i.ZERO, sides, revision, candidate.now_min(), 1)
	if error == "":
		error = candidate.advance_encounter(key, key + "_deploy", revision + 1, "deployment",
				{"dawn": [id], "dusk": [plan.rival]})
	if error == "":
		error = candidate.advance_encounter(key, key + "_start", revision + 2, "active")
	if error != "":
		return {"error_code": error}
	var encounter := candidate.encounter(key)
	var fits := {}
	var weapons: Dictionary = view.armoury.weapons
	for member in encounter.ships:
		fits[member] = _fit(encounter.ships[member], view.ships[member].hull_hp, weapons)
	var policies := {plan.fleet_id: POLICY, "stock": POLICY}
	var defensive := weapons.keys().filter(func(key: String) -> bool: return weapons[key].family == "point_defence")
	var result := Resolver.resolve(encounter, _catalogue(weapons), fits, policies, false, defensive)
	if result == null:
		return {"error_code": "condition_mismatch"}
	var receipt := candidate.commit_battle(result, key + "_settle", revision + 3)
	if receipt.error_code != "":
		return receipt
	var report := World.Result.report(result.record(), "player").duplicate()
	var after: Dictionary = candidate.yard_view("player").ships[id]
	report.crew_lost = view.ships[id].personnel.count - after.personnel.count
	report.make_read_only()
	return {"error_code": "", "world": candidate, "report": report}
