extends RefCounted
## The starter fleet's private observations. One stationary, unresolved emission
## represents the activity region. It is not evidence of any particular ship.

const Local := preload("res://src/core/local_navigation.gd")
const Travel := preload("res://src/core/hyperspace.gd")
const RANGE_KM := 1600
const SURVEY_MLY := 8000
const HALF_LIFE_MIN := 60

var _discoveries: Dictionary[String, bool] = {}
var _last_seen := -1
var _signal_system := ""


static func _position(system: Dictionary) -> Vector2i:
	return Vector2i(system.x_ly, system.y_ly) * Travel.MLY_PER_LY


## Public beacons identify charted geography only. A generated frontier star
## without a beacon must be surveyed. Names never determine entity identity.
static func _public(system: Dictionary) -> bool:
	return system.role != "frontier"


## Return true only when a scan adds a new discovery.
func scan_route(systems: Array, travel: Travel, first: int, last: int) -> bool:
	var before := _discoveries.size()
	# Sample the same campaign minutes for short and long advances. The fuel
	# budget bounds this interval to the lifetime of one hyperspace order.
	var unknown := []
	for system in systems:
		if not _public(system) and not _discoveries.has(system.id):
			unknown.append(system)
	if unknown.is_empty():
		return false
	for offset in range(last - first + 1):
		var point := travel.position_at(first + offset)
		for system in unknown:
			if point.distance_squared_to(_position(system)) <= SURVEY_MLY * SURVEY_MLY:
				_discoveries[system.id] = true
	return _discoveries.size() > before


static func _covered(point: Vector2i) -> bool:
	return point.distance_squared_to(Local.RAID_CENTRE) <= RANGE_KM * RANGE_KM


## Updates the reading timestamp on every sighting. Only first contact returns true.
func scan_local(system_id: String, local: Local, first: int, last: int) -> bool:
	var unseen := _last_seen == -1
	if _covered(local.position_at(last)):
		_last_seen = last
		_signal_system = system_id
	elif local.active():
		# Reverse search finds the last visible minute even on a full crossing.
		for minute in range(last - 1, first - 1, -1):
			if _covered(local.position_at(minute)):
				_last_seen = minute
				_signal_system = system_id
				break
	return unseen and _last_seen >= 0


func stars(systems: Array) -> Array:
	var visible := []
	for system in systems:
		if _public(system) or _discoveries.has(system.id):
			visible.append({"id": system.id, "name": system.name, "position_mly": _position(system)})
	return visible


func contacts(local: Dictionary, now: int) -> Array:
	if _last_seen < 0:
		return []
	var age := now - _last_seen
	var live: bool = (age == 0 and local.get("system_id", "") == _signal_system
			and _covered(local.position_km))
	return [{"system_id": _signal_system, "position_km": Local.RAID_CENTRE,
			"source": "Fleet sensors", "estimate": "Unresolved signal", "live": live,
			"seen_min": _last_seen, "age_min": age, "confidence": 0.8 * pow(0.5, float(age) / HALF_LIFE_MIN),
			"uncertainty_km": 50 + mini(age, 1440) * 5}]


func snapshot() -> Dictionary:
	if _discoveries.is_empty() and _last_seen == -1:
		return {}
	var ids := _discoveries.keys()
	ids.sort()
	return {"discovered": ids, "seen_min": _last_seen, "signal_system": _signal_system}


func restore(data: Dictionary, galaxy: Dictionary, now: int) -> bool:
	if data.is_empty():
		return true
	if data.seen_min < -1 or data.seen_min > now:
		return false
	if data.signal_system != ("" if data.seen_min == -1 else galaxy.hostile.system_id):
		return false
	var eligible := {}
	for system in galaxy.systems:
		if not _public(system):
			eligible[system.id] = true
	for id in data.discovered:
		if not id is String or not eligible.has(id):
			return false
		_discoveries[id] = true
	_last_seen = data.seen_min
	_signal_system = data.signal_system
	return snapshot() == data
