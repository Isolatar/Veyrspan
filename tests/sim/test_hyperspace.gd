extends RefCounted

const Session := preload("res://src/app/campaign_session.gd")
const World := Session.World
const Codec := Session.Saves.Codec
const FLEET := "player_fleet"
const ORCHARD := Vector2i(3000, 4000)
const TURN := Vector2i(3000, 0)
const STORM := [Vector2i(1, 0)]
const GOLDEN := "res://tests/fixtures/saves/v4.json"


static func run(check: Callable) -> void:
	_preview(check)
	_orders(check)
	_interruption(check)
	_dispatch(check)
	_persistence(check)
	_generated(check)


static func _order(id: String, rev: int, tick: int, points: Array = []) -> Dictionary:
	var payload := {"fleet_id": FLEET, "expected_min": tick}
	if not points.is_empty():
		payload.waypoints_mly = points
	return {"id": id, "actor_id": "player", "expected_revision": rev, "payload": payload,
			"type": "cancel_course" if points.is_empty() else "set_course"}


static func _status(world: World) -> Dictionary:
	return world.navigation("player", FLEET)


static func _preview(check: Callable) -> void:
	var world: World = Session.Starter.load_fixture().world
	var before := world.campaign_hash()
	check.call(_status(world).position_mly == Vector2i.ZERO, "Start at Hearth")
	var direct := world.preview_route("player", FLEET, [ORCHARD])
	check.call(direct.error_code.is_empty() and direct.distance_uly == 5000000
			and direct.arrival_min == 300 and direct.legs.size() == 1, "Direct five LY route")
	check.call(direct.fuel_micro == 15000000 and direct.reserve_micro == 45000000,
			"Preview fuel and reserve")
	check.call(direct.expected_min == 0 and direct.expected_revision == 0, "Preview order guards")
	var off_map := world.preview_route("player", FLEET, [Vector2i(-300, -400)])
	check.call(off_map.arrival_min == 30 and off_map.fuel_micro == 1500000, "Free fractional target")
	var tiny := world.preview_route("player", FLEET, [Vector2i(1, 1)])
	check.call(tiny.arrival_min == 1 and tiny.distance_uly == 1415, "Round up short legs")
	var excessive := []
	for i in 33:
		excessive.append(Vector2i(i + 1, 0))
	for invalid in [null, [], [Vector2i.ZERO], [TURN, TURN], [Vector2(1, 2)],
			[Vector2i(1000000001, 0)], excessive]:
		check.call(world.preview_route("player", FLEET, invalid).error_code == "invalid_waypoints",
				"Reject malformed waypoints")
	var clear := world.preview_route("player", FLEET, [TURN])
	var storm := world.preview_route("player", FLEET, [TURN], STORM)
	check.call(clear.exposure_uly == 0 and clear.fuel_micro == 9000000, "No hidden chart costs")
	check.call(storm.exposure_uly == 1000000 and storm.fuel_micro == 12000000
			and storm.arrival_min == 180, "Charge crossed portion only")
	var reverse := world.preview_route("player", FLEET, [TURN, Vector2i.ZERO], STORM)
	check.call(reverse.exposure_uly == 2000000, "Reverse crossing")
	var border := world.preview_route("player", FLEET, [TURN], [Vector2i(1, -1), Vector2i(1, 0)])
	check.call(border == storm, "Shared edge counted once")
	var corner := world.preview_route("player", FLEET, [Vector2i(2000, 2000)], STORM)
	check.call(corner.exposure_uly == 0, "Touching a corner costs nothing")
	var bypass := world.preview_route("player", FLEET, [Vector2i(1000, -100), Vector2i(2000, -100), TURN], STORM)
	check.call(bypass.exposure_uly == 0 and bypass.fuel_micro == 9029928
			and bypass.arrival_min == 182, "Manual detour trades time for fuel")
	for cells in [STORM + STORM, [42], [Vector2i(1000001, 0)]]:
		check.call(world.preview_route("player", FLEET, [TURN], cells).error_code == "invalid_chart",
				"Reject invalid storm cells")
	check.call(world.preview_route("player", FLEET, [Vector2i(20000, 0)]).reserve_micro == 0,
			"Exact range accepted")
	var far := world.preview_route("player", FLEET, [Vector2i(20001, 0)])
	check.call(far.error_code == "insufficient_fuel" and far.reserve_micro == -3000, "Report shortfall")
	check.call(world.navigation("raiders", FLEET) == {"error_code": "not_controller"}
			and world.preview_route("raiders", FLEET, [TURN]) == {"error_code": "not_controller"},
			"Do not disclose another fleet's location or range")
	check.call(world.navigation("player", "other").error_code == "invalid_fleet", "Unknown fleet")
	check.call(before == world.campaign_hash(), "All previews and queries are pure")
	world.advance_time(World.Clock.MAX_MINUTE - 1)
	check.call(world.submit("player", _order("late", 0, world.now_min(), [TURN])).error_code
			== "time_overflow", "ETA cannot wrap")


static func _orders(check: Callable) -> void:
	var world: World = Session.Starter.load_fixture().world
	var before := world.campaign_hash()
	var request := _order("go", 0, 0, [ORCHARD])
	check.call(world.submit("raiders", request).error_code == "invalid_actor", "Reject spoofed actor")
	var other := request.duplicate(true)
	other.actor_id = "raiders"
	check.call(world.submit("raiders", other).error_code == "not_controller", "Reject another actor")
	var spoof := request.duplicate(true)
	spoof.payload.storm_cells = []
	check.call(world.submit("player", spoof).error_code == "invalid_payload", "No client chart override")
	check.call(world.submit("player", _order("stop", 0, 0)).error_code == "no_course", "Idle cancel")
	check.call(before == world.campaign_hash(), "Invalid orders leave the fleet docked")
	var result := world.submit("player", request)
	check.call(result.accepted and result.events[0].type == "course_set"
			and result.events[0].payload.arrival_min == 300, "Course committed")
	request.payload.waypoints_mly[0] = TURN
	check.call(world.submit("player", request).error_code == "duplicate_command", "No replay")
	check.call(world.galaxy().player.station_id.is_empty(), "Departure clears the port")
	world.set_paused(true)
	world.advance_time(700)
	check.call(world.now_min() == 0 and _status(world).fuel_micro == 60000000, "Pause freezes travel")
	world.set_paused(false)
	check.call(world.advance_time(299).events.is_empty(), "No early arrival")
	var arrived := world.advance_time(1)
	check.call(arrived.events.size() == 1 and arrived.events[0].type == "hyperspace_arrived"
			and arrived.events[0].tick == 300, "Arrive at the precise campaign minute")
	check.call(_status(world).position_mly == ORCHARD and _status(world).arrival_min == -1
			and _status(world).fuel_micro == 45000000, "Original target, cost and stopped state")
	check.call(world.advance_time(900).events.is_empty() and world.galaxy().player.station_id == "",
			"No repeated arrival or automatic docking")


static func _interruption(check: Callable) -> void:
	var world: World = Session.Starter.load_fixture().world
	world.submit("player", _order("go", 0, 0, [ORCHARD]))
	world.advance_time(150)
	var halfway := _status(world)
	check.call(halfway.position_mly == Vector2i(1500, 2000) and halfway.fuel_micro == 52500000,
			"Halfway position and fractional fuel")
	var before := world.campaign_hash()
	check.call(world.submit("player", _order("new", 0, 150, [TURN])).error_code == "stale_revision",
			"Check revision on replacement")
	check.call(world.submit("player", _order("stop", 1, 0)).error_code == "stale_time",
			"Time can change independently of revision")
	check.call(world.submit("player", _order("new", 1, 150, [Vector2i(30000, 0)])).error_code
			== "insufficient_fuel", "Reject unaffordable replacement")
	check.call(world.campaign_hash() == before, "Failed orders preserve the active course")
	var alternate: World = Codec.decode(Codec.encode(world, "alt").text).world
	var turn := _order("new", 1, 150, [Vector2i(2500, 2000)])
	check.call(alternate.submit("player", turn).accepted and _status(alternate).arrival_min == 210,
			"Replace from actual position after load")
	var events: Array = alternate.advance_time(300).events
	check.call(events.size() == 1 and events[0].tick == 210 and _status(alternate).fuel_micro == 49500000,
			"Replacement keeps spent fuel and removes old deadline")
	var result := world.submit("player", _order("stop", 1, 150))
	check.call(result.accepted and result.events[0].type == "course_cancelled", "Cancel en route")
	check.call(world.advance_time(600).events.is_empty() and _status(world).arrival_min == -1,
			"Cancelled deadline never fires")
	check.call(_status(world).position_mly == halfway.position_mly and _status(world).fuel_micro == 52500000,
			"Cancellation preserves position and fractional cost")
	var restored := Codec.decode(Codec.encode(world, "idle").text)
	check.call(restored.error_code.is_empty() and world.campaign_hash() == restored.world.campaign_hash(),
			"Stopped state and fractional debt survive reload")
	restored.world.submit("player", _order("resume", 2, 750, [ORCHARD]))
	restored.world.advance_time(150)
	check.call(_status(restored.world).fuel_micro == 45000000, "Resume without refund or double charge")


static func _dispatch(check: Callable) -> void:
	var world: World = Session.Starter.load_fixture().world
	check.call(world.schedule_event(2, 0, World.Travel.ARRIVAL) == ERR_INVALID_PARAMETER,
			"Only navigation can schedule arrivals")
	world.schedule_event(300, World.Travel.PRIORITY, "legacy")
	var legacy := Codec.decode(Codec.encode(world, "legacy").text)
	check.call(legacy.error_code.is_empty() and legacy.world.campaign_hash() == world.campaign_hash(),
			"Existing minimum-priority events survive schema 2 load")
	world.schedule_event(1, 0, "first")
	world.schedule_event(180, -1, "second")
	world.submit("player", _order("go", 0, 0, [TURN]))
	var before := world.campaign_hash()
	check.call(world.submit("player", _order("change", 1, 0, [ORCHARD])).error_code == "schedule_failed"
			and world.campaign_hash() == before, "Scheduling collision preserves prior course")
	check.call(world.schedule_event(180, World.Travel.PRIORITY, "conflict") == ERR_INVALID_PARAMETER,
			"Protect first arrival dispatch")
	var seen := []
	var observe := func(_event: Dictionary) -> void: seen.append(_status(world))
	var partial := world.advance_time(200, 1, observe)
	check.call(partial.backlog and seen[0].position_mly == Vector2i(17, 0)
			and seen[0].fuel_micro == 59949000, "Charge snapped position before dispatch")
	var arrival := world.advance_time(0, 1, observe)
	check.call(arrival.backlog and arrival.events[0].type == World.Travel.ARRIVAL
			and seen[1].arrival_min == -1 and seen[1].position_mly == TURN,
			"Arrival precedes other events at the same tick")
	var final := world.advance_time(0, 1, observe)
	check.call(not final.backlog and seen[1] == seen[2] and world.now_min() == 200,
			"Same-tick work does not charge twice")


static func _persistence(check: Callable) -> void:
	var world: World = Session.Starter.load_fixture().world
	var request := _order("nav1", 0, 0, [TURN, ORCHARD])
	world.submit("player", request, STORM)
	world.advance_time(91)
	var golden := FileAccess.get_file_as_string(GOLDEN).strip_edges()
	var legacy := Codec.decode(golden)
	check.call(legacy.error_code.is_empty() and Codec.encode(legacy.world, "travel").text == golden,
			"Schema 4 mid-storm fixture stays byte stable before the clock advances")
	var loaded := Codec.decode(Codec.encode(world, "travel").text)
	check.call(loaded.error_code.is_empty() and world.campaign_hash() == loaded.world.campaign_hash(),
			"Restore the in-flight hash")
	var copy: World = loaded.world
	check.call(_status(copy).fuel_micro == 53898000, "Charge only traversed storm distance")
	check.call(copy.submit("player", request, STORM).error_code == "duplicate_command", "Replay after load")
	var events: Array = world.advance_time(500).events
	var stepped := []
	for i in 500:
		stepped.append_array(copy.advance_time(1).events)
		if copy.now_min() == 180:
			check.call(_status(copy).position_mly == TURN and _status(copy).arrival_min == 420
					and _status(copy).fuel_micro == 48000000, "Waypoint is a turn, no final arrival yet")
	check.call(stepped == events and events.size() == 1 and events[0].tick == 420,
			"One deadline for the full route")
	check.call(world.campaign_hash() == copy.campaign_hash() and _status(copy).fuel_micro == 36000000,
			"Travel invariant under tick splitting and reload")

	for fault in ["debt", "pair", "bounds", "depart", "cell", "fuel", "missing", "duplicate",
			"tick", "priority", "port", "manifest"]:
		var data: Dictionary = JSON.parse_string(golden)
		var nav: Dictionary = data.world.navigation
		var queue: Array = data.scheduler.queue
		var expected := "invalid_navigation"
		match fault:
			"debt": nav.debt_micro = "1000000"
			"pair": nav.waypoints_mly[0] = ["1"]
			"bounds": nav.x_mly = "4294967296"
			"depart": nav.depart_min = "92"
			"cell": nav.storm_cells.append(["5", "5"])
			"fuel": data.world.galaxy.player.fuel = "1"
			"missing":
				queue.clear()
				expected = "invalid_continuation"
			"duplicate":
				queue.push_front(queue[0].duplicate())
				queue[0].sequence = "1"
				data.scheduler.sequence = "2"
				expected = "invalid_continuation"
			"tick", "priority":
				queue[0][fault] = "421"
				expected = "invalid_continuation"
			"port":
				data.world.galaxy.player.station_id = "hearth_port"
				expected = "invalid_player"
			"manifest":
				data.content_manifest.pop_back()
				expected = "missing_content"
		data.erase("checksum")
		data.schema_version = 4
		data.checksum = JSON.stringify(data, "", true, true).sha256_text()
		var result := Codec.decode(JSON.stringify(data))
		check.call(result.error_code == expected and not result.has("world"), "Reject altered " + fault)


static func _generated(check: Callable) -> void:
	var session := Session.new()
	check.call(session.navigation("player", FLEET).error_code == "no_campaign"
			and session.preview_route("player", FLEET, [TURN]).error_code == "no_campaign"
			and session.advance_time(1).error == ERR_UNCONFIGURED, "Empty session cannot travel")
	check.call(session.start_generated("generated", "base:systems_30", 42).error_code.is_empty(),
			"Start on a generated map")
	var target: Vector2i = session.navigation("player", FLEET).position_mly + Vector2i(-300, 400)
	var plan := session.preview_route("player", FLEET, [target])
	check.call(plan.arrival_min == 30 and session.submit("player", _order("go", 0, 0, [target])).accepted,
			"Use the generated starting system as origin")
	session.advance_time(8)
	var slot := "nav_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var saved := session.save_slot(slot)
	var loaded := Session.new()
	check.call(saved.error_code.is_empty() and loaded.load_slot(slot, "generated").error_code.is_empty()
			and loaded.campaign_hash() == session.campaign_hash(), "Generated flight round-trips on disk")
	DirAccess.remove_absolute(Session.Saves.DIRECTORY.path_join("slot_" + slot + ".json"))
	loaded.advance_time(22)
	check.call(loaded.navigation("player", FLEET).position_mly == target, "Finish generated flight")
