extends RefCounted
## Seeded coarse delegation for a trusted active snapshot. No world writes.
## Each phase samples the same fictional effects as the tactical fixtures.

const Result := preload("res://src/battle/battle_result.gd")
const Combat := preload("res://src/battle/tactical_combat.gd")
const PHASE_TICKS := 60
const MAX_PHASES := 60

var _rng := RandomNumberGenerator.new()
var _ships := {}
var _order := []
var _starts := {}
var _waiting := {}
var _catalogue: Dictionary
var _defensive_effects: Array


## Use a fresh resolver for every attempt, including replay.
static func resolve(encounter: Dictionary, catalogue: Dictionary, fits: Dictionary,
		policies: Dictionary = {}, reinforce: bool = true, defensive_effects: Array = []) -> Result:
	if (encounter.get("phase") != "active" or not Combat.Profiles.valid_catalogue(catalogue)
			or fits.size() != encounter.ships.size()):
		return null
	var sim := new()
	for fleet in policies:
		var policy: Variant = policies[fleet]
		if (not encounter.fleets.has(fleet) or not policy is Dictionary or policy.size() != 2
				or not policy.get("distance_m") is int or policy.distance_m < 1 or policy.distance_m > Result.LIMIT
				or not policy.get("retreat_percent") is int or policy.retreat_percent < 0 or policy.retreat_percent > 100):
			return null
	sim._rng.seed = encounter.battle_seed
	sim._catalogue = catalogue
	sim._defensive_effects = defensive_effects
	for side in encounter.deployment:
		var plan: Dictionary = encounter.deployment[side]
		sim._waiting[side] = plan.reserves.duplicate() if reinforce else []
		for id in plan.deployed + plan.reserves:
			# No position simulation in delegation. Offsets remain bounded data.
			if not Combat.Profiles.valid_ship(fits.get(id), catalogue.effects, Result.LIMIT):
				return null
			var ship: Dictionary = encounter.ships[id]
			var start := Result.initial(ship, fits[id])
			if start.is_empty():
				return null
			sim._starts[id] = start
			sim._ships[id] = {"side": side, "condition": Combat.Condition.new(fits[id]),
					"status": "active" if id in plan.deployed else "reserve",
					"policy": policies.get(ship.fleet_id, {"distance_m": 80, "retreat_percent": 20})}
	sim._order = sim._ships.keys()
	sim._order.sort()
	return sim._run(encounter)


func _run(encounter: Dictionary) -> Result:
	var active := _active()
	var phases := 0
	while active.size() > 1 and phases < MAX_PHASES:
		phases += 1
		var contacts := []
		for id in _order:
			var ship: Dictionary = _ships[id]
			if ship.status == "active":
				_collect(ship, active, phases * PHASE_TICKS, contacts)
		# Resolve the whole batch, including simultaneous losses.
		for contact in contacts:
			var condition: Combat.Condition = _ships[contact.target].condition
			var effect: Dictionary = contact.effect
			condition.apply(int(effect.points), _catalogue.damage[effect.damage_id], 0.0, phases * PHASE_TICKS)
		for id in _order:
			var ship: Dictionary = _ships[id]
			if ship.status != "active":
				continue
			var hp: int = ship.condition.hull
			if hp == 0:
				ship.status = "disabled"
			elif Result.yields_at(encounter.ships[id], _starts[id].hull, hp):
				ship.status = "surrendered"
			elif hp * 100 <= _starts[id].hull * ship.policy.retreat_percent:
				ship.status = "retreated"
		active = _active()
		for side in _waiting:
			var slots: int = encounter.cap - active.get(side, []).size()
			for index in mini(slots, _waiting[side].size()):
				var entrant: String = _waiting[side].pop_front()
				_ships[entrant].status = "active"
		active = _active()
	var winner: String = active.keys()[0] if active.size() == 1 else ""
	var ends := {}
	for id in _order:
		var ship: Dictionary = _ships[id]
		var status: String = ship.status
		if status == "active":
			status = "survived" if ship.side == winner else "retreated"
		var condition: Combat.Condition = ship.condition
		ends[id] = {"status": status, "hull": condition.hull, "armour": condition.armour,
				"ammo": Result.ammo(condition.mounts)}
	return Result.new(encounter, "delegated", phases * PHASE_TICKS, winner, _starts, ends)


func _active() -> Dictionary:
	var sides := {}
	for id in _order:
		if _ships[id].status == "active":
			sides.get_or_add(_ships[id].side, []).append(id)
	return sides


func _collect(ship: Dictionary, active: Dictionary, tick: int, contacts: Array) -> void:
	var opponents := []
	for side in active:
		if side != ship.side:
			opponents.append_array(active[side])
	var target: String = opponents[_rng.randi_range(0, opponents.size() - 1)]
	var condition: Combat.Condition = ship.condition
	condition.recover(tick)
	for key in condition.mounts:
		var slot: Dictionary = condition.mounts[key]
		var effect_id: String = condition.mount(key).effect_id
		if effect_id in _defensive_effects:
			continue
		var effect: Dictionary = _catalogue.effects[effect_id]
		if (slot.ammo == 0 or effect.power > condition.power or tick < slot.ready_tick
				or effect.range_m < maxf(ship.policy.distance_m, _ships[target].policy.distance_m)):
			continue
		condition.power -= int(effect.power)
		slot.ammo -= 1
		slot.ready_tick = tick + int(effect.cooldown_ticks)
		contacts.append({"target": target, "effect": effect})
