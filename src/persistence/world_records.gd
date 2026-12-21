extends RefCounted
## Shared world records for foundation, fixture and generated campaigns. Only primitive values cross this boundary.

const ServiceScenario := preload("res://src/sim/service_scenario.gd")
const YardScenario := preload("res://src/sim/shipyard_scenario.gd")
const Galaxy := preload("res://src/core/galaxy.gd")
const World := preload("res://src/core/world_state.gd")
const LOCAL_COORDS := ["x_km", "y_km", "target_x_km", "target_y_km"]
const NAV_COUNTERS := ["x_mly", "y_mly", "debt_micro", "depart_min"]
const NAV_LISTS := ["waypoints_mly", "storm_cells"]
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
	if state.has("recovery"):
		payload.recovery = state.recovery
		for claim in payload.recovery.claims:
			claim.credits_before_cr = str(claim.credits_before_cr)
	if state.has("skills"):
		payload.skills = state.skills
	if state.has("galaxy"):
		payload.galaxy = Galaxy.for_save(state.galaxy)
	if state.has("supply_debt_min"):
		payload.supply_debt_min = str(state.supply_debt_min)
	if state.has("observations"):
		payload.observations = state.observations
		payload.observations.seen_min = str(state.observations.seen_min)
	if state.has("local"):
		payload.local = state.local
		for key in LOCAL_COORDS + ["depart_min"]:
			payload.local[key] = str(state.local[key])
	if state.has("navigation"):
		var nav: Dictionary = state.navigation
		for key in NAV_COUNTERS:
			nav[key] = str(nav[key])
		for key in NAV_LISTS:
			for pair in nav[key]:
				pair[0] = str(pair[0])
				pair[1] = str(pair[1])
		payload.navigation = nav
	var history := {}
	if state.has("service"):
		history.service = state.service
		history.battles = []
		for order in history.service.orders:
			order.after_battles = str(order.after_battles)
			order.payload.minute = str(order.payload.minute)
	if state.has("yard"):
		history.yard = state.yard
		history.battles = []
		for id in state.yard.balances:
			state.yard.balances[id] = str(state.yard.balances[id])
		for move in state.yard.moves:
			move.after_battles = str(move.after_battles)
			if move.has("minute"):
				move.minute = str(move.minute)
			if move.has("price_cr"):
				move.price_cr = str(move.price_cr)
	if state.has("battles") or (state.has("galaxy") and _extra_fleet_records(records, state.galaxy) != 0):
		var entries: Array = state.get("battles", [])
		for entry in entries:
			_write_battle(entry.result)
		history.battles = entries
	return {
		"world": payload,
		"scheduler": state.clock, "rng": state.random, "history": history,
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


static func _read_local(data: Variant) -> bool:
	if (not _shape(data, LOCAL_COORDS + ["depart_min", "approach_id", "hostile_controllers"])
			or not _convert(data, LOCAL_COORDS + ["depart_min"])
			or not data.approach_id is String or not data.hostile_controllers is Array
			or data.hostile_controllers.size() > Galaxy.FACTIONS.size()):
		return false
	for key in LOCAL_COORDS:
		if data[key] < -World.Local.LIMIT_KM or data[key] > World.Local.LIMIT_KM:
			return false
	return true


static func _read_travel(data: Variant, now: int, fuel: int) -> World.Travel:
	if not _shape(data, NAV_COUNTERS + NAV_LISTS) or not _convert(data, NAV_COUNTERS):
		return null
	for key in NAV_LISTS:
		var limit: int = World.Travel.MAX_POINTS if key == "waypoints_mly" else World.Travel.MAX_CELLS
		if not data[key] is Array or data[key].size() > limit:
			return null
		for pair in data[key]:
			if not pair is Array or pair.size() != 2:
				return null
			for axis in 2:
				if not _integer(pair[axis]):
					return null
				pair[axis] = pair[axis].to_int()
				if pair[axis] < -World.Travel.MAX_COORD or pair[axis] > World.Travel.MAX_COORD:
					return null
	if (data.x_mly < -World.Travel.MAX_COORD or data.x_mly > World.Travel.MAX_COORD
			or data.y_mly < -World.Travel.MAX_COORD or data.y_mly > World.Travel.MAX_COORD):
		return null
	var travel := World.Travel.new(Vector2i(data.x_mly, data.y_mly))
	return travel if travel.restore(data, now, fuel, Galaxy.FUEL_CAPACITY) else null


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
static func unpack(data: Dictionary, battle_schema: bool = false, yard_schema: bool = false,
		skills: Array = [], recovery: Dictionary = {}, membership: bool = false) -> Dictionary:
	if not recovery.is_empty():
		if (not _shape(recovery, ["preset", "ironman", "claims"])
				or not recovery.preset is String or not World.Recovery.PRESETS.has(recovery.preset)
				or not recovery.ironman is bool or not recovery.claims is Array
				or (recovery.preset == World.Recovery.STANDARD and not recovery.ironman and recovery.claims.is_empty())):
			return {"error_code": "invalid_recovery"}
		for claim in recovery.claims:
			if (not _shape(claim, ["command_id", "result_id", "credits_before_cr"])
					or not claim.command_id is String or not claim.result_id is String
					or not _convert(claim, ["credits_before_cr"])):
				return {"error_code": "invalid_recovery"}
	var state: Variant = data.world
	var fields := ["next_id", "revision", "committed_ids", "entities"]
	if data.schema_version >= 2:
		fields.append("galaxy")
	var has_navigation: bool = data.schema_version in [4, 6, 7] or (data.schema_version == 5 and state.has("navigation"))
	if has_navigation:
		fields.append("navigation")
	if data.schema_version >= 5:
		fields.append("supply_debt_min")
	var has_local: bool = data.schema_version == 6 or (data.schema_version == 7 and state.has("local"))
	if has_local:
		fields.append("local")
	if data.schema_version == 7:
		fields.append("observations")
	if (not membership and not battle_schema and not yard_schema and not _shape(data.history, [])) or not _shape(state, fields):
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
	var moves := []
	var salvage_times := []
	if membership:
		if (not _shape(data.history, ["service", "battles"]) or not data.history.battles is Array
				or not _shape(data.history.service, ["orders", "digest"])
				or not data.history.service.orders is Array or not data.history.service.digest is String
				or not ServiceScenario.populate(candidate)):
			return {"error_code": "invalid_service"}
		moves = data.history.service.orders
		for order in moves:
			if (not _shape(order, ["id", "actor_id", "type", "payload", "after_battles"])
					or not order.id is String or not order.actor_id is String or not order.type is String
					or order.type not in World.Service.ACTIONS or not order.payload is Dictionary
					or not _convert(order.payload, ["minute"]) or not _convert(order, ["after_battles"])):
				return {"error_code": "invalid_service_order"}
	elif yard_schema:
		var yard: Dictionary = data.history.yard
		var personnel: bool = YardScenario.PERSONNEL in data.content_manifest
		var plans: bool = YardScenario.COMMAND in data.content_manifest
		var service: bool = YardScenario.SERVICE in data.content_manifest
		var opening := false
		var prior: int = data.history.battles.size()
		var keys := ["balances", "moves"]
		var refits: bool = YardScenario.REFIT in data.content_manifest
		if refits:
			keys.append("loadouts")
			if not yard.get("loadouts") is Dictionary or yard.loadouts.is_empty():
				return {"error_code": "invalid_refit"}
		var salvage: bool = YardScenario.SALVAGE in data.content_manifest
		var intake := false
		var pre_salvage := prior
		if salvage:
			keys.append("salvage")
			var ledger: Variant = yard.get("salvage")
			if (not _shape(ledger, ["opening", "legacy_battles", "settled_at", "digest"])
					or not ledger.opening is bool or not _integer(ledger.legacy_battles)
					or not ledger.settled_at is Array):
				return {"error_code": "invalid_salvage"}
			intake = ledger.opening
			pre_salvage = ledger.legacy_battles.to_int()
			if pre_salvage != prior - ledger.settled_at.size() or pre_salvage < 0 or (intake and pre_salvage != 0):
				return {"error_code": "invalid_salvage"}
			for stamp in ledger.settled_at:
				if not _integer(stamp):
					return {"error_code": "invalid_salvage"}
				salvage_times.append(stamp.to_int())
		if service:
			keys.append("service")
			if (not _shape(yard.get("service"), ["opening", "legacy_battles", "digest"])
					or not yard.service.opening is bool or not _integer(yard.service.legacy_battles)):
				return {"error_code": "invalid_service"}
			opening = yard.service.opening
			var count: int = yard.service.legacy_battles.to_int()
			if count < 0 or count > prior or (opening and count != 0):
				return {"error_code": "invalid_service"}
			prior = count
		if plans:
			keys.append("command_hash")
		if personnel:
			keys.append("personnel_hash")
		if salvage and ((intake and not opening) or pre_salvage < prior):
			return {"error_code": "invalid_salvage"}
		if (not _shape(yard, keys) or not yard.moves is Array
				or not _shape(yard.balances, YardScenario.CONFIG.balances.keys())
				or not _convert(yard.balances, YardScenario.CONFIG.balances.keys())
				or not YardScenario.populate(candidate, opening, prior, intake, pre_salvage)):
			return {"error_code": "invalid_yard"}
		moves = yard.moves
		for move in moves:
			if (not move is Dictionary or not move.get("id") is String
					or not move.get("type") is String or not move.get("payload") is Dictionary):
				return {"error_code": "invalid_move"}
			if refits and move.type == World.Yard.Refits.INSTALL:
				if (not _shape(move, World.Yard.ORDER_FIELDS + ["price_cr"])
						or not _convert(move, ["after_battles", "price_cr"])):
					return {"error_code": "invalid_refit"}
			elif salvage and move.type in World.Yard.Salvage.ACTIONS:
				if (not _shape(move, World.Yard.ORDER_FIELDS + ["minute"])
						or not _convert(move, ["after_battles", "minute"]) or move.after_battles < pre_salvage):
					return {"error_code": "invalid_salvage"}
			elif service and move.type in World.Yard.Repairs.ACTIONS:
				if (not _shape(move, World.Yard.ORDER_FIELDS + ["minute"])
						or not _convert(move, ["after_battles", "minute"]) or move.after_battles < prior):
					return {"error_code": "invalid_service"}
			elif ((personnel and move.type in World.Yard.Personnel.ACTIONS)
					or (plans and move.type in World.Yard.Fleet.ACTIONS)):
				if not _shape(move, World.Yard.ORDER_FIELDS) or not _convert(move, ["after_battles"]):
					return {"error_code": "invalid_order"}
			elif (move.type not in World.Yard.TRADES or not _shape(move, World.Yard.MOVE_FIELDS)
					or not move.hull_id is String or not _convert(move, ["after_battles", "price_cr"])):
				return {"error_code": "invalid_move"}
	elif not _read_entities(candidate, state.entities):
		return {"error_code": "invalid_entities"}
	var entries: Array = data.history.battles if battle_schema or yard_schema or membership else []
	for entry in entries:
		if not entry is Dictionary or not _read_battle(entry.get("result")):
			return {"error_code": "invalid_history"}
	var extras := 0
	var components := {}
	var catalogue: Galaxy.Registry
	var travel: World.Travel
	var logistics: World.Logistics
	if data.schema_version >= 2:
		var generated: bool = data.schema_version == 3 or (data.schema_version >= 4
				and state.galaxy is Dictionary and state.galaxy.has("preset_id"))
		var issue := Galaxy.parse(state.galaxy, true, generated)
		if issue.is_empty():
			var undocked: bool = has_navigation and (not has_local or state.galaxy.player.station_id.is_empty())
			if battle_schema:
				extras = _extra_fleet_records(state.entities, state.galaxy)
				if extras < 0:
					return {"error_code": "invalid_fleet_records"}
			issue = Galaxy.validate(candidate, state.galaxy, undocked, extras)
		if not issue.is_empty():
			return issue
		var source := Galaxy.starting_catalogue()
		if not source.error_code.is_empty():
			return source
		catalogue = source.registry
		components = state.galaxy
	if data.schema_version >= 5:
		if (not _convert(state, ["supply_debt_min"]) or state.supply_debt_min < 0
				or state.supply_debt_min >= World.Logistics.MIN_PER_SUPPLY
				or state.supply_debt_min > data.scheduler.now_min
				or (components.player.supplies == 0 and state.supply_debt_min != 0)):
			return {"error_code": "invalid_logistics"}
		logistics = World.Logistics.new()
		logistics.debt_min = state.supply_debt_min
	if has_navigation:
		travel = _read_travel(state.navigation, data.scheduler.now_min, components.player.fuel)
		if travel == null:
			return {"error_code": "invalid_navigation"}
	if has_local and not _read_local(state.local):
		return {"error_code": "invalid_local"}
	if data.schema_version == 7:
		var obs: Variant = state.observations
		if (not _shape(obs, ["discovered", "seen_min", "signal_system"])
				or not _convert(obs, ["seen_min"]) or not obs.signal_system is String
				or not obs.discovered is Array or obs.discovered.size() > components.systems.size()
				or (obs.seen_min >= 0 and not has_local)):
			return {"error_code": "invalid_observations"}
	if battle_schema and entries.is_empty() and extras == 0:
		return {"error_code": "invalid_history"}
	if not candidate.finish_restoration(state.next_id, state.committed_ids, data.scheduler,
			rng.states, components, travel, logistics, state.get("local", {}), state.get("observations", {}),
			entries, catalogue, moves, salvage_times, skills, recovery):
		return {"error_code": "invalid_continuation"}
	if membership:
		if pack(candidate).world.entities != state.entities or candidate.snapshot().service != data.history.service:
			return {"error_code": "service_mismatch"}
	if yard_schema:
		var rebuilt := pack(candidate)
		if (rebuilt.world.entities != state.entities
				or candidate.snapshot().yard != data.history.yard):
			return {"error_code": "yard_mismatch"}
	return {"error_code": "", "world": candidate, "campaign_id": data.campaign_id}


## The starter galaxy can have additional registered patrols in schema 8.
## Count only linked non-player fleets and their ships, never stray entities.
static func _extra_fleet_records(records: Array, galaxy: Dictionary) -> int:
	var fleets := {}
	var total := 0
	for row in records:
		if row.kind == "fleet" and row.id != galaxy.player.fleet_id:
			if row.controller_id == galaxy.player.id:
				return -1
			fleets[row.id] = false
			total += 1
	for row in records:
		if row.kind == "ship" and row.id != galaxy.player.ship_id:
			if not fleets.has(row.fleet_id):
				return -1
			fleets[row.fleet_id] = true
			total += 1
	return -1 if false in fleets.values() else total


static func _write_battle(result: Dictionary) -> void:
	for field in ["minutes", "ticks"]:
		result[field] = str(result[field])
	for ship in result.ships.values():
		for field in World.Result.COUNTERS:
			ship[field] = str(ship[field])
		for pool in [ship.ammo, ship.initial_ammo]:
			for slot in pool:
				pool[slot] = str(pool[slot])


static func _read_battle(result: Variant) -> bool:
	if (not result is Dictionary or not _convert(result, ["minutes", "ticks"])
			or not result.get("ships") is Dictionary):
		return false
	for ship in result.ships.values():
		if not ship is Dictionary or not _convert(ship, World.Result.COUNTERS):
			return false
		for name in ["initial_ammo", "ammo"]:
			if not ship.get(name) is Dictionary or not _convert(ship[name], ship[name].keys()):
				return false
	return true
