extends RefCounted

const Starter := preload("res://src/sim/starter_scenario.gd")
const Session := preload("res://src/app/campaign_session.gd")
const Codec := preload("res://src/persistence/save_codec.gd")
const GOLDEN := "res://tests/fixtures/saves/v2.json"
const NAMES := ["Hearth", "Rivet", "Meridian", "Ember", "Bastion Gate",
		"Pale Orchard", "Drift", "Cinder", "Quiet Reach", "Far Lantern"]
const OWNERS := ["alliance", "directorate", "consortium", "consortium", "directorate",
		"alliance", "", "", "", ""]


static func run(check: Callable) -> void:
	var result := Starter.load_fixture()
	check.call(result.error_code.is_empty(), "Load starter file: " + str(result.get("path", "")))
	if not result.has("world"):
		return
	_opening(check, result)
	_invalid(check)
	_persistence(check, result.world)


static func _opening(check: Callable, result: Dictionary) -> void:
	var world: Starter.World = result.world
	var data := world.galaxy()
	var date := world.calendar()
	check.call(world.now_min() == 0 and date.year == 2180 and date.month == 1 and date.day == 1,
			"1 January 2180")
	check.call(world.revision() == 0 and world.create_ship("player").is_empty(), "Sealed initial state")
	check.call(data.factions.size() == 3 and data.systems.size() == 10, "Three major factions, ten systems")
	for i in NAMES.size():
		var system: Dictionary = data.systems[i]
		check.call(system.id == "vs_%02d" % (i + 1) and system.name == NAMES[i]
				and world.entity(system.id).sovereign_id == OWNERS[i], "System and ownership " + NAMES[i])
	var parents := {}
	for body in data.bodies:
		parents[body.id] = body.system_id
	check.call(parents.size() == 10 and data.stations.size() == 6, "Ten bodies and six stations")
	for station in data.stations:
		var holding := world.entity(station.id)
		check.call(holding.territory_id == parents[station.body_id]
				and holding.legal_owner_id == world.entity(holding.territory_id).sovereign_id
				and holding.controller_id == holding.legal_owner_id, "Station ownership " + station.id)
	var p: Dictionary = data.player
	check.call(world.entity(p.station_id).territory_id == "vs_01" and p.background == "independent_mercenary",
			"Independent mercenary starts at Hearth")
	check.call(p.credits_cr == 8000 and p.crew == 40 and p.fuel == 60 and p.supplies == 25,
			"Exact starting balance and stores")
	check.call(p.hull_id == "base:frigate_patrol" and world.fleet_members(p.fleet_id) == [p.ship_id]
			and world.entity(p.ship_id).legal_owner_id == p.id and world.entity(p.fleet_id).controller_id == p.id,
			"Player owns and commands one Kestrel")
	var count := 0
	var property := false
	for record in world.snapshot().entities.values():
		if record.kind == Starter.World.Kind.SHIP:
			count += 1
		if record.get("sovereign_id") == p.id or (record.kind == Starter.World.Kind.HOLDING and record.legal_owner_id == p.id):
			property = true
	check.call(count == 1 and not property, "No extra ships, player holdings or sovereignty")
	check.call(data.hostile.credits_cr > 0 and data.hostile.system_id == "vs_08"
			and world.entity("vs_08").sovereign_id.is_empty(), "Funded minor has no sovereignty")
	check.call(result.neighbour == {"system_id": "vs_06", "station_id": "orchard_port", "distance_ly": 5.0},
			"Direct safe market 5 LY away")
	var hash_before := world.campaign_hash()
	data.player.fuel = 0
	data.systems.clear()
	check.call(world.campaign_hash() == hash_before, "Detached galaxy reads")
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Starter.FILE))
	for key in ["systems", "bodies", "stations", "factions"]:
		source[key].reverse()
	var shuffled := Starter.from_json(JSON.stringify(source))
	check.call(shuffled.world.campaign_hash() == hash_before, "File ordering cannot alter state")


static func _invalid(check: Callable) -> void:
	var source := FileAccess.get_file_as_string(Starter.FILE)
	for test in [
		["systems", 1, "id", "vs_01", "duplicate_id"],
		["systems", 3, "sovereign_id", "missing", "invalid_sovereign"],
		["systems", 1, "x_ly", 1.5, "invalid_number"],
		["bodies", 1, "system_id", "vs_99", "invalid_station"],
		["bodies", 9, "system_id", "vs_99", "invalid_body"],
		["bodies", 4, "id", "player", "duplicate_id"],
		["stations", 1, "body_id", "missing", "invalid_station"],
		["stations", 0, "owner_id", "raiders", "invalid_station"],
		["stations", 0, "safe_market", false, "no_safe_market"],
		["stations", 5, "safe_market", false, "no_safe_market"],
		["stations", 4, "safe_market", "yes", "invalid_flag"],
		["factions", 0, "definition_id", "base:unknown", "invalid_faction"],
		["player", -1, "ship_id", "hearth_port", "duplicate_id"],
		["player", -1, "hull_id", "base:unknown", "invalid_player"],
		["player", -1, "crew", -1, "invalid_number"],
		["player", -1, "supplies", 41, "invalid_player"],
		["player", -1, "credits_cr", 8001, "invalid_opening"],
		["player", -1, "station_id", "orchard_port", "invalid_opening"],
		["hostile", -1, "credits_cr", 0, "invalid_hostile"],
	]:
		var data: Dictionary = JSON.parse_string(source)
		var row: Dictionary = data[test[0]] if test[1] == -1 else data[test[0]][test[1]]
		row[test[2]] = test[3]
		var rejected := Starter.from_json(JSON.stringify(data))
		check.call(rejected.error_code == test[4] and not rejected.has("world") and not rejected.path.is_empty(),
				"%s.%s expects %s" % [test[0], test[2], test[4]])
	for x in [0, 8, 9]:
		var data: Dictionary = JSON.parse_string(source)
		data.systems[5].x_ly = x
		data.systems[5].y_ly = 0
		var result := Starter.from_json(JSON.stringify(data))
		var expected := "duplicate_position" if x == 0 else ("" if x == 8 else "no_safe_market")
		check.call(result.error_code == expected, "Market distance boundary %d LY" % x)
	var malformed: Dictionary = JSON.parse_string(source)
	malformed.id = 42
	check.call(Starter.from_json(JSON.stringify(malformed)).error_code == "unsupported_scenario",
			"Reject non-string scenario ID without a script error")
	var local: Dictionary = JSON.parse_string(source)
	local.stations[5].body_id = "hearth_prime"
	check.call(Starter.from_json(JSON.stringify(local)).error_code == "no_safe_market",
			"A second market at Hearth is not a neighbour")
	check.call(Starter.from_json("{").error_code == "invalid_json", "Malformed scenario")
	check.call(Starter.from_json(" ".repeat(Starter.MAX_BYTES + 1)).error_code == "too_large", "Bounded scenario")


static func _persistence(check: Callable, world: Starter.World) -> void:
	var golden := FileAccess.get_file_as_string(GOLDEN).strip_edges()
	check.call(Codec.encode(world, "starter").text == golden, "Stable schema 2 bytes")
	var loaded := Codec.decode(golden)
	check.call(loaded.error_code.is_empty() and loaded.world.campaign_hash() == world.campaign_hash(),
			"Full opening state survives save and load")
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Starter.FILE))
	source.systems[5].x_ly = 4
	var changed: Starter.World = Starter.from_json(JSON.stringify(source)).world
	changed.advance_time(20)
	var restored := Codec.decode(Codec.encode(changed, "edited").text)
	check.call(restored.world.campaign_hash() == changed.campaign_hash()
			and restored.world.galaxy().systems[5].x_ly == 4, "Load actual geography without regeneration")
	for code in ["missing_content", "invalid_number", "invalid_station", "invalid_player", "unmatched_entities"]:
		var data: Dictionary = JSON.parse_string(golden)
		match code:
			"unmatched_entities":
				data.world.galaxy.stations.pop_back()
			"missing_content":
				data.content_manifest = []
			"invalid_number":
				data.world.galaxy.player.credits_cr = "-1"
			"invalid_station":
				data.world.galaxy.stations[0].body_id = "unknown"
			"invalid_player":
				data.world.galaxy.player.fleet_id = "unknown"
		data.erase("checksum")
		data.schema_version = 2
		data.checksum = JSON.stringify(data, "", true, true).sha256_text()
		var rejected := Codec.decode(JSON.stringify(data))
		check.call(rejected.error_code == code and not rejected.has("world"), "Reject re-signed " + code)

	var session := Session.new()
	check.call(session.start_fixture("starter").error_code.is_empty()
			and session.campaign_hash() == world.campaign_hash(), "Explicit session start")
	check.call(session.start_fixture("").error_code == "invalid_campaign_id"
			and session.campaign_id() == "starter" and session.campaign_hash() == world.campaign_hash(),
			"Failed fixture start preserves active campaign")
	var slot := "scenario_" + Crypto.new().generate_random_bytes(12).hex_encode()
	check.call(session.save_slot(slot).error_code.is_empty(), "Write schema 2 to disk")
	session.activate("different", changed)
	check.call(session.load_slot(slot, "starter").error_code.is_empty()
			and session.campaign_hash() == world.campaign_hash(), "Restore the selected scenario from disk")
	DirAccess.remove_absolute(Session.Saves.DIRECTORY.path_join("slot_" + slot + ".json"))
