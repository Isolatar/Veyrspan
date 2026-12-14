extends RefCounted
## Encounter-local point pools. Neither a campaign entity nor a save record.

var hull: int
var armour: int
var power: int
var mounts := {}
var _fit: Dictionary
var _pools: Array[int] = []
var _ready: Array[int] = []
var _adapted := -1


func _init(fit: Dictionary) -> void:
	_fit = fit.duplicate(true)
	hull = int(fit.hull)
	armour = int(fit.armour)
	power = int(fit.power)
	for index in (4 if fit.shield.mode == "segmented" else 1):
		_pools.append(int(fit.shield.capacity))
		_ready.append(0)
	for id in _fit.mounts:
		mounts[id] = {"ammo": int(_fit.mounts[id].ammo), "ready_tick": 0, "state": "idle"}
	mounts.sort()


func recover(tick: int) -> void:
	if hull == 0:
		return
	power = mini(_fit.power, power + int(_fit.recovery))
	for index in _pools.size():
		if tick >= _ready[index]:
			_pools[index] = mini(_fit.shield.capacity, _pools[index] + int(_fit.shield.recharge))
	for slot in mounts.values():
		slot.state = "idle"


func mount(id: String) -> Dictionary:
	return _fit.mounts[id]


## Relative contact angle is measured from the receiving sprite's heading.
## Sector zero is centred on the bow. A shared pool has a single cooldown.
func _sector(angle: float) -> int:
	return posmod(floori((angle + PI / 4.0) / (PI / 2.0)), 4)


func _absorb_shield(points: int, multiplier: int, angle: float, tick: int) -> int:
	var shield: Dictionary = _fit.shield
	var sector := _sector(angle)
	var index := sector if shield.mode == "segmented" else 0
	if shield.mode == "directional" and absf(angle) > deg_to_rad(shield.arc_deg * 0.5) + 0.000001:
		return points
	if _pools[index] == 0:
		return points
	var capacity := _pools[index]
	if shield.mode == "adaptive":
		if sector == _adapted:
			capacity *= 2
		_adapted = sector
	var absorbed := mini(points * multiplier, capacity)
	var cost := ceili(0.5 * absorbed) if capacity > _pools[index] else absorbed
	_pools[index] -= cost
	_ready[index] = tick + int(shield.delay_ticks)
	return points - ceili(float(absorbed) / multiplier)


## One raw point is indivisible. A layer absorbing part of that point
## consumes it once. Carry only unspent points into the next layer.
func apply(points: int, profile: Dictionary, relative_angle: float, tick: int) -> Dictionary:
	if hull == 0 or points <= 0:
		return {}
	var old := _pools.duplicate()
	var left := _absorb_shield(points, int(profile.shield), wrapf(relative_angle, -PI, PI), tick)
	var shield_spent := 0
	for index in old.size():
		shield_spent += old[index] - _pools[index]
	var absorbed := mini(armour, left * int(profile.armour))
	armour -= absorbed
	left -= ceili(float(absorbed) / int(profile.armour))
	var loss := mini(hull, left * int(profile.hull))
	hull -= loss
	return {"shield": shield_spent, "armour": absorbed, "hull": loss, "disabled": hull == 0}


func snapshot() -> Dictionary:
	var slots := mounts.duplicate(true)
	for slot in slots.values():
		slot.make_read_only()
	slots.make_read_only()
	var pools := _pools.duplicate()
	pools.make_read_only()
	var record := {"hull": hull, "armour": armour, "power": power, "mode": _fit.shield.mode,
			"shield": pools, "adapted": _adapted, "mounts": slots}
	record.make_read_only()
	return record
