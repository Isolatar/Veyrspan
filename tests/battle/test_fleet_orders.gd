extends RefCounted

const World := preload("res://src/core/world_state.gd")
const Orders := preload("res://src/battle/fleet_orders.gd")
const ARENA := Rect2(-1000, -1000, 2000, 2000)
const GROUPS := {"wing": ["b", "a"]}
const HOLD := {"kind": "hold"}
const CLEAR := {"kind": "clear"}


static func run(check: Callable) -> void:
	var world := _world(["a", "b", "c"], ["d", "e"])
	var before := world.campaign_hash()
	var battle := world.encounter("trial")
	_setup(check, battle)
	_hierarchy(check, battle)
	_rejected(check, battle)
	_visibility(check, battle)
	_guidance(check, battle)
	_tracking(check)
	_crossing(check)
	_formation(check)
	check.call(world.campaign_hash() == before and world.encounter_for("spare") == "trial",
			"Orders preserve campaign records and reserve locks")


static func _world(blue: Array, red: Array) -> World:
	var world := World.new(42)
	world.create_territory("", "orbit")
	world.create_character("alpha")
	world.create_organisation("beta")
	world.create_fleet("alpha", "alpha", "blue")
	world.create_fleet("beta", "beta", "red")
	for id in blue:
		world.assign_ship(world.create_ship("beta" if id == "a" else "alpha", id), "blue")
	world.assign_ship(world.create_ship("alpha", "spare"), "blue")
	for id in red:
		world.assign_ship(world.create_ship("beta", id), "red")
	world.finish_setup()
	var groups := {"one": ["blue"], "two": ["red"]}
	world.reserve_encounter("trial", "orbit", Vector2i.ZERO, groups, 0, 0, blue.size())
	world.advance_encounter("trial", "plan", 1, "deployment")
	world.advance_encounter("trial", "begin", 2, "active")
	return world


static func _ship(x: float, y: float) -> Dictionary:
	return {"position_m": Vector2(x, y), "velocity_mps": Vector2.ZERO, "heading_rad": 0.0,
			"mass_kg": 1000.0, "thrust_n": 20000.0, "max_accel_mps2": 40.0,
			"speed_cap_mps": 65.0, "turn_rate_rad_s": PI / 2, "radius_m": 5.0}


static func _spawns() -> Dictionary:
	return {"a": _ship(-160, 0), "b": _ship(-160, 60), "c": _ship(-160, 150),
			"d": _ship(160, -40), "e": _ship(160, 40)}


static func _request(id: String, scope: String, subject: String, order: Dictionary, revision: int,
		tick: int = 0) -> Dictionary:
	return {"id": id, "expected_tick": tick, "expected_revision": revision,
			"scope": scope, "subject_id": subject, "order": order}


static func _move(x: float, y: float = 0) -> Dictionary:
	return {"kind": "move", "point_m": Vector2(x, y)}


static func _setup(check: Callable, battle: Dictionary) -> void:
	var sim := Orders.new()
	check.call(sim.step(0) == "not_started" and sim.observe("alpha").is_empty(), "Require a running encounter")
	for invalid in [{"left": []}, {"left": ["a", "d"]}, {"left": ["a", "spare"]},
			{"left": ["a"], "right": ["a"]}, {"left": [2]}, {"": ["a"]}]:
		check.call(sim.start(battle, _spawns(), ARENA, invalid) == "invalid_group", "Reject group " + str(invalid))
	for policy in [{"range_m": -1}, {"stance": "pilot"}, {"priority": "secret"}, {"tolerance_m": NAN},
			{"thrust_n": 10}, {"range_m": INF}]:
		check.call(sim.start(battle, _spawns(), ARENA, GROUPS, {"blue": policy}) == "invalid_doctrine",
				"Reject doctrine " + str(policy))
	check.call(sim.start(battle, _spawns(), ARENA, GROUPS, {"missing": {}}) == "invalid_doctrine",
			"Doctrine requires a deployed fleet")
	check.call(sim.start(battle, _spawns(), ARENA, GROUPS) == "" and sim.start(battle, {}, ARENA) == "already_started",
			"Initialize once after setup failures")
	var view := sim.observe("alpha")
	check.call(view.is_read_only() and view.ships.is_read_only() and view.ships.a.is_read_only()
			and view.ships.a.last_interruption.is_read_only(), "Observer output recursively frozen")
	check.call(view.ships.keys() == ["a", "b", "c"] and sim.observe("beta").ships.keys() == ["d", "e"]
			and sim.observe("unknown").is_empty(), "Only controlled active ships appear")


static func _hierarchy(check: Callable, battle: Dictionary) -> void:
	var sim := Orders.new()
	var groups := GROUPS.duplicate(true)
	sim.start(battle, _spawns(), ARENA, groups)
	groups.wing.clear()
	var initial := sim.observe("alpha")
	check.call(initial.ships.a.source == "doctrine" and initial.ships.a.kind == "hold", "Default doctrine")
	var order := _move(100, 70)
	check.call(sim.submit("alpha", _request("f", "fleet", "blue", order, 0)) == "", "Fleet accepts move")
	order.point_m = Vector2.ZERO
	var moved: Dictionary = sim.observe("alpha").ships
	check.call(moved.a.goal_m == Vector2(100, 0) and moved.c.goal_m == Vector2(100, 150),
			"Move preserves the formation around its centroid and detaches inputs")
	sim.submit("alpha", _request("g", "group", "wing", HOLD, 1))
	sim.submit("alpha", _request("s", "ship", "a", _move(40), 2))
	check.call(sim.submit("alpha", _request("new", "fleet", "blue", _move(80, 70), 3)) == "",
			"Replace the underlying fleet order")
	var rows: Dictionary = sim.observe("alpha").ships
	check.call(rows.a.order_id == "s" and rows.b.order_id == "g" and rows.c.order_id == "new",
			"Individual overrides group, group overrides fleet")
	check.call(sim.submit("alpha", _request("g2", "group", "wing", _move(0, 30), 4)) == ""
			and sim.observe("alpha").ships.a.order_id == "s", "Group update preserves individual override")
	sim.submit("alpha", _request("release", "ship", "a", CLEAR, 5))
	check.call(sim.observe("alpha").ships.a.order_id == "g2", "Release exposes latest group intent")
	sim.submit("alpha", _request("release2", "group", "wing", CLEAR, 6))
	check.call(sim.observe("alpha").ships.b.order_id == "new", "Group release exposes new fleet intent")
	sim.submit("alpha", _request("release3", "fleet", "blue", CLEAR, 7))
	check.call(sim.observe("alpha").ships.c.source == "doctrine" and initial.revision == 0, "Return to doctrine")
	check.call(sim.submit("beta", _request("f", "fleet", "red", HOLD, 0)) == ""
			and sim.observe("alpha").revision == 8, "Controller-local order IDs and revisions")


static func _rejected(check: Callable, battle: Dictionary) -> void:
	var sim := Orders.new()
	sim.start(battle, _spawns(), ARENA, GROUPS)
	var before := sim.observe("alpha")
	for bad in [null, {}, _request("x", "pilot", "a", HOLD, 0), _request(" ", "ship", "a", HOLD, 0)]:
		check.call(sim.submit("alpha", bad) == "invalid_request", "Reject malformed request")
	for bad in [{"kind": "steer"}, {"kind": "move", "point_m": Vector2.ZERO, "thrust_n": Vector2.RIGHT},
			{"kind": "hold", "heading_rad": 0}, {"kind": "engage", "velocity_mps": Vector2.ONE},
			{"kind": "clear", "actor": "beta"}, {"kind": "hold", "brake": true}]:
		check.call(sim.submit("alpha", _request("x", "ship", "a", bad, 0)) == "invalid_order",
				"Reject piloting and extra fields " + str(bad))
	for id in ["a", "spare", "missing"]:
		check.call(sim.submit("beta", _request("x", "ship", id, HOLD, 0)) == "not_controller",
				"Ownership does not give operational command over " + id)
	check.call(sim.submit("beta", _request("x", "group", "wing", HOLD, 0)) == "not_controller"
			and sim.submit("beta", _request("x", "fleet", "blue", HOLD, 0)) == "not_controller",
			"Group and fleet authority checks")
	check.call(sim.submit("alpha", _request("x", "fleet", "blue", _move(0, 950), 0)) == "invalid_destination",
			"Out-of-bounds trailing member rejects entire formation")
	check.call(sim.submit("alpha", _request("x", "ship", "a", _move(NAN), 0)) == "invalid_destination",
			"Reject non-finite goals")
	check.call(sim.submit("alpha", _request("x", "ship", "a", HOLD, 2)) == "stale_revision"
			and sim.submit("alpha", _request("x", "ship", "a", HOLD, 0, 5)) == "stale_tick"
			and sim.step(1) == "stale_tick", "Reject stale revisions and ticks")
	check.call(sim.observe("alpha") == before, "Rejections leave all intents and motion unchanged")
	var typed: Dictionary[String, String] = {"kind": "hold"}
	var retry := _request("x", "ship", "a", typed, 0)
	check.call(sim.submit("alpha", retry) == "" and sim.submit("alpha", retry) == "duplicate_order",
			"Rejected IDs are reusable and accepted IDs cannot replay")


static func _visibility(check: Callable, battle: Dictionary) -> void:
	var sim := Orders.new()
	var spawns := _spawns()
	spawns.d.velocity_mps = Vector2(10, 0)
	var policies := {"blue": {"stance": "engage", "priority": "slowest", "range_m": 60}}
	sim.start(battle, spawns, ARENA, GROUPS, policies)
	policies.blue.priority = "nearest"
	check.call(sim.observe("alpha").ships.a.reason == "no_visible_target", "No automatic hidden contacts")
	var focus := {"kind": "focus_fire", "target_id": "d"}
	check.call(sim.submit("alpha", _request("f", "ship", "a", focus, 0)) == "unknown_target",
			"Cannot focus hidden ship")
	check.call(sim.set_contacts("alpha", 0, ["e", "d"]) == "" and sim.observe("alpha").ships.a.target_id == "e",
			"Doctrine selects slowest observed opponent")
	check.call(sim.submit("alpha", _request("f", "ship", "a", focus, 0)) == ""
			and sim.observe("alpha").ships.a.target_id == "d", "Specific focus wins over doctrine")
	for bad in [["d", "spare"], ["e", "e"], [1]]:
		check.call(sim.set_contacts("alpha", 0, bad) == "invalid_contact"
				and sim.observe("alpha").ships.a.target_id == "d", "Reject bad contact set atomically")
	for invalid in [{"kind": "attack", "target_id": "b"}, {"kind": "escort", "target_id": "e"},
			{"kind": "screen", "target_id": "a"}]:
		check.call(sim.submit("alpha", _request("bad", "ship", "a", invalid, 1)) == "invalid_target",
				"Validate target allegiance and self-reference")
	sim.step(0)
	check.call(sim.set_contacts("alpha", 0, []) == "stale_tick", "Reject stale observation")
	sim.set_contacts("alpha", 1, ["e"])
	var lost: Dictionary = sim.observe("alpha").ships.a
	check.call(lost.state == "blocked" and lost.reason == "contact_lost" and lost.target_id == ""
			and lost.goal_m == null and lost.desired_heading_rad == null, "Clear the invisible target and cached guidance immediately")
	sim.step(1)
	check.call(sim.observe("alpha").ships.a.velocity_mps.length() < 0.001, "Brake on lost focus")
	sim.set_contacts("alpha", 2, ["d"])
	check.call(sim.observe("alpha").ships.a.target_id == "d" and sim.observe("alpha").ships.a.order_id == "f",
			"Reacquire without losing the explicit order")
	var tie := Orders.new()
	tie.start(battle, _spawns(), ARENA, GROUPS, {"blue": {"stance": "engage"}})
	tie.set_contacts("alpha", 0, ["e", "d"])
	check.call(tie.observe("alpha").ships.a.target_id == "d" and tie.observe("alpha").ships.b.target_id == "e",
			"Nearest visible target with stable ID tie-break")


static func _guidance(check: Callable, battle: Dictionary) -> void:
	var sim := Orders.new()
	var spawns := _spawns()
	spawns.d.velocity_mps = Vector2(0, 20)
	sim.start(battle, spawns, ARENA, GROUPS)
	sim.set_contacts("alpha", 0, ["d"])
	var revision := 0
	for kind in ["escort", "screen", "flank", "intercept", "attack", "maintain_range"]:
		var friendly: bool = kind in ["escort", "screen"]
		var order := {"kind": kind, "target_id": "b" if friendly else "d"}
		if kind == "maintain_range":
			order.range_m = -1
			check.call(sim.submit("alpha", _request(kind, "ship", "a", order, revision)) == "invalid_range",
					"Reject negative range")
			order.range_m = 125.0
		check.call(sim.submit("alpha", _request(kind, "ship", "a", order, revision)) == "", "Accept " + kind)
		var goal: Vector2 = sim.observe("alpha").ships.a.goal_m
		match kind:
			"escort": check.call(goal == Vector2(-240, 60), "Escort trails ally")
			"screen": check.call(goal.x > -160 and goal.y < 60, "Screen lies toward observed opponent")
			"flank": check.call(goal == Vector2(160, -120), "Flank uses target facing")
			"intercept": check.call(goal.y > 0, "Intercept leads moving contact")
			"attack": check.call(absf(goal.distance_to(spawns.d.position_m) - 80) < 0.01, "Respect preferred range")
			"maintain_range": check.call(absf(goal.distance_to(spawns.d.position_m) - 125) < 0.01,
					"Explicit range overrides doctrine")
		revision += 1
	var withdraw := {"kind": "withdraw", "point_m": Vector2(-400, 0)}
	check.call(sim.submit("alpha", _request("back", "ship", "a", withdraw, revision)) == ""
			and sim.step(0) == "" and sim.observe("alpha").ships.a.velocity_mps.x < 0, "Withdraw is movement only")


static func _tracking(check: Callable) -> void:
	var sim := Orders.new()
	var world := _world(["a", "b"], ["d"])
	sim.start(world.encounter("trial"), {"a": _ship(-240, 0), "b": _ship(-160, 0), "d": _ship(400, 0)}, ARENA)
	sim.submit("alpha", _request("follow", "ship", "a", {"kind": "escort", "target_id": "b"}, 0))
	sim.submit("alpha", _request("lead", "ship", "b", _move(80), 1))
	for tick in 720:
		sim.step(tick)
		if tick == 210:
			var flight: Dictionary = sim.observe("alpha").ships
			check.call(flight.a.velocity_mps.x > 30 and flight.a.goal_m.x > -160,
					"Escort recomputes its slot behind a moving ally")
	var settled: Dictionary = sim.observe("alpha").ships
	check.call(absf(settled.b.position_m.distance_to(settled.a.position_m) - 80) <= 1.1
			and settled.a.velocity_mps == Vector2.ZERO, "Escort brakes when the leader stops")
	sim.set_contacts("alpha", 720, ["d"])
	var order := {"kind": "maintain_range", "target_id": "d", "range_m": 100}
	sim.submit("alpha", _request("range", "ship", "b", order, 2, 720))
	for tick in range(720, 1440):
		sim.step(tick)
	var at_range: Dictionary = sim.observe("alpha").ships.b
	check.call(absf(at_range.position_m.x - 300) <= 1 and at_range.velocity_mps == Vector2.ZERO,
			"Explicit range settles and stays at rest")
	sim.set_contacts("alpha", 1440, [])
	check.call(sim.observe("alpha").ships.b.reason == "contact_lost", "Station keeping needs a live contact")


static func _crossing(check: Callable) -> void:
	var world := _world(["a"], ["d"])
	var sim := Orders.new()
	sim.start(world.encounter("trial"), {"a": _ship(-160, 0), "d": _ship(160, 0)}, ARENA)
	sim.submit("alpha", _request("east", "ship", "a", _move(160), 0))
	sim.submit("beta", _request("west", "fleet", "red", _move(-160), 0))
	var interrupted := false
	var gap := INF
	var preserved := true
	for tick in 600:
		sim.step(tick)
		var a: Dictionary = sim.observe("alpha").ships.a
		var d: Dictionary = sim.observe("beta").ships.d
		gap = minf(gap, a.position_m.distance_to(d.position_m) - 10)
		interrupted = interrupted or (a.state == "interrupted" and a.reason == "avoid")
		preserved = preserved and a.order_id == "east" and d.order_id == "west"
	var arrival: Dictionary = sim.observe("alpha").ships.a
	check.call(interrupted and preserved, "Visible avoidance keeps both underlying orders")
	check.call(gap > 2, "Automated pass maintains hull clearance")
	check.call(arrival.last_interruption.reason == "avoid" and arrival.last_interruption.resumed_tick >
			arrival.last_interruption.tick and arrival.state == "active", "Show reason and resumption after short event")
	check.call(arrival.position_m.distance_to(Vector2(160, 0)) < 1 and arrival.velocity_mps == Vector2.ZERO,
			"AI resumes, brakes and settles at original destination")


static func _formation(check: Callable) -> void:
	var blue := []
	var red := []
	var spawns := {}
	for i in 10:
		blue.append("a%d" % i)
		red.append("b%d" % i)
		spawns[blue.back()] = _ship(-160, i * 35 - 157.5)
		spawns[red.back()] = _ship(500, i * 35 - 157.5)
	var battle := _world(blue, red).encounter("trial")
	var frames := []
	for reverse in [false, true]:
		var sim := Orders.new()
		var wing := blue.slice(0, 4)
		if reverse:
			wing.reverse()
		sim.start(battle, spawns, ARENA, {"wing": wing})
		sim.submit("alpha", _request("advance", "fleet", "blue", _move(0), 0))
		sim.submit("alpha", _request("lead", "group", "wing", _move(80, -105), 1))
		sim.submit("alpha", _request("stay", "ship", "a0", HOLD, 2))
		for tick in 540:
			sim.step(tick)
		frames.append(sim.observe("alpha"))
	check.call(frames[0] == frames[1], "Twenty-ship replay ignores group input order")
	var ships: Dictionary = frames[0].ships
	check.call(ships.size() == 10 and ships.a0.position_m == spawns.a0.position_m, "Individual hold remains fixed")
	check.call(absf(ships.a1.position_m.x - 80) <= 1 and absf(ships.a4.position_m.x) <= 1,
			"Group and fleet move independently in one simulation")
