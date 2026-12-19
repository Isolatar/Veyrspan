extends RefCounted

const World := preload("res://src/core/world_state.gd")
const Codec := preload("res://src/persistence/save_codec.gd")
const Repository := preload("res://src/persistence/save_repository.gd")
const FIXTURE := "res://tests/fixtures/saves/v1.json"
const ORDER := {
	"id": "order-1", "type": "assign_ships", "actor_id": "captain", "expected_revision": 0,
	"payload": {"fleet_id": "fleet", "ship_ids": ["ship"]},
}


static func run(check: Callable) -> void:
	_test_round_trip(check)
	_test_rejections(check)
	_test_slots(check)


static func _fixture() -> World:
	var world := World.new(-9223372036854775808)
	world.create_character("captain")
	world.create_organisation("state")
	world.create_territory("state", "port")
	world.create_holding("port", "captain", "state", "business")
	world.create_fleet("state", "captain", "fleet")
	world.create_ship("captain", "ship")
	world.create_ship("captain")
	world.finish_setup()
	world.submit("captain", ORDER)
	world.draw_random("economy")
	world.draw_random("battles")
	world.schedule_event(2, 0, "first")
	world.schedule_event(2, 1, "second")
	world.schedule_event(4, 0, "third")
	world.schedule_event(9223372036854775807, -4, "distant")
	world.advance_time(10, 1)
	world.set_paused(true)
	return world


static func _test_round_trip(check: Callable) -> void:
	var empty := World.new()
	check.call(Codec.encode(empty, "test").error_code == "not_at_boundary", "Reject unfinished setup")
	empty.finish_setup()
	check.call(Codec.encode(empty, " ").error_code == "invalid_campaign_id", "Require campaign ID")
	var initial := Codec.decode(Codec.encode(empty, "test").text)
	check.call(initial.world.campaign_hash() == empty.campaign_hash(), "Round-trip initial state")
	empty.schedule_event(3, 0, "boundary")
	var handler := func(_event: Dictionary) -> void:
		check.call(Codec.encode(empty, "test").error_code == "not_at_boundary", "Reject mid-dispatch save")
	empty.advance_time(5, 1, handler)

	var world := _fixture()
	var before := world.campaign_hash()
	var packed := Codec.encode(world, "fixture")
	var golden := FileAccess.get_file_as_string(FIXTURE).strip_edges()
	check.call(packed.text == golden, "Stable schema 1 fixture bytes")
	var result := Codec.decode(golden)
	check.call(result.error_code.is_empty() and result.campaign_id == "fixture", "Read archived fixture")
	var loaded: World = result.world
	check.call(loaded != world and before == loaded.campaign_hash(), "Round-trip complete canonical state")
	check.call(Codec.encode(loaded, "fixture").text == golden, "Canonical re-encoding")
	check.call(loaded.fleet_members("fleet") == ["ship"], "Rebuild reverse roster")
	check.call(loaded.submit("captain", ORDER).error_code == "duplicate_command"
			and loaded.campaign_hash() == before, "Replay protection survives loading")
	check.call(loaded.is_paused() and loaded.advance_time(100).events.is_empty(),
			"Paused backlog remains paused")
	for name in World.RandomStreams.NAMES:
		check.call(loaded.draw_random(name) == world.draw_random(name), "Continue RNG " + name)
	for candidate in [world, loaded]:
		candidate.set_paused(false)
		candidate.schedule_event(2, 1, "new")
	var events := loaded.advance_time(0)
	var expected := world.advance_time(0)
	check.call(str(events) == str(expected), "Keep event log field order across restore")
	check.call(events == expected and events.events.size() == 3
			and events.events[0].type == "second" and events.events[1].type == "new"
			and loaded.now_min() == 10, "Retain target, tie order and sequence after restore")
	var next := ORDER.duplicate(true)
	next.id = "order-2"
	next.expected_revision = 1
	next.payload.ship_ids = ["e_1"]
	var output := loaded.submit("captain", next)
	check.call(output.accepted and output == world.submit("captain", next),
			"Continue committed revisions and event ticks")
	check.call(loaded.campaign_hash() == world.campaign_hash(), "Same state after continued simulation")
	loaded.advance_time(1)
	check.call(loaded.now_min() != world.now_min(), "Loaded world is independent")


## Recompute the checksum to ensure semantic validation is exercised independently.
static func _signed(data: Dictionary) -> String:
	data.erase("checksum")
	data.schema_version = int(data.schema_version)
	data.checksum = JSON.stringify(data, "", true, true).sha256_text()
	return JSON.stringify(data)


static func _reject(check: Callable, text: String, code: String, label: String) -> void:
	var result := Codec.decode(text)
	check.call(result.error_code == code and not result.has("world"), label + " gives " + code)


static func _test_rejections(check: Callable) -> void:
	var original := FileAccess.get_file_as_string(FIXTURE)
	_reject(check, "{", "invalid_json", "Truncated JSON")
	_reject(check, "{}", "invalid_format", "Missing format")
	_reject(check, original.replace("order-1", "order-9"), "checksum_mismatch", "Tampered command")
	var data: Dictionary = JSON.parse_string(original)
	for version in [0, 15]:
		data.schema_version = version
		_reject(check, _signed(data), "unsupported_schema", "Schema %d" % version)
	for case in [
		["build_id", "other", "incompatible_build"],
		["content_manifest", ["absent:mod"], "missing_content"],
		["campaign_id", null, "invalid_campaign_id"],
		["world", [], "invalid_world"],
		["rng", {}, "invalid_rng"],
		["scheduler", false, "invalid_scheduler"],
	]:
		data = JSON.parse_string(original)
		data[case[0]] = case[1]
		_reject(check, _signed(data), case[2], case[0])
	for case in [
		["world", "revision", "4", "invalid_counters"],
		["world", "next_id", "999", "invalid_continuation"],
		["world", "next_id", "9223372036854775808", "invalid_counters"],
		["world", "committed_ids", [null], "invalid_continuation"],
		["rng", "states", {}, "invalid_rng"],
		["rng", "seed", 0.0, "invalid_rng"],
		["scheduler", "now_min", "11", "invalid_continuation"],
		["scheduler", "sequence", "0", "invalid_continuation"],
		["scheduler", "queue", [null], "invalid_scheduler"],
	]:
		data = JSON.parse_string(original)
		data[case[0]][case[1]] = case[2]
		_reject(check, _signed(data), case[3], case[1])
	for case in [["fleet_id", "missing"], ["legal_owner_id", "port"], ["kind", null], ["id", ""]]:
		data = JSON.parse_string(original)
		for row in data.world.entities:
			if row.id == "ship":
				row[case[0]] = case[1]
		_reject(check, _signed(data), "invalid_entities", "Bad ship " + case[0])
	data = JSON.parse_string(original)
	data.world.entities.append(data.world.entities[0])
	_reject(check, _signed(data), "invalid_entities", "Duplicate record")
	data = JSON.parse_string(original)
	data.scheduler.queue.reverse()
	_reject(check, _signed(data), "invalid_continuation", "Out-of-order queue")
	data = JSON.parse_string(original)
	data.scheduler.queue[1].sequence = data.scheduler.queue[0].sequence
	_reject(check, _signed(data), "invalid_continuation", "Duplicate sequence")


static func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


static func _test_slots(check: Callable) -> void:
	var world := _fixture()
	var slot := "test_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var path := Repository.DIRECTORY.path_join("slot_" + slot + ".json")
	var backup := path + ".bak"
	var stage := path + ".tmp"
	check.call(Repository.save_slot("../bad", world, "test").error_code == "invalid_slot",
			"Reject paths as slot names")
	check.call(Repository.load_slot(slot).error_code == "not_found", "Report absent slot")
	check.call(Repository.save_slot(slot, world, "test").error_code.is_empty(), "Write first generation")
	var first := FileAccess.get_file_as_string(path)
	var first_hash := world.campaign_hash()
	_write(stage, "interrupted")
	check.call(Repository.load_slot(slot).world.campaign_hash() == first_hash, "Ignore stale stage")
	world.draw_random("ai")
	var current := world.campaign_hash()
	check.call(Repository.save_slot(slot, world, "test").error_code.is_empty(), "Replace stale stage")
	check.call(FileAccess.get_file_as_string(backup) == first, "Preserve prior verified bytes")
	var second := FileAccess.get_file_as_string(path)
	var primary := Repository.load_slot(slot)
	check.call(primary.source == "primary" and primary.world.campaign_hash() == current,
			"Load latest valid generation")

	# Force filesystem errors before and after the new generation is staged.
	for blocked in [stage, backup + ".tmp"]:
		DirAccess.make_dir_absolute(blocked)
		var failure := Repository.save_slot(slot, primary.world, "later")
		DirAccess.remove_absolute(blocked)
		check.call(failure.error_code == ("stage_failed" if blocked == stage else "backup_failed"),
				"Report blocked staging path")
		check.call(FileAccess.get_file_as_string(path) == second
				and FileAccess.get_file_as_string(backup) == first, "Failed save preserves both copies")

	var newer: Dictionary = JSON.parse_string(second)
	newer.schema_version = 15
	var future := _signed(newer)
	_write(path, future)
	check.call(Repository.load_slot(slot).error_code == "unsupported_schema",
			"Never silently roll back a newer save")
	check.call(Repository.save_slot(slot, world, "test").error_code == "existing_save_invalid"
			and FileAccess.get_file_as_string(path) == future, "Incompatible original survives")
	var oversized := FileAccess.open(path, FileAccess.WRITE)
	var resized := oversized.resize(Codec.MAX_BYTES + 1)
	oversized.close()
	check.call(resized == OK and Repository.load_slot(slot).error_code == "too_large",
			"Reject oversized file before decode")
	_write(path, "{broken")
	var recovered := Repository.load_slot(slot)
	check.call(recovered.source == "backup" and recovered.primary_error == "invalid_json"
			and recovered.world.campaign_hash() == first_hash, "Report and recover corrupt primary")
	check.call(FileAccess.get_file_as_string(path) == "{broken", "Recovery is read-only")
	DirAccess.remove_absolute(path)
	check.call(Repository.load_slot(slot).source == "backup", "Recover missing primary")
	_write(backup, "{}")
	var failed := Repository.load_slot(slot)
	check.call(failed.backup_error == "invalid_format" and not failed.has("world"),
			"Never promote an invalid backup or leftover stage")
	check.call(world.campaign_hash() == current, "Loading never changes the existing campaign")
	for file in [stage, backup]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
