extends RefCounted
## Primitive scenario components. Ownership and membership live in WorldState alone.

const World := preload("res://src/core/world_state.gd")
const Registry := preload("res://src/content/content_registry.gd")
const SHIPS := "res://content/base/ships.json"
const Layout := preload("res://src/core/galaxy_layout.gd")
const GENERATED_MANIFEST := ["base:starter@1", "base:generation@1"]
const MANIFEST := ["base:starter@1"]
const HULL := "base:frigate_patrol"
const CARGO_CAPACITY := World.Logistics.CARGO_CAPACITY
const FUEL_CAPACITY := World.Logistics.FUEL_CAPACITY
const FUEL_PER_LY := World.Logistics.FUEL_PER_LY
const GROUPS := {
	"factions": ["id", "definition_id", "name"],
	"systems": ["id", "name", "x_ly", "y_ly", "role"],
	"bodies": ["id", "system_id", "kind"],
	"stations": ["id", "body_id", "safe_market"],
	"hostile": ["id", "system_id", "credits_cr", "fuel", "supplies"],
	"player": ["id", "background", "credits_cr", "fleet_id", "station_id", "ship_id",
			"hull_id", "crew", "fuel", "supplies"],
}
const NUMBERS := ["credits_cr", "fuel", "crew", "supplies", "x_ly", "y_ly"]
const FACTIONS := ["base:directorate", "base:consortium", "base:alliance"]


static func error(code: String, path: String) -> Dictionary:
	return {"error_code": code, "path": path}


## The starter manifest has one immutable fit per hull. Resolve it only
## when building a candidate campaign, never during a simulation step.
static func starting_catalogue() -> Dictionary:
	var registry := Registry.new()
	var issues := registry.load_file(SHIPS)
	if not issues.is_empty():
		return error("invalid_ship_catalogue", SHIPS + " " + issues[0].path)
	var hull := registry.definition(HULL)
	if (hull.get("kind") != "hull" or hull.crew != 40 or hull.cargo != CARGO_CAPACITY
			or hull.fuel_per_ly != FUEL_PER_LY or hull.supplies_per_day != 1):
		return error("invalid_starter_hull", HULL)
	return {"error_code": "", "registry": registry}


## The source uses integer JSON quantities. Saves use exact decimal strings.
static func _number(value: Variant, key: String, saved: bool) -> Variant:
	var n: int
	if saved:
		if not value is String or value.length() > 20 or not value.is_valid_int():
			return null
		n = value.to_int()
		if str(n) != value:
			return null
	elif value is int:
		n = value
	else:
		if not value is float or not is_finite(value) or absf(value) > 9007199254740991 or floorf(value) != value:
			return null
		n = int(value)
	if key in ["x_ly", "y_ly"]:
		return n if n >= -1000000 and n <= 1000000 else null
	return n if n >= 0 else null


static func _validate_row(row: Variant, fields: Array, path: String, saved: bool) -> Dictionary:
	if not row is Dictionary or row.size() != fields.size() or not row.has_all(fields):
		return error("invalid_fields", path)
	for key in fields:
		var value: Variant = row[key]
		if key in NUMBERS:
			row[key] = _number(value, key, saved)
			if row[key] == null:
				return error("invalid_number", path + "." + key)
		elif key == "safe_market":
			if not value is bool:
				return error("invalid_flag", path + "." + key)
		elif not value is String or value.strip_edges() != value or (value.is_empty()
				and key != "sovereign_id" and not (saved and key == "station_id")):
			return error("invalid_text", path + "." + key)
		elif key in ["id", "fleet_id", "ship_id"] and not value.is_valid_ascii_identifier():
			return error("invalid_id", path + "." + key)
	return {}


## Consume freshly parsed records. Sort by identity so JSON array order is immaterial.
static func parse(data: Variant, saved: bool, generated: bool = false) -> Dictionary:
	var keys := GROUPS.keys()
	if generated:
		keys.append("preset_id")
	if not data is Dictionary or data.size() != keys.size() or not data.has_all(keys):
		return error("invalid_galaxy", "$")
	if generated and (not data.preset_id is String or not Layout.PRESETS.has(data.preset_id)):
		return error("unsupported_preset", "preset_id")
	var ids := {}
	for group in GROUPS:
		var fields: Array = GROUPS[group].duplicate()
		if generated and group == "systems":
			fields.append("star_class")
		if not saved and group == "systems":
			fields.append("sovereign_id")
		if not saved and group == "stations":
			fields.append("owner_id")
		var single: bool = group in ["player", "hostile"]
		var rows: Variant = [data[group]] if single else data[group]
		if not rows is Array or rows.is_empty():
			return error("invalid_group", group)
		for i in rows.size():
			var path: String = group if single else "%s[%d]" % [group, i]
			var issue := _validate_row(rows[i], fields, path, saved)
			if not issue.is_empty():
				return issue
			for key in ["id", "fleet_id", "ship_id"]:
				if not rows[i].has(key):
					continue
				var id: String = rows[i][key]
				if ids.has(id):
					return error("duplicate_id", path + "." + key)
				ids[id] = true
		rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	return {}


static func for_save(galaxy: Dictionary) -> Dictionary:
	for group in GROUPS:
		var rows: Array = [galaxy[group]] if group in ["player", "hostile"] else galaxy[group]
		for row in rows:
			for key in NUMBERS:
				if row.has(key):
					row[key] = str(row[key])
	return galaxy


## Check component references against the candidate's authority records before sealing it.
static func validate(world: World, data: Dictionary, in_space: bool = false, extra_records: int = 0) -> Dictionary:
	# Each registered record must have a matching component. The other four
	# records are the minor organisation, player, fleet and ship.
	var expected: int = data.factions.size() + data.systems.size() + data.stations.size() + 4
	if world.entity_count() != expected + extra_records:
		return error("unmatched_entities", "world.entities")
	var factions := {}
	var definitions := {}
	for faction in data.factions:
		if (faction.definition_id not in FACTIONS or definitions.has(faction.definition_id)
				or world.entity(faction.id).get("kind") != World.Kind.ORGANISATION):
			return error("invalid_faction", faction.id)
		factions[faction.id] = true
		definitions[faction.definition_id] = true
	if definitions.size() != FACTIONS.size():
		return error("missing_faction", "factions")

	var layout: Layout
	if data.has("preset_id"):
		var profile: Dictionary = Layout.PRESETS[data.preset_id]
		if data.systems.size() != profile.count:
			return error("system_count", "systems")
		layout = Layout.new(profile.radius_ly)
	var systems := {}
	var positions := {}
	for system in data.systems:
		var record := world.entity(system.id)
		if (record.get("kind") != World.Kind.TERRITORY
				or (record.sovereign_id != "" and not factions.has(record.sovereign_id))):
			return error("invalid_sovereign", system.id)
		var position := Vector2i(system.x_ly, system.y_ly)
		if positions.has(position):
			return error("duplicate_position", system.id)
		if layout != null:
			if system.star_class not in Layout.STAR_CLASSES:
				return error("invalid_star", system.id)
			if not layout.reserve(position):
				return error("invalid_placement", system.id)
		positions[position] = true
		systems[system.id] = 0

	var bodies := {}
	for body in data.bodies:
		if layout != null and body.kind not in Layout.BODY_KINDS:
			return error("invalid_body", body.id)
		if not systems.has(body.system_id) or not world.entity(body.id).is_empty():
			return error("invalid_body", body.id)
		systems[body.system_id] += 1
		if layout != null and systems[body.system_id] > Layout.MAX_BODIES:
			return error("body_count", body.system_id)
		bodies[body.id] = body.system_id
	if systems.values().has(0):
		return error("missing_body", "systems")

	var ports := {}
	for station in data.stations:
		var holding := world.entity(station.id)
		if (holding.get("kind") != World.Kind.HOLDING or not factions.has(holding.legal_owner_id)
				or not factions.has(holding.controller_id) or bodies.get(station.body_id) != holding.territory_id):
			return error("invalid_station", station.id)
		ports[station.id] = true
	var minor: Dictionary = data.hostile
	if world.entity(minor.id).get("kind") != World.Kind.ORGANISATION or not systems.has(minor.system_id):
		return error("invalid_hostile", "hostile")
	var p: Dictionary = data.player
	var fleet := world.entity(p.fleet_id)
	var ship := world.entity(p.ship_id)
	var valid_location: bool = p.station_id.is_empty() if in_space else ports.has(p.station_id)
	if (world.entity(p.id).get("kind") != World.Kind.CHARACTER or not valid_location
			or fleet.get("kind") != World.Kind.FLEET or fleet.controller_id != p.id or fleet.legal_owner_id != p.id
			or ship.get("kind") != World.Kind.SHIP or ship.legal_owner_id != p.id or ship.fleet_id != fleet.id
			or p.hull_id != HULL or p.fuel > FUEL_CAPACITY or p.supplies > CARGO_CAPACITY):
		return error("invalid_player", "player")
	return {}
