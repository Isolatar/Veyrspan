extends RefCounted
## One delegated encounter at Cinder. The operator of the surrendered
## scout is distinct from the organisation holding its legal title.

const Galaxy := preload("res://src/core/galaxy.gd")
const World := Galaxy.World
const Resolver := preload("res://src/battle/auto_resolver.gd")
const Loadout := preload("res://src/battle/delegated_loadout.gd")
const PLAYER := "player"
const SOURCE := "watch"
const FLEET := "patrol"
const HOSTILE := "raiders"
const ROSTER := {
	SOURCE: {"name": "Watch", "hull_id": "base:destroyer_line", "surrender_percent": 0},
	"keel": {"name": "Keel", "hull_id": "base:freighter_light", "surrender_percent": 0},
	"wisp": {"name": "Wisp", "hull_id": "base:frigate_scout", "surrender_percent": 55},
}
const SEED := 42
const CAPACITY := 12
const STORES := 3

var world: World
var _orders := []


static func prepare(seed_value: int, people: int, stores: int) -> Dictionary:
	var ships := Galaxy.Registry.new()
	if not ships.load_file(Galaxy.SHIPS).is_empty():
		return {}
	var candidate := World.new(seed_value)
	candidate.create_character(PLAYER)
	candidate.create_organisation(HOSTILE)
	candidate.create_organisation("consortium")
	candidate.create_territory("", "vs_08")
	candidate.create_fleet(PLAYER, PLAYER, FLEET)
	candidate.create_fleet(HOSTILE, HOSTILE, "red_wing")
	for id: String in ROSTER:
		var owner := PLAYER if id == SOURCE else ("consortium" if id == "wisp" else HOSTILE)
		var fleet := FLEET if id == SOURCE else "red_wing"
		if candidate.assign_ship(candidate.create_ship(owner, id), fleet) != OK:
			return {}
	if not candidate.configure_boarding(SOURCE, people, stores, ROSTER, ships) or not candidate.finish_setup():
		return {}
	var sides := {"dawn": [FLEET], "dusk": ["red_wing"]}
	if (candidate.reserve_encounter("cinder", "vs_08", Vector2i.ZERO, sides, 0, 0, 2) != ""
			or candidate.advance_encounter("cinder", "deploy", 1, "deployment") != ""
			or candidate.advance_encounter("cinder", "engage", 2, "active") != ""):
		return {}
	var weapons := {}
	var defensive := []
	for key in ships.ids():
		var item := ships.definition(key)
		if item.kind == "weapon":
			weapons[key] = item
			if item.family == "point_defence":
				defensive.append(key)
	var encounter := candidate.encounter("cinder")
	var fits := {}
	for id in encounter.ships:
		var hp: int = ships.definition(ROSTER[id].hull_id).hull_hp
		fits[id] = Loadout.fit(encounter.ships[id], hp, weapons)
	var doctrine := {"distance_m": 200, "retreat_percent": 0}
	var policies := {FLEET: doctrine, "red_wing": doctrine}
	var result := Resolver.resolve(encounter, Loadout.catalogue(weapons), fits, policies, false, defensive)
	return {"world": candidate, "result": result} if result != null else {}


func start() -> String:
	if world != null:
		return "already_started"
	var trial := prepare(SEED, CAPACITY, STORES)
	if trial.is_empty():
		return "invalid_setup"
	var receipt: Dictionary = trial.world.commit_battle(trial.result, "settle", 3)
	if receipt.error_code != "":
		return receipt.error_code
	world = trial.world
	return ""


func view() -> Dictionary:
	return world.boarding_view(PLAYER)


static func payload(report: Dictionary, id: String, teams: int) -> Dictionary:
	return {"result_id": report.result_id, "fleet_id": report.fleet_id, "ship_id": id, "teams": teams}


func preview(report: Dictionary, id: String, teams: int) -> Dictionary:
	return world.preview_boarding(PLAYER, payload(report, id, teams))


func board(report: Dictionary, id: String, teams: int) -> String:
	var receipt := world.submit(PLAYER, {"actor_id": PLAYER, "id": "board_%d" % report.revision,
			"type": World.Boarding.BOARD, "expected_revision": report.revision,
			"payload": payload(report, id, teams)})
	if receipt.accepted:
		_orders.append({"target": id, "teams": teams})
	return receipt.error_code


## A small, versioned drill checkpoint. Rebuild the trusted battle and
## replay choices instead of accepting ownership, resistance or rewards.
func checkpoint() -> String:
	return JSON.stringify({"schema": 1, "orders": _orders, "digest": world.campaign_hash()})


static func restore(text: String) -> RefCounted:
	if text.length() > 1024:
		return null
	var data: Variant = JSON.parse_string(text)
	if (not data is Dictionary or data.size() != 3 or data.get("schema") != 1
			or not data.get("orders") is Array or data.orders.size() > 2 or not data.get("digest") is String):
		return null
	var drill := new()
	if drill.start() != "":
		return null
	for order in data.orders:
		if (not order is Dictionary or order.size() != 2 or not order.get("target") is String
				or not order.get("teams") is float or order.teams not in [1.0, 2.0, 3.0]):
			return null
		if drill.board(drill.view(), order.target, int(order.teams)) != "":
			return null
	return drill if drill.world.campaign_hash() == data.digest else null
