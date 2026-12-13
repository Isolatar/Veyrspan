extends RefCounted

const Session := preload("res://src/app/campaign_session.gd")
const World := preload("res://src/core/world_state.gd")
const ORDER := {
	"id": "assign", "type": "assign_ships", "actor_id": "captain", "expected_revision": 0,
	"payload": {"fleet_id": "fleet", "ship_ids": ["ship"]},
}


static func fixture() -> World:
	var world := World.new(12345)
	world.create_character("captain")
	world.create_fleet("captain", "captain", "fleet")
	world.create_ship("captain", "ship")
	world.finish_setup()
	world.schedule_event(17, 0, "arrival")
	world.advance_time(8)
	world.draw_random("events")
	return world


static func run(check: Callable) -> void:
	var session := Session.new()
	check.call(session.campaign_id().is_empty() and session.campaign_hash().is_empty(),
			"Empty session creates no world")
	check.call(session.save_slot("unused").error_code == "no_campaign", "Cannot save an empty session")
	check.call(session.submit("captain", ORDER).error_code == "no_campaign", "No command before activation")
	var first := fixture()
	check.call(session.activate("first", first).is_empty(), "Adopt a completed world")
	check.call(session.submit("someone_else", ORDER).error_code == "invalid_actor",
			"Session preserves trusted actor checks")
	check.call(session.submit("captain", ORDER).accepted, "Commit through the session")
	var saved_hash := session.campaign_hash()
	check.call(saved_hash == first.campaign_hash(), "Session owns the supplied world")
	check.call(session.activate("  ", fixture()) == "invalid_campaign_id", "Reject invalid campaign ID")
	check.call(session.activate("unfinished", World.new()) == "not_at_boundary", "Reject unfinished setup")
	check.call(session.campaign_id() == "first" and session.campaign_hash() == saved_hash,
			"Invalid starts preserve campaign and identity")

	var slot := "session_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var path := Session.Saves.DIRECTORY.path_join("slot_" + slot + ".json")
	check.call(session.save_slot(slot).error_code.is_empty(), "Save with the active identity")
	var dispatch := func(_event: Dictionary) -> void:
		check.call(session.load_slot(slot, "first").error_code == "not_at_boundary",
				"Cannot replace the world mid-dispatch")
	first.advance_time(10, 1, dispatch)
	check.call(session.campaign_hash() == first.campaign_hash() and session.campaign_hash() != saved_hash,
			"Original dispatch completed")
	var second := fixture()
	check.call(session.activate("second", second).is_empty(), "Start another campaign")
	var second_hash := session.campaign_hash()
	check.call(session.load_slot(slot + "_missing", "first").error_code == "not_found",
			"Failed load reports repository error")
	check.call(session.load_slot(slot, "second").error_code == "unexpected_campaign",
			"Reject a different primary identity")
	check.call(session.campaign_hash() == second_hash and session.campaign_id() == "second",
			"Failed loads preserve active world")
	var loaded := session.load_slot(slot, "first")
	check.call(loaded.error_code.is_empty() and loaded.source == "primary" and not loaded.has("world"),
			"Successful load returns metadata only")
	check.call(session.campaign_hash() == saved_hash and session.campaign_id() == "first",
			"Adopt the validated primary")
	check.call(session.submit("captain", ORDER).error_code == "duplicate_command", "Preserve replay guard")

	# Reusing a slot for another campaign can leave an unrelated backup.
	session.activate("second", second)
	check.call(session.save_slot(slot).error_code.is_empty(), "Save another campaign to this slot")
	check.call(DirAccess.remove_absolute(path) == OK, "Simulate lost primary")
	var rejected := session.load_slot(slot, "second")
	check.call(rejected.error_code == "unexpected_campaign" and rejected.source == "backup"
			and rejected.campaign_id == "first" and not rejected.has("world"),
			"Report a backup for a different campaign without adopting it")
	check.call(session.campaign_id() == "second" and session.campaign_hash() == second_hash,
			"Unrelated backup preserves the running campaign")
	var recovered := session.load_slot(slot, "first")
	check.call(recovered.error_code.is_empty() and recovered.source == "backup"
			and recovered.primary_error == "not_found" and session.campaign_hash() == saved_hash,
			"Explicit recovery adopts the selected identity and retains diagnostics")
	for file in [path, path + ".bak"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
