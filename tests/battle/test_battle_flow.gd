extends RefCounted

const Flow := preload("res://src/battle/battle_flow.gd")
const Fixtures := preload("res://tests/battle/test_tactical_combat.gd")
const World := Fixtures.World
const ARENA := Rect2(-200, -120, 400, 240)
const REGIONS := {"one": Rect2(-200, -120, 60, 240), "two": Rect2(140, -120, 60, 240)}
const EXIT := {"kind": "withdraw", "point_m": Vector2(-170, 0)}
const ENTER := {"kind": "reinforce"}
const RELEASE := {"kind": "stand_down"}


static func run(check: Callable) -> void:
	_setup(check)
	_clocks(check)
	_exit(check)
	_reserves(check)
	_alliance(check)
	_group_exit(check)
	_multi_side(check)
	_endings(check)


static func _fixture(cap: int = 1, extra: bool = true, ally: bool = false,
		selection: Dictionary = {"one": ["a"]}) -> Dictionary:
	var world := World.new(42)
	world.create_territory("", "orbit")
	var actors := {"a": "blue", "b": "red"}
	var sides := {"one": ["blue_fleet"], "two": ["red_fleet"]}
	if extra:
		actors["c"] = "blue"
	if ally:
		actors["d"] = "green"
		sides.one.append("green_fleet")
	var bodies := Fixtures._spawns()
	var fits := {"a": Fixtures._fit(), "b": Fixtures._fit()}
	for id in actors:
		var actor: String = actors[id]
		if id != "c":
			world.create_organisation(actor)
			world.create_fleet(actor, actor, actor + "_fleet")
		world.assign_ship(world.create_ship(actor, id), actor + "_fleet")
		if id in ["c", "d"]:
			bodies[id] = Fixtures._body(-170, 45 if id == "c" else -45)
			fits[id] = Fixtures._fit()
	world.finish_setup()
	world.reserve_encounter("trial", "orbit", Vector2i.ZERO, sides, 0, 0, cap)
	world.advance_encounter("trial", "plan", 1, "deployment", selection)
	world.advance_encounter("trial", "begin", 2, "active")
	return {"world": world, "bodies": bodies, "fits": fits, "regions": REGIONS.duplicate(),
			"encounter": world.encounter("trial"), "sim": Flow.new()}


static func _start(f: Dictionary) -> String:
	return f.sim.start(f.encounter, f.bodies, ARENA, f.regions, Fixtures._catalogue(), f.fits)


static func _request(view: Dictionary, id: String, order: Dictionary, scope: String = "ship") -> Dictionary:
	return {"id": "cmd_%d" % view.revision, "expected_tick": view.tick, "expected_revision": view.revision,
			"scope": scope, "subject_id": id, "order": order}


static func _send(sim: Flow, actor: String, id: String, order: Dictionary,
		scope: String = "ship", confirmed: bool = false) -> String:
	return sim.submit(actor, _request(sim.observe(actor), id, order, scope), confirmed)


static func _setup(check: Callable) -> void:
	var f := _fixture()
	var sim: Flow = f.sim
	check.call(sim.observe("blue").is_empty() and sim.advance(0) == "not_started"
			and sim.set_speed(1) == "not_started", "No commands before setup")
	for region in [null, Rect2(), Rect2(-210, 0, 30, 50), Rect2(-100, 0, 20, 20), REGIONS.two]:
		f.regions.one = region
		check.call(_start(f) == "invalid_region", "Reject missing, invalid or overlapping edge region")
	f.regions.one = REGIONS.one
	f.bodies.c.position_m = Vector2(-142, 0)
	check.call(_start(f) == "invalid_berth", "Entire reserve disc must fit its own region")
	f.bodies.c.position_m = Vector2(-175, 0)
	f.fits.c.hull = -1
	check.call(_start(f) == "invalid_fit", "Validate reserve fits before starting")
	f.fits.c.hull = 100
	f.encounter = f.encounter.duplicate(true)
	f.encounter.deployment.one.reserves.append("c")
	check.call(_start(f) == "invalid_deployment", "Reject duplicate reserves")
	f.encounter = f.world.encounter("trial")
	check.call(_start(f) == "" and _start(f) == "already_started", "Atomic retry and no restart")
	var view := sim.observe("blue")
	check.call(view.participation == {"a": "active", "c": "reserve"} and view.cap == 1
			and view.active_count == 1 and view.ships.keys() == ["a"] and view.participation.is_read_only()
			and view.is_read_only(), "Active and reserve counts are distinct and immutable")
	check.call(sim.observe("other").is_empty() and not view.conditions.has("b")
			and not sim.observe("red").participation.has("c"), "No opposing roster or reserve details")
	check.call(sim.set_contacts("red", 0, ["c"]) == "invalid_contact", "No reserve contacts")
	check.call(sim.submit("blue", null) == "invalid_request" and sim.submit("other", {}) == "invalid_controller",
			"Reject invalid commands and callers")


static func _clocks(check: Callable) -> void:
	var f := _fixture()
	_start(f)
	var sim: Flow = f.sim
	var before := sim.observe("blue")
	check.call(sim.advance(0) == "" and sim.observe("blue") == before, "Battle starts paused")
	check.call(sim.set_speed(3) == "invalid_speed" and sim.set_speed(-1) == "invalid_speed"
			and sim.observe("blue") == before, "No invalid speeds")
	check.call(_send(sim, "blue", "a", EXIT) == "" and sim.observe("blue").tick == 0,
			"Orders accepted while paused")
	check.call(sim.set_speed(4) == "" and sim.advance(0) == "" and sim.observe("blue").tick == 4,
			"Four fixed steps per interval")
	check.call(sim.advance(0) == "stale_tick" and sim.observe("blue").tick == 4, "Reject duplicate interval")
	sim.set_speed(0)
	var paused := sim.observe("blue")
	check.call(sim.advance(4) == "" and sim.observe("blue") == paused, "Mid-battle pause is lossless")
	sim.set_speed(2)
	sim.advance(4)
	var regular := _fixture()
	_start(regular)
	_send(regular.sim, "blue", "a", EXIT)
	regular.sim.set_speed(1)
	for tick in 6:
		regular.sim.advance(tick)
	check.call(sim.observe("blue").tick == 6 and sim.observe("blue").ships == regular.sim.observe("blue").ships,
			"Speed presets reproduce identical physics")
	var world := World.new(42)
	world.create_territory("", "orbit")
	for actor in ["blue", "red"]:
		world.create_organisation(actor)
		world.create_fleet(actor, actor, actor + "_fleet")
		world.assign_ship(world.create_ship(actor, actor + "_ship"), actor + "_fleet")
	world.finish_setup()
	world.schedule_event(1, 1, "first")
	world.schedule_event(2, 1, "second")
	world.reserve_encounter("trial", "orbit", Vector2i.ZERO, {"one": ["blue_fleet"], "two": ["red_fleet"]}, 0, 0)
	var result := world.advance_time(10, 1)
	check.call(world.now_min() == 1 and result.backlog and not world.is_paused(), "Reservation permits campaign time")
	world.advance_encounter("trial", "plan", 1, "deployment")
	world.advance_encounter("trial", "begin", 2, "active")
	var frozen := world.campaign_hash()
	world.set_paused(false)
	result = world.advance_time(100)
	check.call(world.is_paused() and world.now_min() == 1 and result.events.is_empty() and result.backlog
			and result.error == OK and world.campaign_hash() == frozen, "Active battle freezes campaign horizon")
	check.call(world.advance_time(0).events.is_empty() and world.campaign_hash() == frozen,
			"No backlog drain during tactical time")
	check.call(world.advance_time(-1).error == ERR_INVALID_PARAMETER, "Freeze preserves clock validation")


static func _exit(check: Callable) -> void:
	var f := _fixture(1, false)
	var before: String = f.world.campaign_hash()
	var sim: Flow = f.sim
	_start(f)
	for point in [Vector2.ZERO, Vector2(170, 0), Vector2(-144, 0)]:
		check.call(_send(sim, "blue", "a", {"kind": "withdraw", "point_m": point}) == "invalid_exit",
				"Reject non-exit, hostile region or insufficient clearance")
	check.call(_send(sim, "blue", "blue_fleet", EXIT, "fleet") == "confirmation_required"
			and sim.observe("blue").revision == 0, "Fleet withdrawal needs confirmation")
	check.call(_send(sim, "blue", "blue_fleet", EXIT, "fleet", true) == "", "Confirm fleet withdrawal")
	sim.set_speed(1)
	var previous := sim.observe("blue")
	var tick := 0
	while tick < 600 and sim.observe("blue").outcome == "ongoing":
		previous = sim.observe("blue")
		sim.advance(tick)
		tick += 1
	var end := sim.observe("blue")
	check.call(tick > 60 and tick < 600 and previous.ships.a.position_m.x > -145
			and previous.ships.a.position_m.x < -143, "Withdraw under motion until the whole ship crosses")
	check.call(end.participation.a == "retreated" and end.conditions.a.hull == 100 and end.ships.is_empty()
			and end.active_count == 0, "Retreat preserves hull and frees slot")
	check.call(end.outcome == "defeat" and sim.observe("red").outcome == "victory" and end.speed == 0,
			"Last valid exit ends battle locally")
	check.call(sim.advance(tick) == "finished" and sim.set_speed(1) == "finished"
			and sim.submit("blue", {}) == "finished" and sim.set_contacts("red", tick, []) == "finished"
			and sim.observe("blue") == end, "Terminal state rejects further changes")
	check.call(f.world.encounter_for("a") == "trial" and f.world.campaign_hash() == before
			and f.world.is_paused() and not f.world.can_save(), "Local ending retains locks, time and save guard")
	f = _fixture(1, false)
	f.bodies.a.position_m = EXIT.point_m
	_start(f)
	sim = f.sim
	_send(sim, "blue", "a", {"kind": "hold"})
	_send(sim, "blue", "blue_fleet", EXIT, "fleet", true)
	sim.set_speed(1)
	sim.advance(0)
	check.call(sim.observe("blue").participation.a == "active", "Presence and overridden withdrawal cannot exit")
	_send(sim, "blue", "a", {"kind": "clear"})
	sim.advance(1)
	check.call(sim.observe("blue").participation.a == "retreated", "Restored withdrawal exits")


static func _reserves(check: Callable) -> void:
	var f := _fixture()
	f.bodies.a.position_m = EXIT.point_m
	var sim: Flow = f.sim
	_start(f)
	var request := _request(sim.observe("blue"), "c", ENTER)
	check.call(sim.submit("red", request) == "not_controller"
			and _send(sim, "blue", "a", ENTER) == "not_reserve", "Check control and reserve eligibility")
	check.call(_send(sim, "blue", "c", {"kind": "reinforce", "point_m": Vector2.ZERO}) == "invalid_order",
			"Controller cannot supply a spawn")
	check.call(sim.submit("blue", request) == "" and sim.submit("blue", request) == "duplicate_order",
			"Reinforcement command is idempotent")
	check.call(_send(sim, "blue", "c", ENTER) == "not_reserve" and sim.observe("blue").revision == 1,
			"Cannot queue the same hull twice")
	check.call(sim.advance(0) == "" and sim.observe("blue").participation.c == "queued", "No entry on pause")
	sim.set_speed(1)
	sim.advance(0)
	check.call(sim.observe("blue").participation.c == "queued" and sim.observe("blue").active_count == 1,
			"Full side cap delays entry")
	f.bodies.c.position_m = Vector2.ZERO
	_send(sim, "blue", "a", EXIT)
	sim.advance(1)
	var after := sim.observe("blue")
	check.call(after.participation == {"a": "retreated", "c": "active"} and after.active_count == 1
			and after.outcome == "ongoing" and after.ships.c.position_m == Vector2(-170, 45),
			"Detached berth fills freed slot once before victory evaluation")
	check.call(_send(sim, "blue", "c", ENTER) == "not_reserve" and _send(sim, "blue", "a", ENTER) == "not_reserve",
			"No duplicate entry or return from retreat")
	check.call(_send(sim, "blue", "c", {"kind": "hold"}) == "" and sim.set_contacts("red", 2, ["c"]) == "",
			"Arrival joins the order book and can be observed")
	f = _fixture(2)
	f.bodies.a.position_m = f.bodies.c.position_m
	_start(f)
	sim = f.sim
	_send(sim, "blue", "c", ENTER)
	sim.set_speed(1)
	sim.advance(0)
	check.call(sim.observe("blue").participation.c == "queued", "Occupied berth prevents overlap")
	_send(sim, "blue", "a", EXIT)
	sim.advance(1)
	check.call(sim.observe("blue").participation.c == "active", "Blocked berth retries after departure")
	f = _fixture(2)
	f.bodies.b.position_m = Vector2(-140, -60)
	_start(f)
	sim = f.sim
	_send(sim, "blue", "c", ENTER)
	sim.set_speed(1)
	sim.advance(0)
	check.call(sim.observe("blue").participation.c == "queued", "Opponent touching region prevents entry")
	check.call(_send(sim, "blue", "c", RELEASE) == "confirmation_required"
			and _send(sim, "blue", "c", RELEASE, "ship", true) == "", "Confirm standing down a queued reserve")
	check.call(_send(sim, "blue", "c", ENTER) == "not_reserve", "Standing down is final")


static func _alliance(check: Callable) -> void:
	var runs := []
	for reverse in [false, true]:
		var f := _fixture(2, true, true)
		var sim: Flow = f.sim
		_start(f)
		var waiting := sim.observe("green")
		check.call(waiting.ships.is_empty() and waiting.active_count == 1 and waiting.participation == {"d": "reserve"},
				"Reserve-only controller sees side capacity and own hull")
		for actor in (["blue", "green"] if reverse else ["green", "blue"]):
			_send(sim, actor, "c" if actor == "blue" else "d", ENTER)
		sim.set_speed(1)
		sim.advance(0)
		check.call(sim.observe("blue").active_count == 2 and sim.observe("blue").participation.c == "queued"
				and sim.observe("green").participation.d == "active", "Allies share cap with canonical deployment priority")
		_send(sim, "green", "d", EXIT)
		sim.advance(1)
		check.call(sim.observe("blue").active_count == 2 and sim.observe("blue").participation.c == "active"
				and sim.observe("green").participation.d == "retreated", "Allied departure releases a single slot")
		runs.append([sim.observe("green"), sim.observe("blue")])
	check.call(runs[0] == runs[1], "Stable alliance replay under reversed requests")


static func _endings(check: Callable) -> void:
	var f := _fixture()
	f.fits.a.hull = 10
	f.fits.b.mounts["front"] = Fixtures._slot()
	_start(f)
	var sim: Flow = f.sim
	sim.set_contacts("red", 0, ["a"])
	_send(sim, "red", "b", {"kind": "attack", "target_id": "a"})
	sim.set_speed(1)
	sim.advance(0)
	check.call(sim.observe("blue").participation.a == "disabled" and sim.observe("blue").outcome == "ongoing",
			"Uncommitted reserves prevent premature defeat")
	check.call(_send(sim, "blue", "c", RELEASE, "ship", true) == "", "May decline remaining deployment")
	sim.advance(1)
	check.call(sim.observe("blue").outcome == "defeat", "No remaining participants")
	for style in ["test:glow", "test:spark"]:
		f = _fixture(1, false)
		for id in ["a", "b"]:
			f.fits[id].hull = 10
			f.fits[id].mounts["front"] = Fixtures._slot(style if id == "a" else "test:glow")
		_start(f)
		sim = f.sim
		for actor in ["blue", "red"]:
			var target := "b" if actor == "blue" else "a"
			sim.set_contacts(actor, 0, [target])
			_send(sim, actor, "a" if actor == "blue" else "b", {"kind": "attack", "target_id": target})
		sim.set_speed(4)
		sim.advance(0)
		if style == "test:spark":
			check.call(sim.observe("blue").outcome == "ongoing", "In-flight pulse postpones result")
			sim.advance(4)
			sim.advance(8)
		check.call(sim.observe("blue").outcome == "draw" and sim.observe("red").outcome == "draw"
				and sim.observe("blue").tick == (9 if style == "test:spark" else 1),
				"Mutual loss stops accelerated interval at exact final tick")
	f = _fixture(1, false)
	f.fits.a.hull = 10
	f.fits.b.mounts["front"] = Fixtures._slot()
	f.bodies.a.position_m = EXIT.point_m
	f.bodies.b.position_m = Vector2(-90, 0)
	_start(f)
	sim = f.sim
	sim.set_contacts("red", 0, ["a"])
	_send(sim, "red", "b", {"kind": "attack", "target_id": "a"})
	_send(sim, "blue", "a", EXIT)
	sim.set_speed(1)
	sim.advance(0)
	check.call(sim.observe("blue").participation.a == "disabled", "Disablement takes precedence over same-tick exit")


static func _group_exit(check: Callable) -> void:
	var f := _fixture(2)
	var world: World = f.world
	var sim: Flow = f.sim
	_start(f)
	_send(sim, "blue", "blue_fleet", {"kind": "hold"}, "fleet")
	_send(sim, "blue", "c", ENTER)
	sim.set_speed(1)
	sim.advance(0)
	var view := sim.observe("blue")
	check.call(view.ships.a.source == "fleet" and view.ships.c.source == "doctrine",
			"New entrant does not inherit an earlier fleet formation slot")
	check.call(_send(sim, "blue", "blue_fleet", EXIT, "fleet", true) == "invalid_exit"
			and sim.observe("blue") == view, "Reject entire formation if one destination misses the region")
	check.call(world.encounter("trial").deployment.one.reserves == ["c"]
			and world.encounter_for("c") == "trial", "Live participation cannot rewrite the campaign plan")
	var split := _fixture(2, true, false, {})
	split.bodies.a.position_m = Vector2(-170, -45)
	sim = split.sim
	check.call(sim.start(split.encounter, split.bodies, ARENA, REGIONS,
			Fixtures._catalogue(), split.fits, {"wing": ["a", "c"]}) == "", "Start a two-ship group")
	check.call(_send(sim, "blue", "wing", EXIT, "group") == "", "Group withdrawal accepted")
	sim.set_speed(1)
	sim.advance(0)
	check.call(sim.observe("blue").participation == {"a": "retreated", "c": "retreated"}
			and sim.observe("red").outcome == "victory", "Both group members exit together")


static func _multi_side(check: Callable) -> void:
	var world := World.new(42)
	world.create_territory("", "orbit")
	var sides := {"one": ["blue"], "two": ["red"], "three": ["green"]}
	for actor in ["blue", "red", "green"]:
		world.create_organisation(actor + "_actor")
		world.create_fleet(actor + "_actor", actor + "_actor", actor)
		world.assign_ship(world.create_ship(actor + "_actor", actor + "_ship"), actor)
	world.finish_setup()
	world.reserve_encounter("trial", "orbit", Vector2i.ZERO, sides, 0, 0)
	world.advance_encounter("trial", "plan", 1, "deployment")
	world.advance_encounter("trial", "begin", 2, "active")
	var regions := REGIONS.duplicate()
	regions["three"] = Rect2(-60, -120, 120, 60)
	var bodies := {"blue_ship": Fixtures._body(-170), "red_ship": Fixtures._body(170),
			"green_ship": Fixtures._body(0, -90)}
	var fits := {"blue_ship": Fixtures._fit(), "red_ship": Fixtures._fit(), "green_ship": Fixtures._fit()}
	var sim := Flow.new()
	sim.start(world.encounter("trial"), bodies, ARENA, regions, Fixtures._catalogue(), fits)
	_send(sim, "blue_actor", "blue_ship", EXIT)
	sim.set_speed(1)
	sim.advance(0)
	check.call(sim.observe("red_actor").outcome == "ongoing", "Two other contenders keep battle active")
	_send(sim, "red_actor", "red_ship", {"kind": "withdraw", "point_m": Vector2(170, 0)})
	sim.advance(1)
	check.call(sim.observe("green_actor").outcome == "victory" and sim.observe("blue_actor").outcome == "defeat"
			and sim.observe("red_actor").outcome == "defeat", "Last of three sides wins")
