class_name StarterScenario
extends RefCounted
## M02.01 trusted fixture. Expose only a complete, sealed candidate to the caller.

const World := preload("res://src/core/world_state.gd")
const Galaxy := preload("res://src/core/galaxy.gd")
const FILE := "res://content/base/starter.json"
const MAX_BYTES := 1024 * 1024
const MAX_NEIGHBOUR_LY := 8


static func load_fixture(preset: String = World.Recovery.STANDARD, ironman: bool = false) -> Dictionary:
	var source := read_template()
	return assemble(World.new(), source.data, preset, ironman) if source.error_code.is_empty() else source


static func read_template() -> Dictionary:
	var file := FileAccess.open(FILE, FileAccess.READ)
	if file == null:
		return Galaxy.error("read_failed", FILE)
	if file.get_length() > MAX_BYTES:
		return Galaxy.error("too_large", FILE)
	return _parse_template(file.get_as_text())


static func from_json(text: String) -> Dictionary:
	var source := _parse_template(text)
	return assemble(World.new(), source.data) if source.error_code.is_empty() else source


static func _parse_template(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return Galaxy.error("too_large", "$")
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return Galaxy.error("invalid_json", "line %d" % (json.get_error_line() + 1))
	var data: Dictionary = json.data
	if (not data.get("schema") is float or data.schema != 1.0
			or not data.get("id") is String or data.id != "base:starter"):
		return Galaxy.error("unsupported_scenario", "$")
	data.erase("id")
	data.erase("schema")
	var issue := Galaxy.parse(data, false)
	if not issue.is_empty():
		return issue
	if data.systems.size() != 10:
		return Galaxy.error("system_count", "systems")
	for i in range(10):
		if data.systems[i].id != "vs_%02d" % (i + 1):
			return Galaxy.error("missing_system", "vs_%02d" % (i + 1))
	return {"error_code": "", "data": data}


## Consume a validated, detached source and seal the world only after all checks.
static func assemble(world: World, data: Dictionary,
		preset: String = World.Recovery.STANDARD, ironman: bool = false) -> Dictionary:
	var issue := _populate(world, data)
	if issue.is_empty():
		issue = Galaxy.validate(world, data)
	if not issue.is_empty():
		return issue
	var neighbour := _check_opening(world, data)
	if neighbour.has("error_code"):
		return neighbour
	var catalogue := Galaxy.starting_catalogue()
	if not catalogue.error_code.is_empty():
		return catalogue
	if not world.finish_setup(data, catalogue.registry, preset, ironman):
		return Galaxy.error("invalid_setup", "player")
	return {"error_code": "", "world": world, "neighbour": neighbour}


static func _populate(world: World, data: Dictionary) -> Dictionary:
	for faction in data.factions:
		if world.create_organisation(faction.id).is_empty():
			return Galaxy.error("invalid_faction", faction.id)
	if world.create_organisation(data.hostile.id).is_empty():
		return Galaxy.error("invalid_hostile", "hostile")
	for system in data.systems:
		if world.create_territory(system.sovereign_id, system.id).is_empty():
			return Galaxy.error("invalid_sovereign", system.id)
		system.erase("sovereign_id")
	var parents := {}
	for body in data.bodies:
		parents[body.id] = body.system_id
	for station in data.stations:
		var system_id: String = parents.get(station.body_id, "")
		var owner: String = station.owner_id
		if world.create_holding(system_id, owner, owner, station.id).is_empty():
			return Galaxy.error("invalid_station", station.id)
		station.erase("owner_id")

	var p: Dictionary = data.player
	if (world.create_character(p.id).is_empty()
			or world.create_fleet(p.id, p.id, p.fleet_id).is_empty()
			or world.create_ship(p.id, p.ship_id).is_empty()
			or world.assign_ship(p.ship_id, p.fleet_id) != OK):
		return Galaxy.error("invalid_player", "player")
	return {}


## Check direct distance only. The fixture has no hazards, lanes or travel simulation.
static func _check_opening(world: World, data: Dictionary) -> Dictionary:
	var systems := {}
	for system in data.systems:
		systems[system.id] = system

	var p: Dictionary = data.player
	var start := world.entity(p.station_id)
	if (start.territory_id != "vs_01" or p.background != "independent_mercenary"
			or p.credits_cr != 8000 or p.crew != 40 or p.fuel != 60 or p.supplies != 25):
		return Galaxy.error("invalid_opening", "player")
	var minor: Dictionary = data.hostile
	if (minor.system_id != "vs_08" or minor.credits_cr == 0 or minor.fuel == 0
			or minor.supplies == 0 or world.entity(minor.system_id).sovereign_id != ""):
		return Galaxy.error("invalid_hostile", "hostile")

	var origin: Dictionary = systems[start.territory_id]
	var safe_start := false
	var fuel_access := false
	var nearest := {}
	var limit := MAX_NEIGHBOUR_LY * MAX_NEIGHBOUR_LY
	for station in data.stations:
		if not station.safe_market:
			continue
		var target_id: String = world.entity(station.id).territory_id
		if target_id == minor.system_id:
			return Galaxy.error("unsafe_market", station.id)
		if station.id == p.station_id:
			safe_start = true
		if target_id == start.territory_id:
			continue
		var dx: int = systems[target_id].x_ly - origin.x_ly
		var dy: int = systems[target_id].y_ly - origin.y_ly
		var squared := dx * dx + dy * dy
		if squared > MAX_NEIGHBOUR_LY ** 2 or squared * Galaxy.FUEL_PER_LY * Galaxy.FUEL_PER_LY > p.fuel * p.fuel:
			continue
		if systems[target_id].role == "volatiles_fuel_refinery":
			fuel_access = true
		if squared <= limit:
			nearest = {"station_id": station.id, "system_id": target_id, "distance_ly": sqrt(squared)}
			limit = squared
	if not safe_start or nearest.is_empty():
		return Galaxy.error("no_safe_market", "stations")
	if data.has("preset_id") and not fuel_access:
		return Galaxy.error("no_fuel_market", "stations")
	return nearest
