extends RefCounted

const World := preload("res://src/core/world_state.gd")
const Motion := preload("res://src/battle/tactical_motion.gd")
const ARENA := Rect2(-1000, -1000, 2000, 2000)
const BRAKES := {"a": {"brake": true}, "b": {"brake": true}}


static func run(check: Callable) -> void:
	var world := _fixture()
	var frozen := world.campaign_hash()
	var active := world.encounter("pass")
	_inputs(check, active)
	_thrust(check, active)
	_brakes(check, active)
	_steering(check, active)
	_avoidance(check, active)
	_contacts(check, active)
	check.call(world.campaign_hash() == frozen and world.encounter_for("spare") == "pass",
			"Isolated motion preserves campaign clock, RNG, snapshots and reserve locks")


static func _fixture() -> World:
	var world := World.new(42)
	world.create_territory("", "orbit")
	for id in ["a", "b"]:
		var actor := world.create_organisation(id + "_group")
		var fleet := world.create_fleet(actor, actor, id + "_fleet")
		world.assign_ship(world.create_ship(actor, id), fleet)
	world.assign_ship(world.create_ship("a_group", "spare"), "a_fleet")
	world.finish_setup()
	var sides := {"blue": ["a_fleet"], "red": ["b_fleet"]}
	world.reserve_encounter("pass", "orbit", Vector2i.ZERO, sides, 0, 0, 1)
	world.advance_encounter("pass", "plan", 1, "deployment")
	world.advance_encounter("pass", "begin", 2, "active")
	return world


static func _ship(x: float, speed: float, y: float = 0.0, mass: float = 1000.0) -> Dictionary:
	return {"position_m": Vector2(x, y), "velocity_mps": Vector2(speed, 0), "heading_rad": 0.0,
			"mass_kg": mass, "thrust_n": 20000.0, "max_accel_mps2": 40.0, "speed_cap_mps": 150.0,
			"turn_rate_rad_s": PI / 2, "radius_m": 5.0}


static func _inputs(check: Callable, active: Dictionary) -> void:
	var sim := Motion.new()
	var spawns := {"a": _ship(0, 0), "b": _ship(50, 0)}
	check.call(sim.step(0) == "not_started", "Require an encounter before motion")
	var pending := active.duplicate(true)
	pending.phase = "deployment"
	check.call(sim.start(pending, spawns, ARENA) == "invalid_encounter", "No motion during deployment")
	check.call(sim.start(active, spawns, Rect2()) == "invalid_arena", "Bounds must have area")
	check.call(sim.start(active, {"a": spawns.a}, ARENA) == "invalid_spawn", "Require both deployed ships")
	spawns.spare = _ship(-50, 0)
	check.call(sim.start(active, spawns, ARENA) == "unexpected_spawn", "Reserve cannot join motion")
	spawns.erase("spare")
	for pair in [["mass_kg", 0], ["mass_kg", NAN], ["thrust_n", INF], ["thrust_n", -1],
			["max_accel_mps2", 0], ["speed_cap_mps", "1"], ["radius_m", 0.0], ["turn_rate_rad_s", false],
			["position_m", Vector2(996, 0)], ["position_m", Vector2(INF, 0)], ["heading_rad", NAN],
			["velocity_mps", Vector2(151, 0)], ["velocity_mps", Vector2(0, -INF)], ["extra", 1]]:
		var broken := spawns.duplicate(true)
		broken.b[pair[0]] = pair[1]
		check.call(sim.start(active, broken, ARENA) == "invalid_spawn", "Reject spawn field " + pair[0])
	check.call(sim.start(active, {"a": _ship(0, 0), "b": _ship(9, 0)}, ARENA) == "overlap",
			"Cannot spawn overlapping discs")
	check.call(sim.start(active, spawns, ARENA) == "" and sim.start(active, spawns, ARENA) == "already_started",
			"Start once after rejected attempts")
	spawns.a.position_m = Vector2.ONE
	var before := sim.snapshot()
	check.call(before.is_read_only() and before.ships.is_read_only() and before.ships.a.is_read_only()
			and before.ships.a.position_m == Vector2.ZERO and before.ships.size() == 2, "Detached motion frame")
	for bad in [null, {"thrust_n": 100}, {"thrust_n": Vector2(INF, 1)}, {"brake": 1}, {"heading_rad": NAN},
			{"brake": true, "thrust_n": Vector2.RIGHT}, {"position_m": Vector2.ONE}, {"velocity_mps": Vector2.ONE}]:
		check.call(sim.step(0, {"a": {"thrust_n": Vector2(100, 0)}, "b": bad}) == "invalid_request"
				and sim.snapshot() == before, "Atomic rejection of invalid input " + str(bad))
	check.call(sim.step(0, {"spare": {}}) == "invalid_request" and sim.snapshot() == before, "No reserve input")
	check.call(sim.step(1) == "stale_tick" and sim.step(0) == "" and sim.step(0) == "stale_tick"
			and sim.snapshot().tick == 1 and before.tick == 0, "No skipped or duplicated physics tick")


static func _thrust(check: Callable, active: Dictionary) -> void:
	var sim := Motion.new()
	var other := _ship(0, 0, 500)
	other.max_accel_mps2 = 8.0
	sim.start(active, {"a": _ship(0, 0), "b": other}, ARENA)
	var requests := {"a": {"thrust_n": Vector2(60000, 80000)}, "b": {"thrust_n": Vector2(20000, 0)}}
	for tick in 60:
		sim.step(tick, requests)
	var first: Dictionary = sim.snapshot().ships
	check.call(first.a.velocity_mps.distance_to(Vector2(12, 16)) < 0.001, "Clamp total force, preserve direction")
	check.call(first.a.position_m.distance_to(Vector2(6.1, 8.133333)) < 0.001, "Integrate using updated velocity")
	check.call(absf(first.b.velocity_mps.x - 8.0) < 0.001, "Acceleration ceiling overrides larger engine thrust")
	for tick in range(60, 120):
		sim.step(tick)
	var coast: Dictionary = sim.snapshot().ships
	check.call(first.a.velocity_mps == coast.a.velocity_mps
			and coast.a.position_m.distance_to(first.a.position_m + first.a.velocity_mps) < 0.001,
			"Coasting preserves momentum")
	var limited := Motion.new()
	var ship := _ship(0, 0)
	ship.speed_cap_mps = 6.0
	limited.start(active, {"a": ship, "b": _ship(500, 0)}, ARENA)
	for tick in 120:
		limited.step(tick, {"a": {"thrust_n": Vector2(3000, 4000)}})
		if tick == 59:
			check.call(limited.snapshot().ships.a.velocity_mps.distance_to(Vector2(3, 4)) < 0.001,
					"Below maximum apply requested force divided by mass")
	check.call(limited.snapshot().ships.a.velocity_mps.distance_to(Vector2(3.6, 4.8)) < 0.001,
			"Limit speed by magnitude, not per axis")


static func _brakes(check: Callable, active: Dictionary) -> void:
	var sim := Motion.new()
	sim.start(active, {"a": _ship(0, 60), "b": _ship(0, 60, 300, 2000)}, ARENA)
	var monotone := true
	var previous: Dictionary = sim.snapshot().ships
	for tick in 420:
		sim.step(tick, BRAKES)
		var frame: Dictionary = sim.snapshot().ships
		for id in ["a", "b"]:
			var speed: float = frame[id].velocity_mps.x
			monotone = monotone and speed >= 0 and speed <= previous[id].velocity_mps.x
		if tick == 179:
			check.call(frame.a.velocity_mps == Vector2.ZERO and absf(frame.b.velocity_mps.x - 30.0) < 0.001,
					"At three seconds the heavier ship still carries half speed")
		if tick == 359:
			check.call(frame.b.velocity_mps == Vector2.ZERO, "Heavier ship stops at six seconds")
		previous = frame
	check.call(monotone, "Explicit braking never accelerates or reverses")
	# For N integral ticks, the semi-implicit sum is v0 * (N - 1) / (2 * Hz).
	for id in ["a", "b"]:
		var expected := 89.5 if id == "a" else 179.5
		check.call(absf(previous[id].position_m.x - expected) < 0.01, "Braking distance within 1 cm for " + id)
		check.call(previous[id].velocity_mps == Vector2.ZERO, "At rest after sustained braking for " + id)


static func _steering(check: Callable, active: Dictionary) -> void:
	var sim := Motion.new()
	var b := _ship(0, 0, 400)
	b.heading_rad = deg_to_rad(179.0)
	sim.start(active, {"a": _ship(0, 10), "b": b}, ARENA)
	var request := {"a": {"heading_rad": PI / 2}, "b": {"heading_rad": deg_to_rad(-179.0)}}
	var previous := 0.0
	var bounded := true
	for tick in 90:
		sim.step(tick, request)
		var frame: Dictionary = sim.snapshot().ships
		bounded = bounded and absf(angle_difference(previous, frame.a.heading_rad)) <= PI / 120 + 0.00001
		previous = frame.a.heading_rad
		if tick == 0:
			check.call(absf(previous - PI / 120) < 0.00001, "Turn limited to 1.5 degrees on first tick")
			check.call(absf(frame.b.heading_rad - deg_to_rad(-179.5)) < 0.00001, "Shortest arc across angle wrap")
		if tick == 59:
			check.call(absf(previous - PI / 2) < 0.00001, "Reach target in one second")
	check.call(bounded and absf(previous - PI / 2) < 0.00001, "Turn cap and no overshoot")
	check.call(sim.snapshot().ships.a.velocity_mps == Vector2(10, 0), "Facing is independent of drift")


static func _avoidance(check: Callable, active: Dictionary) -> void:
	for crossing in [false, true]:
		var sim := Motion.new()
		var other := _ship(160, -40)
		if crossing:
			other.position_m = Vector2(0, -160)
			other.velocity_mps = Vector2(0, 40)
		var a := _ship(-160, 40)
		sim.start(active, {"a": a, "b": other}, ARENA)
		var replay := Motion.new()
		replay.start(active, {"b": other, "a": a}, ARENA)
		var previous: Dictionary = sim.snapshot().ships
		var clearance := INF
		var assisted := false
		var bounded := true
		for tick in 420:
			sim.step(tick)
			replay.step(tick)
			var frame: Dictionary = sim.snapshot().ships
			clearance = minf(clearance, frame.a.position_m.distance_to(frame.b.position_m) - 10)
			assisted = assisted or frame.a.intervention == "avoid"
			for id in frame:
				var delta: Vector2 = frame[id].position_m - previous[id].position_m
				bounded = (bounded and delta.distance_to(frame[id].velocity_mps / 60.0) < 0.0001
						and frame[id].velocity_mps.distance_to(previous[id].velocity_mps) <= 20.0 / 60 + 0.0001)
			previous = frame
		check.call(assisted and clearance > 2.0, "Predictive separation with clearance")
		check.call(previous.a.position_m.x > 0 and previous.a.intervention.is_empty(), "Pass and release assistance")
		check.call(bounded, "No position jumps or extra acceleration during avoidance")
		check.call(sim.snapshot() == replay.snapshot(), "Independent of spawn dictionary order")
	var sparse := {}
	for index in 100:
		sparse[str(index)] = _ship(index * 3000, 0)
	check.call(Motion.Separation.neighbours(sparse).is_empty(), "Distant cells emit no candidate pairs")


static func _contacts(check: Callable, active: Dictionary) -> void:
	var sim := Motion.new()
	sim.start(active, {"a": _ship(850, 60), "b": _ship(-850, -60)}, ARENA)
	var braked := false
	var inside := true
	for tick in 420:
		sim.step(tick)
		for state in sim.snapshot().ships.values():
			braked = braked or state.intervention == "boundary"
			inside = inside and absf(state.position_m.x) <= 995 and state.intervention != "contact"
	check.call(braked and inside and sim.snapshot().ships.a.velocity_mps == Vector2.ZERO,
			"Brake before the arena edge with radius included")
	var fast := Motion.new()
	var a := _ship(-10, 2000)
	var b := _ship(10, -2000)
	a.speed_cap_mps = 2000
	b.speed_cap_mps = 2000
	fast.start(active, {"a": a, "b": b}, ARENA)
	fast.step(0)
	var hit: Dictionary = fast.snapshot().ships
	check.call(hit.a.intervention == "contact" and hit.b.intervention == "contact"
			and hit.a.velocity_mps == Vector2.ZERO and hit.b.velocity_mps == Vector2.ZERO,
			"Unavoidable high-speed pass stops both bodies")
	check.call(absf(hit.a.position_m.x + 5) < 0.01 and absf(hit.b.position_m.x - 5) < 0.01,
			"Swept contact stops at first touch without tunnelling")
	var wall := Motion.new()
	wall.start(active, {"a": _ship(994, 150), "b": _ship(-500, 0)}, ARENA)
	wall.step(0)
	var stopped: Dictionary = wall.snapshot().ships.a
	check.call(stopped.position_m == Vector2(995, 0) and stopped.velocity_mps == Vector2.ZERO
			and stopped.intervention == "contact", "Unavoidable edge contact stops at the inset boundary")
