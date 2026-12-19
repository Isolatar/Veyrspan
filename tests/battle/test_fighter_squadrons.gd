extends RefCounted

const Drill := preload("res://src/app/fleet_drill.gd")
const Base := preload("res://tests/battle/test_battle_flow.gd")
const Flow := Base.Flow
const CONFIG := {"carrier": "a", "supplies": 2, "wings": {"Tern": "attack"}, "weapon": "test:wing"}
const RECALL := {"kind": "recall"}
const AUTO := {"kind": "auto"}
const STRIKE := {"kind": "strike", "target_id": "b"}


static func run(check: Callable) -> void:
	_permissions(check)
	_guidance(check)
	_service(check)
	_departure(check)
	var normal := _exercise(check, 1)
	var fast := _exercise(check, 4)
	check.call(not normal.is_empty() and normal == fast, "Speed does not change fighter outcomes")


static func _start(f: Dictionary, config: Dictionary = CONFIG) -> String:
	var catalogue := Base.Fixtures._catalogue()
	catalogue.effects["test:wing"] = Drill.WING_BEAM.duplicate()
	catalogue.effects["test:wing"].damage_id = "test:azure"
	return f.sim.start(f.encounter, f.bodies, Base.ARENA, f.regions, catalogue, f.fits, {}, {}, config)


static func _send(sim: Flow, order: Dictionary) -> String:
	return Base._send(sim, "blue", "Tern", order, "squadron")


static func _advance(sim: Flow, count: int) -> Dictionary:
	sim.set_speed(1)
	var tick: int = sim.observe("blue").tick
	for i in count:
		if sim.advance(tick + i) != "":
			break
	return sim.observe("blue").fighters


static func _permissions(check: Callable) -> void:
	var f := Base._fixture()
	var sim: Flow = f.sim
	for pair in [["carrier", "c"], ["carrier", "missing"], ["supplies", -1], ["supplies", 1.2],
			["wings", {}], ["wings", {"A": "attack", "B": "guard", "C": "guard"}],
			["wings", {"a": "attack"}], ["wings", {"A": "unknown"}], ["weapon", "test:spark"]]:
		var config := CONFIG.duplicate()
		config[pair[0]] = pair[1]
		check.call(_start(f, config) == "invalid_carrier" and sim.observe("blue").is_empty(),
				"Reject invalid or reserve carrier configuration " + str(pair))
	check.call(_start(f) == "", "Start valid carrier after setup rejections")
	var opening := sim.observe("blue")
	check.call(opening.active_count == 1 and opening.cap == 1 and opening.participation.c == "reserve"
			and opening.fighters.airborne == 0 and opening.fighters.budget == 8, "Separate warship and fighter budgets")
	check.call(opening.fighters.is_read_only() and opening.fighters.wings.Tern.is_read_only()
			and not sim.observe("red").has("fighters") and sim.observe("unknown").is_empty(), "Private sealed flight deck")
	check.call(Base._send(sim, "red", "Tern", RECALL, "squadron") == "not_controller"
			and Base._send(sim, "blue", "unknown", AUTO, "squadron") == "not_controller", "Only the owning controller")
	for order in [STRIKE, {"kind": "escort", "target_id": "b"}, {"kind": "escort", "target_id": "c"},
			{"kind": "strike", "target_id": "a"}, {"kind": "strike", "target_id": 5}, {"kind": "steer"},
			{"kind": "auto", "supplies": 50}, {"kind": "patrol", "point_m": Vector2.INF},
			{"kind": "patrol", "point_m": Vector2(201, 0)}, {"kind": "recall", "point_m": Vector2.ZERO}]:
		check.call(_send(sim, order) != "" and sim.observe("blue") == opening, "Atomic rejection " + str(order))
	var request := Base._request(opening, "Tern", RECALL, "squadron")
	check.call(sim.submit("blue", request) == "" and sim.submit("blue", request) == "duplicate_order",
			"Squadron orders share the ship order revision")
	request.id = "other"
	check.call(sim.submit("blue", request) == "stale_revision" and sim.advance(0) == ""
			and sim.observe("blue").tick == 0, "Reject stale order during pause")
	request.expected_revision = 1
	var state := _advance(sim, 4)
	check.call(sim.submit("blue", request) == "stale_tick" and state.airborne == 0 and state.supplies == 2,
			"Preflight recall holds the squadron at no cost")


static func _guidance(check: Callable) -> void:
	var f := Base._fixture(1, false)
	var sim: Flow = f.sim
	f.bodies.b.velocity_mps = Vector2(0, 25)
	_start(f)
	sim.set_contacts("blue", 0, ["b"])
	var order := {"kind": "intercept", "target_id": "b"}
	check.call(_send(sim, order) == "", "Issue manual intercept")
	order.target_id = "changed"
	var row: Dictionary = _advance(sim, 1).wings.Tern
	check.call(row.kind == "intercept" and row.goal_m.y > sim.observe("blue").contacts.b.position_m.y,
			"Intercept leads a moving contact and keeps detached orders")
	check.call(_send(sim, STRIKE) == "" and _advance(sim, 1).wings.Tern.goal_m == sim.observe("blue").contacts.b.position_m,
			"Direct strike follows the observed contact")
	sim.set_contacts("blue", 2, [])
	row = _advance(sim, 1).wings.Tern
	check.call(row.kind == "recall" and row.reason == "target_lost" and row.goal_m == null,
			"Lost contact cancels direct guidance")
	check.call(_send(sim, {"kind": "escort", "target_id": "a"}) == ""
			and _advance(sim, 1).wings.Tern.kind == "escort", "Escort active friendly hull")
	var centre := Vector2(15, 0)
	check.call(_send(sim, {"kind": "patrol", "point_m": centre}) == ""
			and is_equal_approx(_advance(sim, 25).wings.Tern.goal_m.distance_to(centre), 40.0), "Orbit patrol anchor")
	check.call(_send(sim, RECALL) == "" and _advance(sim, 1).wings.Tern.phase == "returning",
			"Manual recall overrides patrol in flight")
	sim.set_contacts("blue", 30, ["b"])
	var held := _advance(sim, 160)
	check.call(held.airborne == 0 and held.wings.Tern.kind == "recall" and held.wings.Tern.shots == 0,
			"Carrier doctrine cannot relaunch a recalled squadron even after contact returns")
	check.call(_send(sim, AUTO) == "" and _advance(sim, 1).airborne == 4, "Release manual override explicitly")


static func _service(check: Callable) -> void:
	for balance in [2, 1]:
		var f := Base._fixture(1, false)
		var sim: Flow = f.sim
		var config := CONFIG.duplicate()
		config.supplies = balance
		_start(f, config)
		sim.set_contacts("blue", 0, ["b"])
		var air := _advance(sim, 112)
		var row: Dictionary = air.wings.Tern
		check.call(row.ammo == 0 and row.shots == 3 and row.phase == "returning" and row.reason == "depleted",
				"Exhausted squadron returns automatically")
		check.call(row.strength == 3 and row.losses == 1 and row.cost == 2 and air.supplies == balance,
				"Pending replacement and ammunition have no early charge")
		check.call(sim.observe("red").conditions.b.hull == 67, "Two full volleys and one reduced volley hit actual hull")
		check.call(_send(sim, RECALL) == "" and _advance(sim, 60).wings.Tern.phase == "servicing", "Hold after replenishment")
		air = _advance(sim, 140)
		row = air.wings.Tern
		if balance == 2:
			check.call(air.spent == 2 and air.supplies == 0 and row.replaced == 1 and row.losses == 1
					and row.strength == 4 and row.ammo == 3, "Charge both replacement and rearm once")
			check.call(row.phase == "ready" and _advance(sim, 100) == air, "Recall persists after service")
		else:
			check.call(row.phase == "grounded" and air.spent == 0 and air.supplies == 1
					and row.replaced == 0 and row.strength == 3 and row.ammo == 0, "No partial or free replacement")
			check.call(_send(sim, AUTO) == "insufficient_supplies" and _advance(sim, 100) == air,
					"Insufficient stores prevent relaunch and repeat charges")


static func _departure(check: Callable) -> void:
	var f := Base._fixture(1, false)
	var sim: Flow = f.sim
	f.bodies.a.position_m = Vector2(-170, 0)
	_start(f)
	_send(sim, {"kind": "patrol", "point_m": Vector2(100, 70)})
	_advance(sim, 58)
	check.call(Base._send(sim, "blue", "a", {"kind": "withdraw"}) == "", "Withdraw launched carrier")
	var air := _advance(sim, 1)
	check.call(air.wings.Tern.phase == "returning" and sim.result() == null and _send(sim, AUTO) == "carrier_unavailable",
			"Carrier at exit waits for wing and rejects relaunch")
	air = _advance(sim, 260)
	check.call(air.airborne == 0 and air.losses == 0 and air.wings.Tern.phase == "retreated"
			and sim.observe("blue").participation.a == "retreated", "Recover before retreat, no stranded craft")
	f = Base._fixture(1, false)
	sim = f.sim
	f.fits.a.hull = 1
	f.fits.b.mounts["front"] = Base.Fixtures._slot()
	check.call(_start(f) == "", "Start armed carrier-loss fixture")
	sim.set_contacts("red", 0, ["a"])
	Base._send(sim, "red", "b", {"kind": "focus_fire", "target_id": "a"})
	air = _advance(sim, 10)
	check.call(air.losses == 4 and air.airborne == 0 and air.wings.Tern.phase == "disabled"
			and sim.result() != null, "Losing the carrier accounts for every remaining craft exactly once")


static func _exercise(check: Callable, speed: int) -> Dictionary:
	var drill := Drill.new()
	check.call(drill.start(true) == "" and drill.observe().active_count == 5, "Start five-ship carrier exercise")
	drill.speed(speed)
	for i in 1600:
		if drill.advance() != "" or not drill.report().is_empty():
			break
	var report := drill.report()
	check.call(report.has("fighters") and report.is_read_only() and report.ships.size() == 5,
			"Attach exercise totals to the committed ship report")
	if not report.has("fighters"):
		return {}
	var air: Dictionary = report.fighters
	check.call(air.losses > 0 and air.spent > 0 and air.spent + air.supplies == Drill.CARRIER.supplies
			and air.wings.Kite.shots > 0 and air.wings.Lance.shots > 0, "Both doctrines share general supplies")
	for wing in air.wings.values():
		check.call(wing.strength == 4 + wing.replaced - wing.losses, "Conserve fighter complements")
	check.call(drill.advance() == "finished" and drill.report() == report, "Single final report")
	return report
