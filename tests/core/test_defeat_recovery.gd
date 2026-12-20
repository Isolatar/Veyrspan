extends RefCounted

const Battle := preload("res://tests/battle/test_battle_results.gd")
const Session := Battle.Session
const World := Battle.World
const Codec := Battle.Codec
const Saves := Session.Saves
const Fixtures := preload("res://tests/persistence/test_saves.gd")
const GOLDEN := "res://tests/fixtures/saves/v16.json"
const SHIP := "starter_ship"


static func run(check: Callable) -> void:
	_setup(check)
	for row in [["forgiving", 0, 10, 25, 8000, 0], ["standard", 2000, 6, 12, 6000, 0],
			["hardcore", 10000, 3, 6, 0, 2000]]:
		_loss(check, row)
	_repeat(check)
	_history(check)
	_ironman(check)


static func _setup(check: Callable) -> void:
	var session := Session.new()
	check.call(session.player_recovery().is_empty() and session.rescue_flagship("none", 0, 0).error_code
			== "no_campaign", "No world to rescue")
	check.call(session.start_fixture("test").error_code == "" and session.player_recovery().preset == "standard"
			and not session.player_recovery().ironman, "Standard by default")
	var before := session.campaign_hash()
	check.call(session.start_fixture("test", "permadeath").error_code == "invalid_defeat_preset"
			and session.campaign_hash() == before, "Reject unknown difficulty without switching")
	check.call(session.rescue_flagship("none", 0, 0).error_code == "no_defeat"
			and session.campaign_hash() == before, "No free repair")
	check.call(session.start_generated("test", "base:systems_30", 1, "hardcore").error_code == ""
			and session.player_recovery().preset == "hardcore", "Generated world takes selected policy")
	var world: World = Session.Generator.generate("base:systems_30", 1, "forgiving").world
	var loaded := Codec.decode(Codec.encode(world, "generated").text)
	check.call(loaded.error_code == "" and loaded.world.campaign_hash() == world.campaign_hash(),
			"Generated preset survives before first battle")
	var win := Battle.cinder(session)
	check.call(session.commit_battle(win.result, "commit", 5).error_code == ""
			and not session.player_recovery().pending, "Surviving ship receives no rescue")


static func _loss(check: Callable, row: Array) -> void:
	var session := Session.new()
	var sample := Battle.cinder(session, true, row[0])
	var world: World = sample.world
	check.call(session.rescue_flagship("none", 5, 889).error_code == "not_at_boundary", "No rescue in battle")
	check.call(session.commit_battle(sample.result, "commit", 5).error_code == "", "Commit a lost flagship")
	var quote := session.player_recovery()
	check.call(quote.is_read_only() and quote.pending and quote.preset == row[0] and quote.fee_cr == row[1]
			and quote.hull_after == row[2] and quote.supplies_after == row[3] and quote.debt_after_cr == row[5],
			"Quote the selected consequences for " + row[0])
	check.call(world.player_recovery("raiders").is_empty(), "Private rescue terms")
	var saved := Codec.encode(world, "contact")
	var restored := Codec.decode(saved.text)
	check.call(restored.error_code == "" and restored.world.player_recovery("player") == quote
			and restored.world.campaign_hash() == world.campaign_hash(), "Pending choice survives load")
	world = restored.world
	session.activate("contact", world)
	var before := session.campaign_hash()
	check.call(session.rescue_flagship(quote.result_id, 5, 890).error_code == "stale_revision"
			and session.rescue_flagship("other", 6, 890).error_code == "stale_rescue"
			and session.rescue_flagship(quote.result_id, 6, 889).error_code == "stale_rescue",
			"Reject stale revision, result and clock")
	var order := {"id": "forge", "actor_id": "player", "expected_revision": 6, "type": World.Recovery.RESCUE,
			"payload": {"result_id": quote.result_id, "expected_min": 890, "fee_cr": 0}}
	check.call(session.submit("player", order).error_code == "invalid_payload", "No client price")
	order.actor_id = "raiders"
	check.call(session.submit("raiders", order).error_code == "invalid_actor" and session.campaign_hash() == before,
			"All rejected requests are atomic")
	var progress := session.player_progression()
	var reputation := session.player_reputation()
	var receipt := session.rescue_flagship(quote.result_id, 6, 890)
	check.call(receipt.accepted and receipt.events[0].type == "flagship_recovered", "Rescue at campaign boundary")
	var state := world.battle_state(SHIP)
	check.call(state.hull == row[2] and state.status == "recovered" and state.wreck_id == ""
			and world.entity(SHIP).legal_owner_id == "player" and world.fleet_members("player_fleet") == [SHIP]
			and world.entity("player").kind == World.Kind.CHARACTER, "Keep player and hull identity, consume wreck")
	check.call(world.galaxy().player.credits_cr == row[4] and world.galaxy().player.supplies == row[3]
			and session.player_recovery().debt_cr == row[5] and session.player_recovery().rescues == 1
			and not session.player_recovery().pending, "Charge once and keep emergency stores")
	check.call(session.player_progression().total_xp == progress.total_xp and state.xp == 1
			and session.player_reputation().factions == reputation.factions, "No duplicated XP or reputation")
	check.call(session.player_map().local.station_id == "hearth_port" and world.galaxy().player.fuel == 30
			and world.snapshot().navigation.debt_micro == 294472, "Tow preserves fractional fuel expenditure")
	before = session.campaign_hash()
	check.call(session.rescue_flagship(quote.result_id, 6, 890).error_code == "duplicate_command"
			and session.rescue_flagship(quote.result_id, 7, 890).error_code == "no_defeat"
			and session.campaign_hash() == before, "No repeated settlement")
	saved = Codec.encode(world, "contact")
	restored = Codec.decode(saved.text)
	check.call(restored.error_code == "" and restored.world.campaign_hash() == before
			and restored.world.battle_state(SHIP) == state, "Rebuild repaired condition on load")
	if row[0] == "standard":
		check.call(saved.text == FileAccess.get_file_as_string(GOLDEN).strip_edges(), "Stable version 16 bytes")
	session.activate("contact", restored.world)
	check.call(session.player_order("set_course", {"waypoints_mly": [Vector2i(3000, 4000)]}, 7, 890).accepted,
			"Set a real course after recovery")
	session.pause_campaign(false)
	session.advance_time(300)
	check.call(session.player_map().local.system_id == "vs_06", "Reach Pale Orchard after total loss")
	check.call(session.learn_skill("base:market_literacy", 8).accepted, "Still able to spend earned points")
	var combined := Codec.decode(Codec.encode(restored.world, "contact").text)
	check.call(combined.error_code == "" and combined.world.campaign_hash() == session.campaign_hash(),
			"Recovery and skill histories coexist")


static func _repeat(check: Callable) -> void:
	var session := Session.new()
	var sample := Battle.cinder(session, true, "hardcore")
	var world: World = sample.world
	session.commit_battle(sample.result, "commit", 5)
	session.set_docking_hostility("alliance", true)
	var q := session.player_recovery()
	check.call(q.station_id == "" and session.rescue_flagship(q.result_id, q.revision, q.minute).accepted
			and session.player_map().local.system_id == "vs_08", "No forced docking at a hostile port")
	var position: Vector2i = session.player_map().local.position_km
	var sides := {"blue": ["player_fleet"], "red": ["test_patrol"]}
	check.call(world.reserve_encounter("second", "vs_08", position, sides, 7, 890, 1) == ""
			and world.advance_encounter("second", "deploy2", 8, "deployment") == ""
			and world.advance_encounter("second", "start2", 9, "active") == "", "Repaired flagship can deploy")
	var encounter := world.encounter("second")
	var starts := {}
	var ends := {}
	for id in encounter.ships:
		var ship: Dictionary = encounter.ships[id]
		starts[id] = ship.condition.duplicate(true)
		ends[id] = starts[id].duplicate(true)
		ends[id].status = "reserve" if id not in encounter.deployment[ship.side].deployed else "survived"
	ends[SHIP].hull = 0
	ends[SHIP].status = "disabled"
	var result := World.Result.new(encounter, "tactical", 1, "red", starts, ends)
	check.call(session.commit_battle(result, "commit2", 10).error_code == "", "Second defeat")
	q = session.player_recovery()
	check.call(q.pending and q.paid_cr == 0 and q.debt_after_cr == 12000
			and session.rescue_flagship(q.result_id, q.revision, q.minute).accepted, "Recover while insolvent")
	var loaded := Codec.decode(Codec.encode(world, "contact").text)
	check.call(loaded.error_code == "" and loaded.world.campaign_hash() == world.campaign_hash()
			and loaded.world.battle_state(SHIP).hull == 1 and loaded.world.player_recovery("player").rescues == 2,
			"Replay repairs between two battles and preserve a positive hull")


static func _history(check: Callable) -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GOLDEN))
	for edit in [{"preset": "other"}, {"ironman": 1}, {"claims": []}, {"claims": [false]}, {"debt_cr": 0}]:
		var doc := source.duplicate(true)
		doc.history.recovery.merge(edit, true)
		check.call(not Codec.decode(Fixtures._signed(doc)).has("world"), "Reject policy " + str(edit))
	for edit in [{"command_id": "absent"}, {"command_id": "commit"}, {"result_id": "missing"},
			{"credits_before_cr": "1000"}, {"credits_before_cr": "-1"}, {"hull": "100"}]:
		var doc := source.duplicate(true)
		doc.history.recovery.claims[0].merge(edit, true)
		check.call(not Codec.decode(Fixtures._signed(doc)).has("world"), "Reject invalid rescue " + str(edit))
	var repeated := source.duplicate(true)
	repeated.history.recovery.claims.append(repeated.history.recovery.claims[0])
	check.call(not Codec.decode(Fixtures._signed(repeated)).has("world"), "No repeated claim")
	source.content_manifest.pop_back()
	check.call(Codec.decode(Fixtures._signed(source)).error_code == "missing_content", "Require recovery manifest")


static func _ironman(check: Callable) -> void:
	var id := "rescue_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var slot := Saves.ironman_slot(id)
	var path := Saves._path(slot)
	var session := Session.new()
	var sample := Battle.cinder(session, true, "standard", true, id)
	var receipt := session.commit_battle(sample.result, "commit", 5)
	check.call(receipt.checkpoint_error == "" and session.player_recovery().ironman, "Ironman loss checkpoint")
	var manual := Session.new()
	manual.start_fixture("manual")
	check.call(manual.save_slot(slot).error_code == "ironman_rollback", "Cannot overwrite Ironman with manual save")
	var pending := Saves.load_slot(slot)
	check.call(pending.error_code == "" and pending.world.player_recovery("player").pending, "Checkpoint pending rescue")
	check.call(session.save_slot(id).error_code == "ironman_slot"
			and not FileAccess.file_exists(Saves._path(id)), "Block manual branches")
	check.call(Session.new().start_fixture(id, "standard", true).error_code == "ironman_exists", "Prevent restart over slot")
	var quote := session.player_recovery()
	var recovery := session.rescue_flagship(quote.result_id, 6, 890)
	check.call(recovery.accepted and recovery.checkpoint_error == "", "Checkpoint recovery")
	check.call(Saves.save_slot(slot, pending.world, id).error_code == "ironman_rollback",
			"Block rollback to an earlier checkpoint")
	var fresh := Session.new()
	check.call(fresh.load_slot(slot, id).error_code == "" and fresh.campaign_hash() == session.campaign_hash(),
			"Resume only the latest state")
	check.call(fresh.learn_skill("base:market_literacy", 7).accepted
			and fresh.load_slot(slot, id).error_code == "ironman_rollback", "No manual undo of a skill purchase")
	var previous := FileAccess.get_file_as_string(path)
	DirAccess.make_dir_absolute(path + ".tmp")
	var blocked := fresh.save_slot(slot)
	DirAccess.remove_absolute(path + ".tmp")
	check.call(blocked.error_code == "stage_failed" and FileAccess.get_file_as_string(path) == previous,
			"Failed checkpoint keeps the previous primary")
	Fixtures._write(path, "{broken")
	var backup := Saves.load_slot(slot)
	check.call(backup.source == "backup" and backup.world.player_recovery("player").pending,
			"Preserve automatic corruption recovery")
	for suffix in ["", ".bak"]:
		DirAccess.remove_absolute(path + suffix)
