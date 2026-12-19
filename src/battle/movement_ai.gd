extends RefCounted
## Pure movement planning. Contacts are filtered by the tactical observer
## before entering this module. Only the motion runtime receives thrust.

const Motion := preload("res://src/battle/tactical_motion.gd")
const PERIOD := preload("res://src/core/fleet_command.gd").BASE_PERIOD
const DEFAULTS := {"stance": "hold", "priority": "nearest", "range_m": 80.0, "tolerance_m": 1.0}
const FRIENDLY := ["escort", "screen"]
const HOSTILE := ["attack", "focus_fire", "intercept", "flank", "maintain_range"]


static func positive(value: Variant) -> bool:
	return ((value is int or value is float) and is_finite(value) and value > 0.0
			and is_finite(Vector2(value, 0.0).length_squared()))


static func valid_doctrine(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for key in data:
		if not key is String or not DEFAULTS.has(key):
			return false
	return (data.get("stance", DEFAULTS.stance) in ["hold", "engage"]
			and data.get("priority", DEFAULTS.priority) in ["nearest", "slowest"]
			and positive(data.get("range_m", DEFAULTS.range_m)) and positive(data.get("tolerance_m", DEFAULTS.tolerance_m)))


static func _choose(origin: Vector2, contacts: Dictionary, priority: String) -> String:
	var best := ""
	var score := INF
	for id in contacts:
		var other: Dictionary = contacts[id]
		var cost := origin.distance_squared_to(other.position_m)
		if priority == "slowest":
			cost = other.velocity_mps.length_squared()
		if cost < score or (cost == score and id < best):
			best = id
			score = cost
	return best


static func plan(ship: Dictionary, order: Dictionary, doctrine: Dictionary, friends: Dictionary,
		enemies: Dictionary, bounds: Rect2, profile: Dictionary) -> Dictionary:
	var kind: String = order.kind
	var origin: Vector2 = ship.position_m
	var goal: Vector2 = order.get("point_m", origin)
	var target: String = order.get("target_id", "")
	var drift := Vector2.ZERO
	var face := Vector2.ZERO
	var radius: float = profile.radius_m
	var distance: float = order.get("range_m", doctrine.range_m)
	if kind == "engage":
		target = _choose(origin, enemies, doctrine.priority)
		if target.is_empty():
			return {"reason": "no_visible_target"}
	if kind in FRIENDLY or kind in HOSTILE or kind == "engage":
		var known := friends if kind in FRIENDLY else enemies
		if not known.has(target):
			return {"reason": "contact_lost"}
		var other: Dictionary = known[target]
		var centre: Vector2 = other.position_m
		drift = other.velocity_mps
		face = centre - origin
		var axis := face.normalized()
		var forward := Vector2.from_angle(other.heading_rad)
		var slot: float = order.get("slot", 0.0)
		var spacing: float = slot * profile.spacing_m
		# Keep shared approach slots anchored to the formation. Recomputing
		# a lateral offset from each ship's current bearing causes orbiting.
		if not is_zero_approx(slot):
			var anchor: Vector2 = order.anchor_m
			axis = anchor.direction_to(centre)
			if axis.is_zero_approx():
				axis = forward
		match kind:
			"escort":
				goal = centre - forward * distance + forward.orthogonal() * spacing
			"screen":
				var threat := _choose(centre, enemies, "nearest")
				if not threat.is_empty():
					forward = centre.direction_to(enemies[threat].position_m)
				goal = centre + forward * distance + forward.orthogonal() * spacing
				face = forward
			"flank":
				goal = centre + forward.orthogonal() * distance + forward * spacing
			"intercept":
				var lead := minf(2.0, face.length() / profile.speed_cap_mps)
				goal = centre + drift * lead - axis * distance + axis.orthogonal() * spacing
			_:
				goal = centre - axis * distance + axis.orthogonal() * spacing
	var area := bounds.grow(-radius)
	goal = goal.clamp(area.position, area.end)
	if face.is_zero_approx():
		face = goal - origin
	return {"goal_m": goal, "drift": drift, "target_id": target, "reason": "",
			"facing": ship.heading_rad if face.is_zero_approx() else face.angle()}


## Recompute braking from actual velocity on every physics tick. Approach
## moving slots relative to their velocity. Never write position or facing.
static func steer(ship: Dictionary, plan_data: Dictionary, profile: Dictionary, tolerance: float) -> Dictionary:
	if not plan_data.reason.is_empty():
		return {"brake": true}
	var delta: Vector2 = plan_data.goal_m - ship.position_m
	var distance := delta.length()
	var desired: Vector2 = plan_data.drift
	if distance > tolerance:
		var speed := sqrt(2.0 * profile.accel * (distance - tolerance))
		desired += delta.normalized() * minf(speed, distance * 2.0)
	if desired.is_zero_approx():
		return {"brake": true, "heading_rad": plan_data.facing}
	var change: Vector2 = desired.limit_length(profile.speed_cap_mps) - ship.velocity_mps
	return {"thrust_n": change.limit_length(profile.accel * Motion.DT) * (profile.mass_kg * Motion.HZ),
			"heading_rad": plan_data.facing}
