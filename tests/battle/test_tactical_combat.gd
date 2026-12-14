extends RefCounted

const World := preload("res://src/core/world_state.gd")
const Combat := preload("res://src/battle/tactical_combat.gd")
const Condition := Combat.Condition
const FILE := "res://tests/fixtures/battle/effects.json"
const ARENA := Rect2(-1000, -1000, 2000, 2000)


static func _catalogue() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FILE))


static func _world(extra: bool = false) -> World:
	var world := World.new(42)
	world.create_territory("", "orbit")
	for actor in ["blue", "red"]:
		world.create_organisation(actor)
		world.create_fleet(actor, actor, actor + "_fleet")
	world.assign_ship(world.create_ship("blue", "a"), "blue_fleet")
	world.assign_ship(world.create_ship("red", "b"), "red_fleet")
	if extra:
		world.assign_ship(world.create_ship("red", "c"), "red_fleet")
	world.finish_setup()
	var sides := {"one": ["blue_fleet"], "two": ["red_fleet"]}
	world.reserve_encounter("trial", "orbit", Vector2i.ZERO, sides, 0, 0)
	world.advance_encounter("trial", "plan", 1, "deployment")
	world.advance_encounter("trial", "begin", 2, "active")
	return world


static func _body(x: float, y: float = 0, facing: float = 0) -> Dictionary:
	return {"position_m": Vector2(x, y), "velocity_mps": Vector2.ZERO, "heading_rad": facing,
			"mass_kg": 1000.0, "thrust_n": 20000.0, "max_accel_mps2": 40.0,
			"speed_cap_mps": 65.0, "turn_rate_rad_s": PI / 2, "radius_m": 5.0}


static func _spawns() -> Dictionary:
	return {"a": _body(-40), "b": _body(40, 0, PI)}


static func _slot(effect: String = "test:glow") -> Dictionary:
	return {"effect_id": effect, "ammo": 3, "offset_m": Vector2.ZERO, "bearing_deg": 0, "arc_deg": 90}


static func _fit(mode: String = "none") -> Dictionary:
	return {"hull": 100, "armour": 0, "power": 10, "recovery": 0, "mounts": {},
			"shield": {"mode": mode, "capacity": 0 if mode == "none" else 40,
			"arc_deg": 120 if mode == "directional" else 360, "recharge": 0, "delay_ticks": 3}}


static func _fits(effect: String = "test:glow") -> Dictionary:
	var fits := {"a": _fit(), "b": _fit()}
	fits.a.mounts["front"] = _slot(effect)
	return fits


static func _engage(sim: Combat, actor: String = "blue", target: String = "b") -> String:
	sim.set_contacts(actor, 0, [target])
	return sim.submit(actor, {"id": "focus", "expected_tick": 0, "expected_revision": 0,
			"scope": "fleet", "subject_id": actor + "_fleet", "order": {"kind": "focus_fire", "target_id": target}})


static func run(check: Callable) -> void:
	var world := _world()
	var before := world.campaign_hash()
	var encounter := world.encounter("trial")
	_validation(check, encounter)
	_layers(check)
	_resources(check, encounter)
	_geometry(check, encounter)
	_flight(check, encounter)
	_disable(check, encounter)
	_replay(check, encounter)
	check.call(world.campaign_hash() == before and world.encounter_for("a") == "trial"
			and world.encounter_for("b") == "trial", "Condition changes remain battle-local")


static func _validation(check: Callable, encounter: Dictionary) -> void:
	var sim := Combat.new()
	check.call(sim.step(0) == "not_started" and sim.observe("blue").is_empty(), "Require initialized combat")
	for pair in [["style", "unknown"], ["range_m", 0], ["speed_mps", 2], ["cooldown_ticks", -1],
			["power", 0.5], ["points", INF], ["damage_id", "test:missing"], ["extra", 1]]:
		var data := _catalogue()
		data.effects["test:glow"][pair[0]] = pair[1]
		check.call(sim.start(encounter, _spawns(), ARENA, data, _fits()) == "invalid_catalogue",
				"Reject effect field " + pair[0])
	for value in [-1, 0, 0.5, NAN, true, "2", 1000001]:
		var data := _catalogue()
		data.damage["test:azure"].hull = value
		check.call(sim.start(encounter, _spawns(), ARENA, data, _fits()) == "invalid_catalogue",
				"Reject invalid coefficient " + str(value))
	var data := _catalogue()
	for pair in [["ammo", -1], ["effect_id", "test:none"], ["offset_m", Vector2(6, 0)],
			["offset_m", Vector2(NAN, 0)], ["arc_deg", 0], ["arc_deg", 361], ["bearing_deg", -181]]:
		var fits := _fits()
		fits.a.mounts.front[pair[0]] = pair[1]
		check.call(sim.start(encounter, _spawns(), ARENA, data, fits) == "invalid_fit", "Reject slot " + pair[0])
	for pair in [["mode", "unknown"], ["capacity", -1], ["recharge", INF], ["delay_ticks", -1], ["arc_deg", 0]]:
		var fits := _fits()
		fits.b.shield[pair[0]] = pair[1]
		check.call(sim.start(encounter, _spawns(), ARENA, data, fits) == "invalid_fit", "Reject shield " + pair[0])
	for pair in [["hull", 0], ["armour", -1], ["power", -1], ["recovery", 0.1]]:
		var fits := _fits()
		fits.b[pair[0]] = pair[1]
		check.call(sim.start(encounter, _spawns(), ARENA, data, fits) == "invalid_fit", "Reject ship " + pair[0])
	var missing := _fits()
	missing.erase("b")
	check.call(sim.start(encounter, _spawns(), ARENA, data, missing) == "invalid_fit", "All deployed fits required")
	var fits := _fits()
	check.call(sim.start(encounter, _spawns(), ARENA, data, fits) == "" and
			sim.start(encounter, _spawns(), ARENA, data, fits) == "already_started", "Retry setup and prevent reset")
	fits.a.mounts.front.ammo = 0
	data.effects["test:glow"].points = 999
	var view := sim.observe("blue")
	check.call(view.conditions.keys() == ["a"] and view.conditions.a.is_read_only()
			and view.conditions.a.shield.is_read_only() and view.conditions.a.mounts.front.is_read_only()
			and sim.observe("outsider").is_empty(), "Private read-only condition snapshots")
	check.call(_engage(sim) == "" and sim.step(0) == "" and sim.observe("red").conditions.b.hull == 90
			and view.conditions.a.mounts.front.ammo == 3, "Detached catalogue, loadout and older projection")


static func _layers(check: Callable) -> void:
	var azure: Dictionary = _catalogue().damage["test:azure"]
	var amber: Dictionary = _catalogue().damage["test:amber"]
	var front := Condition.new(_fit("directional"))
	check.call(front.apply(10, azure, PI / 3, 1).shield == 20, "Directional arc includes its edge")
	check.call(front.apply(10, azure, -PI / 3 - 0.01, 2).hull == 10, "Outside arc reaches hull")
	var full := Condition.new(_fit("full"))
	check.call(full.apply(10, azure, PI, 1).shield == 20 and full.apply(10, amber, 0, 2).shield == 10,
			"Full shield shares its pool and respects profile coefficients")
	var adaptive := Condition.new(_fit("adaptive"))
	check.call(adaptive.apply(10, amber, 0, 1).shield == 10 and adaptive.apply(10, amber, 0, 2).shield == 5
			and adaptive.apply(10, amber, PI, 3).shield == 10, "Adaptive reinforcement shifts with the hit sector")
	var fit := _fit("segmented")
	fit.shield.recharge = 7
	var segmented := Condition.new(fit)
	segmented.apply(20, azure, 0, 1)
	segmented.apply(5, amber, PI, 2)
	check.call(segmented.snapshot().shield == [0, 40, 35, 40], "Independent segments")
	segmented.recover(3)
	check.call(segmented.snapshot().shield[0] == 0, "No premature recharge")
	segmented.recover(4)
	check.call(segmented.snapshot().shield == [7, 40, 35, 40], "Independent recovery clocks")
	segmented.recover(5)
	check.call(segmented.snapshot().shield == [14, 40, 40, 40], "Recharge capped at capacity")
	fit = _fit("full")
	fit.shield.capacity = 3
	fit.armour = 5
	var layered := Condition.new(fit)
	var loss := layered.apply(10, amber, 0, 1)
	check.call(loss == {"shield": 3, "armour": 5, "hull": 12, "disabled": false},
			"Consume each damage point once across layers")
	check.call(layered.apply(1000000, amber, 0, 2).hull == 88 and layered.hull == 0
			and layered.armour == 0 and layered.snapshot().shield == [0], "Overkill clamps every pool")
	layered.recover(100)
	check.call(layered.apply(1, amber, 0, 101).is_empty() and layered.hull == 0, "Disabled stays disabled")


static func _resources(check: Callable, encounter: Dictionary) -> void:
	var sim := Combat.new()
	sim.start(encounter, _spawns(), ARENA, _catalogue(), _fits())
	check.call(sim.submit("blue", {"id": "manual", "scope": "ship", "subject_id": "a",
			"expected_revision": 0, "expected_tick": 0, "order": {"kind": "fire"}}) == "invalid_order",
			"Cannot manually fire a slot")
	_engage(sim)
	sim.step(0)
	var first := sim.observe("blue")
	check.call(first.conditions.a.power == 7 and first.conditions.a.mounts.front.ammo == 2,
			"Spend power and ammo once")
	var trace := sim.trace()
	check.call(sim.step(0) == "stale_tick" and sim.observe("blue") == first and sim.trace() == trace,
			"Rejected frame does not repeat effects or reset events")
	trace.events.clear()
	check.call(sim.trace().events.size() == 2, "Detached diagnostics")
	for tick in range(1, 4):
		sim.step(tick)
	check.call(sim.observe("blue").conditions.a.mounts.front.state == "cooldown"
			and sim.observe("red").conditions.b.hull == 90, "Cooldown holds for intervening ticks")
	sim.step(4)
	check.call(sim.observe("red").conditions.b.hull == 80, "Ready exactly on deadline")
	for tick in range(5, 90):
		sim.step(tick)
	var empty: Dictionary = sim.observe("blue").conditions.a
	check.call(empty.mounts.front.state == "empty" and empty.mounts.front.ammo == 0 and empty.power == 1
			and sim.observe("red").conditions.b.hull == 70, "Empty slot cannot overspend")
	var fits := _fits()
	fits.a.power = 3
	fits.a.recovery = 1
	fits.a.mounts["aft"] = _slot()
	var limited := Combat.new()
	limited.start(encounter, _spawns(), ARENA, _catalogue(), fits)
	_engage(limited)
	limited.step(0)
	var state: Dictionary = limited.observe("blue").conditions.a
	check.call(state.mounts.aft.state == "spent" and state.mounts.front.state == "low_power"
			and state.mounts.front.ammo == 3 and state.power == 0, "Stable slot priority and shared power")
	for tick in range(1, 4):
		limited.step(tick)
	check.call(limited.observe("blue").conditions.a.mounts.front.ammo == 2, "Recovered power enables other slot")
	limited.set_contacts("blue", 4, [])
	for tick in range(4, 20):
		limited.step(tick)
	check.call(limited.observe("blue").conditions.a.power == 3 and limited.observe("red").conditions.b.hull == 80,
			"Loss of contact stops automatic activation and power stays bounded")


static func _geometry(check: Callable, encounter: Dictionary) -> void:
	for trial in [["outside_arc", 46, 80, 0], ["spent", 45, 80, 0],
			["out_of_range", 0, 79, 0], ["spent", 0, 79, 1]]:
		var sim := Combat.new()
		var data := _catalogue()
		var fits := _fits()
		fits.a.mounts.front.bearing_deg = trial[1]
		fits.a.mounts.front.offset_m = Vector2(trial[3], 0)
		data.effects["test:glow"].range_m = trial[2]
		sim.start(encounter, _spawns(), ARENA, data, fits)
		_engage(sim)
		sim.step(0)
		var slot: Dictionary = sim.observe("blue").conditions.a.mounts.front
		check.call(slot.state == trial[0] and slot.ammo == (2 if trial[0] == "spent" else 3),
				"Mount arc, range and local offset " + str(trial))
	var reverse := Combat.new()
	var spawns := _spawns()
	spawns.a.heading_rad = PI
	var fits := _fits()
	fits.a.mounts.front.bearing_deg = 180
	fits.b = _fit("directional")
	reverse.start(encounter, spawns, ARENA, _catalogue(), fits)
	_engage(reverse)
	reverse.step(0)
	check.call(reverse.observe("red").conditions.b.shield == [20], "Rotated mount and receiving ship heading")
	var extra := _world(true)
	var blocked := Combat.new()
	spawns = _spawns()
	spawns.c = _body(0)
	fits = _fits()
	fits.c = _fit()
	blocked.start(extra.encounter("trial"), spawns, ARENA, _catalogue(), fits)
	_engage(blocked)
	blocked.step(0)
	var red: Dictionary = blocked.observe("red").conditions
	check.call(red.c.hull == 90 and red.b.hull == 100, "Beam stops at first intersected opponent")
	check.call(not JSON.stringify(blocked.observe("blue")).contains("impact")
			and not blocked.observe("blue").conditions.has("c"), "Hidden contact remains private")


static func _flight(check: Callable, encounter: Dictionary) -> void:
	var sim := Combat.new()
	sim.start(encounter, _spawns(), ARENA, _catalogue(), _fits("test:spark"))
	_engage(sim)
	sim.step(0)
	check.call(sim.trace().pulses.size() == 1 and sim.observe("red").conditions.b.hull == 100,
			"Pulse starts in flight")
	sim.set_contacts("blue", 1, [])
	for tick in range(1, 8):
		sim.step(tick)
	check.call(sim.observe("red").conditions.b.hull == 100 and sim.trace().pulses[0].remaining_m == 170,
			"Flight consumes distance over time")
	sim.step(8)
	check.call(sim.observe("red").conditions.b.hull == 70 and sim.trace().pulses.is_empty(),
			"Existing pulse continues independently of target visibility")
	var data := _catalogue()
	data.effects["test:spark"].speed_mps = 12000
	var fast := Combat.new()
	fast.start(encounter, _spawns(), ARENA, data, _fits("test:spark"))
	_engage(fast)
	fast.step(0)
	fast.step(1)
	check.call(fast.observe("red").conditions.b.hull == 70 and fast.trace().pulses.is_empty(),
			"Fast pulse cannot tunnel between frames")
	var moving := Combat.new()
	var spawns := _spawns()
	spawns.b.velocity_mps = Vector2(0, 65)
	data.effects["test:spark"].speed_mps = 300
	data.effects["test:spark"].range_m = 83
	var fits := _fits("test:spark")
	fits.a.mounts.front.ammo = 1
	moving.start(encounter, spawns, ARENA, data, fits)
	_engage(moving)
	for tick in 17:
		moving.step(tick)
	check.call(moving.trace().pulses.size() == 1 and moving.trace().pulses[0].remaining_m == 3,
			"Preserve the final partial step")
	moving.step(17)
	check.call(moving.trace().pulses.is_empty() and moving.observe("red").conditions.b.hull == 100,
			"Avoided pulse expires at its range limit")
	check.call(is_equal_approx(Combat._touch(Vector2(-5, 5), Vector2(10, -10), 1), 0.42928932),
			"Sweep uses relative displacement on both axes")


static func _disable(check: Callable, encounter: Dictionary) -> void:
	var fits := _fits()
	fits.a.hull = 10
	fits.b = fits.a.duplicate(true)
	var sim := Combat.new()
	sim.start(encounter, _spawns(), ARENA, _catalogue(), fits)
	_engage(sim)
	_engage(sim, "red", "a")
	sim.step(0)
	check.call(sim.observe("blue").conditions.a.hull == 0 and sim.observe("red").conditions.b.hull == 0,
			"Simultaneous beams permit mutual disablement")
	check.call(sim.observe("blue").ships.is_empty() and sim.observe("red").ships.is_empty(),
			"Disabled participants leave motion and orders")
	check.call(sim.set_contacts("blue", 1, ["b"]) == "invalid_contact" and sim.step(1) == ""
			and sim.trace().events.is_empty(), "No re-entry or repeated losses")
	var single := Combat.new()
	fits.b.mounts.clear()
	single.start(encounter, _spawns(), ARENA, _catalogue(), fits)
	_engage(single)
	single.step(0)
	check.call(single.observe("blue").ships.a.reason == "contact_lost"
			and single.observe("blue").ships.a.goal_m == null, "Remove stale guidance on disablement")
	for tick in range(1, 60):
		single.step(tick)
	check.call(single.observe("blue").conditions.a.mounts.front.ammo == 2,
			"No spending on a disabled target")


static func _replay(check: Callable, encounter: Dictionary) -> void:
	var runs := []
	for reverse in [false, true]:
		var fits := _fits("test:spark")
		fits.a.hull = 10
		fits.b.mounts["front"] = _slot()
		var sim := Combat.new()
		var spawns := _spawns()
		if reverse:
			spawns = {"b": spawns.b, "a": spawns.a}
		sim.start(encounter, spawns, ARENA, _catalogue(), fits)
		if reverse:
			_engage(sim, "red", "a")
			_engage(sim)
		else:
			_engage(sim)
			_engage(sim, "red", "a")
		var records := []
		for tick in 10:
			sim.step(tick)
			records.append([sim.observe("blue"), sim.observe("red"), sim.trace()])
		runs.append(records)
	check.call(runs[0] == runs[1], "Replay is stable under reversed spawn and command ordering")
	check.call(runs[0][0][0].conditions.a.hull == 0 and runs[0][0][2].pulses.size() == 1,
			"Disabling a ship preserves its in-flight effect")
	check.call(runs[0][8][1].conditions.b.hull == 70 and runs[0][8][2].pulses.is_empty(),
			"An in-flight effect resolves once after its source leaves motion")
