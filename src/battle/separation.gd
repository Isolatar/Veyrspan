extends RefCounted
## Disc-based safety checks in metres. Work from the same proposed velocities
## for all neighbours, then integrate the whole formation together.

const LOOKAHEAD_S := 3.0
const CLEARANCE := 1.25
const SKIN_M := 0.001


## Each pair appears once. A ship cannot cross more than half a cell within
## the prediction horizon, including its clearance radius. IDs arrive sorted.
static func neighbours(bodies: Dictionary) -> Array:
	var width := 1.0
	for id in bodies:
		var body: Dictionary = bodies[id]
		width = maxf(width, 2.0 * (body.speed_cap_mps * LOOKAHEAD_S + body.radius_m * CLEARANCE))
	var grid := {}
	var pairs := []
	for id in bodies:
		var cell := Vector2i((bodies[id].position_m / width).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				for other in grid.get(cell + Vector2i(x, y), []):
					pairs.append([other, id])
		grid.get_or_add(cell, []).append(id)
	return pairs


static func _avoid(bodies: Dictionary, proposed: Dictionary, pairs: Array) -> Dictionary:
	var steering := {}
	for pair in pairs:
		var a: Dictionary = bodies[pair[0]]
		var b: Dictionary = bodies[pair[1]]
		var offset: Vector2 = b.position_m - a.position_m
		var closing: Vector2 = proposed[pair[0]] - proposed[pair[1]]
		if offset.dot(closing) <= 0.0:
			continue
		var time := offset.dot(closing) / closing.length_squared()
		if time > LOOKAHEAD_S:
			continue
		var miss := closing * time - offset
		if miss.length() >= (a.radius_m + b.radius_m) * CLEARANCE:
			continue
		# A direct approach has no natural passing side. Opposite corrections
		# then follow the perpendicular to relative velocity, independent of ID.
		var side := closing.orthogonal().normalized() if miss.length() < SKIN_M else miss.normalized()
		steering[pair[0]] = steering.get(pair[0], Vector2.ZERO) + side
		steering[pair[1]] = steering.get(pair[1], Vector2.ZERO) - side
	return steering


## Absorb the small single-precision residue from repeated velocity updates.
## Limit the tolerance to a fraction of one tick of available braking.
static func brake(velocity: Vector2, delta_speed: float) -> Vector2:
	var next := velocity.move_toward(Vector2.ZERO, delta_speed)
	return Vector2.ZERO if next.length() <= minf(0.0001, delta_speed * 0.001) else next


static func _needs_brakes(body: Dictionary, velocity: Vector2, arena: Rect2, dt: float) -> bool:
	var stop: Vector2 = body.position_m + velocity * (dt + velocity.length() / (2.0 * body.accel))
	var bounds := arena.grow(-body.radius_m)
	return stop != stop.clamp(bounds.position, bounds.end)


static func advance(bodies: Dictionary, proposed: Dictionary, arena: Rect2, dt: float) -> void:
	var pairs := neighbours(bodies)
	var steering := _avoid(bodies, proposed, pairs)
	for id in bodies:
		var body: Dictionary = bodies[id]
		var velocity: Vector2 = proposed[id]
		var original: Vector2 = body.velocity_mps
		if steering.has(id) and not velocity.is_zero_approx():
			var direction: Vector2 = steering[id]
			velocity = (original + direction.limit_length() * body.accel * dt).limit_length(body.speed_cap_mps)
			body.intervention = "avoid"
		if _needs_brakes(body, velocity, arena, dt):
			velocity = brake(original, body.accel * dt)
			body.intervention = "boundary"
		body.velocity_mps = velocity
	_integrate(bodies, pairs, arena, dt)


## Time of first contact along the relative motion segment. Include an
## inelastic fallback for starts too close for thrust alone to prevent impact.
static func _contact(a: Dictionary, b: Dictionary, seconds: float) -> float:
	var offset: Vector2 = b.position_m - a.position_m
	var relative: Vector2 = a.velocity_mps - b.velocity_mps
	var closing := offset.dot(relative)
	if closing <= 0.0:
		return INF
	var speed_sq := relative.length_squared()
	var closest := minf(seconds, closing / speed_sq)
	var radius: float = a.radius_m + b.radius_m
	if (offset - relative * closest).length_squared() > radius * radius:
		return INF
	var gap := offset.length_squared() - radius * radius
	var root := sqrt(maxf(0.0, closing * closing - speed_sq * gap))
	return maxf(0.0, gap / (closing + root) - SKIN_M / sqrt(speed_sq))


static func _wall(body: Dictionary, arena: Rect2) -> float:
	var bounds := arena.grow(-body.radius_m)
	var time := INF
	for axis in 2:
		var speed: float = body.velocity_mps[axis]
		if speed == 0.0:
			continue
		var edge := bounds.end[axis] if speed > 0.0 else bounds.position[axis]
		time = minf(time, (edge - body.position_m[axis]) / speed)
	return maxf(0.0, time)


## Stop at the earliest unavoidable contact and recheck the remaining
## fraction. Each contact removes at least one moving body from this step.
static func _integrate(bodies: Dictionary, pairs: Array, arena: Rect2, remaining: float) -> void:
	while remaining > 0.0:
		var earliest := INF
		var hit := []
		for id in bodies:
			var time := _wall(bodies[id], arena)
			if time < earliest:
				earliest = time
				hit = [id]
		for pair in pairs:
			var time := _contact(bodies[pair[0]], bodies[pair[1]], remaining)
			if time < earliest:
				earliest = time
				hit = pair
		var duration := minf(remaining, earliest)
		for id in bodies:
			var body: Dictionary = bodies[id]
			body.position_m += body.velocity_mps * duration
		if earliest > remaining:
			break
		for id in hit:
			bodies[id].velocity_mps = Vector2.ZERO
			bodies[id].intervention = "contact"
		remaining -= duration
