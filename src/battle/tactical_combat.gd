extends RefCounted
## Isolated 2D combat. The order book is the only controller input.
## Hits affect local point pools only. No campaign time or result writes.

const Fighters := preload("res://src/battle/fighter_squadrons.gd")
const Orders := preload("res://src/battle/fleet_orders.gd")
const Profiles := preload("res://src/battle/combat_profiles.gd")
const Condition := preload("res://src/battle/ship_condition.gd")
const Motion := preload("res://src/battle/tactical_motion.gd")

var _orders: Orders
var _data: Dictionary
var _ships := {}
var _controlled := {}
var _pulses := []
var _events := []
var _sequence := 0


func start(encounter: Dictionary, spawns: Dictionary, arena: Rect2, catalogue: Dictionary,
		fits: Dictionary, groups: Dictionary = {}, doctrines: Dictionary = {},
		reserves: Dictionary = {}) -> String:
	if _orders != null:
		return "already_started"
	if not Profiles.valid_catalogue(catalogue):
		return "invalid_catalogue"
	var orders := Orders.new()
	var error := orders.start(encounter, spawns, arena, groups, doctrines, reserves)
	if not error.is_empty():
		return error
	var roster := {}
	var bodies := spawns.duplicate()
	bodies.merge(reserves)
	bodies.sort()
	if fits.size() != bodies.size():
		return "invalid_fit"
	for id in bodies:
		if not Profiles.valid_ship(fits.get(id), catalogue.effects, bodies[id].radius_m):
			return "invalid_fit"
		var ship: Dictionary = encounter.ships[id]
		roster[id] = {"actor": ship.controller_id, "side": ship.side, "radius_m": bodies[id].radius_m,
				"condition": Condition.new(fits[id])}
	_ships = roster
	for id in _ships:
		_controlled.get_or_add(_ships[id].actor, []).append(id)
	_data = catalogue.duplicate(true)
	_orders = orders
	return ""


## The trusted battle driver coordinates entry and exit between ticks.
func order_book() -> Orders:
	return _orders


func set_contacts(actor: String, tick: int, ids: Array) -> String:
	return _orders.set_contacts(actor, tick, ids) if _orders != null else "not_started"


func submit(actor: String, request: Variant) -> String:
	return _orders.submit(actor, request) if _orders != null else "not_started"


func observe(actor: String) -> Dictionary:
	if not _controlled.has(actor):
		return {}
	var view := _orders.observe(actor).duplicate()
	var conditions := {}
	for id in _controlled[actor]:
		conditions[id] = _ships[id].condition.snapshot()
	conditions.make_read_only()
	view.conditions = conditions
	view.make_read_only()
	return view


func has_pending_effects() -> bool:
	return not _pulses.is_empty()


## Only the positions and allegiance of emissions from known ships.
func visible_pulses(actor: String, contacts: Dictionary) -> Array:
	var points := []
	for pulse in _pulses:
		var own: bool = _ships[pulse.source].actor == actor
		if own or contacts.has(pulse.source):
			var point := {"position_m": pulse.point, "friendly": own or contacts[pulse.source].friendly}
			point.make_read_only()
			points.append(point)
	points.make_read_only()
	return points


## Detached, private diagnostics. Never send opposing IDs or paths to a view.
func trace() -> Dictionary:
	return {"events": _events.duplicate(true), "pulses": _pulses.duplicate(true)}


func step(expected_tick: int, fighters: Fighters = null) -> String:
	if _orders == null:
		return "not_started"
	var before := _orders.motion_frame()
	var error := _orders.step(expected_tick)
	if not error.is_empty():
		return error
	var frame := _orders.motion_frame()
	_events = []
	for id in frame.ships:
		_ships[id].condition.recover(frame.tick)

	# All shots already in flight see the same start and end positions.
	var impacts := []
	var remaining := []
	for pulse in _pulses:
		if _sweep(pulse, before.ships, frame.ships, impacts):
			remaining.append(pulse)
	_pulses = remaining
	_resolve(impacts, frame.tick)

	# All survivors act before any same-tick beam impact is applied.
	frame = _orders.motion_frame()
	var beams := []
	var intents := {}
	for actor in _controlled:
		intents.merge(_orders.observe(actor).ships)
	for id in frame.ships:
		var intent: Dictionary = intents[id]
		if intent.kind in Orders.AI.HOSTILE or intent.kind == "engage":
			if frame.ships.has(intent.target_id):
				_emit(id, intent.target_id, frame, beams)
	if fighters != null:
		for shot in fighters.step(_orders):
			_sequence += 1
			shot.sequence = _sequence
			_sweep(shot, frame.ships, frame.ships, beams)
	_resolve(beams, frame.tick)
	return ""


func _emit(id: String, target: String, frame: Dictionary, impacts: Array) -> void:
	var condition: Condition = _ships[id].condition
	var body: Dictionary = frame.ships[id]
	for key in condition.mounts:
		var state: Dictionary = condition.mounts[key]
		var slot := condition.mount(key)
		var effect: Dictionary = _data.effects[slot.effect_id]
		var point: Vector2 = body.position_m + slot.offset_m.rotated(body.heading_rad)
		var delta: Vector2 = frame.ships[target].position_m - point
		var facing: float = body.heading_rad + deg_to_rad(slot.bearing_deg)
		if delta.length() > effect.range_m:
			state.state = "out_of_range"
		elif absf(angle_difference(facing, delta.angle())) > deg_to_rad(slot.arc_deg * 0.5) + 0.000001:
			state.state = "outside_arc"
		elif frame.tick < state.ready_tick:
			state.state = "cooldown"
		elif state.ammo == 0:
			state.state = "empty"
		elif condition.power < effect.power:
			state.state = "low_power"
		else:
			state.state = "spent"
			state.ammo -= 1
			condition.power -= int(effect.power)
			state.ready_tick = frame.tick + int(effect.cooldown_ticks)
			_sequence += 1
			var shot := {"sequence": _sequence, "source": id, "mount": key, "effect_id": slot.effect_id,
					"point": point, "direction": delta.normalized(), "remaining_m": float(effect.range_m)}
			_events.append({"type": effect.style, "source": id, "mount": key,
					"sequence": _sequence, "tick": frame.tick})
			if effect.style == "beam":
				_sweep(shot, frame.ships, frame.ships, impacts)
			else:
				_pulses.append(shot)


## First overlap of a moving point and a moving disc in normalized tick time.
static func _touch(offset: Vector2, travel: Vector2, radius: float) -> float:
	var gap := offset.length_squared() - radius * radius
	if gap <= 0.0:
		return 0.0
	var along := -offset.dot(travel)
	if along <= 0.0:
		return INF
	var disc := along * along - travel.length_squared() * gap
	if disc < 0.0:
		return INF
	return gap / (along + sqrt(disc))


## A range-limited final step uses only the corresponding fraction of target
## motion. Resolve the earliest opposing disc, breaking exact ties by ship ID.
func _sweep(shot: Dictionary, before: Dictionary, after: Dictionary, impacts: Array) -> bool:
	var effect: Dictionary = _data.effects[shot.effect_id]
	var beam: bool = effect.style == "beam"
	var stride: float = shot.remaining_m if beam else effect.speed_mps * Motion.DT
	var distance := minf(stride, shot.remaining_m)
	var fraction := 0.0 if beam else distance / stride
	var travel: Vector2 = shot.direction * distance
	var first := INF
	var hit := ""
	for id in after:
		if _ships[id].side == _ships[shot.source].side:
			continue
		var drift: Vector2 = (after[id].position_m - before[id].position_m) * fraction
		var time := _touch(shot.point - before[id].position_m, travel - drift, _ships[id].radius_m)
		if time <= 1.0 and time < first:
			first = time
			hit = id
	if hit != "":
		var time := first * fraction
		var facing := lerp_angle(before[hit].heading_rad, after[hit].heading_rad, time)
		impacts.append({"time": time, "shot": shot, "ship": hit,
				"angle": angle_difference(facing, (-shot.direction).angle())})
		return false
	shot.point += travel
	shot.remaining_m -= distance
	return shot.remaining_m > 0.0


static func _earlier(a: Dictionary, b: Dictionary) -> bool:
	return a.time < b.time if a.time != b.time else a.shot.sequence < b.shot.sequence


func _resolve(impacts: Array, tick: int) -> void:
	impacts.sort_custom(_earlier)
	for impact in impacts:
		var shot: Dictionary = impact.shot
		var effect: Dictionary = _data.effects[shot.effect_id]
		var condition: Condition = _ships[impact.ship].condition
		var loss := condition.apply(int(effect.points) * int(shot.get("strength", 1)), _data.damage[effect.damage_id], impact.angle, tick)
		if loss.is_empty():
			continue
		_events.append({"type": "impact", "sequence": shot.sequence, "ship": impact.ship,
				"tick": tick, "loss": loss})
		if loss.disabled:
			_orders.retire(impact.ship)
