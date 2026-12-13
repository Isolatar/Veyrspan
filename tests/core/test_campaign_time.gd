extends RefCounted

const World := preload("res://src/core/world_state.gd")


static func run(check: Callable) -> void:
	_test_calendar(check)
	_test_order(check)
	_test_dispatch(check)
	_test_streams(check)
	_test_replay(check)


static func _test_calendar(check: Callable) -> void:
	var world := World.new()
	world.finish_setup()
	# Absolute minute offsets, including a skipped century leap day and a full cycle.
	for row in [
		[0, 2180, 1, 1, 0, 0], [1439, 2180, 1, 1, 23, 59], [1440, 2180, 1, 2, 0, 0],
		[84960, 2180, 2, 29, 0, 0], [527040, 2181, 1, 1, 0, 0],
		[10604160, 2200, 3, 1, 0, 0], [115793280, 2400, 2, 29, 0, 0],
		[210464640, 2580, 2, 29, 0, 0],
	]:
		world.advance_time(row[0] - world.now_min())
		var date := world.calendar()
		check.call([world.now_min(), date.year, date.month, date.day, date.hour, date.minute] == row,
				"Gregorian date at minute %d" % row[0])

	var before := world.campaign_hash()
	check.call(world.advance_time(-1).error == ERR_INVALID_PARAMETER, "Reject negative advance")
	check.call(world.advance_time(5, 0).error == ERR_INVALID_PARAMETER, "Reject invalid work budget")
	check.call(world.advance_time(9223372036854775807).error == ERR_INVALID_PARAMETER,
			"Reject overflowing time")
	check.call(world.schedule_event(0, 0, "past") == ERR_INVALID_PARAMETER, "Reject past deadline")
	check.call(world.schedule_event(world.now_min(), 0, " ") == ERR_INVALID_PARAMETER,
			"Reject blank type")
	check.call(world.campaign_hash() == before, "Invalid work changes neither clock nor sequence")


static func _test_order(check: Callable) -> void:
	var world := World.new()
	world.finish_setup()
	world.schedule_event(10, 3, "later")
	world.schedule_event(5, 8, "last")
	world.schedule_event(5, 1, "first")
	world.schedule_event(5, 1, "second")
	world.schedule_event(4, 99, "early")
	world.schedule_event(21, -1, "future")
	var first := world.advance_time(20, 2)
	check.call(first.error == OK and first.backlog and world.now_min() == 5,
			"Work budget stops at the last dispatched minute")
	check.call(first.events[0].type == "early" and first.events[1].type == "first",
			"Time precedes priority, lower priority number runs first")

	world.set_paused(true)
	var paused := world.campaign_hash()
	var idle := world.advance_time(80)
	check.call(world.is_paused() and idle.events.is_empty() and idle.backlog
			and world.campaign_hash() == paused, "Pause freezes time and outstanding work")
	world.set_paused(false)
	var rest := world.advance_time(0)
	check.call(rest.events.size() == 3 and rest.events[0].type == "second"
			and rest.events[1].type == "last" and rest.events[2].type == "later",
			"Ties preserve insertion order across pause and budget boundaries")
	check.call(not rest.backlog and world.now_min() == 20, "Resume retains only pre-pause minutes")
	check.call(world.advance_time(1).events[0].type == "future", "Exact deadline is inclusive")
	check.call(world.advance_time(0).events.is_empty(), "Completed events do not replay")

	for i in 257:
		world.schedule_event(22, 0, "burst")
	var burst := world.advance_time(10)
	var tail := world.advance_time(4)
	check.call(burst.backlog and burst.events.size() == 256 and not tail.backlog
			and tail.events.size() == 1 and world.now_min() == 35,
			"New time adds to the old target across the default event limit")


static func _test_dispatch(check: Callable) -> void:
	var world := World.new()
	world.finish_setup()
	world.schedule_event(3, 0, "start")
	var before := world.campaign_hash()
	check.call(world.advance_time(10, 2, world.calendar).error == ERR_INVALID_PARAMETER
			and before == world.campaign_hash(), "Invalid handler arity cannot consume an event")
	var ticks: Array[int] = []
	var handler := func(event: Dictionary) -> void:
		ticks.append(world.now_min())
		if event.type == "start":
			check.call(world.advance_time(100).error == ERR_BUSY, "Reject recursive advancement")
			world.schedule_event(event.tick, 1, "same_tick")
			world.schedule_event(event.tick + 1, 0, "follow_up")
		elif event.type == "follow_up":
			world.set_paused(true)
	var batch := world.advance_time(10, 2, handler)
	check.call(batch.backlog and ticks == [3, 3], "Same-minute follow-ups share the work budget")
	var next := world.advance_time(0, 2, handler)
	check.call(next.backlog and ticks == [3, 3, 4] and world.now_min() == 4,
			"Pausing during dispatch preserves the remaining horizon even with an empty queue")
	world.set_paused(false)
	check.call(not world.advance_time(0).backlog and world.now_min() == 10,
			"Drain the remaining horizon without dispatching twice")


static func _test_streams(check: Callable) -> void:
	var world := World.new(-17)
	var other := World.new(-17)
	var different := World.new(17)
	check.call(world.campaign_hash() != different.campaign_hash(), "Seed affects initial hash")
	var initial := world.campaign_hash()
	check.call(world.draw_random("unknown") == -1 and world.campaign_hash() == initial,
			"Unknown stream consumes nothing")
	var samples := {}
	for stream in ["generation", "economy", "ai", "battles", "events"]:
		var sample := world.draw_random(stream)
		check.call(sample >= 0 and sample == other.draw_random(stream)
				and sample != different.draw_random(stream), "Reproducible stream " + stream)
		samples[sample] = true
	check.call(samples.size() == 5, "Fixture streams have distinct seeds")
	check.call(initial != world.campaign_hash(), "Fingerprint includes live stream positions")
	for i in 100:
		world.draw_random("economy")
	check.call(world.draw_random("ai") == other.draw_random("ai"), "Economy cannot perturb AI")
	check.call(world.campaign_hash() != other.campaign_hash(), "Extra draws change the fingerprint")
	for i in 100:
		other.draw_random("economy")
	check.call(world.campaign_hash() == other.campaign_hash(), "Cross-stream call order is irrelevant")


static func _fixture(reverse: bool = false) -> World:
	var world := World.new(12345)
	world.create_character("captain")
	world.create_fleet("captain", "captain", "fleet")
	for ship in (["b", "a"] if reverse else ["a", "b"]):
		world.create_ship("captain", ship)
	world.finish_setup()
	return world


static func _test_replay(check: Callable) -> void:
	var once := _fixture()
	var split := _fixture(true)
	check.call(once.campaign_hash() == split.campaign_hash(), "Canonical record order")
	var request := {
		"id": "order", "actor_id": "captain", "type": "assign_ships", "expected_revision": 0,
		"payload": {"fleet_id": "fleet", "ship_ids": ["a", "b"]},
	}
	var initial := once.campaign_hash()
	once.schedule_event(8, 0, "assign")
	check.call(initial != once.campaign_hash(), "Pending work affects the hash")
	split.schedule_event(8, 0, "assign")
	var replay := func(world: World, steps: Array) -> Array:
		var results := []
		var handle := func(_event: Dictionary) -> void:
			world.draw_random("events")
			results.append(world.submit("captain", request))
		for minutes in steps:
			world.advance_time(minutes, 4, handle)
		return results
	var output: Array = replay.call(once, [20])
	check.call(output.size() == 1 and output[0].accepted and output[0].events[0].tick == 8,
			"Command event uses its exact campaign tick during a larger advance")
	check.call(output == replay.call(split, [2, 6, 1, 11]), "Equivalent advances emit identical events")
	var fingerprint := once.campaign_hash()
	check.call(fingerprint.length() == 64 and fingerprint == split.campaign_hash(),
			"Same seed and inputs produce the same campaign SHA-256")
	check.call(not once.submit("captain", request).accepted and once.campaign_hash() == fingerprint,
			"Command replay does not change campaign state")
	split.advance_time(1)
	check.call(split.campaign_hash() != fingerprint, "Time changes the campaign hash")
