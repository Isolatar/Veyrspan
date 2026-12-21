extends RefCounted
## Translate installed equipment into phases for delegated engagements.

const Resolver := preload("res://src/battle/auto_resolver.gd")
const Registry := preload("res://src/content/content_registry.gd")
const ARMOUR := 20
const SHIELD := 20
const AMMO := 60


static func catalogue(weapons: Dictionary) -> Dictionary:
	var effects := {}
	for id in weapons:
		var item: Dictionary = weapons[id]
		# Delegation samples one phase per second. PD has no ship target.
		effects[id] = {"style": "beam", "range_m": item.range_m, "speed_mps": 0,
				"cooldown_ticks": ceili(item.cycle_ms * 0.06), "power": item.power,
				"points": item.damage, "damage_id": "haven:standard"}
	return {"effects": effects, "damage": {"haven:standard": {"shield": 1, "armour": 1, "hull": 1}}}


static func fit(ship: Dictionary, hp: int, weapons: Dictionary) -> Dictionary:
	var prior: Dictionary = ship.get("condition", {})
	var mounts := {}
	var shield: bool = ship.installed.has("shield")
	var power := 0
	for slot in ship.installed:
		var key: String = ship.installed[slot]
		if not weapons.has(key):
			continue
		var item: Dictionary = weapons[key]
		power += item.power
		var ammo: int = prior.get("ammo", {}).get(slot, AMMO)
		mounts[slot] = {"effect_id": key, "ammo": ammo, "offset_m": Vector2.ZERO, "bearing_deg": 0,
				"arc_deg": 180}
	return {"hull": hp, "armour": prior.get("armour", ARMOUR), "power": power, "recovery": power,
			"shield": {"mode": "directional" if shield else "none", "capacity": SHIELD if shield else 0,
					"arc_deg": 120 if shield else 360, "delay_ticks": 0, "recharge": 0}, "mounts": mounts}


static func resolve(encounter: Dictionary, ships: Registry, roster: Dictionary, policies: Dictionary) -> Resolver.Result:
	var weapons := {}
	var defensive := []
	for key in ships.ids():
		var item := ships.definition(key)
		if item.kind == "weapon":
			weapons[key] = item
			if item.family == "point_defence":
				defensive.append(key)
	var fits := {}
	for id in encounter.ships:
		var hp: int = ships.definition(roster[id].hull_id).hull_hp
		# A returning ship carries its committed hull damage into the next fight.
		var ship: Dictionary = encounter.ships[id]
		fits[id] = fit(ship, ship.get("condition", {}).get("hull", ship.get("service_hull", hp)), weapons)
	return Resolver.resolve(encounter, catalogue(weapons), fits, policies, false, defensive)
