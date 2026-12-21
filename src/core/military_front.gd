extends RefCounted
## Local fleet readings for one strategic exercise. Each sensor gets only
## its own contacts. Full positions enter through the simulation sampler.

const Diplomacy := preload("res://src/core/diplomacy.gd")
const Sensors := preload("res://src/core/sensor_log.gd")
const ENGAGE_KM := Sensors.Local.RAID_RADIUS

var relations: Diplomacy
var _stations := {}
var _reports := {}


func _init(book: Diplomacy) -> void:
	relations = book


## The scheduler supplies a complete, simultaneous sample of operational
## fleets. Clear live flags even when coverage ends within the same minute.
func sample(rows: Dictionary, minute: int) -> void:
	# A new fleet controller must not inherit the old observer's sightings.
	for fleet in _reports.keys():
		if _stations[fleet].actor != rows.get(fleet, {}).get("actor"):
			_reports.erase(fleet)
	_stations = rows.duplicate(true)
	_stations.sort()
	for observer in _reports.values():
		for previous in observer.values():
			previous.live = false
	for id in _stations:
		var own: Dictionary = _stations[id]
		var known: Dictionary = _reports.get_or_add(id, {})
		for target in _stations:
			var other: Dictionary = _stations[target]
			if own.actor == other.actor or own.system != other.system:
				continue
			if own.point.distance_squared_to(other.point) > Sensors.RANGE_KM * Sensors.RANGE_KM:
				continue
			known[target] = {"id": target, "controller": other.actor, "system": other.system,
					"point": other.point, "estimated_size": other.size_estimate, "seen_min": minute,
					"source": id, "live": true}
		known.sort()


func view(actor: String, fleet: String, minute: int) -> Dictionary:
	var station: Dictionary = _stations.get(fleet, {})
	if station.get("actor") != actor:
		return {}
	var contacts := []
	for row: Dictionary in _reports[fleet].values():
		var age: int = minute - row.seen_min
		var contact := row.duplicate()
		contact.live = row.live and age == 0
		contact.confidence = pow(0.5, float(age) / Sensors.HALF_LIFE_MIN)
		contact.uncertainty_km = mini(age, 1440) * 5
		contact.hostile = relations.at_war(actor, row.controller)
		contacts.append(contact)
	return {"fleet": fleet, "system": station.system, "point": station.point, "contacts": contacts}


## Fail closed at the encounter boundary, even for a stale or forged order.
## This exercise supports a single local attacker and defender.
func check(record: Dictionary, entities: Dictionary, minute: int) -> String:
	var sides: Dictionary = record.sides
	if sides.size() != 2 or sides.get("attack", []).size() != 1 or sides.get("defend", []).size() != 1:
		return "invalid_front"
	var source: String = sides.attack[0]
	var target: String = sides.defend[0]
	var own: Dictionary = _stations.get(source, {})
	var reading: Dictionary = _reports.get(source, {}).get(target, {})
	if (own.is_empty() or not reading.get("live", false) or reading.seen_min != minute
			or own.system != record.system_id or own.point != record.position_km
			or own.point.distance_squared_to(reading.point) > ENGAGE_KM * ENGAGE_KM
			or entities.get(source, {}).get("controller_id") != own.actor
			or entities.get(target, {}).get("controller_id") != reading.controller):
		return "no_live_contact"
	return "" if relations.at_war(own.actor, reading.controller) else "attack_prohibited"
