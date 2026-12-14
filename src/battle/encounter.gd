extends RefCounted
## Pure encounter rules. The campaign alone owns locks, IDs and the battle seed.

const DEFAULT_CAP := 20
const DETECTED := "detected"
const RESERVED := "reserved"
const DEPLOYMENT := "deployment"
const ACTIVE := "active"
const RESOLVED := "resolved"
const COMMITTED := "committed"
const CLOSED := "closed"
const CANCELLED := "cancelled"

const TRANSITIONS := {
	DETECTED: [RESERVED, CANCELLED],
	RESERVED: [DEPLOYMENT, CANCELLED],
	DEPLOYMENT: [ACTIVE, CANCELLED],
	ACTIVE: [RESOLVED],
	RESOLVED: [COMMITTED],
	COMMITTED: [CLOSED],
}


static func allows(phase: String, target: String) -> bool:
	return target in TRANSITIONS.get(phase, [])


## Canonicalise the trusted detector's proposed coalitions before looking up
## campaign participants. Never retain an input array or sort it in place.
static func sides_for(groups: Dictionary) -> Dictionary:
	if groups.size() < 2:
		return {}
	var sides := {}
	var seen := {}
	for side in groups:
		if not side is String or not side.is_valid_ascii_identifier():
			return {}
		if not groups[side] is Array or groups[side].is_empty():
			return {}
		var fleets: Array[String] = []
		for id in groups[side]:
			if not id is String or id.is_empty() or seen.has(id):
				return {}
			seen[id] = true
			fleets.append(id)
		fleets.sort()
		sides[side] = fleets
	sides.sort()
	return sides


## Interleave sorted fleet rosters so one large ally cannot take every slot.
static func _order(fleet_ids: Array, fleets: Dictionary) -> Array[String]:
	var order: Array[String] = []
	var pending := fleet_ids.duplicate()
	var index := 0
	while not pending.is_empty():
		var next_round := []
		for id in pending:
			var members: Array = fleets[id].ship_ids
			order.append(members[index])
			if members.size() > index + 1:
				next_round.append(id)
		pending = next_round
		index += 1
	return order


## Explicit selections are per side. An omitted side uses the same automatic
## policy regardless of who controls it. Every remaining hull is a reserve.
static func deployment(record: Dictionary, selections: Dictionary) -> Dictionary:
	var plan := {}
	for key in selections:
		if not key is String or not record.sides.has(key):
			return {}
	for side in record.sides:
		var order := _order(record.sides[side], record.fleets)
		var chosen := {}
		if selections.has(side):
			var ids: Variant = selections[side]
			if not ids is Array or ids.is_empty() or ids.size() > record.cap:
				return {}
			for id in ids:
				if not id is String or chosen.has(id) or not record.ships.has(id) or record.ships[id].side != side:
					return {}
				chosen[id] = true
		else:
			for id in order.slice(0, mini(order.size(), record.cap)):
				chosen[id] = true
		var deployed: Array[String] = []
		var reserves: Array[String] = []
		for id in order:
			if chosen.has(id):
				deployed.append(id)
			else:
				reserves.append(id)
		plan[side] = {"deployed": deployed, "reserves": reserves}
	return plan
