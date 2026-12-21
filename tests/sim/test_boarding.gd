extends RefCounted

const Exercise := preload("res://src/sim/boarding_exercise.gd")
const World := Exercise.World
const Board := World.Boarding
const Codec := preload("res://src/persistence/save_codec.gd")
const PLAYER := Exercise.PLAYER


static func run(check: Callable) -> void:
	_battle(check)
	_targets(check)
	_rejections(check)
	_capacity(check)
	_checkpoints(check)
	check.call(examples(check).size() == 3, "Three resolved boarding cases")


static func _request(world: World, id: String, count: int) -> Dictionary:
	return {"type": Board.BOARD, "id": "attempt", "expected_revision": world.revision(), "actor_id": PLAYER,
			"payload": Exercise.payload(world.boarding_view(PLAYER), id, count)}


static func _battle(check: Callable) -> void:
	var trial := Exercise.prepare(42, 12, 3)
	check.call(not trial.is_empty(), "Prepare an active Cinder battle")
	if trial.is_empty():
		return
	var world: World = trial.world
	var data: Dictionary = trial.result.record()
	var candidate := {"result_id": data.result_id, "fleet_id": "patrol", "ship_id": "keel", "teams": 1}
	check.call(world.boarding_view(PLAYER).is_empty() and world.preview_boarding(PLAYER, candidate).error_code
			== "not_at_boundary", "No boarding before committed victory")
	check.call(world.entity("keel").legal_owner_id == "raiders" and world.entity("wisp").legal_owner_id == "consortium",
			"Original titles survive resolution")
	check.call(data.winner == "dawn" and data.ships.watch.status == "survived", "Live victor")
	check.call(data.ships.keel.hull == 0 and data.ships.keel.status == "disabled" and data.ships.keel.wreck_id != "",
			"Disabled target has a unique wreck")
	check.call(data.ships.wisp.hull == 310 and data.ships.wisp.status == "surrendered"
			and data.ships.wisp.wreck_id == "", "Surrender retains hull and creates no wreck")
	check.call(not World.Result.yields_at({}, 100, 1) and not World.Result.yields_at({"surrender_percent": 55}, 100, 0)
			and World.Result.yields_at({"surrender_percent": 55}, 100, 55)
			and not World.Result.yields_at({"surrender_percent": 55}, 100, 56), "Opt-in surrender threshold")
	check.call(world.commit_battle(trial.result, "settle", 3).error_code == "", "Commit both outcomes together")
	var report := world.boarding_view(PLAYER)
	check.call(report.targets.keys() == ["keel", "wisp"] and report.revision == 4, "Only two eligible opponents")
	check.call(report.targets.wisp.operator == "raiders" and report.targets.wisp.prior_owner == "consortium"
			and report.targets.wisp.disputed and not report.targets.keel.disputed, "Distinguish owner and operator")
	check.call(report.targets.keel.decision.is_read_only() and report.targets.is_read_only()
			and not report.targets.wisp.has("resistance") and not report.targets.wisp.has("ammo"),
			"Private read-only assessment before boarding")
	check.call(world.boarding_view("raiders").is_empty() and world.boarding_view("consortium").is_empty()
			and world.boarding_view("").is_empty(), "Only the authorised fleet can inspect its opportunities")
	check.call(world.commit_battle(trial.result, "again", 4).error_code == "duplicate_result"
			and world.boarding_view(PLAYER) == report, "A battle cannot regenerate targets")
	check.call(Codec.encode(world, "voyage").error_code == "not_at_boundary", "Never encode drill state as voyage")
	var sides := {"dawn": ["patrol"], "dusk": ["red_wing"]}
	check.call(world.reserve_encounter("retry", "vs_08", Vector2i.ZERO, sides, 4, world.now_min(), 2)
			== "empty_fleet", "Disabled and surrendered opponents cannot redeploy")


static func _targets(check: Callable) -> void:
	var profiles := {"watch": {"name": "Watch"}, "test": {"name": "Test", "model": "Test"}}
	var book := Board.new("watch", 12, 3, profiles)
	var winner := {"side": "a", "status": "survived", "controller_id": PLAYER, "fleet_id": "patrol"}
	var target := {"side": "b", "status": "disabled", "controller_id": "other", "legal_owner_id": "other"}
	var battle := {"winner": "a", "result_id": "one", "ships": {"watch": winner, "test": target}}
	for patch in [{"side": "a"}, {"legal_owner_id": PLAYER}, {"status": "reserve"}, {"status": "retreated"},
			{"status": "survived"}]:
		battle.ships.test = target.merged(patch, true)
		book.observe(battle)
		check.call(book.view(PLAYER, {}, 0).targets.is_empty(), "Ineligible candidate " + str(patch))
	battle.ships.test = target
	for status in ["disabled", "reserve", "retreated", "surrendered"]:
		battle.ships.watch = winner.merged({"status": status}, true)
		book.observe(battle)
		check.call(book.view(PLAYER, {}, 0).is_empty(), "No boarding from " + status + " source")
	battle.ships.watch = winner
	battle.winner = ""
	book.observe(battle)
	check.call(book.view(PLAYER, {}, 0).is_empty(), "Draw denies boarding")


static func _rejections(check: Callable) -> void:
	var demo := Exercise.new()
	demo.start()
	var world := demo.world
	var request := _request(world, "keel", 2)
	var before := world.campaign_hash()
	for patch in [{"teams": 0}, {"teams": 4}, {"teams": -1}, {"teams": 1.5}, {"teams": true},
			{"teams": "1"}, {"captured": true}, {"owner_id": PLAYER}, {"blueprint": "base:laser_s"},
			{"resistance": 0}, {"ship_id": "watch"}, {"ship_id": "phantom"}, {"result_id": "fake"},
			{"fleet_id": "red_wing"}]:
		var bad := request.duplicate(true)
		bad.payload.merge(patch, true)
		check.call(not world.submit(PLAYER, bad).accepted and before == world.campaign_hash(),
				"Reject untrusted choice without drawing a roll " + str(patch))
	check.call(world.submit("raiders", request).error_code == "invalid_actor", "Actor is authenticated separately")
	check.call(world.submit("raiders", request.merged({"actor_id": "raiders"}, true)).error_code == "unauthorised",
			"Opponent cannot issue boarding orders for the victor")
	check.call(world.submit(PLAYER, request.merged({"expected_revision": 3}, true)).error_code == "stale_revision",
			"Reject stale party orders")
	for teams in range(1, 4):
		var plan := demo.preview(demo.view(), "keel", teams)
		check.call(plan.risk == ["High", "Moderate", "Low"][teams - 1] and plan.boarders == teams * 4
				and plan.supplies == teams and not plan.has("resistance") and plan.is_read_only(), "Preview party %d" % teams)
	check.call(before == world.campaign_hash(), "Quotes and rejections preserve RNG and ownership")
	var result := world.submit(PLAYER, request)
	check.call(result.accepted and result.events[0].type == "ship_captured", "Real success event")
	var settled := world.campaign_hash()
	result.events[0].payload.captured = false
	check.call(world.submit(PLAYER, request).error_code == "duplicate_command", "Duplicate command blocked")
	check.call(demo.board(demo.view(), "keel", 1) == "already_resolved" and world.campaign_hash() == settled,
			"Renewed command and altered receipt cannot award a second hull")


static func _capacity(check: Callable) -> void:
	for limits in [[0, 3, "insufficient_boarders"], [12, 0, "insufficient_supplies"]]:
		var trial := Exercise.prepare(42, limits[0], limits[1])
		var world: World = trial.world
		world.commit_battle(trial.result, "settle", 3)
		var before := world.campaign_hash()
		check.call(world.submit(PLAYER, _request(world, "keel", 1)).error_code == limits[2]
				and world.campaign_hash() == before, "Check " + limits[2])
	var demo := Exercise.new()
	demo.start()
	check.call(demo.board(demo.view(), "wisp", 3) == "" and demo.view().available == 0
			and demo.board(demo.view(), "keel", 1) == "insufficient_boarders", "One shared pool across targets")


static func _checkpoints(check: Callable) -> void:
	var demo := Exercise.new()
	demo.start()
	for step in 3:
		var restored := Exercise.restore(demo.checkpoint()) as Exercise
		check.call(restored != null and restored.view() == demo.view()
				and restored.world.campaign_hash() == demo.world.campaign_hash(), "Rebuild checkpoint %d" % step)
		if restored == null:
			return
		if step < 2:
			var ship := "keel" if step == 0 else "wisp"
			demo.board(demo.view(), ship, 2 - step)
			restored.board(restored.view(), ship, 2 - step)
			check.call(restored.world.campaign_hash() == demo.world.campaign_hash(), "Resume without reroll %d" % step)
		else:
			check.call(restored.board(restored.view(), "keel", 1) == "already_resolved", "No reward after reload")
	var snapshot: Dictionary = JSON.parse_string(demo.checkpoint())
	for patch in [{"schema": 2}, {"orders": []}, {"orders": [{"target": "keel", "teams": 1.2}]},
			{"digest": "bad"}, {"owner_id": PLAYER}, {"orders": [snapshot.orders[0], snapshot.orders[0]]}]:
		check.call(Exercise.restore(JSON.stringify(snapshot.merged(patch, true))) == null, "Reject edited checkpoint " + str(patch))


static func examples(check: Callable) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for count in [1, 2]:
		var demo := Exercise.new()
		if demo.start() != "":
			return []
		var world := demo.world
		var original := world.committed_battle(0)
		var total := world.entity_count()
		var order := ["keel"] if count == 1 else ["keel", "wisp"]
		for id: String in order:
			var teams: int = count if id == "keel" else 1
			var old := world.entity(id)
			var wear := world.battle_state(id)
			var installed := world.ship_fit(id)
			var before := demo.view()
			check.call(demo.board(before, id, teams) == "", "Resolve " + id)
			var after := demo.view()
			var ship := world.entity(id)
			var current := world.battle_state(id)
			var result: Dictionary = after.targets[id].decision
			check.call(result.captured == (count == 2) and result.captured == (result.boarders >= result.resistance),
					"Resolved resistance decides the outcome for " + id)
			check.call(after.available == before.available - 4 * teams and after.supplies == before.supplies - teams,
					"Spend resources exactly once for " + id)
			check.call(total == world.entity_count() and world.committed_battle(0) == original
					and original.ships[id].legal_owner_id == old.legal_owner_id, "Keep identity and battle history")
			check.call(current.hull == wear.hull and current.ammo == wear.ammo and current.armour == wear.armour
					and current.xp == wear.xp and world.ship_fit(id) == installed and not installed.is_empty(),
					"Preserve hull, mounts, wear, ammo and XP")
			if result.captured:
				check.call(ship.legal_owner_id == PLAYER and ship.fleet_id == "patrol" and current.wreck_id == ""
						and current.status == "captured" and world.fleet_members("patrol").count(id) == 1
						and not world.fleet_members("red_wing").has(id), "One title and fleet, no live wreck")
				var scores: Dictionary = after.standing[old.legal_owner_id]
				check.call(scores.relations == (-8 if id == "wisp" else -2) and scores.notoriety == (3 if id == "wisp" else 1),
						"Seizure affects the actual prior owner")
				check.call(not result.has("blueprints") and not world.snapshot().has("technology")
						and not world.snapshot().has("skills"), "No technology grant")
			else:
				check.call(ship == old and current == wear and after.standing.is_empty(), "Repelled party changes no title")
				check.call(demo.board(after, id, teams) == "already_resolved", "No retry after failure")
			rows.append({"ship": id, "status": wear.status, "party": result.boarders, "resistance": result.resistance,
					"captured": result.captured, "previous_owner": old.legal_owner_id, "owner": ship.legal_owner_id,
					"fleet": ship.fleet_id, "hp": current.hull, "remaining": after.available, "supplies": after.supplies})
	return rows
