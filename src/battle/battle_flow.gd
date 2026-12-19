extends RefCounted
## Trusted driver for a single active encounter. The campaign still owns the
## reservation. Local conclusions cannot release locks or commit a result.

const Fighters := preload("res://src/battle/fighter_squadrons.gd")
const Result := preload("res://src/battle/battle_result.gd")
const Combat := preload("res://src/battle/tactical_combat.gd")
const Orders := Combat.Orders
const Motion := Combat.Motion
const SPEEDS := [0, 1, 2, 4]

var _encounter: Dictionary
var _starts := {}
var _combat: Combat
var _fighters: Fighters
var _orders: Orders
var _regions := {}
var _ships := {}
var _queues := {}
var _sides := {}
var _cap := 0
var _speed := 0
var _finished := false
var _winner := ""


static func _contains(region: Rect2, point: Vector2, radius: float) -> bool:
	var inner := region.grow(-radius)
	return inner.has_area() and point == point.clamp(inner.position, inner.end)


static func _valid_regions(regions: Dictionary, arena: Rect2, deployment: Dictionary) -> bool:
	if deployment.size() != regions.size():
		return false
	var checked: Array[Rect2] = []
	for side in deployment:
		var region: Variant = regions.get(side)
		if (not region is Rect2 or not region.is_finite() or not region.has_area()
				or not arena.encloses(region)):
			return false
		if (region.position.x != arena.position.x and region.position.y != arena.position.y
				and region.end.x != arena.end.x and region.end.y != arena.end.y):
			return false
		for other in checked:
			if other.intersects(region):
				return false
		checked.append(region)
	return true


## Supply the immutable campaign snapshot and a placement/fit for every hull.
## Only initial participants enter motion. Reserve positions are trusted berths.
func start(encounter: Dictionary, placements: Dictionary, arena: Rect2, regions: Dictionary,
		catalogue: Dictionary, fits: Dictionary, groups: Dictionary = {}, doctrines: Dictionary = {},
		carrier: Dictionary = {}) -> String:
	if _combat != null:
		return "already_started"
	if (encounter.get("phase") != "active" or not encounter.get("deployment") is Dictionary
			or not encounter.get("ships") is Dictionary or not encounter.get("cap") is int
			or encounter.cap <= 0 or placements.size() != encounter.ships.size()):
		return "invalid_encounter"
	if not _valid_regions(regions, arena, encounter.deployment):
		return "invalid_region"
	var deployed := {}
	var reserves := {}
	var roster := {}
	var queues := {}
	var sides := {}
	for side in encounter.deployment:
		var plan: Variant = encounter.deployment[side]
		if (not side is String or side.is_empty() or not plan is Dictionary
				or not plan.get("deployed") is Array or not plan.get("reserves") is Array):
			return "invalid_deployment"
		queues[side] = plan.reserves.duplicate()
		for id in plan.deployed + plan.reserves:
			var ship: Variant = encounter.ships.get(id)
			var body: Variant = placements.get(id)
			if (not id is String or roster.has(id) or not ship is Dictionary
					or ship.get("side") != side or not ship.get("controller_id") is String
					or not ship.get("fleet_id") is String or sides.get(ship.controller_id, side) != side):
				return "invalid_deployment"
			if not Motion.valid_body(body, arena):
				return "invalid_spawn"
			sides[ship.controller_id] = side
			var reserve: bool = id in plan.reserves
			if reserve:
				if not _contains(regions[side], body.position_m, body.radius_m):
					return "invalid_berth"
				reserves[id] = body
			else:
				deployed[id] = body
			roster[id] = {"actor": ship.controller_id, "side": side, "radius": body.radius_m,
					"state": "reserve" if reserve else "active"}
	if roster.size() != placements.size():
		return "invalid_deployment"
	var sim := Combat.new()
	var error := sim.start(encounter, deployed, arena, catalogue, fits, groups, doctrines, reserves)
	if not error.is_empty():
		return error
	var starts := {}
	for id in roster:
		starts[id] = Result.initial(encounter.ships[id], fits[id])
		if starts[id].is_empty():
			return "condition_mismatch"
	if not carrier.is_empty():
		var fighters := Fighters.new()
		if not fighters.start(carrier, encounter.ships, deployed, arena, catalogue.effects):
			return "invalid_carrier"
		_fighters = fighters
	_encounter = encounter
	_starts = starts
	_combat = sim
	_orders = sim.order_book()
	_cap = encounter.cap
	_regions = regions.duplicate()
	_ships = roster
	_queues = queues
	_sides = sides
	return ""


func _guard() -> String:
	if _combat == null:
		return "not_started"
	return "finished" if _finished else ""


## Single-player session controls. A speed is an integer count of 60 Hz
## simulation steps per driver interval. Never scale the physics delta.
func set_speed(speed: int) -> String:
	var error := _guard()
	if not error.is_empty():
		return error
	if speed not in SPEEDS:
		return "invalid_speed"
	_speed = speed
	return ""


func set_contacts(actor: String, tick: int, ids: Array) -> String:
	var error := _guard()
	return error if not error.is_empty() else _combat.set_contacts(actor, tick, ids)


## Confirmation comes from the session, outside the command payload.
func submit(actor: String, request: Variant, confirmed: bool = false) -> String:
	var error := _guard()
	if not error.is_empty():
		return error
	error = _orders.validate_envelope(actor, request, _fighters != null)
	if not error.is_empty():
		return error
	if request.scope == "squadron":
		error = _fighters.submit(actor, request.subject_id, request.order, _orders)
		if error == "":
			_orders.accept(actor, request.id)
		return error
	var kind: Variant = request.order.get("kind")
	if not kind is String:
		return "invalid_order"
	if kind in ["reinforce", "stand_down"]:
		if request.scope != "ship" or request.order.size() != 1:
			return "invalid_order"
		var id: String = request.subject_id
		if not _ships.has(id) or _ships[id].actor != actor:
			return "not_controller"
		var state: String = _ships[id].state
		if state != "reserve" and not (state == "queued" and kind == "stand_down"):
			return "not_reserve"
		if kind == "stand_down" and not confirmed:
			return "confirmation_required"
		_ships[id].state = "queued" if kind == "reinforce" else "stood_down"
		_orders.accept(actor, request.id)
		return ""
	if kind == "withdraw" and not confirmed:
		if request.scope == "fleet" or (request.scope == "selection" and _orders.covers_fleet(actor, request.subject_id)):
			return "confirmation_required"
	return _orders.submit(actor, request, _regions[_sides[actor]])


func _active_counts() -> Dictionary:
	var counts := {}
	for side in _queues:
		counts[side] = 0
	for ship in _ships.values():
		if ship.state == "active":
			counts[ship.side] += 1
	return counts


func observe(actor: String) -> Dictionary:
	if not _sides.has(actor):
		return {}
	var view := _combat.observe(actor).duplicate()
	var side: String = _sides[actor]
	var states := {}
	for id in view.conditions:
		states[id] = _ships[id].state
	states.make_read_only()
	view.participation = states
	view.contacts = _orders.contacts(actor)
	view.pulses = _combat.visible_pulses(actor, view.contacts)
	view.region_m = _regions[side]
	view.active_count = _active_counts()[side]
	view.cap = _cap
	if _fighters != null and actor == _fighters.actor:
		view.fighters = _fighters.observe(actor)
	view.speed = _speed
	view.outcome = "ongoing"
	if _finished:
		view.outcome = "draw" if _winner.is_empty() else ("victory" if _winner == side else "defeat")
	view.make_read_only()
	return view


func advance(expected_tick: int) -> String:
	var error := _guard()
	if not error.is_empty():
		return error
	if expected_tick != _orders.motion_frame().tick:
		return "stale_tick"
	for offset in _speed:
		error = _combat.step(expected_tick + offset, _fighters)
		if not error.is_empty():
			return error
		_departures()
		_reinforce()
		_check_outcome()
		if _finished:
			break
	return ""


func _departures() -> void:
	var frame := _orders.motion_frame()
	for id in _ships:
		var ship: Dictionary = _ships[id]
		if ship.state != "active":
			continue
		# Combat has already removed zero-hull ships, even inside the exit.
		if not frame.ships.has(id):
			ship.state = "disabled"
			if _fighters != null and id == _fighters.carrier:
				_fighters.depart("disabled")
		elif _orders.withdrawing(id) and _contains(_regions[ship.side], frame.ships[id].position_m, ship.radius):
			if _fighters != null and id == _fighters.carrier:
				if _fighters.airborne():
					continue
				_fighters.depart("retreated")
			_orders.retire(id)
			ship.state = "retreated"


func _contested(side: String) -> bool:
	var region: Rect2 = _regions[side]
	var bodies: Dictionary = _orders.motion_frame().ships
	for id in bodies:
		if _ships[id].side == side:
			continue
		var point: Vector2 = bodies[id].position_m
		if point.distance_to(point.clamp(region.position, region.end)) <= _ships[id].radius:
			return true
	return false


## Canonical alliance order determines priority regardless of submission order.
## A blocked berth leaves the hull queued and consumes no active slot.
func _reinforce() -> void:
	var counts := _active_counts()
	for side in _queues:
		if counts[side] >= _cap or _queues[side].is_empty() or _contested(side):
			continue
		for id in _queues[side]:
			if counts[side] >= _cap:
				break
			if _ships[id].state == "queued" and _orders.reinforce(id):
				_ships[id].state = "active"
				counts[side] += 1


func _check_outcome() -> void:
	var remaining := {}
	for ship in _ships.values():
		if ship.state in ["active", "queued", "reserve"]:
			remaining[ship.side] = true
	if remaining.size() > 1 or _combat.has_pending_effects():
		return
	_finished = true
	_winner = "" if remaining.is_empty() else remaining.keys()[0]
	_speed = 0


## Trusted campaign handoff only. Never expose a cross-controller record to UI.
func result() -> Result:
	if not _finished:
		return null
	var ends := {}
	for actor in _sides:
		var conditions: Dictionary = _combat.observe(actor).conditions
		for id in conditions:
			var last: Dictionary = conditions[id]
			var status: String = _ships[id].state
			if status == "active":
				status = "survived"
			elif status in ["reserve", "queued", "stood_down"]:
				status = "reserve"
			ends[id] = {"status": status, "hull": last.hull, "armour": last.armour,
					"ammo": Result.ammo(last.mounts)}
	return Result.new(_encounter, "tactical", _orders.motion_frame().tick, _winner, _starts, ends)
