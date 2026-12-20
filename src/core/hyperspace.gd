extends RefCounted
## Single Kestrel course. Coordinates use milli-LY, distances and costs use millionths.
## Store the departure anchor and integrate from it, independently of frame or tick size.

const Logistics := preload("res://src/core/fleet_logistics.gd")
const UNIT := Logistics.FUEL_UNIT
const MLY_PER_LY := 1000
const MIN_PER_LY := 60
const FUEL_PER_LY := Logistics.FUEL_PER_LY
const MAX_COORD := 1000000000
const MAX_POINTS := 32
const MAX_CELLS := 256
const ARRIVAL := "hyperspace_arrived"
const PRIORITY := -9223372036854775808
const MAX_MINUTE := 9223372036854775807

var _anchor: Vector2i
var _debt := 0
var _legs: Array = []
var _storms: Array = []


func _init(origin: Vector2i) -> void:
	_anchor = origin


func active() -> bool:
	return not _legs.is_empty()


func eta() -> int:
	return _legs.back().arrival_min if active() else -1


static func _bounded(point: Vector2i, limit: int) -> bool:
	return absi(point.x) <= limit and absi(point.y) <= limit


## Clip the swept segment against one half-open 1 LY observation cell.
## Contacts at corners have zero length. A shared edge belongs to just one cell.
static func _crossing(start: Vector2i, delta: Vector2i, cell: Vector2i, distance: int) -> Dictionary:
	var enter := 0.0
	var leave := 1.0
	for axis in 2:
		var low: int = cell[axis] * MLY_PER_LY - start[axis]
		var high := low + MLY_PER_LY
		if delta[axis] == 0:
			if low > 0 or high <= 0:
				return {}
			continue
		var a := float(low) / delta[axis]
		var b := float(high) / delta[axis]
		enter = maxf(enter, minf(a, b))
		leave = minf(leave, maxf(a, b))
		if enter >= leave:
			return {}
	var first := roundi(enter * distance)
	var last := roundi(leave * distance)
	if first == last:
		return {}
	return {"cell": cell, "enter_uly": first, "leave_uly": last}


static func _distance(delta: Vector2i) -> int:
	return ceili(sqrt(float(delta.length_squared())) * 1000.0)


static func _leg(start: Vector2i, target: Vector2i, tick: int, cells: Array) -> Dictionary:
	var delta := target - start
	var distance := _distance(delta)
	var duration := ceili(float(distance * MIN_PER_LY) / UNIT)
	if tick > MAX_MINUTE - duration:
		return {"error_code": "time_overflow"}
	var crossings := []
	var exposure := 0
	for cell in cells:
		var hit := _crossing(start, delta, cell, distance)
		if not hit.is_empty():
			crossings.append(hit)
			exposure += hit.leave_uly - hit.enter_uly
	return {"from_mly": start, "to_mly": target, "depart_min": tick, "arrival_min": tick + duration,
			"minutes_per_ly": MIN_PER_LY, "distance_uly": distance, "exposure_uly": exposure,
			"crossings": crossings, "fuel_micro": (distance + exposure) * FUEL_PER_LY}


## Only the trusted observer context supplies known cells. Never consult the hidden galaxy.
func plan(points: Variant, known_storms: Array, now: int, fuel: int) -> Dictionary:
	if not points is Array or points.is_empty() or points.size() > MAX_POINTS:
		return {"error_code": "invalid_waypoints"}
	if known_storms.size() > MAX_CELLS:
		return {"error_code": "invalid_chart"}
	var unique := {}
	for cell in known_storms:
		if not cell is Vector2i or not _bounded(cell, 1000000) or unique.has(cell):
			return {"error_code": "invalid_chart"}
		unique[cell] = true
	var cells := unique.keys()
	cells.sort()
	var position := position_at(now)
	var tick := now
	var distance := 0
	var exposure := 0
	var legs := []
	for point in points:
		if not point is Vector2i or not _bounded(point, MAX_COORD) or point == position:
			return {"error_code": "invalid_waypoints"}
		var leg := _leg(position, point, tick, cells)
		if leg.has("error_code"):
			return leg
		legs.append(leg)
		distance += leg.distance_uly
		exposure += leg.exposure_uly
		position = point
		tick = leg.arrival_min
	var cost := (distance + exposure) * FUEL_PER_LY
	var remaining := fuel * UNIT - debt_at(now) - cost
	return {"error_code": "" if remaining >= 0 else "insufficient_fuel", "legs": legs,
			"arrival_min": tick, "distance_uly": distance, "exposure_uly": exposure,
			"fuel_micro": cost, "reserve_micro": remaining}


func remaining(now: int) -> Array:
	var points := []
	for leg in _legs:
		if leg.arrival_min > now:
			points.append(leg.to_mly)
	return points


func position_at(now: int) -> Vector2i:
	for leg in _legs:
		if now < leg.arrival_min:
			var delta: Vector2i = leg.to_mly - leg.from_mly
			var ratio: float = float(now - leg.depart_min) / (leg.arrival_min - leg.depart_min)
			return leg.from_mly + Vector2i(roundi(delta.x * ratio), roundi(delta.y * ratio))
	return _legs.back().to_mly if active() else _anchor


func _spent(now: int) -> int:
	var total := _debt
	for leg in _legs:
		if now >= leg.arrival_min:
			total += leg.fuel_micro
			continue
		# Charge the position a cancellation would keep, including coordinate rounding.
		var travelled := _distance(position_at(now) - leg.from_mly)
		var exposure := 0
		for hit in leg.crossings:
			exposure += maxi(0, mini(travelled, hit.leave_uly) - hit.enter_uly)
		total += (travelled + exposure) * FUEL_PER_LY
		break
	return total


func debt_at(now: int) -> int:
	return _spent(now) % UNIT


@warning_ignore("integer_division")
func units_spent(now: int) -> int:
	return _spent(now) / UNIT


func stop(now: int) -> void:
	_anchor = position_at(now)
	_debt = debt_at(now)
	_legs = []
	_storms = []


## Rescue uses external propulsion. Keep fractional fuel already consumed.
func tow_to(destination: Vector2i) -> void:
	assert(not active())
	_anchor = destination


func start(now: int, legs: Array) -> void:
	stop(now)
	_legs = legs.duplicate(true)
	for leg in _legs:
		for hit in leg.crossings:
			if hit.cell not in _storms:
				_storms.append(hit.cell)
	_storms.sort()


## Persist primitive coordinates and intersected observations. Rebuild derived legs on load.
func snapshot() -> Dictionary:
	var points := []
	for leg in _legs:
		points.append([leg.to_mly.x, leg.to_mly.y])
	var cells := []
	for cell in _storms:
		cells.append([cell.x, cell.y])
	return {"x_mly": _anchor.x, "y_mly": _anchor.y, "debt_micro": _debt,
			"depart_min": _legs[0].depart_min if active() else -1,
			"waypoints_mly": points, "storm_cells": cells}


## Restore into a fresh navigator. Never re-charge a partially completed leg.
func restore(data: Dictionary, now: int, fuel: int, capacity: int) -> bool:
	if data.debt_micro < 0 or data.debt_micro >= UNIT or not _bounded(_anchor, MAX_COORD):
		return false
	_debt = data.debt_micro
	if data.waypoints_mly.is_empty():
		return data.depart_min == -1 and data.storm_cells.is_empty() and fuel * UNIT >= _debt
	if data.depart_min < 0 or data.depart_min > now:
		return false
	var points := []
	var cells := []
	for point in data.waypoints_mly:
		points.append(Vector2i(point[0], point[1]))
	for cell in data.storm_cells:
		cells.append(Vector2i(cell[0], cell[1]))
	var course := plan(points, cells, data.depart_min, capacity)
	if not course.error_code.is_empty() or course.arrival_min <= now:
		return false
	start(data.depart_min, course.legs)
	var initial: int = fuel + units_spent(now)
	return (initial <= capacity and initial * UNIT >= _debt + course.fuel_micro
			and snapshot() == data)
