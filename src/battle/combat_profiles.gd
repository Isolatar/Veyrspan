extends RefCounted
## Data-only tactical definitions. Accept whole JSON numbers without silently
## truncating a fractional cost or allowing unbounded resource arithmetic.

const LIMIT := 1000000
const MODES := ["none", "directional", "full", "adaptive", "segmented"]
const EFFECT := ["style", "range_m", "speed_mps", "cooldown_ticks", "power", "points", "damage_id"]
const SHIELD := ["mode", "capacity", "arc_deg", "recharge", "delay_ticks"]
const SHIP := ["hull", "armour", "power", "recovery", "shield", "mounts"]
const MOUNT := ["effect_id", "offset_m", "bearing_deg", "arc_deg", "ammo"]


static func _shape(data: Variant, keys: Array) -> bool:
	return data is Dictionary and data.size() == keys.size() and data.has_all(keys)


static func _whole(value: Variant, low: int = 0, high: int = LIMIT) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == floor(value)


static func _key(value: Variant) -> bool:
	if not value is String:
		return false
	var parts: PackedStringArray = value.split(":")
	return parts.size() == 2 and parts[0].is_valid_ascii_identifier() and parts[1].is_valid_ascii_identifier()


static func valid_catalogue(data: Dictionary) -> bool:
	if (not _shape(data, ["damage", "effects"]) or not data.damage is Dictionary
			or not data.effects is Dictionary):
		return false
	for id in data.damage:
		var profile: Variant = data.damage[id]
		if not _key(id) or not _shape(profile, ["shield", "armour", "hull"]):
			return false
		for field in profile:
			if not _whole(profile[field], 1):
				return false
	for id in data.effects:
		var effect: Variant = data.effects[id]
		if not _key(id) or not _shape(effect, EFFECT):
			return false
		if (not _key(effect.damage_id) or not data.damage.has(effect.damage_id)
				or not _whole(effect.range_m, 1) or not _whole(effect.cooldown_ticks, 1)
				or not _whole(effect.power) or not _whole(effect.points, 1)):
			return false
		match effect.style:
			"pulse":
				if not _whole(effect.speed_mps, 1):
					return false
			"beam":
				if not _whole(effect.speed_mps, 0, 0):
					return false
			_: return false
	return true


static func _valid_shield(data: Variant) -> bool:
	if (not _shape(data, SHIELD) or data.mode not in MODES or not _whole(data.capacity)
			or not _whole(data.arc_deg, 1, 360) or not _whole(data.recharge)
			or not _whole(data.delay_ticks)):
		return false
	if data.mode == "none":
		return data.capacity == 0 and data.recharge == 0
	return data.capacity > 0 and (data.mode == "directional" or data.arc_deg == 360)


static func valid_ship(data: Variant, effects: Dictionary, radius_m: float) -> bool:
	if (not _shape(data, SHIP) or not _whole(data.hull, 1) or not _whole(data.armour)
			or not _whole(data.power) or not _whole(data.recovery) or not _valid_shield(data.shield)
			or not data.mounts is Dictionary):
		return false
	for id in data.mounts:
		var slot: Variant = data.mounts[id]
		if not id is String or not id.is_valid_ascii_identifier() or not _shape(slot, MOUNT):
			return false
		if (not _key(slot.effect_id) or not effects.has(slot.effect_id)
				or not slot.offset_m is Vector2 or not slot.offset_m.is_finite()
				or slot.offset_m.length() > radius_m or not _whole(slot.ammo)
				or not _whole(slot.arc_deg, 1, 360) or not _whole(slot.bearing_deg, -180, 180)):
			return false
	return true
