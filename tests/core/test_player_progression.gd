extends RefCounted

const Battle := preload("res://tests/battle/test_battle_results.gd")
const Yard := preload("res://tests/core/test_shipyard.gd")
const Saves := preload("res://tests/persistence/test_saves.gd")
const Session := Battle.Session
const World := Session.World
const Profile := World.Progression
const Registry := World.Registry
const Codec := Session.Saves.Codec
const ENTRY := "base:market_literacy"
const SPECIALIST := "base:trade_administration"
const TACTICS := "base:fleet_tactics"
const GOLDEN := "res://tests/fixtures/saves/v15.json"


static func run(check: Callable) -> void:
	_catalogue(check)
	_rules(check)
	_authority(check)
	_exploration(check)
	_battles(check)
	_restore(check)


static func _catalogue(check: Callable) -> void:
	var registry := Registry.new()
	check.call(registry.load_file(Profile.FILE).is_empty(), "Load progression definitions")
	var entries := {}
	var specialists := {}
	var playable := []
	var backgrounds := 0
	var hulls: Registry = Session.Starter.Galaxy.starting_catalogue().registry
	for key in registry.ids():
		var row := registry.definition(key)
		if row.kind == "background":
			backgrounds += 1
			check.call(hulls.definition(row.hull_id).kind == "hull", "Resolve background hull for " + key)
			if row.playable:
				playable.append(key)
		if row.kind == "skill":
			if row.requires == "":
				entries[row.branch] = key
			else:
				specialists[row.branch] = row.requires
	check.call(backgrounds == 8 and playable == ["base:independent_mercenary"], "Only the approved opening is active")
	check.call(entries == specialists and entries.size() == 6, "Six linked branches")
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(Profile.FILE))
	rows.reverse()
	check.call(registry.load_json(JSON.stringify(rows)).is_empty(), "Resolve references in either order")
	for edit in [
		["base:progression", "level_step_xp", 0], ["base:progression", "points_per_level", 1.5],
		["base:progression", "awards", {"frontier": 1}], ["base:progression", "branch_cap_bps", 10001],
		["base:progression", "awards", {"signal": 0, "frontier": 1, "battle": 1}],
		["base:independent_mercenary", "starting_skill", SPECIALIST],
		["base:independent_mercenary", "playable", 1], ["base:merchant_captain", "hull_id", "invalid"],
		[ENTRY, "branch", "magic"], [ENTRY, "cost", false], [ENTRY, "cost", -1],
		[ENTRY, "requires", SPECIALIST], [SPECIALIST, "requires", SPECIALIST],
		[SPECIALIST, "requires", TACTICS], [SPECIALIST, "requires", "base:absent"],
		[ENTRY, "bonus_bps", 50000], [ENTRY, "amount", 1],
	]:
		var changed := rows.duplicate(true)
		for row in changed:
			if row.id == edit[0]:
				row[edit[1]] = edit[2]
		check.call(not registry.load_json(JSON.stringify(changed)).is_empty()
				and registry.definition(SPECIALIST).requires == ENTRY, "Reject invalid %s.%s atomically" % [edit[0], edit[1]])


static func _rules(check: Callable) -> void:
	var registry := Registry.new()
	registry.load_file(Profile.FILE)
	var hulls: Registry = Session.Starter.Galaxy.starting_catalogue().registry
	var player: Dictionary = Session.Starter.read_template().data.player
	var profile := Profile.new()
	for bad in [{"background": "former_pirate"}, {"background": "missing"}, {"hull_id": "base:frigate_scout"}]:
		check.call(not profile.configure(player.merged(bad, true), hulls, registry), "Reject mismatched opening")
	check.call(profile.configure(player, hulls, registry), "Initialise skill profile")
	profile.observe({"discovered": ["a", "a"]})
	var state := profile.view(0)
	check.call(state.total_xp == 50 and state.level == 1 and state.level_xp == 50 and state.points == 0,
			"One frontier discovery below threshold")
	profile.observe({"discovered": ["a", "b"]})
	state = profile.view(0)
	check.call(state.total_xp == 100 and state.level == 2 and state.level_xp == 0 and state.required_xp == 200
			and state.points == 1, "Level at the exact threshold")
	profile.observe({"discovered": ["a", "b", "c", "d", "e"]})
	check.call(profile.view(0).level_xp == 150, "Carry XP within a level")
	# A changed rule set must affect behaviour without changes to domain code.
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(Profile.FILE))
	for row in rows:
		if row.kind == "progression_rules":
			row.awards.battle = 650
			row.branch_cap_bps = 400
		if row.id == ENTRY:
			row.cost = 2
	check.call(registry.load_json(JSON.stringify(rows)).is_empty(), "Stage provisional balance changes")
	profile = Profile.new()
	profile.configure(player, hulls, registry)
	var record := {"result_id": "example", "ships": {"a": {"controller_id": "player", "status": "reserve"},
			"b": {"controller_id": "rival", "status": "survived"}}}
	profile.battle("player", record)
	check.call(profile.view(0).total_xp == 0, "Reserves and unrelated outcomes earn nothing")
	record.ships.a.status = "retreated"
	record.ships.b.controller_id = "player"
	profile.battle("player", record)
	profile.battle("player", record)
	state = profile.view(0)
	check.call(state.total_xp == 650 and state.award_count == 1 and state.level == 4 and state.points == 3
			and state.level_xp == 50, "One award per result across multiple ships, retries and thresholds")
	check.call(profile.learn("one", {"skill_id": ENTRY}) == "" and profile.view(0).points == 1
			and profile.learn("two", {"skill_id": SPECIALIST}) == "" and profile.view(0).branch_bps.commerce == 400,
			"Authored costs and additive branch cap")


static func _order(world: World, id: String) -> Dictionary:
	return {"type": Profile.LEARN, "actor_id": "player", "id": "pick", "expected_revision": world.revision(),
			"payload": {"skill_id": id}}


static func _reject(check: Callable, world: World, order: Dictionary, issue: String, actor := "player") -> void:
	var before := world.campaign_hash()
	var state := world.player_progression("player")
	var response := world.submit(actor, order)
	check.call(not response.accepted and response.error_code == issue and response.events.is_empty()
			and world.campaign_hash() == before and state == world.player_progression("player"),
			"Atomic progression rejection of %s, got %s" % [issue, response.error_code])


static func _authority(check: Callable) -> void:
	var session := Session.new()
	check.call(session.player_progression().is_empty() and not session.learn_skill(ENTRY, 0).accepted,
			"No player profile before activation")
	var world: World = Session.Starter.load_fixture().world
	var view := world.player_progression("player")
	check.call(view.level == 1 and view.total_xp == 0 and view.points == 0 and view.skills[TACTICS].learned
			and view.background_id == "base:independent_mercenary", "Opening familiarity costs no earned point")
	check.call(view.is_read_only() and view.skills[ENTRY].is_read_only() and view.branch_bps.is_read_only()
			and world.player_progression("raiders").is_empty(), "Only the owner gets a frozen projection")
	_reject(check, world, _order(world, ENTRY), "invalid_actor", "raiders")
	_reject(check, world, _order(world, ENTRY).merged({"actor_id": "raiders"}, true), "invalid_actor", "raiders")
	_reject(check, world, _order(world, ENTRY).merged({"type": "award_xp"}, true), "unknown_command")
	_reject(check, world, _order(world, ENTRY).merged({"expected_revision": 1}, true), "stale_revision")
	for bad in [{}, {"skill_id": 1}, {"skill_id": ENTRY, "points": 10}, {"skill_id": ENTRY, "xp": 300}]:
		_reject(check, world, _order(world, ENTRY).merged({"payload": bad}, true), "invalid_payload")
	_reject(check, world, _order(world, ENTRY), "insufficient_points")
	_reject(check, world, _order(world, SPECIALIST), "missing_prerequisite")
	_reject(check, world, _order(world, "base:unknown"), "unknown_skill")
	_reject(check, world, _order(world, TACTICS), "already_learned")
	var yard: World = Yard.Scenario.create().world
	check.call(yard.player_progression("player").is_empty() and Yard._move(yard, "lumen", "aurora").accepted
			and yard.entity("lumen").legal_owner_id == "player", "Existing ship purchase needs no player level")


static func _exploration(check: Callable) -> void:
	var session := Session.new()
	session.start_fixture("intel")
	session.player_order("set_course", {"waypoints_mly": [Vector2i(7000, 13000)]}, 0, 0)
	session.advance_time(886)
	check.call(session.player_progression().total_xp == 0, "Entering the system is not detection")
	session.player_order("move_local", {"target_km": Vector2i(6000, 0)}, 1, 886)
	session.advance_time(1)
	check.call(session.player_progression().total_xp == 100, "First observed signal grants XP")
	session.advance_time(2)
	check.call(session.player_progression().total_xp == 100, "Repeated readings do not award again")
	session.start_generated("survey", "base:systems_30", 1)
	var initial := session.player_map()
	var target := Vector2i(-3000, 3000)
	session.player_preview([target])
	check.call(session.player_progression().total_xp == 0, "No points for previewing a route")
	session.player_order("set_course", {"waypoints_mly": [target]}, 0, 0)
	session.advance_time(120)
	var seen: int = session.player_map().stars.size() - initial.stars.size()
	check.call(seen > 0 and session.player_progression().total_xp == seen * 50, "Count newly charted frontier stars")


static func _battles(check: Callable) -> void:
	var session := Session.new()
	var sample := Battle.cinder(session)
	var world: World = sample.world
	_reject(check, world, _order(world, ENTRY), "not_at_boundary")
	check.call(session.commit_battle(sample.result, "commit", 4).error_code == "stale_revision"
			and session.player_progression().total_xp == 100, "Rejected battle commits earn no XP")
	check.call(session.commit_battle(sample.result, "commit", 5).error_code == ""
			and session.player_progression().total_xp == 300 and world.battle_state("starter_ship").xp == 1,
			"Committed battle awards the player separately from the ship")
	var view := session.player_progression()
	check.call(view.level == 3 and view.points == 2 and view.award_count == 2
			and not JSON.stringify(view).contains("test_patrol"), "No opponent data in character view")
	check.call(session.commit_battle(sample.result, "another", 6).error_code == "duplicate_result"
			and session.player_progression() == view, "Battle replay cannot grant points")
	_reject(check, world, _order(world, SPECIALIST), "missing_prerequisite")
	var buy := session.learn_skill(ENTRY, 6)
	check.call(buy.accepted and buy.events[0].type == "skill_learned" and session.player_progression().points == 1
			and not view.skills[ENTRY].learned, "Spend one point and keep previous snapshot intact")
	_reject(check, world, _order(world, ENTRY).merged({"id": "skill_6"}, true), "duplicate_command")
	_reject(check, world, _order(world, ENTRY), "already_learned")
	var encoded := Codec.encode(world, "progression")
	check.call(encoded.text == FileAccess.get_file_as_string(GOLDEN).strip_edges(), "Schema 15 reference bytes")
	var loaded: World = Codec.decode(encoded.text).world
	check.call(loaded.campaign_hash() == world.campaign_hash() and loaded.player_progression("player") == session.player_progression(),
			"Preserve awarded XP, a learned skill and an unspent point")
	check.call(loaded.submit("player", _order(loaded, SPECIALIST)).accepted
			and loaded.player_progression("player").points == 0 and loaded.player_progression("player").branch_bps.commerce == 500,
			"Spend remaining point on specialist after reload")
	_reject(check, loaded, _order(loaded, "base:precision_fire").merged({"id": "next"}, true), "insufficient_points")
	var copy: World = Codec.decode(Codec.encode(loaded, "progression").text).world
	check.call(copy.campaign_hash() == loaded.campaign_hash() and copy.player_progression("player").points == 0,
			"Preserve fully spent progression")


static func _restore(check: Callable) -> void:
	for version in [7, 8]:
		var text := FileAccess.get_file_as_string("res://tests/fixtures/saves/v%d.json" % version).strip_edges()
		var prior := Codec.decode(text)
		var world: World = prior.world
		check.call(Codec.encode(world, prior.campaign_id).text == text
				and world.player_progression("player").total_xp == (100 if version == 7 else 300),
				"Legacy observations and battles reconstruct XP with byte-stable unspent history")
		check.call(world.submit("player", _order(world, ENTRY)).accepted, "Upgrade on first point spent")
		var encoded := Codec.encode(world, prior.campaign_id)
		check.call(JSON.parse_string(encoded.text).schema_version == 15 and Codec.decode(encoded.text).world.campaign_hash()
				== world.campaign_hash(), "Migrate and verify schema " + str(version))
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GOLDEN))
	for edit in [{"skill_id": SPECIALIST}, {"skill_id": "base:unknown"}, {"command_id": "commit"},
			{"command_id": "absent"}, {"points": 9}, {"total_xp": 900}]:
		var doc := source.duplicate(true)
		doc.history.choices[0].merge(edit, true)
		check.call(not Codec.decode(Saves._signed(doc)).has("world"), "Reject invalid purchase " + str(edit))
	for value in [[], null, [false], [source.history.choices[0], source.history.choices[0]]]:
		var doc := source.duplicate(true)
		doc.history.choices = value
		check.call(not Codec.decode(Saves._signed(doc)).has("world"), "Reject empty, malformed or repeated journal")
	var missing := source.duplicate(true)
	missing.content_manifest.pop_back()
	check.call(Codec.decode(Saves._signed(missing)).error_code == "missing_content", "Require progression manifest")
