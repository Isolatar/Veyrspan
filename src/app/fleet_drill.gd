extends RefCounted
## A disposable campaign for the fleet and carrier drills. The running
## voyage, save repository and its random streams are never touched.

const Session := preload("res://src/app/campaign_session.gd")
const Flow := preload("res://src/battle/battle_flow.gd")
const ARENA := Rect2(-420, -280, 840, 560)
const REGIONS := {"dawn": Rect2(-420, -280, 80, 560), "dusk": Rect2(340, -280, 80, 560)}
const WINGS := ["Vanguard", "Beacon", "Meridian", "Solstice"]
const ACCEL := 36.0
const HULL := 100
const ARMOUR := 30
const SHIELD := 40
const COUNT := 20
const CARRIER := {"carrier": "Dawn_03", "wings": {"Kite": "guard", "Lance": "attack"},
		"supplies": 5, "weapon": "drill:wing_beam"}
const WING_BEAM := {"style": "beam", "range_m": 78, "speed_mps": 0,
		"cooldown_ticks": 51, "power": 0, "points": 3, "damage_id": "drill:light"}
const CATALOGUE := {
	"damage": {"drill:light": {"shield": 1, "armour": 1, "hull": 1}},
	"effects": {"drill:flare": {"style": "pulse", "range_m": 196, "speed_mps": 390,
			"cooldown_ticks": 48, "power": 1, "points": 18, "damage_id": "drill:light"}}
}

var _world := Session.World.new(42)
var _flow := Flow.new()
var _session := Session.new()
var _groups := {}
var _report := {}
var _tick := 0
var _speed := 0


static func _body(index: int, side: int) -> Dictionary:
	var offset := index % 5 - 2
	var centre := floori(index / 5.0) * 126 - 189
	var point := Vector2(side * (190 + absi(offset) * 44), centre + offset * 22)
	return {"position_m": point, "velocity_mps": Vector2.ZERO, "heading_rad": 0.0 if side < 0 else PI,
			"mass_kg": 1000, "thrust_n": 36000, "max_accel_mps2": ACCEL,
			"speed_cap_mps": 65.0, "turn_rate_rad_s": PI, "radius_m": 8.0}


static func _fit(index: int) -> Dictionary:
	return {"hull": HULL, "armour": ARMOUR, "power": 10, "recovery": 1,
			"shield": {"mode": "directional", "capacity": SHIELD, "arc_deg": 120, "delay_ticks": 300, "recharge": 0},
			"mounts": {"front": {"effect_id": "drill:flare", "ammo": 100, "offset_m": Vector2.ZERO,
					"bearing_deg": 0, "arc_deg": 120 + 10 * (index % 3)}}}


func start(carrier_drill: bool = false) -> String:
	if not _session.campaign_id().is_empty():
		return "already_started"
	_world.create_territory("", "reach")
	var count := 5 if carrier_drill else COUNT
	var catalogue := CATALOGUE.duplicate(true)
	if carrier_drill:
		catalogue.effects[CARRIER.weapon] = WING_BEAM
	var bodies := {}
	var fits := {}
	var rosters := {}
	for actor in ["player", "rival"]:
		_world.create_organisation(actor)
		_world.create_fleet(actor, actor, actor + "_fleet")
		var ids := []
		for index in count:
			var id := "%s_%02d" % ["Dawn" if actor == "player" else "Dusk", index + 1]
			_world.assign_ship(_world.create_ship(actor, id), actor + "_fleet")
			ids.append(id)
			bodies[id] = _body(index, -1 if actor == "player" else 1)
			fits[id] = _fit(index)
			if carrier_drill:
				var x := 270 if id == CARRIER.carrier else 185 + 22 * absi(index - 2)
				bodies[id].position_m = Vector2(-x if actor == "player" else x, (index - 2) * 78)
			if actor == "player":
				_groups.get_or_add(WINGS[floori(index / 5.0)], []).append(id)
		rosters[actor] = ids
	_world.finish_setup()
	var sides := {"dawn": ["player_fleet"], "dusk": ["rival_fleet"]}
	var policy := {"stance": "engage", "range_m": 140.0}
	var doctrines := {"player_fleet": policy, "rival_fleet": policy}
	var error := _session.activate("drill", _world)
	if error.is_empty():
		error = _world.reserve_encounter("exercise", "reach", Vector2i.ZERO, sides, 0, 0, count)
	if error.is_empty():
		error = _world.advance_encounter("exercise", "deploy", 1, "deployment")
	if error.is_empty():
		error = _world.advance_encounter("exercise", "begin", 2, "active")
	if error.is_empty():
		error = _flow.start(_world.encounter("exercise"), bodies, ARENA, REGIONS, catalogue, fits, _groups, doctrines,
				CARRIER if carrier_drill else {})
	if error.is_empty():
		error = _flow.set_contacts("player", 0, rosters.rival)
	if error.is_empty():
		error = _flow.set_contacts("rival", 0, rosters.player)
	return error


func observe() -> Dictionary:
	return _flow.observe("player")


func group(name: String, view: Dictionary) -> Array:
	var ids := []
	for id in _groups.get(name, []):
		if view.ships.has(id):
			ids.append(id)
	return ids


func speed(rate: int) -> String:
	var error := _flow.set_speed(rate)
	if error.is_empty():
		_speed = rate
	return error


## Free selections apply a single batch of ship overrides. Fixed groups use
## the group layer, so an existing individual instruction still wins.
func issue(view: Dictionary, ids: Array, layer: String, order: Dictionary, confirmed: bool = false) -> String:
	var scope := "selection"
	var subject: Variant = ids
	if layer == "fleet":
		scope = "fleet"
		subject = "player_fleet"
	elif _groups.has(layer):
		if order == {"kind": "withdraw"} and not confirmed and group(layer, view).size() == view.ships.size():
			return "confirmation_required"
		scope = "group"
		subject = layer
	elif layer != "selection":
		return "invalid_scope"
	var request := {"id": "drill_%d" % view.revision, "expected_revision": view.revision,
			"expected_tick": view.tick, "scope": scope, "subject_id": subject, "order": order}
	return _flow.submit("player", request, confirmed)


func order_wing(view: Dictionary, id: String, order: Dictionary) -> String:
	return _flow.submit("player", {"id": "drill_%d" % view.revision, "expected_revision": view.revision,
			"expected_tick": view.tick, "scope": "squadron", "subject_id": id, "order": order})


func advance() -> String:
	if not _report.is_empty():
		return "finished"
	if _speed == 0:
		return ""
	var error := _flow.advance(_tick)
	if not error.is_empty():
		return error
	_tick += _speed
	var result := _flow.result()
	if result == null:
		return ""
	var receipt := _session.commit_battle(result, "settle", 3)
	if not receipt.error_code.is_empty():
		return receipt.error_code
	# Exercise the campaign boundary without taking a disk slot.
	var saved := Session.Saves.Codec.encode(_world, "drill")
	if not saved.error_code.is_empty():
		return saved.error_code
	var loaded := Session.Saves.Codec.decode(saved.text)
	if loaded.error_code != "" or loaded.world.campaign_hash() != _world.campaign_hash():
		return "replay_mismatch"
	_report = _session.take_report()
	var final := observe()
	if final.has("fighters"):
		# Exercise-only statistics accompany the committed ship report.
		_report = _report.duplicate()
		_report.fighters = final.fighters
		_report.make_read_only()
	return ""


func report() -> Dictionary:
	return _report
