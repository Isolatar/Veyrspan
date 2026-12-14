extends RefCounted

const Session := preload("res://src/app/campaign_session.gd")
const World := Session.World
const Codec := Session.Saves.Codec
const FLEET := "player_fleet"
const DAY := 1440
const GOLDEN := "res://tests/fixtures/saves/v5.json"


static func run(check: Callable) -> void:
	_upkeep(check)
	_short_hops(check)
	_reserves(check)
	_delivery(check)
	_partial_balances(check)
	_legacy(check)
	_saves(check)


static func _world() -> World:
	return Session.Starter.load_fixture().world


static func _status(world: World) -> Dictionary:
	return world.navigation("player", FLEET)


static func _order(world: World, point: Vector2i) -> Dictionary:
	return {"id": "course_%d" % world.revision(), "actor_id": "player", "type": "set_course",
			"expected_revision": world.revision(), "payload": {"fleet_id": FLEET,
			"expected_min": world.now_min(), "waypoints_mly": [point]}}


static func _receipt(world: World, fuel: int, supplies: int) -> Dictionary:
	return {"id": "receipt_%d" % world.revision(), "actor_id": "player", "type": "resupply",
			"expected_revision": world.revision(), "payload": {"fleet_id": FLEET,
			"expected_min": world.now_min(), "source_id": "rescue", "fuel": fuel, "supplies": supplies}}


static func _upkeep(check: Callable) -> void:
	var world := _world()
	var initial := _status(world)
	check.call(initial.supply_min == 25 * DAY and initial.range_mly == 20000
			and initial.warnings.is_empty() and not initial.stranded, "Full starting reserves")
	world.set_paused(true)
	world.advance_time(2 * DAY)
	check.call(_status(world) == initial, "No upkeep while paused")
	world.set_paused(false)
	world.advance_time(DAY - 1)
	check.call(world.galaxy().player.supplies == 25 and _status(world).supply_min == 24 * DAY + 1,
			"Only whole units leave the hold")
	world.schedule_event(DAY, 0, "daily")
	world.schedule_event(DAY, 1, "another")
	var seen := []
	var observe := func(_event: Dictionary) -> void: seen.append(_status(world).supply_min)
	var first := world.advance_time(6, 1, observe)
	check.call(first.backlog and seen == [24 * DAY] and world.galaxy().player.supplies == 24,
			"Pay upkeep before dispatch, stop at budget")
	world.advance_time(0, 1, observe)
	check.call(seen == [24 * DAY, 24 * DAY] and _status(world).supply_min == 24 * DAY - 5,
			"Drain backlog without charging the same tick twice")
	check.call(_status(world).fuel_micro == initial.fuel_micro, "Docked upkeep burns no fuel")
	var split := _world()
	var fast := _world()
	for minute in 2 * DAY + 37:
		split.advance_time(1)
	fast.advance_time(2 * DAY + 37)
	check.call(split.campaign_hash() == fast.campaign_hash(), "Tick splitting preserves upkeep")
	fast.advance_time(World.Clock.MAX_MINUTE - fast.now_min())
	check.call(_status(fast).supply_min == 0 and fast.galaxy().player.supplies == 0
			and _status(fast).out_of_supplies, "Huge time advances saturate at zero")


static func _short_hops(check: Callable) -> void:
	var world := _world()
	var accepted := true
	for i in range(1, 1001):
		var order := _order(world, Vector2i(i, 0))
		if not world.submit("player", order).accepted or world.advance_time(1).events.size() != 1:
			accepted = false
			break
		if i == 333:
			var status := _status(world)
			check.call(status.fuel_micro == 59001000 and world.galaxy().player.fuel == 60,
					"Keep a fractional fuel cost just below one unit")
			world = Codec.decode(Codec.encode(world, "hops").text).world
		if i == 334:
			check.call(world.galaxy().player.fuel == 59 and _status(world).fuel_micro == 58998000,
					"First whole unit debited across a reload")
	check.call(accepted and _status(world).position_mly == Vector2i(1000, 0), "Complete 1,000 tiny courses")
	check.call(_status(world).fuel_micro == 57000000 and world.galaxy().player.fuel == 57,
			"Short courses cost the same fuel as one clear LY")
	check.call(_status(world).supply_min == 25 * DAY - 1000, "Each short hop costs its actual time")
	world.advance_time(440)
	check.call(world.galaxy().player.supplies == 24 and _status(world).supply_min == 24 * DAY,
			"Upkeep continues after arrival")


static func _reserves(check: Callable) -> void:
	var world := _world()
	world.advance_time(23 * DAY - 1)
	var before := world.campaign_hash()
	var plan := world.preview_route("player", FLEET, [Vector2i(18000, 0)])
	check.call(_status(world).warnings.is_empty() and plan.projected.warnings == ["low_fuel", "low_supplies"],
			"Warn at two LY and two days before committing")
	check.call(plan.supply_cost_min == 1080 and plan.projected.supply_min == 1801
			and plan.projected.range_mly == 2000, "Preview precise reserve after arrival")
	var near := world.preview_route("player", FLEET, [Vector2i(17999, 0)])
	check.call(near.projected.warnings == ["low_supplies"], "No early fuel warning")
	var storm := world.preview_route("player", FLEET, [Vector2i(17000, 0)], [Vector2i(1, 0)])
	check.call(storm.projected.range_mly == 2000 and storm.supply_cost_min == 1020,
			"Storm affects fuel without extra upkeep")
	var far := world.preview_route("player", FLEET, [Vector2i(20001, 0)])
	check.call(far.error_code == "insufficient_fuel" and far.reserve_micro == -3000
			and far.projected.range_mly == 0, "Unreachable course reports shortfall")
	check.call(world.campaign_hash() == before, "Forecasting is free")
	world.advance_time(1)
	check.call(_status(world).warnings == ["low_supplies"], "Inclusive low supply threshold")
	world.advance_time(2 * DAY - 10)
	var target := Vector2i(1000, 0)
	plan = world.preview_route("player", FLEET, [target])
	check.call(plan.projected.supply_min == -50 and plan.projected.out_of_supplies,
			"Forecast supply shortfall in minutes")
	check.call(world.submit("player", _order(world, target)).accepted, "Fuelled fleet may seek help")
	world.advance_time(60)
	check.call(_status(world).supply_min == 0 and not _status(world).stranded
			and _status(world).out_of_supplies, "No negative inventory or fabricated fuel shortage")
	var tiny := _world()
	tiny.submit("player", _order(tiny, Vector2i(19999, 1)))
	tiny.advance_time(1200)
	check.call(_status(tiny).fuel_micro == 2997 and _status(tiny).stranded,
			"Sub-step fuel cannot move the smallest legal distance")


static func _delivery(check: Callable) -> void:
	var world := _world()
	var session := Session.new()
	var stock := {"id": "rescue", "fuel": 70, "supplies": 50}
	var full := _receipt(world, 1, 1)
	check.call(session.resupply("player", full, stock).error_code == "no_campaign", "No campaign")
	session.activate("rescue", world)
	check.call(session.submit("player", full).error_code == "source_required",
			"Ordinary requests cannot mint resources")
	check.call(session.resupply("player", full, stock).error_code == "capacity_exceeded",
			"Full tank rejects the whole delivery")
	var target := Vector2i(20000, 0)
	check.call(world.preview_route("player", FLEET, [target]).projected.stranded,
			"Forecast exact-range stranding")
	session.submit("player", _order(world, target))
	session.advance_time(600)
	check.call(session.resupply("player", _receipt(world, 2, 1), stock).error_code == "in_transit",
			"Cannot change tank during a leg")
	session.advance_time(600)
	var stranded := _status(world)
	check.call(stranded.fuel_micro == 0 and stranded.stranded and stranded.warnings == ["low_fuel"]
			and stranded.position_mly == target, "Exact-range arrival stops and warns")
	var before := world.campaign_hash()
	var inventory := stock.duplicate()
	check.call(world.submit("player", _order(world, Vector2i.ZERO)).error_code == "insufficient_fuel",
			"Stranded fleet cannot continue")
	var transfer := _receipt(world, 9, 2)
	check.call(session.resupply("other", transfer, stock).error_code == "invalid_actor", "Reject forgery")
	for fault in ["stale_revision", "stale_time", "not_controller", "invalid_fleet", "invalid_source",
			"insufficient_stock", "capacity_exceeded", "invalid_payload"]:
		var bad := transfer.duplicate(true)
		match fault:
			"stale_revision": bad.expected_revision = 0
			"stale_time": bad.payload.expected_min = 0
			"not_controller": bad.actor_id = "raiders"
			"invalid_fleet": bad.payload.fleet_id = "other"
			"invalid_source": bad.payload.source_id = "elsewhere"
			"insufficient_stock": bad.payload.fuel = World.Clock.MAX_MINUTE
			"capacity_exceeded": bad.payload.supplies = 16
			"invalid_payload": bad.payload.extra = 1
		check.call(session.resupply(bad.actor_id, bad, stock).error_code == fault, "Reject " + fault)
	for quantity in [-1, 0, 1.5, "1", true, null]:
		var bad := _receipt(world, 0, 0)
		bad.payload.fuel = quantity
		check.call(session.resupply("player", bad, stock).error_code == "invalid_payload",
				"Require a positive integral delivery")
	var locked := stock.duplicate()
	locked.make_read_only()
	check.call(session.resupply("player", transfer, locked).error_code == "invalid_source",
			"Reject read-only inventory")
	check.call(world.campaign_hash() == before and stock == inventory, "Rejections preserve both sides")
	var result := session.resupply("player", transfer, stock)
	check.call(result.accepted and result.events[0].type == "fleet_resupplied"
			and result.events[0].tick == 1200 and result.revision == 2, "One committed transfer")
	check.call(stock.fuel == 61 and stock.supplies == 48 and world.galaxy().player.supplies == 27,
			"Debit the source and credit the receiving ship")
	check.call(not _status(world).stranded and _status(world).range_mly == 3000
			and _status(world).supply_min == 27 * DAY - 1200, "Recover without forgiving partial upkeep")
	var copy: World = Codec.decode(Codec.encode(world, "rescue").text).world
	check.call(copy.resupply("player", transfer, stock).error_code == "duplicate_command"
			and stock.fuel == 61 and copy.campaign_hash() == world.campaign_hash(), "Replay guard after reload")
	check.call(copy.submit("player", _order(copy, Vector2i(19000, 0))).accepted, "Travel after rescue")
	copy.advance_time(60)
	check.call(_status(copy).warnings == ["low_fuel"], "Recompute warnings after rescue and travel")


static func _partial_balances(check: Callable) -> void:
	var world := _world()
	var stock := {"id": "rescue", "fuel": 1, "supplies": 2}
	world.submit("player", _order(world, Vector2i(500, 0)))
	world.advance_time(30)
	var order := _receipt(world, 1, 0)
	check.call(world.resupply("player", order, stock).accepted and stock.fuel == 0
			and _status(world).fuel_micro == 59500000, "Adding one unit preserves half-unit fuel debt")
	world.advance_time(26 * DAY)
	check.call(_status(world).supply_min == 0 and _status(world).out_of_supplies,
			"Empty hold cannot borrow future supplies")
	check.call(world.resupply("player", _receipt(world, 0, 2), stock).accepted
			and stock.supplies == 0 and _status(world).supply_min == 2 * DAY,
			"Supply-only transfer covers exactly two new days")
	world.advance_time(1)
	check.call(_status(world).supply_min == 2 * DAY - 1, "Upkeep resumes immediately after restocking")
	var fresh := _world()
	var initial := {"id": "rescue", "fuel": 0, "supplies": 15}
	check.call(fresh.resupply("player", _receipt(fresh, 0, 15), initial).accepted
			and fresh.galaxy().player.supplies == 40, "Fill cargo to the exact limit while docked")
	var loaded := Codec.decode(Codec.encode(fresh, "docked").text)
	check.call(loaded.error_code.is_empty() and loaded.world.campaign_hash() == fresh.campaign_hash(),
			"Save a docked transfer at minute zero")


static func _legacy(check: Callable) -> void:
	for version in [2, 3, 4]:
		var text := FileAccess.get_file_as_string("res://tests/fixtures/saves/v%d.json" % version).strip_edges()
		var old := Codec.decode(text)
		var world: World = old.world
		check.call(Codec.encode(world, old.campaign_id).text == text and _status(world).supply_min == 25 * DAY,
				"Legacy schema %d incurs no retroactive upkeep" % version)
		world.advance_time(1)
		var changed := Codec.encode(world, old.campaign_id)
		var loaded := Codec.decode(changed.text)
		check.call(JSON.parse_string(changed.text).schema_version == 5 and loaded.error_code.is_empty()
				and _status(loaded.world).supply_min == 25 * DAY - 1
				and loaded.world.campaign_hash() == world.campaign_hash(), "Upgrade schema %d on advance" % version)
		if version == 4:
			loaded.world.advance_time(328)
			check.call(_status(loaded.world).fuel_micro == 36000000 and _status(loaded.world).arrival_min == -1,
					"Preserve pre-existing travel")


static func _saves(check: Callable) -> void:
	var world := _world()
	var course := _order(world, Vector2i(3000, 0))
	course.id = "nav1"
	course.payload.waypoints_mly.append(Vector2i(3000, 4000))
	world.submit("player", course, [Vector2i(1, 0)])
	world.advance_time(91)
	var golden := FileAccess.get_file_as_string(GOLDEN).strip_edges()
	check.call(Codec.encode(world, "travel").text == golden, "Stable schema 5 fixture")
	var restored: World = Codec.decode(golden).world
	check.call(restored.campaign_hash() == world.campaign_hash() and _status(restored).supply_min == 35909,
			"Mid-storm fuel and supply remainders restored")
	restored.advance_time(DAY - 91)
	check.call(_status(restored).supply_min == 24 * DAY and _status(restored).fuel_micro == 36000000,
			"Arrival and idle time charge one full day")
	for fault in ["negative", "too_large", "future", "noncanonical", "numeric", "empty", "missing", "manifest"]:
		var doc: Dictionary = JSON.parse_string(golden)
		var expected := "invalid_logistics"
		match fault:
			"negative": doc.world.supply_debt_min = "-1"
			"too_large": doc.world.supply_debt_min = "1440"
			"future": doc.world.supply_debt_min = "92"
			"noncanonical": doc.world.supply_debt_min = "091"
			"numeric": doc.world.supply_debt_min = 91.0
			"empty": doc.world.galaxy.player.supplies = "0"
			"missing":
				doc.world.erase("supply_debt_min")
				expected = "invalid_world"
			"manifest":
				doc.content_manifest.pop_back()
				expected = "missing_content"
		doc.erase("checksum")
		doc.schema_version = 5
		doc.checksum = JSON.stringify(doc, "", true, true).sha256_text()
		var result := Codec.decode(JSON.stringify(doc))
		check.call(result.error_code == expected and not result.has("world"), "Reject logistics " + fault)
