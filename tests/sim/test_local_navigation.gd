extends RefCounted

const Session := preload("res://src/app/campaign_session.gd")
const World := Session.World
const Local := World.Local
const Codec := Session.Saves.Codec
const FLEET := "player_fleet"
const ORCHARD := Vector2i(3000, 4000)
const CINDER := Vector2i(7000, 13000)
const PORT := {"station_id": "orchard_port"}
const ACROSS := {"target_km": Vector2i(6000, 0)}
const GOLDEN := "res://tests/fixtures/saves/v6.json"


static func run(check: Callable) -> void:
	_access(check)
	_flight(check)
	_interrupt(check)
	_encounters(check)
	_restore(check)
	_generated(check)


static func _status(world: World) -> Dictionary:
	return world.local_status("player", FLEET)


static func _request(world: World, kind: String, fields: Dictionary = {}) -> Dictionary:
	var payload := {"fleet_id": FLEET, "expected_min": world.now_min()}
	payload.merge(fields, true)
	return {"id": "cmd%d" % world.revision(), "actor_id": "player", "type": kind,
			"expected_revision": world.revision(), "payload": payload}


static func _send(world: World, kind: String, fields: Dictionary = {}) -> Dictionary:
	return world.submit("player", _request(world, kind, fields))


static func _arrive(point: Vector2i) -> World:
	var world: World = Session.Starter.load_fixture().world
	_send(world, "set_course", {"waypoints_mly": [point]})
	world.advance_time(world.navigation("player", FLEET).arrival_min)
	return world


static func _copy(world: World) -> World:
	return Codec.decode(Codec.encode(world, "copy").text).world


static func _access(check: Callable) -> void:
	var world: World = Session.Starter.load_fixture().world
	var before := world.campaign_hash()
	var home := world.station_access("player", FLEET, "hearth_port")
	check.call(home.docked and home.in_range and home.services == ["resupply"], "Opening berth grants services")
	check.call(_status(world).system_id == "vs_01" and _status(world).position_km == home.position_km,
			"Start at the local port")
	check.call(world.local_status("raiders", FLEET) == {"error_code": "not_controller"}
			and world.station_access("raiders", FLEET, "hearth_port") == {"error_code": "not_controller"},
			"Keep location and access private")
	check.call(world.station_access("player", FLEET, "orchard_port") == {"error_code": "invalid_station"},
			"No remote port query")
	check.call(_send(world, "move_local", ACROSS).error_code == "already_docked", "Undock before movement")
	check.call(_send(world, "undock", {"controller": "player"}).error_code == "invalid_payload",
			"Disallow caller-specified access")
	check.call(_send(world, "undock", {"fleet_id": "other"}).error_code == "invalid_fleet", "Unknown fleet")
	check.call(world.set_docking_hostility("unknown", true).error_code == "invalid_controller", "Unknown authority")
	check.call(world.campaign_hash() == before, "Rejected commands and inspections leave no changes")
	var launch := _request(world, "undock")
	check.call(world.submit("player", launch).accepted and _status(world).station_id == "", "Undock explicitly")
	check.call(world.submit("player", launch).error_code == "duplicate_command", "No replay of undocking")
	check.call(_send(world, "undock").error_code == "not_docked", "Cannot undock twice")
	check.call(_send(world, "cancel_local").error_code == "no_local_course", "Idle cancellation")
	check.call(_send(world, "approach_station", PORT).error_code == "invalid_station", "No remote approach")
	check.call(_send(world, "dock", PORT).error_code == "invalid_station", "No remote docking")
	for value in [null, [1, 2], Vector2(5, 7)]:
		check.call(_send(world, "move_local", {"target_km": value}).error_code == "invalid_payload",
				"Only integer coordinate pairs")
	for value in [home.position_km, Vector2i(-100001, 0), Vector2i(0, 2147483647)]:
		check.call(_send(world, "move_local", {"target_km": value}).error_code == "invalid_destination",
				"Reject invalid destinations")
	var old := _request(world, "move_local", ACROSS)
	world.advance_time(1)
	check.call(world.submit("player", old).error_code == "stale_time", "Check the local preview minute")
	world.advance_time(World.Clock.MAX_MINUTE - 1)
	check.call(_send(world, "move_local", ACROSS).error_code == "time_overflow", "Prevent local time overflow")


static func _flight(check: Callable) -> void:
	var world := _arrive(ORCHARD)
	check.call(_status(world).position_km == Vector2i.ZERO and _status(world).system_id == "vs_06",
			"Reach the system arrival point")
	var stock := {"id": "orchard_port", "fuel": 10, "supplies": 5}
	var delivery := {"source_id": stock.id, "fuel": 5, "supplies": 0}
	check.call(world.resupply("player", _request(world, "resupply", delivery), stock).error_code == "not_docked",
			"Presence in a system grants no station stock")
	check.call(_send(world, "dock", PORT).error_code == "out_of_range", "No docking from arrival point")
	check.call(_send(world, "approach_station", PORT).accepted and _status(world).arrival_min == 307,
			"Approach targets the actual station")
	world.set_paused(true)
	world.advance_time(100)
	check.call(_status(world).position_km == Vector2i.ZERO, "Paused local movement")
	world.set_paused(false)
	world.advance_time(2)
	check.call(_status(world).position_km == Vector2i(1714, -87), "Interpolate the local leg")
	var hash_before := world.campaign_hash()
	check.call(_send(world, "dock", PORT).error_code == "in_transit", "No docking mid-flight")
	check.call(world.preview_route("player", FLEET, [CINDER]).error_code == "in_transit",
			"Preview and commit share the local movement guard")
	check.call(_send(world, "move_local", ACROSS).error_code == "in_transit", "Cancel before replacing")
	check.call(_send(world, "set_course", {"waypoints_mly": [CINDER]}).error_code == "in_transit",
			"No simultaneous local and hyperspace legs")
	check.call(world.resupply("player", _request(world, "resupply", delivery), stock).error_code == "in_transit",
			"No moving deliveries")
	check.call(world.campaign_hash() == hash_before, "Retain original approach and deadline")
	check.call(Codec.encode(world, "approach").text == FileAccess.get_file_as_string(GOLDEN).strip_edges(),
			"Stable mid-approach schema 6 fixture")
	var copy := _copy(world)
	var events: Array = world.advance_time(5).events
	for i in 5:
		copy.advance_time(1)
	check.call(events.size() == 1 and events[0].type == Local.ARRIVAL and events[0].tick == 307
			and copy.campaign_hash() == world.campaign_hash(), "Restore and arrive once across tick sizes")
	var port := world.station_access("player", FLEET, stock.id)
	check.call(port.can_dock and not port.docked and port.services.is_empty(), "Arrival requires explicit docking")
	var balance := world.navigation("player", FLEET)
	check.call(balance.supply_min == 36000 - 307 and balance.fuel_micro == 45000000, "Local time costs upkeep")
	check.call(_send(world, "dock", PORT).accepted and _status(world).station_id == stock.id,
			"Dock after approach")
	world = _copy(world)
	check.call(world.station_access("player", FLEET, stock.id).services == ["resupply"],
			"Reload the berth and services")
	check.call(world.resupply("player", _request(world, "resupply", delivery), stock).accepted
			and stock.fuel == 5 and world.galaxy().player.fuel == 50, "Use a docked service once")
	check.call(_send(world, "set_course", {"waypoints_mly": [Vector2i.ZERO]}).accepted,
			"Depart for hyperspace from a local berth")
	world = _copy(world)
	check.call(_status(world).error_code == "outside_system", "No system while in flight")
	world.advance_time(300)
	check.call(_status(world).system_id == "vs_01" and _status(world).position_km == Vector2i.ZERO,
			"Local position resets on a system change")
	var empty := _arrive(Vector2i(3500, 4000))
	check.call(_status(empty).error_code == "outside_system"
			and _send(empty, "move_local", ACROSS).error_code == "outside_system", "No phantom system in deep space")


static func _interrupt(check: Callable) -> void:
	var world := _arrive(ORCHARD)
	_send(world, "approach_station", PORT)
	world.advance_time(2)
	var point: Vector2i = _status(world).position_km
	check.call(_send(world, "cancel_local").accepted and _status(world).position_km == point,
			"Cancellation keeps progress")
	check.call(world.advance_time(20).events.is_empty(), "Cancellation removes local deadline")
	_send(world, "approach_station", PORT)
	world.advance_time(1)
	point = _status(world).position_km
	var result := world.set_docking_hostility("alliance", true)
	check.call(result.interrupted and result.reason == "hostile_port", "Revoke an active approach")
	check.call(world.advance_time(20).events.is_empty() and _status(world).position_km == point,
			"Revocation stops the fleet at its current position")
	check.call(_send(world, "approach_station", PORT).error_code == "hostile_port", "Deny hostile approach")
	world = _copy(world)
	var port := world.station_access("player", FLEET, "orchard_port")
	check.call(port.hostile and not port.can_dock, "Persist controller denial")
	_send(world, "move_local", {"target_km": port.position_km + Vector2i(100, 0)})
	world.advance_time(10)
	var before := world.campaign_hash()
	check.call(_send(world, "dock", PORT).error_code == "hostile_port" and before == world.campaign_hash(),
			"Reject hostile docking even at the range boundary")
	world.set_docking_hostility("alliance", false)
	check.call(_send(world, "dock", PORT).accepted, "Exactly 100 km is in range")
	world.set_docking_hostility("alliance", true)
	var stock := {"id": "orchard_port", "fuel": 2, "supplies": 2}
	var request := _request(world, "resupply", {"source_id": stock.id, "fuel": 2, "supplies": 1})
	check.call(world.resupply("player", request, stock).error_code == "hostile_port" and stock.fuel == 2,
			"Recheck service rights at transfer time")
	check.call(_send(world, "undock").accepted, "Hostile port still permits departure")
	world.set_docking_hostility("alliance", false)
	_send(world, "move_local", {"target_km": port.position_km - Vector2i(101, 0)})
	world.advance_time(1)
	check.call(_send(world, "dock", PORT).error_code == "out_of_range", "101 km is outside docking range")
	var neutral := _arrive(Vector2i(-6000, -3000))
	check.call(not neutral.station_access("player", FLEET, "rivet_port").hostile,
			"A market without a safety guarantee is not automatically hostile")


static func _encounters(check: Callable) -> void:
	var world := _arrive(CINDER)
	var start := world.now_min()
	check.call(world.schedule_event(start + 3, 0, "observer") == OK, "Same-minute observation")
	check.call(_send(world, "move_local", ACROSS).accepted, "Cross Cinder's activity area")
	check.call(_status(world).arrival_min == start + 6, "Nominal ETA never reveals an unseen contact")
	check.call(world.schedule_event(start + 3, World.Travel.PRIORITY, "conflict") == ERR_INVALID_PARAMETER,
			"Protect encounter priority")
	world.advance_time(2)
	var copy := _copy(world)
	var seen := []
	var observe := func(_event: Dictionary) -> void: seen.append(_status(world))
	var first := world.advance_time(20, 1, observe)
	check.call(first.backlog and first.events.size() == 1 and first.events[0].type == Local.ENCOUNTER
			and first.events[0].tick == start + 3, "Swept entry between two outside positions")
	check.call(seen[0].position_km == Vector2i(2400, 0) and seen[0].arrival_min == -1,
			"Stop at contact before the handler runs")
	var rest := world.advance_time(0, 1, observe)
	check.call(rest.events.size() == 1 and rest.events[0].type == "observer" and seen[0] == seen[1],
			"No arrival or duplicate encounter")
	var stepped := []
	for i in 20:
		stepped.append_array(copy.advance_time(1).events)
	check.call(stepped == first.events + rest.events and world.campaign_hash() == copy.campaign_hash(),
			"One-minute steps match a long advance after reload")
	if seen[0].position_km != Vector2i(2400, 0):
		return
	_send(world, "move_local", ACROSS)
	check.call(world.advance_time(10).events[0].type == Local.ARRIVAL, "Leave the region without repeated detection")
	_send(world, "move_local", {"target_km": Vector2i.ZERO})
	check.call(world.advance_time(10).events[0].type == Local.ENCOUNTER
			and _status(world).position_km == Vector2i(2600, 0), "Re-enter from the opposite side")
	var c := Local.RAID_CENTRE
	check.call(Local.entry(Vector2i(0, 100), Vector2i(6000, 100), c, 100) > 0, "Count a tangent")
	check.call(Local.entry(Vector2i(0, 101), Vector2i(6000, 101), c, 100) < 0, "One km clear")
	check.call(Local.entry(Vector2i.ZERO, Vector2i(2400, 0), c, 100) == 1.0, "Contact on endpoint")
	check.call(Local.entry(Vector2i.ZERO, Vector2i(2399, 0), c, 100) < 0, "Stop before boundary")
	check.call(Local.entry(Vector2i.ZERO, Vector2i(-5000, 0), c, 100) < 0, "Moving away")
	check.call(Local.entry(c, c, c, 100) < 0, "No stationary contact")
	check.call(Local.entry(Vector2i(-100000, -100000), Vector2i(100000, -100000), c, 100) < 0,
			"Long offset does not overflow")
	var safe := _arrive(ORCHARD)
	check.call(safe.schedule_event(301, 0, Local.ENCOUNTER) == ERR_INVALID_PARAMETER,
			"Cannot spoof an encounter")
	safe.schedule_event(306, World.Travel.PRIORITY, "prior")
	var original := safe.campaign_hash()
	check.call(_send(safe, "move_local", ACROSS).error_code == "schedule_failed"
			and safe.campaign_hash() == original, "Conflicting booking leaves world intact")
	safe.advance_time(6)
	_send(safe, "move_local", ACROSS)
	check.call(safe.advance_time(10).events[0].type == Local.ARRIVAL, "Other systems exclude Cinder's region")


static func _restore(check: Callable) -> void:
	var golden := FileAccess.get_file_as_string(GOLDEN)
	for fault in ["bounds", "number", "depart", "port", "point", "controller", "duplicate", "hostility",
			"docked", "system", "missing", "tick", "event", "manifest"]:
		var doc: Dictionary = JSON.parse_string(golden)
		var local: Dictionary = doc.world.local
		var expected := "invalid_continuation"
		match fault:
			"bounds":
				local.x_km = "4294967296"
				expected = "invalid_local"
			"number":
				local.depart_min = "0300"
				expected = "invalid_local"
			"depart": local.depart_min = "303"
			"port": local.approach_id = "unknown"
			"point": local.target_y_km = "25"
			"controller": local.hostile_controllers = ["missing"]
			"duplicate": local.hostile_controllers = ["directorate", "directorate"]
			"hostility": local.hostile_controllers = ["alliance"]
			"docked": doc.world.galaxy.player.station_id = "orchard_port"
			"system": doc.world.navigation.x_mly = "0"
			"missing": doc.scheduler.queue.clear()
			"tick": doc.scheduler.queue[0].tick = "310"
			"event": doc.scheduler.queue[0].type = Local.ENCOUNTER
			"manifest":
				doc.content_manifest.pop_back()
				expected = "missing_content"
		doc.erase("checksum")
		doc.schema_version = 6
		doc.checksum = JSON.stringify(doc, "", true, true).sha256_text()
		var result := Codec.decode(JSON.stringify(doc))
		check.call(result.error_code == expected and not result.has("world"), "Reject local save " + fault)


static func _generated(check: Callable) -> void:
	var session := Session.new()
	check.call(session.local_status("player", FLEET).error_code == "no_campaign"
			and session.station_access("player", FLEET, "hearth_port").error_code == "no_campaign",
			"Empty session cannot access ports")
	var world: World = Session.Generator.generate("base:systems_30", 42).world
	session.activate("local", world)
	var refinery: Dictionary = world.galaxy().systems.filter(func(s: Dictionary) -> bool: return s.id == "vs_04")[0]
	var target := Vector2i(refinery.x_ly, refinery.y_ly) * 1000
	var course := _request(world, "set_course", {"waypoints_mly": [target]})
	check.call(session.submit("player", course).accepted, "Reach generated refinery")
	session.advance_time(session.navigation("player", FLEET).arrival_min)
	check.call(session.local_status("player", FLEET).system_id == "vs_04", "Resolve generated system")
	var order := _request(world, "approach_station", {"station_id": "ember_port"})
	check.call(session.submit("player", order).accepted, "Approach generated station")
	session.advance_time(1)
	var slot := "local_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var loaded := Session.new()
	check.call(session.save_slot(slot).error_code.is_empty() and loaded.load_slot(slot, "local").error_code.is_empty()
			and loaded.campaign_hash() == session.campaign_hash(), "Restore generated approach from disk")
	DirAccess.remove_absolute(Session.Saves.DIRECTORY.path_join("slot_" + slot + ".json"))
	session.advance_time(10)
	loaded.advance_time(10)
	check.call(session.campaign_hash() == loaded.campaign_hash()
			and loaded.station_access("player", FLEET, "ember_port").can_dock, "Match after generated approach")
	check.call(loaded.set_docking_hostility("consortium", true).error_code.is_empty()
			and not loaded.station_access("player", FLEET, "ember_port").can_dock,
			"Session rechecks controller access on the generated map")
