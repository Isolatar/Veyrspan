extends RefCounted
## Shared world records for foundation, fixture and generated campaigns. Only primitive values cross this boundary.

const Galaxy := preload("res://src/core/galaxy.gd")
const World := preload("res://src/core/world_state.gd")
const CLOCK_COUNTERS := ["now_min", "target_min", "sequence"]
const EVENT_COUNTERS := ["tick", "priority", "sequence"]
# Restore in dependency order, independent of file order and enum ordinals.
const RECORD_FIELDS := {
	"character": ["kind", "id"],
	"organisation": ["kind", "id"],
	"territory": ["kind", "id", "sovereign_id"],
	"fleet": ["kind", "id", "legal_owner_id", "controller_id"],
	"holding": ["kind", "id", "legal_owner_id", "controller_id", "territory_id"],
	"ship": ["kind", "id", "legal_owner_id", "fleet_id"],
}


static func pack(world: World) -> Dictionary:
	var state := world.snapshot()
	var ids: Array = state.entities.keys()
	ids.sort()
	var records := []
	for id in ids:
		var record: Dictionary = state.entities[id]
		record.kind = World.Kind.find_key(record.kind).to_lower()
		records.append(record)
	var commands: Array = state.committed_ids.keys()
	commands.sort()
	for key in CLOCK_COUNTERS:
		state.clock[key] = str(state.clock[key])
	for event in state.clock.queue:
		for key in EVENT_COUNTERS:
			event[key] = str(event[key])
	var payload := {"entities": records, "next_id": str(state.next_id),
			"revision": str(state.revision), "committed_ids": commands}
	if state.has("galaxy"):
		payload.galaxy = Galaxy.for_save(state.galaxy)
	return {
		"world": payload,
		"scheduler": state.clock, "rng": state.random, "history": {},
	}


static func _shape(value: Variant, keys: Array) -> bool:
	return value is Dictionary and value.size() == keys.size() and value.has_all(keys)


## Decimal strings must round-trip exactly, including INT64_MIN.
static func _integer(value: Variant) -> bool:
	if not value is String or value.length() > 20 or not value.is_valid_int():
		return false
	var negative: bool = value.begins_with("-")
	var digits: String = value.trim_prefix("-")
	var limit := "9223372036854775808" if negative else "9223372036854775807"
	if digits.length() > 19 or (digits.length() == 19 and digits > limit):
		return false
	return str(value.to_int()) == value


static func _convert(data: Dictionary, fields: Array) -> bool:
	for key in fields:
		if not _integer(data.get(key)):
			return false
		data[key] = data[key].to_int()
	return true


static func _read_clock(data: Variant) -> bool:
	if not _shape(data, CLOCK_COUNTERS + ["paused", "queue"]):
		return false
	if not data.paused is bool or not data.queue is Array or not _convert(data, CLOCK_COUNTERS):
		return false
	for event in data.queue:
		if not _shape(event, EVENT_COUNTERS + ["type"]):
			return false
		if not event.type is String or not _convert(event, EVENT_COUNTERS):
			return false
	return true


static func _register(world: World, row: Dictionary) -> bool:
	match row.kind:
		"character":
			return world.create_character(row.id) == row.id
		"organisation":
			return world.create_organisation(row.id) == row.id
		"territory":
			return world.create_territory(row.sovereign_id, row.id) == row.id
		"holding":
			return world.create_holding(row.territory_id, row.legal_owner_id,
					row.controller_id, row.id) == row.id
		"fleet":
			return world.create_fleet(row.legal_owner_id, row.controller_id, row.id) == row.id
		"ship":
			if world.create_ship(row.legal_owner_id, row.id) != row.id:
				return false
			return row.fleet_id.is_empty() or world.assign_ship(row.id, row.fleet_id) == OK
	return false


static func _read_entities(world: World, records: Array) -> bool:
	var groups := {}
	for row in records:
		if not row is Dictionary or not row.get("kind") is String or not RECORD_FIELDS.has(row.kind):
			return false
		if not _shape(row, RECORD_FIELDS[row.kind]):
			return false
		for value in row.values():
			if not value is String:
				return false
		if row.id.is_empty():
			return false
		groups.get_or_add(row.kind, []).append(row)
	for kind in RECORD_FIELDS:
		for row in groups.get(kind, []):
			if not _register(world, row):
				return false
	return true


## Consume a freshly parsed document. The caller never passes an active world.
static func unpack(data: Dictionary) -> Dictionary:
	var state: Variant = data.world
	var fields := ["next_id", "revision", "committed_ids", "entities"]
	if data.schema_version >= 2:
		fields.append("galaxy")
	if not _shape(data.history, []) or not _shape(state, fields):
		return {"error_code": "invalid_world"}
	if not state.entities is Array or not state.committed_ids is Array:
		return {"error_code": "invalid_world"}
	if not _convert(state, ["next_id", "revision"]) or state.revision != state.committed_ids.size():
		return {"error_code": "invalid_counters"}
	var rng: Variant = data.rng
	if not _shape(rng, ["seed", "states"]) or not _integer(rng.seed):
		return {"error_code": "invalid_rng"}
	if not _shape(rng.states, World.RandomStreams.NAMES) or not _convert(rng.states, World.RandomStreams.NAMES):
		return {"error_code": "invalid_rng"}
	if not _read_clock(data.scheduler):
		return {"error_code": "invalid_scheduler"}

	var candidate := World.new(rng.seed.to_int())
	if not _read_entities(candidate, state.entities):
		return {"error_code": "invalid_entities"}
	var components := {}
	if data.schema_version >= 2:
		var issue := Galaxy.parse(state.galaxy, true, data.schema_version == 3)
		if issue.is_empty():
			issue = Galaxy.validate(candidate, state.galaxy)
		if not issue.is_empty():
			return issue
		components = state.galaxy
	if not candidate.finish_restoration(state.next_id, state.committed_ids, data.scheduler, rng.states, components):
		return {"error_code": "invalid_continuation"}
	return {"error_code": "", "world": candidate, "campaign_id": data.campaign_id}
