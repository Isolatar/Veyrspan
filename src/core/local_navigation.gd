extends RefCounted
## One local movement leg. The galaxy supplies a system ID and a static
## encounter region. No scene, wall clock or sensor data enters the simulation.

const Travel := preload("res://src/core/hyperspace.gd")
const ARRIVAL := "local_arrived"
const ENCOUNTER := "local_encounter"
const SPEED_KM_MIN := 1000
const LIMIT_KM := 100000
const DOCK_KM := 100
const RAID_CENTRE := Vector2i(2500, 0)
const RAID_RADIUS := 100

var anchor: Vector2i
var target: Vector2i
var depart_min := -1
var approach_id := ""
var hostile_controllers: Array[String] = []
# Rebuilt from the committed leg. Do not disclose a future encounter to a view.
var eta := -1
var deadline := -1
var event_type := ""
var _stop: Vector2i


func _init(origin: Vector2i = Vector2i.ZERO) -> void:
	reset(origin)


static func port_position(station_id: String) -> Vector2i:
	# Stable placement until authored orbital coordinates are available.
	var offset := station_id.sha256_text().left(4).hex_to_int() % 4001 - 2000
	return Vector2i(6000, offset)


static func bounded(point: Vector2i) -> bool:
	return absi(point.x) <= LIMIT_KM and absi(point.y) <= LIMIT_KM


func active() -> bool:
	return depart_min >= 0


func reset(point: Vector2i) -> void:
	anchor = point
	target = point
	depart_min = -1
	approach_id = ""
	eta = -1
	deadline = -1
	event_type = ""


func position_at(now: int) -> Vector2i:
	if not active():
		return anchor
	if now >= deadline:
		return _stop
	return _point(anchor, target - anchor, float(now - depart_min) / (eta - depart_min))


static func _point(start: Vector2i, delta: Vector2i, fraction: float) -> Vector2i:
	return start + Vector2i(roundi(delta.x * fraction), roundi(delta.y * fraction))


## First entry of the entire segment into a closed disc, including tangency.
## Starting inside allows departure without firing repeatedly. Use 64-bit
## scalars for the determinant and reject distant lines before squaring it.
static func entry(start: Vector2i, end: Vector2i, centre: Vector2i, radius: int) -> float:
	var d := end - start
	var offset := centre - start
	var length_sq := d.length_squared()
	var along := offset.x * d.x + offset.y * d.y
	if length_sq == 0 or along <= 0 or offset.length_squared() <= radius * radius:
		return -1.0
	if along >= length_sq and end.distance_squared_to(centre) > radius * radius:
		return -1.0
	var cross := offset.x * d.y - offset.y * d.x
	if absi(cross) > radius * (absi(d.x) + absi(d.y)):
		return -1.0
	var discriminant := radius * radius * length_sq - cross * cross
	if discriminant < 0:
		return -1.0
	return (along - sqrt(float(discriminant))) / length_sq


## Prepare a detached candidate. Only install it once the deadline is reserved.
func plan(destination: Vector2i, station_id: String, now: int, raider_space: bool) -> String:
	if not bounded(destination) or destination == anchor:
		return "invalid_destination"
	var duration := ceili(sqrt(float(anchor.distance_squared_to(destination))) / SPEED_KM_MIN)
	if now > Travel.MAX_MINUTE - duration:
		return "time_overflow"
	depart_min = now
	target = destination
	approach_id = station_id
	eta = now + duration
	deadline = eta
	event_type = ARRIVAL
	_stop = target
	if raider_space:
		var fraction := entry(anchor, target, RAID_CENTRE, RAID_RADIUS)
		if fraction >= 0.0:
			event_type = ENCOUNTER
			deadline = now + maxi(1, ceili(duration * fraction))
			_stop = _point(anchor, target - anchor, fraction)
			# Snap into the disc if rounding put the contact just outside it.
			if _stop.distance_squared_to(RAID_CENTRE) > RAID_RADIUS * RAID_RADIUS:
				_stop += (RAID_CENTRE - _stop).sign()
	return ""


func snapshot() -> Dictionary:
	return {"x_km": anchor.x, "y_km": anchor.y, "target_x_km": target.x, "target_y_km": target.y,
			"depart_min": depart_min, "approach_id": approach_id,
			"hostile_controllers": hostile_controllers.duplicate()}


static func system_at(systems: Array, position_mly: Vector2i) -> String:
	for system in systems:
		if Vector2i(system.x_ly, system.y_ly) * Travel.MLY_PER_LY == position_mly:
			return system.id
	return ""


func port_info(id: String, controller: String, berth: String, now: int) -> Dictionary:
	var point := port_position(id)
	var nearby := point.distance_squared_to(position_at(now)) <= DOCK_KM * DOCK_KM
	var hostile := controller in hostile_controllers
	var docked := berth == id
	return {"error_code": "", "station_id": id, "position_km": point, "hostile": hostile,
			"in_range": nearby, "docked": docked,
			"can_dock": not hostile and nearby and not active() and berth.is_empty(),
			"services": ["resupply"] if docked and not hostile else []}


## The codec validates primitive types before reconstruction. Resolve references
## against the saved world and rebuild the exact first-contact deadline.
static func restore(data: Dictionary, now: int, galaxy: Dictionary, entities: Dictionary,
		system_id: String) -> RefCounted:
	var start := Vector2i(data.x_km, data.y_km)
	var end := Vector2i(data.target_x_km, data.target_y_km)
	var local := new(start)
	for id in data.hostile_controllers:
		if not id is String or not galaxy.factions.any(func(f: Dictionary) -> bool: return f.id == id):
			return null
		if not local.hostile_controllers.is_empty() and local.hostile_controllers.back() >= id:
			return null
		local.hostile_controllers.append(id)
	var berth: String = galaxy.player.station_id
	if not berth.is_empty():
		if entities[berth].territory_id != system_id or start != port_position(berth):
			return null
	if system_id.is_empty() and start != Vector2i.ZERO:
		return null
	if data.depart_min != -1:
		if data.depart_min < 0 or data.depart_min > now or not berth.is_empty() or system_id.is_empty():
			return null
		var id: String = data.approach_id
		if not id.is_empty():
			if not galaxy.stations.any(func(s: Dictionary) -> bool: return s.id == id):
				return null
			if (entities[id].territory_id != system_id or port_position(id) != end
					or entities[id].controller_id in local.hostile_controllers):
				return null
		if local.plan(end, id, data.depart_min, system_id == galaxy.hostile.system_id) != "" or local.deadline <= now:
			return null
	return local if local.snapshot() == data else null
