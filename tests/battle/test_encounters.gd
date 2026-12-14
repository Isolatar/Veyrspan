extends RefCounted

const Session := preload("res://src/app/campaign_session.gd")
const World := Session.World
const Battle := World.Encounter
const Codec := Session.Saves.Codec
const SIDES := {"blue": ["wing", "guard"], "red": ["opposition"]}
const POINT := Vector2i(400, -300)


static func run(check: Callable) -> void:
	_lifecycle(check)
	_conflicts(check)
	_invalid(check)
	_deployments(check)
	_replay(check)
	_contact(check)


static func _fleet(world: World, id: String, actor: String, count: int) -> void:
	world.create_fleet(actor, actor, id)
	for i in range(count - 1, -1, -1):
		# One ship under operational control of an ally retains its legal owner.
		var owner := "captain" if id == "wing" and i == 0 else actor
		var ship := world.create_ship(owner, "%s_%03d" % [id, i])
		world.assign_ship(ship, id)


static func _fixture(count: int = 4) -> World:
	var world := World.new(42)
	world.create_territory("", "orbit")
	world.create_character("captain")
	world.create_organisation("ally")
	world.create_organisation("rival")
	_fleet(world, "guard", "captain", count)
	_fleet(world, "wing", "ally", 2)
	_fleet(world, "opposition", "rival", count)
	_fleet(world, "relief", "captain", 1)
	_fleet(world, "patrol", "rival", 1)
	_fleet(world, "empty", "rival", 0)
	world.create_ship("captain", "loose")
	world.finish_setup()
	return world


static func _reserve(world: World, id: String = "first", groups: Dictionary = SIDES, cap: Variant = 2) -> String:
	return world.reserve_encounter(id, "orbit", POINT, groups, world.revision(), world.now_min(), cap)


static func _assign(world: World, target: String) -> Dictionary:
	return world.submit("captain", {"id": "assign", "actor_id": "captain", "type": "assign_ships",
			"expected_revision": world.revision(), "payload": {"fleet_id": target, "ship_ids": ["loose"]}})


static func _lifecycle(check: Callable) -> void:
	var path := ["detected", "reserved", "deployment", "active", "resolved", "committed", "closed", "cancelled"]
	for i in path.size():
		var legal := []
		for phase in path:
			if Battle.allows(path[i], phase):
				legal.append(phase)
		var expected := [path[i + 1]] if i < 6 else []
		if i < 3:
			expected.append("cancelled")
		check.call(legal == expected, "Legal successors of " + path[i])
	var world := _fixture()
	var groups := SIDES.duplicate(true)
	check.call(_reserve(world, "first", groups) == "", "Reserve complete encounter")
	groups.blue.clear()
	var initial := world.encounter("first")
	check.call(initial.phase == "reserved" and initial.position_km == POINT and initial.tick == 0
			and initial.system_id == "orbit" and initial.cap == 2 and initial.ships.size() == 10,
			"Initial location, time, cap and participants")
	check.call(initial.is_read_only() and initial.sides.blue.is_read_only() and initial.ships.wing_000.is_read_only()
			and initial.fleets.guard.ship_ids.is_read_only() and initial.sides.blue == ["guard", "wing"],
			"Deeply frozen independent snapshot")
	var ship: Dictionary = initial.ships.wing_000
	check.call(ship.fleet_id == "wing" and ship.side == "blue" and ship.legal_owner_id == "captain"
			and ship.controller_id == "ally", "Allegiance, membership, ownership and command are distinct")
	var before := world.campaign_hash()
	check.call(world.advance_encounter("first", "early", 1, Battle.ACTIVE) == "invalid_transition"
			and world.campaign_hash() == before, "Cannot bypass deployment")
	check.call(world.advance_encounter("first", "deploy", 1, Battle.DEPLOYMENT) == "", "Enter deployment")
	var deployment := world.encounter("first")
	check.call(initial.phase == "reserved" and initial.deployment.is_empty() and deployment.phase == "deployment",
			"Older snapshot stays unchanged")
	check.call(deployment.deployment.blue.deployed == ["guard_000", "wing_000"]
			and deployment.deployment.blue.reserves == ["guard_001", "wing_001", "guard_002", "guard_003"],
			"Allied fleets alternate within one shared cap")
	check.call(deployment.deployment.red.deployed == ["opposition_000", "opposition_001"]
			and deployment.deployment.red.reserves.is_read_only(), "Opposition uses the same cap")
	check.call(world.advance_encounter("first", "begin", 2, Battle.ACTIVE) == ""
			and world.encounter("first").phase == "active", "Activate the fixed deployment")
	before = world.campaign_hash()
	for phase in ["active", "deployment", "cancelled", "resolved", "committed", "closed", "other"]:
		check.call(world.advance_encounter("first", "bypass", 3, phase) == "invalid_transition"
				and world.campaign_hash() == before, "No unvalidated exit to " + phase)
	check.call(world.encounter_for("guard_003") == "first" and _reserve(world, "again") == "participant_reserved"
			and not world.can_save(), "Active reserves stay locked")


static func _conflicts(check: Callable) -> void:
	var world := _fixture()
	var separate := {"blue": ["relief"], "red": ["patrol"]}
	_reserve(world)
	var before := world.campaign_hash()
	check.call(_reserve(world, "first") == "duplicate_command", "Reserve ID is unique")
	check.call(_reserve(world, "second", {"a": ["relief"], "b": ["wing"]}) == "participant_reserved"
			and world.encounter_for("relief_000") == "" and world.encounter("second").is_empty(),
			"Late conflict cannot strand a partial lock")
	check.call(_assign(world, "guard").error_code == "participant_reserved" and world.campaign_hash() == before,
			"Cannot change a reserved roster")
	check.call(_assign(world, "relief").accepted, "An independent fleet can still receive orders")
	check.call(_reserve(world, "second", separate) == "" and world.encounter_for("loose") == "second",
			"Disjoint encounters may coexist")
	check.call(world.advance_encounter("first", "withdraw", 3, Battle.CANCELLED) == ""
			and world.encounter("first").is_empty() and world.encounter_for("guard") == ""
			and world.encounter_for("wing_001") == "" and world.encounter_for("relief") == "second",
			"Release only cancelled participants")
	check.call(world.advance_encounter("second", "deploy", 4, Battle.DEPLOYMENT) == ""
			and world.advance_encounter("second", "cancel", 5, Battle.CANCELLED) == ""
			and world.can_save(), "Cancellation during deployment restores save boundary")
	check.call(_reserve(world, "third") == "" and world.encounter_for("wing_001") == "third",
			"Fresh encounter may reserve released ships")


static func _invalid(check: Callable) -> void:
	check.call(_reserve(World.new()) == "setup_incomplete", "Setup required")
	var world := _fixture()
	world.schedule_event(0, 1, "detection")
	var results := []
	world.advance_time(0, 1, func(_event: Dictionary) -> void: results.append(_reserve(world)))
	check.call(results == ["not_at_boundary"] and world.encounter_for("guard") == "",
			"Detection must finish dispatch before reserving")
	var before := world.campaign_hash()
	for cap in [0, -1, 2.5, "20", true, null]:
		check.call(_reserve(world, "bad", SIDES, cap) == "invalid_cap", "Reject cap " + str(cap))
	for groups in [{}, {"a": ["wing"]}, {"a": [], "b": ["guard"]}, {"a": [1], "b": ["wing"]},
			{"a": "guard", "b": ["wing"]}, {0: ["guard"], "b": ["wing"]},
			{"a": ["guard", "guard"], "b": ["wing"]}, {"a": ["wing"], "b": ["wing"]}]:
		check.call(_reserve(world, "bad", groups) == "invalid_sides", "Invalid side assignment " + str(groups))
	for pair in [["missing", "invalid_fleet"], ["loose", "invalid_fleet"], ["empty", "empty_fleet"],
			["relief", "split_controller"]]:
		check.call(_reserve(world, "bad", {"a": ["guard"], "b": [pair[0]]}) == pair[1],
				"Reject participant " + pair[0])
	check.call(world.reserve_encounter("bad", "wing", POINT, SIDES, 0, 0) == "invalid_location"
			and world.reserve_encounter("bad", "orbit", Vector2i(100001, 0), SIDES, 0, 0) == "invalid_location",
			"Validate campaign location")
	check.call(_reserve(world, " ") == "invalid_command" and world.reserve_encounter("bad", "orbit", POINT,
			SIDES, 1, 0) == "stale_revision" and world.reserve_encounter("bad", "orbit", POINT,
			SIDES, 0, 1) == "stale_time", "Reject invalid ID and stale detector inputs")
	check.call(world.campaign_hash() == before, "No state, locks or battle RNG spent on failure")
	_reserve(world)
	before = world.campaign_hash()
	for choices in [{"blue": []}, {"blue": "wing"}, {"blue": [false]}, {"third": ["wing_001"]},
			{"blue": ["guard_000", "wing_001", "guard_003"]}, {"red": ["opposition_002", "opposition_002"]},
			{"blue": ["missing"]}, {"blue": ["guard_000"], "red": ["wing_001"]}]:
		check.call(world.advance_encounter("first", "draft", 1, Battle.DEPLOYMENT, choices) == "invalid_deployment"
				and world.campaign_hash() == before, "Reject selection atomically " + str(choices))
	check.call(world.advance_encounter("first", "draft", 0, Battle.DEPLOYMENT) == "stale_revision"
			and world.advance_encounter("missing", "draft", 1, Battle.DEPLOYMENT) == "unknown_encounter"
			and world.advance_encounter("first", "draft", 1, Battle.CANCELLED, SIDES) == "invalid_deployment"
			and before == world.campaign_hash(), "Reject stale, unknown and malformed transitions")
	var picks := {"blue": ["wing_001"]}
	check.call(world.advance_encounter("first", "draft", 1, Battle.DEPLOYMENT, picks) == "", "Retry valid selection")
	picks.blue.clear()
	var plan: Dictionary = world.encounter("first").deployment
	check.call(plan.blue.deployed == ["wing_001"] and plan.blue.reserves.size() == 5 and plan.red.deployed.size() == 2,
			"Manual deployment may hold slots open and cannot mutate through inputs")
	check.call(world.advance_encounter("first", "draft", 2, Battle.ACTIVE) == "duplicate_command",
			"Replay cannot activate a different phase")


static func _deployments(check: Callable) -> void:
	for cap in [1, 20, 40, 60, 100]:
		var world := _fixture(103)
		_reserve(world, "large", SIDES, cap)
		world.advance_encounter("large", "deploy", 1, Battle.DEPLOYMENT)
		var record := world.encounter("large")
		var ids := []
		for side in record.sides:
			var plan: Dictionary = record.deployment[side]
			check.call(plan.deployed.size() == cap, "Per-side cap %s on %s" % [cap, side])
			ids.append_array(plan.deployed + plan.reserves)
		ids.sort()
		var expected: Array = record.ships.keys()
		expected.sort()
		check.call(ids == expected, "Each ship represented once at cap %s" % cap)
	var small := _fixture(1)
	small.reserve_encounter("opening", "orbit", POINT, SIDES, 0, 0)
	small.advance_encounter("opening", "deploy", 1, Battle.DEPLOYMENT)
	var record := small.encounter("opening")
	check.call(record.cap == 20 and record.deployment.red.deployed.size() == 1
			and record.deployment.blue.reserves.is_empty(), "Cap never creates ships")


static func _replay(check: Callable) -> void:
	var a := _fixture()
	var b: World = Codec.decode(Codec.encode(a, "before").text).world
	var session := Session.new()
	session.activate("before", a)
	var seed := _fixture().draw_random("battles")
	_reserve(a)
	_reserve(b, "first", {"red": ["opposition"], "blue": ["guard", "wing"]})
	check.call(a.encounter("first").battle_seed == seed and a.campaign_hash() == b.campaign_hash(),
			"Pre-encounter save and reordered input produce identical seed and snapshot")
	check.call(Codec.encode(a, "during").error_code == "not_at_boundary"
			and session.start_fixture("replacement").error_code == "not_at_boundary"
			and session.campaign_hash() == a.campaign_hash(), "Cannot lose locks on save or campaign replacement")
	for world in [a, b]:
		world.advance_encounter("first", "deploy", 1, Battle.DEPLOYMENT)
	check.call(a.campaign_hash() == b.campaign_hash(), "Reordered automatic plans agree")
	a.advance_encounter("first", "stop", 2, Battle.CANCELLED)
	var restored: World = Codec.decode(Codec.encode(a, "after").text).world
	check.call(a.campaign_hash() == restored.campaign_hash() and _reserve(restored) == "duplicate_command"
			and restored.encounter_for("guard") == "", "Cancellation survives save without reopening old IDs")
	check.call(_reserve(restored, "next") == "" and _reserve(a, "next") == ""
			and a.campaign_hash() == restored.campaign_hash(), "Next encounter resumes battle RNG")


static func _contact(check: Callable) -> void:
	# Only the test adds an opposing fleet. The live Cinder signal is unresolved.
	var world := World.new()
	var data: Dictionary = Session.Starter.read_template().data
	Session.Starter._populate(world, data)
	_fleet(world, "test_patrol", data.hostile.id, 3)
	world.finish_setup(data, Session.Starter.Galaxy.starting_catalogue().registry)
	var session := Session.new()
	session.activate("contact", world)
	var groups := {"blue": ["player_fleet"], "red": ["test_patrol"]}
	var system: String = data.hostile.system_id
	check.call(world.reserve_encounter("detect", system, POINT, groups, 0, 0) == "fleet_unavailable",
			"Docked fleet cannot join a remote encounter")
	session.player_order("set_course", {"waypoints_mly": [Vector2i(7000, 13000)]}, 0, 0)
	session.advance_time(886)
	session.player_order("move_local", {"target_km": Vector2i(6000, 0)}, 1, 886)
	check.call(world.reserve_encounter("detect", system, Vector2i.ZERO, groups, 2, 886) == "fleet_unavailable",
			"Cannot claim a moving fleet")
	var event: Dictionary = session.advance_time(3).events[0]
	var position: Vector2i = session.player_map().local.position_km
	check.call(event.type == "local_encounter" and world.reserve_encounter("detect", system, POINT,
			groups, 2, 889) == "fleet_unavailable", "Wrong contact position refused")
	check.call(world.reserve_encounter("detect", system, position, groups, 2, 889) == ""
			and world.encounter("detect").ships[data.player.ship_id].hull_id == data.player.hull_id,
			"Reserve the stopped fleet at first contact")
	var installed: Dictionary = world.encounter("detect").ships[data.player.ship_id].installed
	check.call(installed == world.ship_fit(data.player.ship_id) and installed.size() == 6 and installed.is_read_only(),
			"Encounter captures the complete immutable Kestrel fit")
	var chart := JSON.stringify(session.player_map())
	check.call(not chart.contains("test_patrol") and not chart.contains("battle_seed")
			and not chart.contains("deployment"), "Private participant records stay out of projections")
	var before := world.campaign_hash()
	var orders := {"set_course": {"waypoints_mly": [Vector2i(7200, 13000)]},
			"move_local": {"target_km": Vector2i.ZERO}, "cancel_course": {}, "cancel_local": {},
			"dock": {"station_id": "orchard_port"}, "undock": {}, "approach_station": {"station_id": "orchard_port"}}
	for order in orders:
		check.call(session.player_order(order, orders[order], 3, 889).error_code == "participant_reserved",
				"Reserved fleet rejects " + order)
	var stock := {"id": "rescue", "fuel": 5, "supplies": 1}
	var receipt := {"id": "delivery", "actor_id": "player", "type": "resupply", "expected_revision": 3,
			"payload": {"fleet_id": "player_fleet", "expected_min": 889, "source_id": "rescue", "fuel": 1, "supplies": 0}}
	check.call(session.resupply("player", receipt, stock).error_code == "participant_reserved" and stock.fuel == 5,
			"Reservation also protects the supply ledger")
	check.call(world.submit(data.hostile.id, {"id": "probe", "actor_id": data.hostile.id, "type": "move_local",
			"expected_revision": 3, "payload": {"fleet_id": "player_fleet", "expected_min": 889,
			"target_km": Vector2i.ZERO}}).error_code == "not_controller", "Caller cannot probe a foreign lock")
	check.call(world.campaign_hash() == before, "Blocked navigation leaves the campaign unchanged")
	check.call(world.advance_encounter("detect", "cancel", 3, Battle.CANCELLED) == ""
			and session.player_order("move_local", {"target_km": Vector2i.ZERO}, 4, 889).accepted,
			"Cancelled contact permits travel again")
