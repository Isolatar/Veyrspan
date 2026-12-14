extends RefCounted
## Battle-local kinematics. A trusted simulation driver supplies one batch per
## physics tick. No scene, frame delta, campaign writer or player input.

const Encounter := preload("res://src/battle/encounter.gd")
const Separation := preload("res://src/battle/separation.gd")
const HZ := 60
const DT := 1.0 / HZ
const POSITIVE := ["mass_kg", "thrust_n", "max_accel_mps2", "speed_cap_mps", "turn_rate_rad_s", "radius_m"]
const COMMAND_FIELDS := ["thrust_n", "brake", "heading_rad"]

var _encounter_id := ""
var _tick := 0
var _bodies := {}
var _arena: Rect2


static func _number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func _vector(value: Variant) -> bool:
	return value is Vector2 and value.is_finite() and is_finite(value.length_squared())


static func valid_body(body: Variant, arena: Rect2) -> bool:
	if not body is Dictionary or body.size() != POSITIVE.size() + 3:
		return false
	for key in POSITIVE:
		if not _number(body.get(key)) or body[key] <= 0:
			return false
	if (not _vector(body.get("position_m")) or not _vector(body.get("velocity_mps"))
			or not _number(body.get("heading_rad")) or body.velocity_mps.length() > body.speed_cap_mps):
		return false
	var bounds := arena.grow(-body.radius_m)
	return (bounds.has_area() and body.position_m == body.position_m.clamp(bounds.position, bounds.end)
			and is_finite(body.thrust_n / float(body.mass_kg)) and body.thrust_n / float(body.mass_kg) > 0.0
			and is_finite(Vector2(body.speed_cap_mps, body.max_accel_mps2).length_squared()))


## Shared by motion and autonomous braking after profile validation.
static func acceleration_limit(body: Dictionary) -> float:
	return minf(body.thrust_n / float(body.mass_kg), body.max_accel_mps2)


## Accept only the deployed set of a trusted active encounter. Never retain a
## mutable reference to the deployment, profile or initial placement.
func start(encounter: Dictionary, spawns: Dictionary, arena: Rect2) -> String:
	if not _encounter_id.is_empty():
		return "already_started"
	if (encounter.get("phase") != Encounter.ACTIVE or not encounter.get("id") is String
			or encounter.id.is_empty() or not encounter.get("deployment") is Dictionary
			or not encounter.get("ships") is Dictionary or encounter.deployment.size() < 2
			or not encounter.get("cap") is int):
		return "invalid_encounter"
	if not arena.has_area() or not _vector(arena.position) or not _vector(arena.end):
		return "invalid_arena"
	var pending := {}
	for side in encounter.deployment:
		var plan: Variant = encounter.deployment[side]
		if (not plan is Dictionary or not plan.get("deployed") is Array
				or plan.deployed.is_empty() or plan.deployed.size() > encounter.cap):
			return "invalid_encounter"
		for id in plan.deployed:
			var ship: Variant = encounter.ships.get(id)
			if not id is String or pending.has(id) or not ship is Dictionary or ship.get("side") != side:
				return "invalid_encounter"
			if not valid_body(spawns.get(id), arena):
				return "invalid_spawn"
			pending[id] = _prepare(spawns[id])
	if pending.size() != spawns.size():
		return "unexpected_spawn"
	pending.sort()
	for pair in Separation.neighbours(pending):
		var a: Dictionary = pending[pair[0]]
		var b: Dictionary = pending[pair[1]]
		if a.position_m.distance_to(b.position_m) < a.radius_m + b.radius_m:
			return "overlap"
	_arena = arena
	_encounter_id = encounter.id
	_bodies = pending
	return ""


static func _valid_request(request: Variant) -> bool:
	if not request is Dictionary:
		return false
	for key in request:
		if not key is String or key not in COMMAND_FIELDS:
			return false
	return (_vector(request.get("thrust_n", Vector2.ZERO))
			and request.get("brake", false) is bool and _number(request.get("heading_rad", 0.0))
			and not (request.get("brake", false) and request.has("thrust_n")))


static func _velocity(body: Dictionary, request: Dictionary) -> Vector2:
	var velocity: Vector2 = body.velocity_mps
	if request.get("brake", false):
		return Separation.brake(velocity, body.accel * DT)
	var force: Vector2 = request.get("thrust_n", Vector2.ZERO)
	var magnitude := minf(force.length() / float(body.mass_kg), body.accel)
	return (velocity + force.normalized() * magnitude * DT).limit_length(body.speed_cap_mps)


## Missing input coasts. Validate the entire batch before any state changes.
func step(expected_tick: int, requests: Dictionary = {}) -> String:
	if _encounter_id.is_empty():
		return "not_started"
	if expected_tick != _tick:
		return "stale_tick"
	for id in requests:
		if not id is String or not _bodies.has(id) or not _valid_request(requests[id]):
			return "invalid_request"
	var proposed := {}
	for id in _bodies:
		var body: Dictionary = _bodies[id]
		var request: Dictionary = requests.get(id, {})
		proposed[id] = _velocity(body, request)
		var desired := wrapf(request.get("heading_rad", body.heading_rad), -PI, PI)
		body.heading_rad = wrapf(rotate_toward(body.heading_rad, desired, body.turn_rate_rad_s * DT), -PI, PI)
		body.intervention = ""
	Separation.advance(_bodies, proposed, _arena, DT)
	_tick += 1
	return ""


func snapshot() -> Dictionary:
	var ships := {}
	for id in _bodies:
		var body: Dictionary = _bodies[id]
		var state := {"position_m": body.position_m, "velocity_mps": body.velocity_mps,
				"heading_rad": body.heading_rad, "intervention": body.intervention}
		state.make_read_only()
		ships[id] = state
	ships.make_read_only()
	var frame := {"encounter_id": _encounter_id, "tick": _tick, "ships": ships}
	frame.make_read_only()
	return frame


## The trusted battle driver retires a disabled body between physics ticks.
func retire(id: String) -> void:
	_bodies.erase(id)


static func _prepare(spawn: Dictionary) -> Dictionary:
	var body := spawn.duplicate(true)
	body.accel = acceleration_limit(body)
	body.heading_rad = wrapf(body.heading_rad, -PI, PI)
	body.intervention = ""
	return body


## Trusted reserve entry between ticks. Never displace an existing ship.
func try_enter(id: String, spawn: Dictionary) -> bool:
	if _bodies.has(id) or not valid_body(spawn, _arena):
		return false
	for other in _bodies.values():
		var gap: float = spawn.position_m.distance_to(other.position_m)
		if gap < (spawn.radius_m + other.radius_m) * Separation.CLEARANCE:
			return false
	_bodies[id] = _prepare(spawn)
	_bodies.sort()
	return true
