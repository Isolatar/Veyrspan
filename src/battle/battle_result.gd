extends RefCounted
## Internal handoff from either resolver. Views never submit battle outcomes.

const MAX_MINUTES := 60
const TICKS_PER_MINUTE := 3600
const LIMIT := 1000000
const COUNTERS := ["initial_hull", "hull", "initial_armour", "armour", "xp"]
const FIELDS := ["encounter_id", "result_id", "system_id", "mode", "ticks", "minutes", "winner", "ships"]
const SHIP_FIELDS := ["fleet_id", "controller_id", "legal_owner_id", "side", "status", "wreck_id",
		"initial_ammo", "ammo"] + COUNTERS

var _source: Dictionary
var _record: Dictionary


## Only a trusted deployment can opt a vessel into surrender.
static func yields_at(ship: Dictionary, initial_hp: int, remaining_hp: int) -> bool:
	return remaining_hp > 0 and remaining_hp * 100 <= initial_hp * ship.get("surrender_percent", 0)


static func duration(ticks: int) -> int:
	return clampi(ceili(float(ticks) / TICKS_PER_MINUTE), 1, MAX_MINUTES)


static func _key(encounter_id: String, ship_id: String = "") -> String:
	var prefix := "result_" if ship_id.is_empty() else "wreck_"
	return prefix + JSON.stringify([encounter_id, ship_id]).sha256_text()


static func ammo(mounts: Dictionary) -> Dictionary:
	var counts := {}
	for slot in mounts:
		counts[slot] = int(mounts[slot].ammo)
	return counts


## Persistent battle wear cannot be reset by supplying a new fixture.
static func initial(ship: Dictionary, fit: Dictionary) -> Dictionary:
	var state := {"hull": int(fit.hull), "armour": int(fit.armour), "ammo": ammo(fit.mounts)}
	if ship.get("service_hull", state.hull) != state.hull:
		return {}
	return state if ship.get("condition", state) == state else {}


func _init(source: Dictionary, mode: String, ticks: int, winner: String,
		starts: Dictionary, ends: Dictionary) -> void:
	_source = source
	var rows := {}
	for id in source.ships:
		var ship: Dictionary = source.ships[id]
		var before: Dictionary = starts[id]
		var after: Dictionary = ends[id]
		rows[id] = {"fleet_id": ship.fleet_id, "controller_id": ship.controller_id,
				"legal_owner_id": ship.legal_owner_id, "side": ship.side, "status": after.status,
				"initial_hull": before.hull, "initial_armour": before.armour, "initial_ammo": before.ammo,
				"hull": after.hull, "armour": after.armour, "ammo": after.ammo,
				"xp": 0 if after.status == "reserve" else 1,
				"wreck_id": _key(source.id, id) if after.status == "disabled" else ""}
	rows.sort()
	_record = {"encounter_id": source.id, "result_id": _key(source.id), "system_id": source.system_id,
			"mode": mode, "ticks": ticks, "minutes": duration(ticks), "winner": winner, "ships": rows}
	_record = _record.duplicate(true)
	_seal(_record)


static func _seal(data: Dictionary) -> void:
	for value in data.values():
		if value is Dictionary:
			_seal(value)
	data.make_read_only()


func record() -> Dictionary:
	return _record


func matches(encounter: Dictionary) -> bool:
	if not is_same(_source, encounter) or encounter.get("phase") != "active":
		return false
	if (encounter.id != _record.encounter_id or encounter.system_id != _record.system_id
			or encounter.ships.size() != _record.ships.size()):
		return false
	var active := {}
	for id in encounter.ships:
		var ship: Dictionary = encounter.ships[id]
		var row: Dictionary = _record.ships.get(id, {})
		if (row.get("side") != ship.side or row.get("fleet_id") != ship.fleet_id
				or row.get("controller_id") != ship.controller_id or row.get("legal_owner_id") != ship.legal_owner_id):
			return false
		if id in encounter.deployment[ship.side].deployed and row.status == "reserve":
			return false
		if row.status == "surrendered" and not yields_at(ship, row.initial_hull, row.hull):
			return false
		if row.status == "survived":
			active[ship.side] = active.get(ship.side, 0) + 1
			if active[ship.side] > encounter.cap:
				return false
	return true


static func _shape(value: Variant, fields: Array) -> bool:
	return value is Dictionary and value.size() == fields.size() and value.has_all(fields)


static func _valid_row(row: Variant, allow_surrender: bool) -> bool:
	if not _shape(row, SHIP_FIELDS) or row.status not in ["survived", "disabled", "retreated", "reserve", "surrendered"]:
		return false
	if row.status == "surrendered" and (not allow_surrender or row.hull == row.initial_hull):
		return false
	for field in ["side", "fleet_id", "controller_id", "legal_owner_id"]:
		if not row[field] is String or row[field].is_empty():
			return false
	for field in COUNTERS:
		if not row[field] is int or row[field] < 0 or row[field] > LIMIT:
			return false
	if (row.initial_hull == 0 or row.hull > row.initial_hull or row.armour > row.initial_armour
			or (row.status == "disabled") != (row.hull == 0)
			or not row.initial_ammo is Dictionary or not row.ammo is Dictionary
			or row.initial_ammo.size() != row.ammo.size()):
		return false
	for slot in row.initial_ammo:
		if (not slot is String or not slot.is_valid_ascii_identifier()
				or not row.initial_ammo[slot] is int or not row.ammo.get(slot) is int
				or row.initial_ammo[slot] > LIMIT or row.ammo[slot] < 0 or row.ammo[slot] > row.initial_ammo[slot]):
			return false
	if row.status == "reserve":
		return (row.xp == 0 and row.hull == row.initial_hull and row.armour == row.initial_armour
				and row.ammo == row.initial_ammo)
	return row.xp == 1


## Recheck the same invariants at commit and on load. Legal title stays on
## the original record, including disabled hulls awaiting later recovery.
static func valid(data: Variant, entities: Dictionary, latest: Dictionary, allow_surrender := false) -> bool:
	if (not _shape(data, FIELDS) or data.mode not in ["tactical", "delegated"]
			or not data.encounter_id is String or data.result_id != _key(data.encounter_id)
			or not data.ticks is int or data.ticks <= 0 or not data.minutes is int
			or duration(data.ticks) != data.minutes or not data.ships is Dictionary
			or not data.system_id is String or not entities.has(data.system_id)):
		return false
	var contenders := {}
	var sides := {}
	var deployed := {}
	for id in data.ships:
		var row: Variant = data.ships[id]
		if not id is String or not _valid_row(row, allow_surrender):
			return false
		var ship: Dictionary = entities.get(id, {})
		var fleet: Dictionary = entities.get(row.fleet_id, {})
		if (ship.get("fleet_id") != row.fleet_id or ship.get("legal_owner_id") != row.legal_owner_id
				or fleet.get("controller_id") != row.controller_id or not row.side.is_valid_ascii_identifier()
				or sides.get(row.controller_id, row.side) != row.side):
			return false
		sides[row.controller_id] = row.side
		if row.status != "reserve":
			deployed[row.side] = true
		if row.status == "survived":
			contenders[row.side] = true
		if row.wreck_id != (_key(data.encounter_id, id) if row.hull == 0 else ""):
			return false
		if latest.has(id):
			var prior: Dictionary = latest[id]
			if prior.hull != row.initial_hull or (prior.has("armour") and (
					prior.armour != row.initial_armour or prior.ammo != row.initial_ammo)):
				return false
	for side in sides.values():
		if not deployed.has(side):
			return false
	return (deployed.size() >= 2 and contenders.size() <= 1
			and data.winner == ("" if contenders.is_empty() else contenders.keys()[0]))


## No opposing ship IDs, positions, ownership records or random data.
static func report(data: Dictionary, actor: String) -> Dictionary:
	var rows := {}
	var side := ""
	var losses := 0
	var xp := 0
	for id in data.ships:
		var row: Dictionary = data.ships[id]
		if row.controller_id != actor:
			continue
		side = row.side
		rows[id] = {"status": row.status, "hull": row.hull, "initial_hull": row.initial_hull,
				"armour": row.armour, "initial_armour": row.initial_armour, "xp": row.xp}
		losses += int(row.status == "disabled")
		xp += row.xp
	if rows.is_empty():
		return {}
	rows.sort()
	var outcome := "draw" if data.winner.is_empty() else ("victory" if side == data.winner else "defeat")
	var view := {"result_id": data.result_id, "outcome": outcome, "mode": data.mode, "minutes": data.minutes,
			"ticks": data.ticks, "ships": rows, "disabled": losses, "xp": xp}
	_seal(view)
	return view
