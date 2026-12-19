extends RefCounted
## A test carrier's squadrons share one exercise fleet's general supplies.
## Positions are formation centres. Fighters never enter the warship roster.

const Orders := preload("res://src/battle/fleet_orders.gd")
const DT := Orders.Motion.DT
const BUDGET := 8
const STRENGTH := 4
const VOLLEYS := 3
const TURNAROUND := 90
const SPEED := 155.0
const ACCEL := 355.0
const EXPOSURE := 65
const FLAK_RANGE := 95.0
const KINDS := ["auto", "intercept", "escort", "strike", "patrol", "recall"]

var carrier: String
var actor: String
var _arena: Rect2
var _wings := {}
var _initial: int
var _supplies: int
var _weapon: String
var _effect: Dictionary
var _departed := ""


func start(config: Dictionary, roster: Dictionary, bodies: Dictionary, arena: Rect2, effects: Dictionary) -> bool:
	if (not _wings.is_empty() or not config.get("carrier") is String or not bodies.has(config.carrier)
			or not config.get("supplies") is int or config.supplies < 0
			or not config.get("wings") is Dictionary or config.wings.is_empty()
			or config.wings.size() * STRENGTH > BUDGET or not config.get("weapon") is String
			or effects.get(config.weapon, {}).get("style") != "beam"):
		return false
	for id in config.wings:
		if (not id is String or not id.is_valid_ascii_identifier() or roster.has(id)
				or config.wings[id] not in ["guard", "attack"]):
			return false
	carrier = config.carrier
	actor = roster[carrier].controller_id
	_arena = arena
	_weapon = config.weapon
	_effect = effects[_weapon].duplicate()
	_initial = config.supplies
	_supplies = _initial
	var ids: Array = config.wings.keys()
	ids.sort()
	for id in ids:
		_wings[id] = {"doctrine": config.wings[id], "order": {"kind": "auto"}, "phase": "ready",
				"position_m": bodies[carrier].position_m, "velocity": Vector2.ZERO, "goal_m": null,
				"strength": STRENGTH, "ammo": VOLLEYS, "losses": 0, "replaced": 0, "exposure": 0,
				"ready_tick": 0, "service_tick": 0, "shots": 0, "effect": {}, "reason": ""}
	return true


func submit(controller: String, id: String, order: Dictionary, orders: Orders) -> String:
	if controller != actor or not _wings.has(id):
		return "not_controller"
	if _departed != "" or orders.withdrawing(carrier):
		return "carrier_unavailable"
	var wing: Dictionary = _wings[id]
	var kind: Variant = order.get("kind")
	if not kind is String or kind not in KINDS:
		return "invalid_order"
	if wing.phase == "grounded":
		return "insufficient_supplies"
	if kind in ["auto", "recall"]:
		if order.size() != 1:
			return "invalid_order"
	elif kind == "patrol":
		if (order.size() != 2 or not order.get("point_m") is Vector2
				or not order.point_m.is_finite() or not _arena.has_point(order.point_m)):
			return "invalid_destination"
	else:
		if order.size() != 2 or not order.get("target_id") is String:
			return "invalid_order"
		if kind == "escort":
			if not orders.observe(actor).ships.has(order.target_id):
				return "invalid_target"
		elif orders.contacts(actor).get(order.target_id, {}).get("friendly", true):
			return "invalid_target"
	wing.order = order.duplicate()
	wing.reason = ""
	return ""


static func _flying(wing: Dictionary) -> bool:
	return wing.phase in ["deployed", "returning"]


func airborne() -> bool:
	for wing in _wings.values():
		if _flying(wing):
			return true
	return false


func depart(status: String) -> void:
	if _departed != "":
		return
	_departed = status
	for wing in _wings.values():
		if status == "disabled":
			wing.losses += wing.strength
			wing.strength = 0
		wing.phase = status
		wing.goal_m = null
		wing.effect = {}


static func _nearest(origin: Vector2, contacts: Dictionary, radius: float) -> String:
	var best := ""
	var distance := radius * radius
	for id in contacts:
		if contacts[id].friendly:
			continue
		var gap := origin.distance_squared_to(contacts[id].position_m)
		if gap < distance:
			best = id
			distance = gap
	return best


## A defensive patrol engages only threats near its anchor. Intercept leads
## a known contact. Strike holds a direct pursuit until the contact is lost.
func _guide(wing: Dictionary, bodies: Dictionary, contacts: Dictionary, tick: int) -> String:
	var order: Dictionary = wing.order
	var anchor: Vector2 = bodies[carrier].position_m
	var target := ""
	var radius := 175.0
	match order.kind:
		"strike", "intercept":
			target = order.target_id
		"patrol":
			anchor = order.point_m
			radius = 115.0
		"escort":
			anchor = bodies[order.target_id].position_m
		"auto":
			if wing.doctrine == "attack":
				radius = INF
	if target == "":
		target = _nearest(anchor, contacts, radius)
	var goal := anchor + Vector2.from_angle(tick * 0.025) * 40.0
	if target != "":
		goal = contacts[target].position_m
		if order.kind == "intercept":
			goal += bodies[target].velocity_mps * minf(0.6, wing.position_m.distance_to(goal) / SPEED)
	wing.goal_m = goal.clamp(_arena.position, _arena.end)
	return target


func _fly(wing: Dictionary) -> void:
	var offset: Vector2 = wing.goal_m - wing.position_m
	var desired := offset.normalized() * minf(SPEED, sqrt(2.0 * ACCEL * offset.length()))
	wing.velocity = wing.velocity.move_toward(desired, ACCEL * DT)
	wing.position_m = (wing.position_m + wing.velocity * DT).clamp(_arena.position, _arena.end)


func _cost(wing: Dictionary) -> int:
	return STRENGTH - wing.strength + int(wing.ammo < VOLLEYS)


func _dock(wing: Dictionary, tick: int) -> void:
	wing.velocity = Vector2.ZERO
	wing.goal_m = null
	wing.exposure = 0
	wing.phase = "ready" if _cost(wing) == 0 else "servicing"
	wing.service_tick = tick + TURNAROUND


## Pay once for a full turnaround, in stable squadron ID order. Failure
## preserves the surviving craft and spent ammunition without overdrawing.
func _replenish(wing: Dictionary) -> void:
	var cost := _cost(wing)
	if cost > _supplies:
		wing.phase = "grounded"
		wing.reason = "insufficient_supplies"
		return
	_supplies -= cost
	wing.replaced += STRENGTH - wing.strength
	wing.strength = STRENGTH
	wing.ammo = VOLLEYS
	wing.phase = "ready"
	wing.reason = ""


func step(orders: Orders) -> Array:
	var shots := []
	if _departed != "":
		return shots
	var frame := orders.motion_frame()
	if not frame.ships.has(carrier):
		depart("disabled")
		return shots
	var home: Vector2 = frame.ships[carrier].position_m
	var contacts := orders.contacts(actor)
	var withdrawing := orders.withdrawing(carrier)
	for wing in _wings.values():
		if frame.tick >= wing.effect.get("until", 0):
			wing.effect = {}
		if not _flying(wing):
			wing.position_m = home
			if withdrawing or wing.phase == "grounded":
				continue
			if wing.phase == "servicing":
				if frame.tick < wing.service_tick:
					continue
				_replenish(wing)
				if wing.phase == "grounded":
					continue
			if wing.order.kind == "recall":
				continue
			wing.phase = "deployed"
		var order: Dictionary = wing.order
		if ((order.kind in ["strike", "intercept"] and not contacts.has(order.target_id))
				or (order.kind == "escort" and not frame.ships.has(order.target_id))):
			wing.order = {"kind": "recall"}
			wing.reason = "target_lost"
		if withdrawing or wing.order.kind == "recall" or wing.ammo == 0:
			wing.phase = "returning"
			if withdrawing:
				wing.reason = "withdrawing"
			wing.goal_m = home
			_fly(wing)
			if wing.position_m.distance_to(home) <= 12.0:
				wing.position_m = home
				_dock(wing, frame.tick)
			continue
		wing.phase = "deployed"
		var target := _guide(wing, frame.ships, contacts, frame.tick)
		_fly(wing)
		# Exercise flak is a shared exposure rate, independent of ship guns.
		if _nearest(wing.position_m, contacts, FLAK_RANGE) != "":
			wing.exposure += 1
			if wing.exposure >= EXPOSURE:
				wing.exposure = 0
				wing.strength -= 1
				wing.losses += 1
				if wing.strength == 0:
					_dock(wing, frame.tick)
					continue
		if target == "" or frame.tick < wing.ready_tick:
			continue
		var delta: Vector2 = contacts[target].position_m - wing.position_m
		if delta.length() > _effect.range_m:
			continue
		wing.ready_tick = frame.tick + _effect.cooldown_ticks
		wing.ammo -= 1
		wing.shots += 1
		wing.effect = {"from": wing.position_m, "to": contacts[target].position_m, "until": frame.tick + 8}
		shots.append({"source": carrier, "effect_id": _weapon, "point": wing.position_m,
				"direction": delta.normalized(), "remaining_m": delta.length(), "strength": wing.strength})
		if wing.ammo == 0:
			wing.phase = "returning"
			wing.reason = "depleted"
	return shots


func observe(controller: String) -> Dictionary:
	if controller != actor:
		return {}
	var rows := {}
	var active := 0
	var losses := 0
	for id in _wings:
		var w: Dictionary = _wings[id]
		var effect: Dictionary = w.effect.duplicate()
		effect.make_read_only()
		var row := {"doctrine": w.doctrine, "kind": w.order.kind, "phase": w.phase, "position_m": w.position_m,
				"heading_rad": w.velocity.angle(), "goal_m": w.goal_m, "strength": w.strength, "ammo": w.ammo,
				"losses": w.losses, "replaced": w.replaced, "shots": w.shots, "reason": w.reason,
				"airborne": _flying(w), "cost": _cost(w), "effect": effect}
		if _flying(w):
			active += w.strength
		losses += w.losses
		row.make_read_only()
		rows[id] = row
	rows.make_read_only()
	var view := {"carrier": carrier, "wings": rows, "airborne": active, "budget": BUDGET,
			"supplies": _supplies, "spent": _initial - _supplies, "losses": losses}
	view.make_read_only()
	return view
