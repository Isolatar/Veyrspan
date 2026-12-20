extends RefCounted
## Two local teams share a clock. A rival takes one scripted turn after
## the first player action ending at or beyond minute 90.

const Galaxy := preload("res://src/core/galaxy.gd")
const World := Galaxy.World
const Field := World.Field
const PLAYER := "player"
const RIVAL := "wayfinder"
const RIVAL_MIN := 90
const FREIGHTER := "drift_wayfarer"
const DRIFT := "contact_03"
const TEAMS := {
	"echo": {"ship_id": "lark", "system_id": "vs_09", "name": "Lark", "system": "Quiet Reach"},
	"delta": {"ship_id": "ibis", "system_id": "vs_07", "name": "Ibis", "system": "Drift"},
	"rival": {"ship_id": "swift", "system_id": "vs_07", "name": "Swift", "system": "Drift"},
}
const SITES := {
	"contact_01": {
		"system_id": "vs_09", "signal": "Periodic pulse", "hazard": "Low interference",
		"name": "Silent relay", "definition_id": "base:ruin_relay", "exclusive": false,
		"finding": "Historical coordinates", "coordinates_ly": Vector2i(-8, -14),
		"expires_min": 1440, "lots": {
			"record": {"id": "echo_01", "definition_id": "base:guidance_record", "name": "Partial guidance record",
				"quantity": 1, "cargo": 2, "value_cr": 0},
		},
	},
	"contact_02": {
		"system_id": "vs_09", "signal": "Faint thermal trace", "hazard": "Unstable structure",
		"name": "Hollow vessel", "definition_id": "base:ruin_derelict", "exclusive": true,
		"finding": "The frame will collapse after one extraction.",
		"expires_min": 240, "lots": {
			"logs": {"id": "echo_02", "definition_id": "base:vessel_logs", "name": "Vessel logs",
				"quantity": 1, "cargo": 2, "value_cr": 0},
			"device": {"id": "echo_03", "definition_id": "base:relay_assembly", "name": "Relay assembly",
				"quantity": 1, "cargo": 14, "value_cr": 2200},
		},
	},
	DRIFT: {
		"system_id": "vs_07", "signal": "Broken transponder", "hazard": "Drifting debris",
		"name": "Abandoned freighter", "definition_id": "base:freighter_light", "exclusive": false,
		"finding": "Wayfarer at 0 HP when surveyed.",
		"ship_id": FREIGHTER, "custodian": "exchange", "expires_min": 180, "lots": {
			"circuits": {"id": "hold_01", "definition_id": "base:electronics", "name": "Electronics",
				"quantity": 8, "cargo": 8, "value_cr": 640},
			"metals": {"id": "hold_02", "definition_id": "base:metals", "name": "Refined metals",
				"quantity": 10, "cargo": 10, "value_cr": 400},
			"frames": {"id": "hold_03", "definition_id": "base:components", "name": "Ship components",
				"quantity": 6, "cargo": 6, "value_cr": 360},
		},
	},
}

var world: World
var _rival_acted := false


func start() -> String:
	if world != null:
		return "already_started"
	var ships := Galaxy.Registry.new()
	var goods := Galaxy.Registry.new()
	if not ships.load_file(Galaxy.SHIPS).is_empty() or not goods.load_file("res://content/base/commodities.json").is_empty():
		return "invalid_content"
	var candidate := World.new()
	candidate.create_character(PLAYER)
	candidate.create_organisation(RIVAL)
	candidate.create_organisation("exchange")
	candidate.create_organisation("institute")
	var teams := TEAMS.duplicate(true)
	var sites := SITES.duplicate(true)
	var fits := {}
	var patrol := ships.default_fit(Galaxy.HULL)
	var hull: String = sites[DRIFT].definition_id
	var freighter := ships.default_fit(hull)
	if patrol.error_code != "" or freighter.error_code != "":
		return "invalid_hull"
	for fleet: String in teams:
		var team: Dictionary = teams[fleet]
		var actor := RIVAL if fleet == "rival" else PLAYER
		candidate.create_fleet(actor, actor, fleet)
		if candidate.assign_ship(candidate.create_ship(actor, team.ship_id), fleet) != OK:
			return "invalid_team"
		fits[team.ship_id] = patrol.installed
		team.capacity = ships.definition(Galaxy.HULL).cargo
		team.supplies = 25
	for lot in sites[DRIFT].lots.values():
		if goods.definition(lot.definition_id).is_empty():
			return "invalid_cargo"
	candidate.create_ship("exchange", FREIGHTER)
	fits[FREIGHTER] = freighter.installed
	sites[DRIFT].tow_hp = floori(ships.definition(hull).hull_hp * 0.2)
	if not candidate.configure_field(sites, teams, fits) or not candidate.finish_setup():
		return "invalid_expedition"
	world = candidate
	return ""


func view() -> Dictionary:
	return world.field_view(PLAYER)


static func payload(contact: Dictionary, minute: int, kind: String, items: Array) -> Dictionary:
	var order := {"fleet_id": contact.fleet_id, "site_id": contact.id, "expected_min": minute}
	if kind == Field.TAKE:
		order.items = items.duplicate()
	return order


static func recommended(contact: Dictionary, free: int) -> Array:
	if contact.status != "surveyed":
		return []
	var items := Field.Salvage.recommend(contact.lots, free, false)
	return items.slice(0, 1) if contact.exclusive else items


func preview(kind: String, order: Dictionary) -> Dictionary:
	return world.preview_field(PLAYER, kind, order)


func _submit(actor: String, kind: String, order: Dictionary, revision: int) -> Dictionary:
	return world.submit(actor, {"id": "field_%d" % revision, "actor_id": actor, "type": kind,
			"expected_revision": revision, "payload": order})


func act(kind: String, order: Dictionary, revision: int) -> String:
	var result := _submit(PLAYER, kind, order, revision)
	if result.accepted and not _rival_acted and world.now_min() >= RIVAL_MIN:
		_rival_acted = true
		_rival_turn()
	return result.error_code


## The second crew must actually survey the same wreck, then carry the
## selected lots in its own hold. Never copy that crew's report to the player.
func _rival_turn() -> void:
	var other := world.field_view(RIVAL)
	var contact: Dictionary = other.contacts[DRIFT]
	if contact.status == "unknown":
		var scan := payload(contact, other.minute, Field.SURVEY, [])
		if not _submit(RIVAL, Field.SURVEY, scan, other.revision).accepted:
			return
		other = world.field_view(RIVAL)
		contact = other.contacts[DRIFT]
	var items := recommended(contact, other.teams[contact.fleet_id].free)
	if not items.is_empty():
		_submit(RIVAL, Field.TAKE, payload(contact, other.minute, Field.TAKE, items), other.revision)
