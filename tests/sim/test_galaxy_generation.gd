extends RefCounted

const Generator := preload("res://src/sim/galaxy_generator.gd")
const Session := preload("res://src/app/campaign_session.gd")
const Codec := preload("res://src/persistence/save_codec.gd")
const Layout := Generator.Layout
const GOLDEN := "res://tests/fixtures/saves/v3.json"
const SMALL := "base:systems_30"
const SEEDS := 100


static func run(check: Callable) -> void:
	_test_inputs(check)
	for preset_id in Layout.PRESETS:
		var valid := 0
		for campaign_seed in SEEDS:
			var result := Generator.generate(preset_id, campaign_seed)
			var issue: String = result.error_code
			if issue.is_empty():
				issue = _check_world(result.world, preset_id)
			check.call(issue.is_empty(), "%s seed %d: %s" % [preset_id, campaign_seed, issue])
			if issue.is_empty():
				valid += 1
		print("Generation %s: %d/%d valid starts" % [preset_id, valid, SEEDS])
		_test_replay(check, preset_id)
	_test_save_failures(check)
	_test_session(check)


## Check the assembled world independently of the generator and its exclusion grid.
static func _check_world(world: Generator.World, preset_id: String) -> String:
	var data := world.galaxy()
	var profile: Dictionary = Layout.PRESETS[preset_id]
	if data.preset_id != preset_id or data.systems.size() != profile.count:
		return "incorrect preset or count"
	var ids := {}
	var positions := {}
	var ordered: Array[Vector2i] = []
	for group in [data.factions, data.systems, data.bodies, data.stations, [data.hostile, data.player]]:
		for row in group:
			if row.id.is_empty() or ids.has(row.id):
				return "duplicate ID " + row.id
			ids[row.id] = true
	for system in data.systems:
		var point := Vector2i(system.x_ly, system.y_ly)
		if point.length_squared() > profile.radius_ly ** 2 or system.star_class not in Layout.STAR_CLASSES:
			return "invalid star " + system.id
		positions[system.id] = point
		ordered.append(point)
	ordered.sort()
	for i in ordered.size():
		for j in range(i + 1, ordered.size()):
			if ordered[j].x - ordered[i].x >= 4:
				break
			if ordered[j].distance_squared_to(ordered[i]) < 16:
				return "stars closer than 4 LY"

	var counts := {}
	var parents := {}
	for body in data.bodies:
		if not positions.has(body.system_id) or body.kind not in Layout.BODY_KINDS:
			return "invalid body " + body.id
		parents[body.id] = body.system_id
		counts[body.system_id] = counts.get(body.system_id, 0) + 1
		if counts[body.system_id] > 4:
			return "too many bodies"
	if counts.size() != profile.count:
		return "system without bodies"

	var p: Dictionary = data.player
	if (ids.has(p.fleet_id) or ids.has(p.ship_id) or p.fleet_id == p.ship_id
			or world.fleet_members(p.fleet_id) != [p.ship_id] or world.now_min() != 0
			or p.credits_cr != 8000 or p.crew != 40 or p.fuel != 60 or p.supplies != 25):
		return "invalid opening fleet"
	var home: Vector2i = positions.vs_01
	if home.distance_squared_to(positions[data.hostile.system_id]) <= 64:
		return "hostile start"
	var owners := {}
	var home_safe := false
	var fuel_safe := false
	for station in data.stations:
		var port := world.entity(station.id)
		if (parents.get(station.body_id) != port.territory_id
				or world.entity(port.territory_id).sovereign_id != port.legal_owner_id):
			return "invalid station " + station.id
		owners[port.legal_owner_id] = true
		if station.id == p.station_id and port.territory_id == "vs_01":
			home_safe = station.safe_market
		if station.safe_market and port.territory_id == "vs_04":
			var distance := home.distance_to(positions.vs_04)
			fuel_safe = distance <= 8 and distance * 3 <= p.fuel
	if not home_safe or not fuel_safe:
		return "no safe opening or reachable fuel market"
	if owners.size() != 3 or not owners.has_all(["alliance", "directorate", "consortium"]):
		return "missing founding assets"
	return ""


static func _test_inputs(check: Callable) -> void:
	for invalid in [null, 30, "", "base:systems_10", "base:systems_501"]:
		check.call(Generator.generate(invalid, 0).error_code == "unsupported_preset", "Reject unsupported preset")
	for invalid in [null, 12.5, true, "42", []]:
		check.call(Generator.generate(SMALL, invalid).error_code == "invalid_seed", "Reject non-integer seed")
	for value in [-9223372036854775808, 9223372036854775807]:
		var world: Generator.World = Generator.generate(SMALL, value).world
		check.call(world.snapshot().random.seed == str(value), "Keep signed seed " + str(value))
	var grid := Layout.new(8)
	check.call(grid.reserve(Vector2i.ZERO) and not grid.reserve(Vector2i(3, 2))
			and grid.reserve(Vector2i(4, 0)) and not grid.reserve(Vector2i(9, 0)), "Exact spacing and radius")
	var impossible := Generator._place_systems({}, {"count": 30, "radius_ly": 1},
			Generator._stream("test", "positions"), Generator._stream("test", "stars"))
	check.call(impossible.error_code == "placement_exhausted", "Impossible placement has a bounded exit")


static func _test_replay(check: Callable, preset_id: String) -> void:
	var first: Generator.World = Generator.generate(preset_id, 42).world
	var repeat: Generator.World = Generator.generate(preset_id, 42).world
	var other: Generator.World = Generator.generate(preset_id, 43).world
	check.call(first.campaign_hash() == repeat.campaign_hash(), "Repeat " + preset_id)
	var a := first.galaxy()
	var b := other.galaxy()
	check.call(a.systems != b.systems and a.bodies != b.bodies and a.factions == b.factions,
			"Seed varies geography and preserves lore " + preset_id)
	var baseline := Generator.World.new(42)
	baseline.draw_random("generation")
	baseline.draw_random("generation")
	check.call(first.snapshot().random == baseline.snapshot().random, "Generation stream isolation " + preset_id)
	var packed := Codec.encode(first, "seed42")
	if preset_id == SMALL:
		check.call(packed.text == FileAccess.get_file_as_string(GOLDEN).strip_edges(), "Stable schema 3 bytes")
	var loaded := Codec.decode(packed.text)
	check.call(loaded.error_code.is_empty() and loaded.world.campaign_hash() == first.campaign_hash(),
			"Generated state round trip " + preset_id)
	check.call(loaded.world.draw_random("generation") == first.draw_random("generation"),
			"Resume generation stream " + preset_id)


static func _test_save_failures(check: Callable) -> void:
	var golden := FileAccess.get_file_as_string(GOLDEN)
	for expected in ["unsupported_preset", "system_count", "invalid_star", "invalid_placement",
			"invalid_body", "body_count", "missing_content"]:
		var doc: Dictionary = JSON.parse_string(golden)
		var galaxy: Dictionary = doc.world.galaxy
		match expected:
			"unsupported_preset":
				galaxy.preset_id = "custom:missing"
			"system_count":
				galaxy.preset_id = "base:systems_75"
			"invalid_star":
				galaxy.systems[0].star_class = "unknown"
			"invalid_placement":
				galaxy.systems[0].x_ly = str(int(galaxy.systems[1].x_ly) + 1)
				galaxy.systems[0].y_ly = galaxy.systems[1].y_ly
			"invalid_body":
				galaxy.bodies[0].kind = "unknown"
			"body_count":
				for i in 4:
					galaxy.bodies.append({"id": "extra_%d" % i, "kind": "icy", "system_id": "vs_01"})
			"missing_content":
				doc.content_manifest.pop_back()
		var result := Codec.decode(_signed(doc))
		check.call(result.error_code == expected and not result.has("world"), "Reject re-signed " + expected)


static func _signed(doc: Dictionary) -> String:
	doc.erase("checksum")
	doc.schema_version = 3
	doc.checksum = JSON.stringify(doc, "", true, true).sha256_text()
	return JSON.stringify(doc)


static func _test_session(check: Callable) -> void:
	var session := Session.new()
	check.call(session.start_generated("generated", SMALL, 42).error_code.is_empty(), "Start generated session")
	var before := session.campaign_hash()
	check.call(session.start_generated("other", "unknown", 4).error_code == "unsupported_preset"
			and session.start_generated("other", SMALL, false).error_code == "invalid_seed"
			and session.campaign_hash() == before and session.campaign_id() == "generated",
			"Failed setup preserves active session")
	var slot := "generated_" + Crypto.new().generate_random_bytes(12).hex_encode()
	check.call(session.save_slot(slot).error_code.is_empty(), "Write generated slot")
	session.start_fixture("fixed")
	check.call(session.load_slot(slot, "generated").error_code.is_empty()
			and session.campaign_hash() == before, "Restore generated slot over fixed world")
	var path := Session.Saves.DIRECTORY.path_join("slot_" + slot + ".json")
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	doc.world.galaxy.preset_id = "custom:missing"
	DirAccess.rename_absolute(path, path + ".bak")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(_signed(doc))
	file.close()
	var rejected := session.load_slot(slot, "generated")
	check.call(rejected.error_code == "unsupported_preset" and not rejected.has("source")
			and session.campaign_hash() == before, "Never silently revert an unsupported preset")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
