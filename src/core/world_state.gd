class_name WorldState
extends RefCounted
## Campaign-local identity and relationships. Only domain code may build or mutate this state.

enum Kind { CHARACTER, ORGANISATION, TERRITORY, HOLDING, FLEET, SHIP }

const Service := preload("res://src/core/faction_service.gd")
const Front := preload("res://src/core/military_front.gd")
const Boarding := preload("res://src/core/boarding.gd")
const Field := preload("res://src/core/field_sites.gd")
const Recovery := preload("res://src/core/defeat_recovery.gd")
const Reputation := preload("res://src/core/player_reputation.gd")
const Progression := preload("res://src/core/player_progression.gd")
const Yard := preload("res://src/core/shipyard.gd")
const Registry := preload("res://src/content/content_registry.gd")
const Result := preload("res://src/battle/battle_result.gd")
const Encounter := preload("res://src/battle/encounter.gd")
const Clock := preload("res://src/core/campaign_clock.gd")
const RandomStreams := preload("res://src/core/random_streams.gd")
const Travel := preload("res://src/core/hyperspace.gd")
const Sensors := preload("res://src/core/sensor_log.gd")
const Local := preload("res://src/core/local_navigation.gd")
const Logistics := preload("res://src/core/fleet_logistics.gd")
const Command := preload("res://src/core/command.gd")

var _service: Service
var _recovery: Recovery
var _progression: Progression
var _reputation: Reputation
var _organisations := {}
var _battles := []
var _resolved := {}
var _condition := {}
var _pending_minutes := 0
var _encounters: Dictionary[String, Dictionary] = {}
var _reserved: Dictionary[String, String] = {}
var _sensors := Sensors.new()
var _local: Local
var _logistics: Logistics
var _travel: Travel
var _clock := Clock.new()
var _random: RandomStreams
var _setup_complete := false
var _galaxy := {}
# Derived from the starter hull. No mutable refits exist in schemas 1–8.
var _ship_fits := {}
var _yard: Yard
var _field: Field
var _boarding: Boarding
var _front: Front
var _revision := 0
var _committed_ids: Dictionary[String, bool] = {}
var _entities: Dictionary[String, Dictionary] = {}
var _next_id: int = 1
# Derived from ship.fleet_id. Never accept a second membership list as input.
var _ships_by_fleet: Dictionary[String, Array] = {}


func _init(campaign_seed: int = 0) -> void:
	_random = RandomStreams.new(campaign_seed)


## A detached record for domain inspection. Unknown IDs return an empty dictionary.
func entity(id: String) -> Dictionary:
	var record: Dictionary = _entities.get(id, {}).duplicate(true)
	record.make_read_only()
	return record


func entity_count() -> int:
	return _entities.size()


## Creation returns a stable ID, or "" on rejection. An omitted ID requests allocation.
func create_character(id: String = "") -> String:
	return _register(Kind.CHARACTER, id, {})


func create_organisation(id: String = "") -> String:
	return _register(Kind.ORGANISATION, id, {})


func create_territory(sovereign_id: String = "", id: String = "") -> String:
	if not _valid_sovereign(sovereign_id):
		return ""
	return _register(Kind.TERRITORY, id, {"sovereign_id": sovereign_id})


func set_sovereign(territory_id: String, sovereign_id: String) -> Error:
	if _setup_complete:
		return ERR_LOCKED
	if not _is_kind(territory_id, Kind.TERRITORY):
		return ERR_INVALID_PARAMETER
	if not _valid_sovereign(sovereign_id):
		return ERR_INVALID_PARAMETER
	_entities[territory_id].sovereign_id = sovereign_id
	return OK


## Sovereignty is resolved via the territory. It is never copied into a holding.
func create_holding(territory_id: String, legal_owner_id: String, controller_id: String,
		id: String = "") -> String:
	if not _is_kind(territory_id, Kind.TERRITORY):
		return ""
	if not _is_actor(legal_owner_id) or not _is_actor(controller_id):
		return ""
	return _register(Kind.HOLDING, id, {
		"territory_id": territory_id,
		"legal_owner_id": legal_owner_id,
		"controller_id": controller_id,
	})


func create_fleet(legal_owner_id: String, controller_id: String, id: String = "") -> String:
	if not _is_actor(legal_owner_id) or not _is_actor(controller_id):
		return ""
	return _register(Kind.FLEET, id, {
		"legal_owner_id": legal_owner_id,
		"controller_id": controller_id,
	})


func create_ship(legal_owner_id: String, id: String = "") -> String:
	if not _is_actor(legal_owner_id):
		return ""
	return _register(Kind.SHIP, id, {"legal_owner_id": legal_owner_id, "fleet_id": ""})


func assign_ship(ship_id: String, fleet_id: String) -> Error:
	if _setup_complete:
		return ERR_LOCKED
	if not _is_kind(ship_id, Kind.SHIP) or not _is_kind(fleet_id, Kind.FLEET):
		return ERR_INVALID_PARAMETER
	if not _entities[ship_id].fleet_id.is_empty():
		return ERR_ALREADY_IN_USE

	_attach_ship(ship_id, fleet_id)
	return OK


func _attach_ship(ship_id: String, fleet_id: String) -> void:
	_entities[ship_id].fleet_id = fleet_id
	_ships_by_fleet.get_or_add(fleet_id, []).append(ship_id)


## Stable ID order makes the roster reproducible after rebuilding the index.
func fleet_members(fleet_id: String) -> Array[String]:
	var members: Array[String] = []
	members.assign(_ships_by_fleet.get(fleet_id, []))
	members.sort()
	return members


## The trusted scenario provides the local market before the world is sealed.
func configure_yard(config: Dictionary, hull_ids: Dictionary, registry: Registry,
		fresh: bool, legacy_battles: int, intake: bool, pre_salvage: int) -> bool:
	if (_setup_complete or _service != null or _yard != null or _field != null or _boarding != null
			or not _is_kind(config.station_id, Kind.HOLDING)):
		return false
	var profiles := {}
	var fits := {}
	for id in hull_ids:
		if not _is_kind(id, Kind.SHIP):
			return false
		if not config.berths.has(_entities[id].fleet_id) and not (intake and _entities[id].fleet_id == ""):
			return false
		var fit := registry.default_fit(hull_ids[id])
		if not fit.error_code.is_empty():
			return false
		profiles[id] = registry.definition(hull_ids[id])
		fits[id] = fit.installed
	_ship_fits = fits
	_yard = Yard.new(config, profiles, fits, _condition, fresh, legacy_battles, intake, pre_salvage, registry)
	return true


## A controller sees local offers and its own roster, never private cash
## or command records belonging to another actor.
func yard_view(actor: String) -> Dictionary:
	if _yard == null or actor != _yard.customer:
		return {}
	var groups := {}
	var rows := {}
	for fleet in _yard.berths:
		groups[fleet] = {"capacity": _yard.berths[fleet], "ships": fleet_members(fleet)}
		if _entities[fleet].controller_id == actor:
			groups[fleet].merge(_yard.personnel.fleet_view(fleet))
			groups[fleet].reserved = _reserved.has(fleet)
			var live: Array = groups[fleet].ships.filter(func(id: String) -> bool:
				return _condition.get(id, {}).get("hull", 1) > 0)
			groups[fleet].command = _yard.command.view(fleet, live, groups[fleet])
			groups[fleet].salvage_capacity = _yard.salvage.capacity(live, _condition, groups[fleet].command.supplies)
		for id in groups[fleet].ships:
			var hull: Dictionary = _yard.hulls[id]
			var owner: String = _entities[id].legal_owner_id
			var actions := {}
			for dest in _yard.berths:
				if dest == fleet:
					continue
				var kind := Yard.TRANSFER
				if fleet == _yard.stock_id:
					kind = Yard.BUY
				elif dest == _yard.stock_id:
					kind = Yard.SELL
				var payload := {"station_id": _yard.station_id, "ship_id": id, "from_id": fleet, "to_id": dest}
				var reason := _yard.validate(actor, kind, payload, _entities, _ships_by_fleet, _condition, _reserved)
				actions[dest] = {"type": kind, "payload": payload, "error_code": reason}
			var prior := battle_state(id)
			var stats := {}
			if not prior.is_empty():
				stats = {"hull": prior.hull, "armour": prior.armour, "xp": prior.xp}
			rows[id] = {"name": id.capitalize(), "hull_id": hull.id, "model": hull.display_name,
					"class": hull.hull_class, "role": hull.role, "price_cr": hull.price_cr, "cargo": hull.cargo,
					"crew": hull.crew, "fleet_id": fleet, "owner_id": owner, "controller_id": _entities[fleet].controller_id,
					"actions": actions, "installed": ship_fit(id), "condition": stats}
			if _entities[fleet].controller_id == actor:
				rows[id].refit = _yard.refits.inspect_ship(id, hull)
				rows[id].personnel = _yard.personnel.ship_view(id)
				rows[id].service = _yard.service_view(id, _entities, _condition, _reserved, now_min())
				rows[id].ammo = prior.get("ammo", {}).duplicate()
			rows[id].armed = _yard.refits.armed(id, prior.get("ammo", {}))
			rows[id].hull_hp = _condition.get(id, {}).get("hull", hull.hull_hp)
			rows[id].hull_limit = _yard.repairs.limit(id)
			rows[id].base_hp = hull.hull_hp
	var result := {"revision": _revision, "credits_cr": _yard.balances[actor], "fleets": groups, "ships": rows}
	result.armoury = _yard.refits.catalogue()
	result.salvage = _yard.salvage.view(now_min())
	result.service = {"job": _yard.repairs.job.duplicate(), "components": _yard.repairs.components,
			"station_id": _yard.station_id, "minute": now_min()}
	result.merge(_yard.personnel.roster())
	_freeze(result)
	return result


func preview_refit(actor: String, payload: Dictionary) -> Dictionary:
	if _yard == null:
		return {"error_code": "yard_unavailable"}
	var plan := _yard.refit_quote(actor, payload, _entities, _condition, _reserved)
	_freeze(plan)
	return plan


func preview_salvage(actor: String, kind: String, payload: Dictionary) -> Dictionary:
	if _yard == null:
		return {"error_code": "yard_unavailable"}
	var plan := _yard.salvage_quote(actor, kind, payload, now_min(), _entities, _ships_by_fleet, _condition, _reserved)
	_freeze(plan)
	return plan


func preview_fleet(actor: String, kind: String, payload: Dictionary) -> Dictionary:
	if _yard == null:
		return {"error_code": "yard_unavailable"}
	var proposal := _yard.preview(actor, kind, payload, _entities, _condition, _reserved)
	_freeze(proposal)
	return proposal


func _yard_move(command_id: String, kind: String, payload: Dictionary, actor: String,
		condition: Dictionary, battle_count: int, minute: int) -> Dictionary:
	if _yard == null:
		return {"error_code": "yard_unavailable"}
	if kind == Yard.Refits.INSTALL:
		return _yard.refit(command_id, payload, actor, _entities, condition, _reserved, battle_count)
	if kind in Yard.Repairs.ACTIONS:
		return _yard.service_order(command_id, kind, payload, actor, _entities, condition, _reserved, battle_count, minute)
	if kind in Yard.Fleet.ACTIONS:
		return _yard.organise(command_id, kind, payload, actor, _entities, condition, _reserved, battle_count)
	if kind in Yard.Personnel.ACTIONS:
		return _yard.order(command_id, kind, payload, actor, _entities, condition, _reserved, battle_count)
	var change: Dictionary
	if kind in Yard.Salvage.ACTIONS:
		var plan := _yard.salvage_quote(actor, kind, payload, minute, _entities, _ships_by_fleet, condition, _reserved)
		if plan.error_code != "":
			return {"error_code": plan.error_code}
		change = _yard.claim(command_id, kind, payload, plan, condition, battle_count, minute)
	else:
		var error := _yard.validate(actor, kind, payload, _entities, _ships_by_fleet, condition, _reserved)
		if not error.is_empty():
			return {"error_code": error}
		change = _yard.settle(command_id, kind, payload, battle_count)
	return _transfer_ship(kind, change)


## Trade, yard salvage and field recovery use one title and roster update.
func _transfer_ship(kind: String, change: Dictionary) -> Dictionary:
	var affected := [change.ship_id]
	if change.from_id != "":
		_ships_by_fleet[change.from_id].erase(change.ship_id)
		affected.append(change.from_id)
	_entities[change.ship_id].legal_owner_id = change.legal_owner_id
	if change.to_id != "":
		_attach_ship(change.ship_id, change.to_id)
		if change.to_id != change.from_id:
			affected.append(change.to_id)
	else:
		_entities[change.ship_id].fleet_id = ""
	return {"type": kind, "entity_ids": affected, "payload": change}


## Close trusted construction permanently. The initial snapshot has revision zero.
func finish_setup(components: Dictionary = {}, catalogue: Registry = null,
		preset: String = Recovery.STANDARD, ironman: bool = false) -> bool:
	if _setup_complete:
		return false
	if not components.is_empty():
		if (catalogue == null or _yard != null or _field != null or _boarding != null or _front != null or _service != null
				or not Recovery.PRESETS.has(preset)):
			return false
		var fit := catalogue.default_fit(components.player.hull_id)
		if not fit.error_code.is_empty():
			return false
		var rules := Registry.new()
		var profile := Progression.new()
		if not rules.load_file(Progression.FILE).is_empty() or not profile.configure(components.player, catalogue, rules):
			return false
		if _recovery == null:
			_recovery = Recovery.new(preset, ironman)
		_reputation = Reputation.new()
		for faction in components.factions:
			_organisations[faction.id] = true
		_organisations[components.hostile.id] = true
		profile.observe(_sensors.snapshot())
		for entry in _battles:
			profile.battle(components.player.id, entry.result)
			_reputation.battle(components.player.id, entry.result, _organisations)
		_progression = profile
		_ship_fits[components.player.ship_id] = fit.installed
	_galaxy = components.duplicate(true)
	_setup_complete = true
	return true


## Trusted query. Return slot IDs mapped to authored definitions only.
func ship_fit(ship_id: String) -> Dictionary:
	return _ship_fits.get(ship_id, {}).duplicate()


func is_ironman() -> bool:
	return _recovery != null and _recovery.ironman


## Single-slot saves may advance the existing campaign, never discard its orders.
func continues_ironman(previous: WorldState) -> bool:
	if not is_ironman() or not previous.is_ironman():
		return false
	var prior: Array = previous._recovery.snapshot().claims
	var choices := previous._progression.choices()
	return (_recovery.preset == previous._recovery.preset
			and _random.snapshot().seed == previous._random.snapshot().seed
			and _galaxy.get("preset_id") == previous._galaxy.get("preset_id")
			and now_min() >= previous.now_min() and _committed_ids.has_all(previous._committed_ids.keys())
			and _battles.slice(0, previous._battles.size()) == previous._battles
			and _progression.choices().slice(0, choices.size()) == choices
			and _recovery.snapshot().claims.slice(0, prior.size()) == prior)


func player_recovery(actor: String) -> Dictionary:
	if not _setup_complete or _recovery == null or _galaxy.player.id != actor:
		return {}
	var view := _recovery.preview(_galaxy.player, _condition)
	view.revision = _revision
	view.minute = now_min()
	if view.pending:
		view.station_id = _rescue_station()
	view.make_read_only()
	return view


## Prefer an accessible safe market. If every operator is hostile, the
## emergency team repairs the ship in place and leaves docking rights intact.
func _rescue_station() -> String:
	for port in _galaxy.stations:
		if port.safe_market and (_local == null or _entities[port.id].controller_id not in _local.hostile_controllers):
			return port.id
	return ""


func _rescue(actor: String, request: Dictionary) -> Dictionary:
	var quote := player_recovery(actor)
	var payload: Dictionary = request.payload
	if quote.is_empty():
		return {"error_code": "invalid_actor"}
	if not can_save() or (_travel != null and _travel.active()) or (_local != null and _local.active()):
		return {"error_code": "not_at_boundary"}
	if not quote.pending:
		return {"error_code": "no_defeat"}
	if payload.size() != 2 or not payload.get("result_id") is String or not payload.get("expected_min") is int:
		return {"error_code": "invalid_payload"}
	if payload.result_id != quote.result_id or payload.expected_min != quote.minute:
		return {"error_code": "stale_rescue"}
	var player: Dictionary = _galaxy.player
	_recovery.settle(player, _condition, request.id, quote)
	if quote.station_id != "":
		player.station_id = quote.station_id
		_travel = _navigator()
		_travel.tow_to(_station_anchor(quote.station_id))
		var local := _local_state()
		local.reset(Local.port_position(quote.station_id))
		_install_local(local)
	return {"type": "flagship_recovered", "entity_ids": [actor, player.ship_id], "payload": quote}


func player_reputation(actor: String) -> Dictionary:
	if not _setup_complete:
		return {}
	if _service != null and actor == _service.officer:
		return _service.reputation.view(_revision)
	if _yard != null and actor == _yard.customer:
		return _yard.reputation.view(_revision)
	if _reputation != null and actor == _galaxy.player.id:
		return _reputation.view(_revision)
	return {}


func player_progression(actor: String) -> Dictionary:
	if _progression == null or actor != _galaxy.player.id:
		return {}
	var result := _progression.view(_revision)
	_freeze(result)
	return result


func galaxy() -> Dictionary:
	return _galaxy.duplicate(true)


func revision() -> int:
	return _revision


## Only a trusted detector may supply sides and location. Encounter records
## contain both sides' private data and must never enter a player projection.
func encounter(id: String) -> Dictionary:
	return _encounters.get(id, {})


func encounter_for(entity_id: String) -> String:
	return _reserved.get(entity_id, "")


func _encounter_guard(command_id: String, expected_revision: int) -> String:
	if not _setup_complete:
		return "setup_incomplete"
	if _clock.is_advancing():
		return "not_at_boundary"
	if command_id.is_empty() or command_id.strip_edges() != command_id:
		return "invalid_command"
	if _committed_ids.has(command_id):
		return "duplicate_command"
	if expected_revision != _revision:
		return "stale_revision"
	return ""


func _capture_fleets(record: Dictionary) -> String:
	var allegiance := {}
	for side in record.sides:
		for fleet_id in record.sides[side]:
			if not _is_kind(fleet_id, Kind.FLEET):
				return "invalid_fleet"
			if _reserved.has(fleet_id):
				return "participant_reserved"
			if _service != null and _service.blocked(fleet_id):
				return "fleet_unavailable"
			var fleet: Dictionary = _entities[fleet_id].duplicate(true)
			var controller: String = fleet.controller_id
			if allegiance.get(controller, side) != side:
				return "split_controller"
			allegiance[controller] = side
			fleet.side = side
			fleet.ship_ids = []
			for member in fleet_members(fleet_id):
				if _yard != null and _yard.repairs.busy(member):
					return "in_service"
				if _condition.get(member, {}).get("status") in ["surrendered", "captured"]:
					continue
				if _condition.get(member, {}).get("hull", 1) > 0:
					fleet.ship_ids.append(member)
			if fleet.ship_ids.is_empty():
				return "empty_fleet"
			if _yard != null and controller == _yard.customer:
				fleet.merge(_yard.personnel.fleet_view(fleet_id))
				var report := _yard.command.view(fleet_id, fleet.ship_ids, fleet)
				fleet.battle_groups = report.groups
				fleet.assignments = report.assignments
				fleet.coordination_delay = report.delay
			record.fleets[fleet_id] = fleet
			for ship_id in fleet.ship_ids:
				if _reserved.has(ship_id) or record.ships.has(ship_id):
					return "participant_reserved"
				var ship: Dictionary = _entities[ship_id].duplicate(true)
				if _condition.has(ship_id):
					var prior: Dictionary = _condition[ship_id]
					if prior.has("armour"):
						ship.condition = {"hull": prior.hull, "armour": prior.armour, "ammo": prior.ammo.duplicate()}
					else:
						ship.service_hull = prior.hull
				if _yard != null and _yard.hulls.has(ship_id):
					ship.hull_id = _yard.hulls[ship_id].id
					ship.installed = ship_fit(ship_id)
					if controller == _yard.customer:
						ship.personnel = _yard.personnel.ship_view(ship_id)
				if _boarding != null:
					ship.surrender_percent = _boarding.surrender_percent(ship_id)
					ship.installed = ship_fit(ship_id)
				ship.side = side
				ship.controller_id = controller
				record.ships[ship_id] = ship
	if not _galaxy.is_empty() and record.fleets.has(_galaxy.player.fleet_id):
		var player: Dictionary = _galaxy.player
		if (not player.station_id.is_empty() or _system_id() != record.system_id
				or (_local != null and _local.active()) or _local_state().position_at(now_min()) != record.position_km):
			return "fleet_unavailable"
		if not record.ships.has(player.ship_id):
			return "fleet_unavailable"
		record.ships[player.ship_id].hull_id = player.hull_id
		record.ships[player.ship_id].installed = ship_fit(player.ship_id)
	return ""


## Optional strategic authority for in-memory faction exercises. Keep
## practice battles and existing voyage saves independent of this front.
func configure_front(front: Front) -> bool:
	if _setup_complete or _service != null or _front != null or front == null or front.relations == null:
		return false
	_front = front
	return true


## Detection is transient. Publish the seed, complete snapshot and all locks
## together only after every participant and guard has passed.
func reserve_encounter(id: String, system_id: String, position_km: Vector2i, groups: Dictionary,
		expected_revision: int, expected_min: int, cap: Variant = Encounter.DEFAULT_CAP) -> String:
	var error := _encounter_guard(id, expected_revision)
	if not error.is_empty():
		return error
	if expected_min != now_min():
		return "stale_time"
	if not _is_kind(system_id, Kind.TERRITORY) or not Local.bounded(position_km):
		return "invalid_location"
	if not cap is int or cap < 1:
		return "invalid_cap"
	var sides := Encounter.sides_for(groups)
	if sides.is_empty():
		return "invalid_sides"
	var record := {"id": id, "system_id": system_id, "position_km": position_km,
			"tick": now_min(), "cap": cap, "sides": sides, "fleets": {}, "ships": {},
			"phase": Encounter.DETECTED, "deployment": {}}
	if _front != null:
		error = _front.check(record, _entities, now_min())
		if error != "":
			return error
	error = _capture_fleets(record)
	if not error.is_empty():
		return error
	record.battle_seed = draw_random("battles")
	for participant in record.fleets.keys() + record.ships.keys():
		_reserved[participant] = id
	_commit_encounter(id, record, Encounter.RESERVED)
	return ""


## Resolution and result commits require the later validated result service.
## They cannot be requested by passing a phase name here.
func advance_encounter(id: String, command_id: String, expected_revision: int, phase: String,
		selections: Dictionary = {}) -> String:
	var error := _encounter_guard(command_id, expected_revision)
	if not error.is_empty():
		return error
	if not _encounters.has(id):
		return "unknown_encounter"
	var current: Dictionary = _encounters[id]
	if (phase not in [Encounter.DEPLOYMENT, Encounter.ACTIVE, Encounter.CANCELLED]
			or not Encounter.allows(current.phase, phase)):
		return "invalid_transition"
	if _front != null and phase != Encounter.CANCELLED:
		error = _front.check(current, _entities, now_min())
		if error != "":
			return error
	var record := current.duplicate()
	if phase == Encounter.DEPLOYMENT:
		record.deployment = Encounter.deployment(current, selections)
		if record.deployment.is_empty():
			return "invalid_deployment"
	elif not selections.is_empty():
		return "invalid_deployment"
	_commit_encounter(command_id, record, phase)
	return ""


func _commit_encounter(command_id: String, record: Dictionary, phase: String) -> void:
	if phase == Encounter.CANCELLED:
		for participant in record.fleets.keys() + record.ships.keys():
			_reserved.erase(participant)
		_encounters.erase(record.id)
	else:
		record.phase = phase
		_freeze(record)
		_encounters[record.id] = record
	_committed_ids[command_id] = true
	_revision += 1


## The trusted caller supplies actor_id independently of the submitted envelope.
func submit(actor_id: String, request: Variant, known_storms: Array = []) -> Dictionary:
	return _submit(actor_id, request, known_storms, {})


## The service supplies the actual accessible inventory independently of the request.
func resupply(actor_id: String, request: Variant, stock: Dictionary) -> Dictionary:
	if not request is Dictionary or not request.get("type") is String or request.type != Command.RESUPPLY:
		return Command.rejected(_revision, "invalid_command")
	return _submit(actor_id, request, [], stock)


func configure_service(officer: String, personal: String, fleets: Dictionary, funds: Dictionary) -> bool:
	if (_setup_complete or _service != null or _yard != null or _front != null
			or _field != null or _boarding != null
			or not _is_kind(officer, Kind.CHARACTER) or not _is_kind(personal, Kind.FLEET)
			or _entities[personal].legal_owner_id != officer or _entities[personal].controller_id != officer):
		return false
	for actor: String in fleets:
		var fleet: String = fleets[actor]
		if (not _is_kind(actor, Kind.ORGANISATION) or not _is_kind(fleet, Kind.FLEET)
				or _entities[fleet].legal_owner_id != actor or _entities[fleet].controller_id != actor
				or not funds.get(actor) is int or funds[actor] < 0):
			return false
	_service = Service.new(officer, personal, fleets, funds)
	return true


func service_view(actor: String) -> Dictionary:
	if not _setup_complete or _service == null:
		return {}
	return _service.view(actor, _revision, now_min())


func payroll_view(actor: String) -> Dictionary:
	if not _setup_complete or _service == null:
		return {}
	return _service.payroll(actor)


func _service_order(request: Dictionary, minute: int, count: int, condition: Dictionary) -> Dictionary:
	var event := _service.apply(request, minute, count, _entities, _ships_by_fleet, condition)
	if event.has("error_code"):
		return event
	for change in event.transfers:
		_transfer_ship(request.type, change)
	event.erase("transfers")
	return event


func _submit(actor_id: String, request: Variant, known_storms: Array, stock: Dictionary) -> Dictionary:
	if not _setup_complete:
		return Command.rejected(_revision, "setup_incomplete")
	var error := Command.validate_envelope(request)
	if not error.is_empty():
		return Command.rejected(_revision, error)
	if actor_id != request.actor_id or not _is_actor(actor_id):
		return Command.rejected(_revision, "invalid_actor")
	if _committed_ids.has(request.id):
		return Command.rejected(_revision, "duplicate_command")
	if request.expected_revision != _revision:
		return Command.rejected(_revision, "stale_revision")

	var target: Variant = request.payload.get("fleet_id")
	if (target is String and _reserved.has(target) and _entities[target].kind == Kind.FLEET
			and _entities[target].controller_id == actor_id):
		return Command.rejected(_revision, "participant_reserved")

	if (not _galaxy.is_empty() and target == _galaxy.player.fleet_id and actor_id == _galaxy.player.id
			and _condition.get(_galaxy.player.ship_id, {}).get("hull", 1) == 0
			and request.type not in [Command.RESUPPLY, Command.ASSIGN_SHIPS]):
		return Command.rejected(_revision, "ship_disabled")

	# Validate the entire batch. Nothing may yield or call out during commit.
	var event: Dictionary
	match request.type:
		_ when request.type in Service.ACTIONS:
			if _service == null:
				return Command.rejected(_revision, "service_unavailable")
			if _clock.is_advancing() or not _encounters.is_empty():
				return Command.rejected(_revision, "not_at_boundary")
			event = _service_order(request, now_min(), _battles.size(), _condition)
			if event.has("error_code"):
				return Command.rejected(_revision, event.error_code)
		Recovery.RESCUE:
			event = _rescue(actor_id, request)
			if event.has("error_code"):
				return Command.rejected(_revision, event.error_code)
		Progression.LEARN:
			if _progression == null or actor_id != _galaxy.player.id:
				return Command.rejected(_revision, "invalid_actor")
			if _clock.is_advancing() or not _encounters.is_empty():
				return Command.rejected(_revision, "not_at_boundary")
			error = _progression.learn(request.id, request.payload)
			if error != "":
				return Command.rejected(_revision, error)
			event = {"type": "skill_learned", "entity_ids": [actor_id],
					"payload": {"command_id": request.id, "skill_id": request.payload.skill_id}}
		Boarding.BOARD:
			event = _board(actor_id, request.payload)
			if event.has("error_code"):
				return Command.rejected(_revision, event.error_code)
		_ when request.type in Field.ACTIONS:
			event = _field_action(actor_id, request)
			if event.has("error_code"):
				return Command.rejected(_revision, event.error_code)
		_ when request.type in Yard.ACTIONS:
			if _clock.is_advancing():
				return Command.rejected(_revision, "not_at_boundary")
			var minute := now_min()
			if (request.type in Yard.Repairs.ACTIONS or request.type in Yard.Salvage.ACTIONS) and _pending_minutes > 0:
				return Command.rejected(_revision, "not_at_boundary")
			if request.type == Yard.Repairs.FINISH and _yard != null and not _yard.repairs.job.is_empty():
				# Collection can wait to the deadline only at a quiet clock boundary.
				if not _encounters.is_empty():
					return Command.rejected(_revision, "participant_reserved")
				var clock := _clock.snapshot()
				minute = maxi(minute, _yard.repairs.job.due_min)
				var due: bool = not clock.queue.is_empty() and clock.queue.back().tick <= minute
				if minute > now_min() and (clock.paused or clock.target_min != now_min() or due):
					return Command.rejected(_revision, "clock_busy")
			event = _yard_move(request.id, request.type, request.payload, actor_id, _condition, _battles.size(), minute)
			if not event.has("error_code") and minute > now_min():
				_clock.advance(minute - now_min(), Clock.DEFAULT_BUDGET, Callable(), _progress)
			if event.has("error_code"):
				return Command.rejected(_revision, event.error_code)
		Command.RESUPPLY:
			if stock.is_empty():
				return Command.rejected(_revision, "source_required")
			error = _resupply(actor_id, request.payload, stock)
			if not error.is_empty():
				return Command.rejected(_revision, error)
			event = {"type": "fleet_resupplied", "entity_ids": [request.payload.fleet_id],
					"payload": {"command_id": request.id, "source_id": request.payload.source_id,
							"fuel": request.payload.fuel, "supplies": request.payload.supplies}}
		Command.MOVE_LOCAL, Command.APPROACH, Command.CANCEL_LOCAL, Command.DOCK, Command.UNDOCK:
			var result := _local_command(actor_id, request)
			if result.has("error_code"):
				return Command.rejected(_revision, result.error_code)
			event = result
		Command.SET_COURSE, Command.CANCEL_COURSE:
			if _local != null and _local.active():
				return Command.rejected(_revision, "in_transit")
			var result := _course_command(actor_id, request, known_storms)
			if result.has("error_code"):
				return Command.rejected(_revision, result.error_code)
			event = result
		Command.ASSIGN_SHIPS:
			error = _validate_assignment(actor_id, request.payload)
			if not error.is_empty():
				return Command.rejected(_revision, error)
			event = _commit_assignment(request)
		_:
			return Command.rejected(_revision, "unknown_command")

	_committed_ids[request.id] = true
	_revision += 1
	event.id = "event_%d" % _revision
	event.tick = _clock.now_min()
	return Command.accepted(_revision, event)


## Only the current single-ship player fleet has a defined cruise profile.
func _route_access(actor_id: String, fleet_id: String) -> String:
	if _galaxy.is_empty() or fleet_id != _galaxy.player.fleet_id:
		return "invalid_fleet"
	if _entities[fleet_id].controller_id != actor_id:
		return "not_controller"
	if fleet_members(fleet_id) != [_galaxy.player.ship_id]:
		return "unsupported_fleet"
	return ""


func _navigator() -> Travel:
	if _travel != null:
		return _travel
	return Travel.new(_station_anchor(_galaxy.player.station_id))


func _station_anchor(station_id: String) -> Vector2i:
	var system_id: String = _entities[station_id].territory_id
	for system in _galaxy.systems:
		if system.id == system_id:
			return Vector2i(system.x_ly, system.y_ly) * Travel.MLY_PER_LY
	return Vector2i.ZERO


func _system_id() -> String:
	if _travel == null:
		return _entities[_galaxy.player.station_id].territory_id
	if _travel.active():
		return ""
	return Local.system_at(_galaxy.systems, _travel.position_at(now_min()))


func _local_state() -> Local:
	if _local != null:
		return _local
	var berth: String = _galaxy.player.station_id
	return Local.new(Vector2i.ZERO if berth.is_empty() else Local.port_position(berth))


func _install_local(state: Local) -> void:
	if _travel == null:
		_travel = _navigator()
	if _logistics == null:
		_logistics = Logistics.new()
	_local = state


func local_status(actor_id: String, fleet_id: String) -> Dictionary:
	var error := _route_access(actor_id, fleet_id)
	if not error.is_empty():
		return {"error_code": error}
	var system_id := _system_id()
	if system_id.is_empty():
		return {"error_code": "outside_system"}
	var local := _local_state()
	return {"error_code": "", "system_id": system_id, "position_km": local.position_at(now_min()),
			"station_id": _galaxy.player.station_id, "arrival_min": local.eta,
			"approach_id": local.approach_id, "target_km": local.target,
			"now_min": now_min(), "revision": _revision}


func station_access(actor_id: String, fleet_id: String, station_id: String) -> Dictionary:
	var status := local_status(actor_id, fleet_id)
	if not status.error_code.is_empty():
		return status
	if not _is_kind(station_id, Kind.HOLDING) or _entities[station_id].territory_id != status.system_id:
		return {"error_code": "invalid_station"}
	return _local_state().port_info(station_id, _entities[station_id].controller_id,
			status.station_id, now_min())


func _stop_local() -> void:
	_clock.cancel_type(_local.event_type)
	_local.reset(_local.position_at(now_min()))


## Trusted simulation input for port access. A change of access never changes
## ownership or sovereignty. Undocking remains possible if access is revoked.
func set_docking_hostility(controller_id: String, hostile: bool) -> Dictionary:
	if _galaxy.is_empty() or not _galaxy.factions.any(func(f: Dictionary) -> bool: return f.id == controller_id):
		return {"error_code": "invalid_controller"}
	var local := _local_state()
	var interrupted := false
	if hostile != (controller_id in local.hostile_controllers):
		_install_local(local)
		if hostile:
			local.hostile_controllers.append(controller_id)
			local.hostile_controllers.sort()
			if not local.approach_id.is_empty() and _entities[local.approach_id].controller_id == controller_id:
				_stop_local()
				interrupted = true
		else:
			local.hostile_controllers.erase(controller_id)
	return {"error_code": "", "interrupted": interrupted, "reason": "hostile_port" if interrupted else ""}


func _local_command(actor_id: String, request: Dictionary) -> Dictionary:
	var p: Dictionary = request.payload
	var kind: String = request.type
	var validation := Command.validate_local(kind, p)
	if not validation.is_empty():
		return {"error_code": validation}
	var status := local_status(actor_id, p.fleet_id)
	if not status.error_code.is_empty():
		return status
	if p.expected_min != now_min():
		return {"error_code": "stale_time"}
	var local := _local_state()
	var berth: String = status.station_id
	var ids := [p.fleet_id]
	var event_type: String
	if kind == Command.CANCEL_LOCAL:
		if not local.active():
			return {"error_code": "no_local_course"}
		_stop_local()
		event_type = "local_cancelled"
	elif kind == Command.UNDOCK:
		if berth.is_empty():
			return {"error_code": "not_docked"}
		_install_local(local)
		_galaxy.player.station_id = ""
		ids.append(berth)
		event_type = "undocked"
	else:
		if not berth.is_empty():
			return {"error_code": "already_docked"}
		if local.active():
			return {"error_code": "in_transit"}
		var port: Dictionary
		if kind in [Command.APPROACH, Command.DOCK]:
			port = station_access(actor_id, p.fleet_id, p.station_id)
			if not port.error_code.is_empty():
				return port
			if port.hostile:
				return {"error_code": "hostile_port"}
			ids.append(p.station_id)
		if kind == Command.DOCK:
			if not port.can_dock:
				return {"error_code": "out_of_range"}
			local.reset(port.position_km)
			_install_local(local)
			_galaxy.player.station_id = p.station_id
			event_type = "docked"
		else:
			var candidate := Local.new(status.position_km)
			candidate.hostile_controllers = local.hostile_controllers.duplicate()
			var error := candidate.plan(p.target_km if port.is_empty() else port.position_km,
					p.get("station_id", ""), now_min(), status.system_id == _galaxy.hostile.system_id)
			if not error.is_empty():
				return {"error_code": error}
			if (_clock.occupied(candidate.deadline, Travel.PRIORITY, candidate.event_type)
					or _clock.schedule(candidate.deadline, Travel.PRIORITY, candidate.event_type) != OK):
				return {"error_code": "schedule_failed"}
			_install_local(candidate)
			event_type = "local_departed"
	return {"type": event_type, "entity_ids": ids, "payload": {"command_id": request.id}}


## Whitelist only the controlling observer's readings. No canonical records,
## encounter deadlines, enemy IDs, shipping manifests or private stock.
func chart(actor_id: String, known_storms: Array = []) -> Dictionary:
	if _galaxy.is_empty() or actor_id != _galaxy.player.id:
		return {"error_code": "invalid_observer"}
	var fleet: String = _galaxy.player.fleet_id
	var nav := navigation(actor_id, fleet)
	if not nav.error_code.is_empty():
		return nav
	var local := local_status(actor_id, fleet)
	var ports := []
	var bodies := []
	if local.error_code.is_empty():
		for station in _galaxy.stations:
			var holding: Dictionary = _entities[station.id]
			if holding.territory_id == local.system_id:
				var access := station_access(actor_id, fleet, station.id)
				access.owner = holding.legal_owner_id.capitalize()
				ports.append(access)
		for body in _galaxy.bodies:
			if body.system_id == local.system_id:
				bodies.append({"id": body.id, "kind": body.kind})
	var chart_data := {"error_code": "", "clock": calendar(), "paused": is_paused(),
			"credits": _galaxy.player.credits_cr, "fleet_id": fleet, "ships": ["Kestrel"],
			"nav": nav, "local": local, "stars": _sensors.stars(_galaxy.systems),
			"ports": ports, "bodies": bodies, "sensor_km": Sensors.RANGE_KM,
			"contacts": _sensors.contacts(local, now_min()), "storms": known_storms.duplicate(),
			"route": _travel.remaining(now_min()) if _travel != null else []}
	_freeze(chart_data)
	return chart_data


static func _freeze(value: Variant) -> void:
	if value is Dictionary:
		for key in value:
			_freeze(value[key])
		value.make_read_only()
	elif value is Array:
		for item in value:
			_freeze(item)
		value.make_read_only()


func _supply_minutes() -> int:
	return Logistics.supply_minutes(_galaxy.player, _logistics.debt_min if _logistics != null else 0)


func _resupply(actor_id: String, payload: Dictionary, stock: Dictionary) -> String:
	if not payload.get("fleet_id") is String or not payload.get("expected_min") is int:
		return "invalid_payload"
	var error := _route_access(actor_id, payload.fleet_id)
	if not error.is_empty():
		return error
	if payload.expected_min != now_min():
		return "stale_time"
	if (_travel != null and _travel.active()) or (_local != null and _local.active()):
		return "in_transit"
	if stock.get("id") is String and _is_kind(stock.id, Kind.HOLDING):
		var port := station_access(actor_id, payload.fleet_id, stock.id)
		if not port.error_code.is_empty() or not port.docked:
			return "not_docked"
		if "resupply" not in port.services:
			return "hostile_port"
	error = Logistics.transfer(_galaxy.player, stock, payload)
	if error.is_empty() and _logistics == null:
		_logistics = Logistics.new()
	return error


func navigation(actor_id: String, fleet_id: String) -> Dictionary:
	var error := _route_access(actor_id, fleet_id)
	if not error.is_empty():
		return {"error_code": error}
	var nav := _navigator()
	var fuel: int = _galaxy.player.fuel * Travel.UNIT - nav.debt_at(now_min())
	var status := Logistics.reserves(fuel, _supply_minutes(), _galaxy.player.station_id.is_empty())
	status.merge({"error_code": "", "position_mly": nav.position_at(now_min()),
			"arrival_min": nav.eta(), "revision": _revision, "now_min": now_min(), "fuel_micro": fuel})
	return status


func preview_route(actor_id: String, fleet_id: String, points: Variant, known_storms: Array = []) -> Dictionary:
	var error := _route_access(actor_id, fleet_id)
	if not error.is_empty():
		return {"error_code": error}
	if _local != null and _local.active():
		return {"error_code": "in_transit"}
	var plan := _navigator().plan(points, known_storms, now_min(), _galaxy.player.fuel)
	if plan.has("arrival_min"):
		plan.supply_cost_min = plan.arrival_min - now_min()
		plan.projected = Logistics.reserves(plan.reserve_micro, _supply_minutes() - plan.supply_cost_min, true)
	plan.expected_min = now_min()
	plan.expected_revision = _revision
	return plan


func _course_command(actor_id: String, request: Dictionary, known_storms: Array) -> Dictionary:
	var payload: Dictionary = request.payload
	var cancel: bool = request.type == Command.CANCEL_COURSE
	if (not payload.get("fleet_id") is String or not payload.get("expected_min") is int
			or payload.size() != (2 if cancel else 3) or (not cancel and not payload.has("waypoints_mly"))):
		return {"error_code": "invalid_payload"}
	var error := _route_access(actor_id, payload.fleet_id)
	if not error.is_empty():
		return {"error_code": error}
	if payload.expected_min != now_min():
		return {"error_code": "stale_time"}
	var nav := _navigator()
	if cancel:
		if not nav.active():
			return {"error_code": "no_course"}
		_clock.cancel_type(Travel.ARRIVAL)
		nav.stop(now_min())
	else:
		var plan := nav.plan(payload.waypoints_mly, known_storms, now_min(), _galaxy.player.fuel)
		if not plan.error_code.is_empty():
			return {"error_code": plan.error_code}
		# Reserve first dispatch at arrival without invalidating older unrelated deadlines.
		if _clock.occupied(plan.arrival_min, Travel.PRIORITY, Travel.ARRIVAL):
			return {"error_code": "schedule_failed"}
		if _clock.schedule(plan.arrival_min, Travel.PRIORITY, Travel.ARRIVAL, true) != OK:
			return {"error_code": "schedule_failed"}
		nav.start(now_min(), plan.legs)
		_travel = nav
		if _local != null:
			_local.reset(Vector2i.ZERO)
		_galaxy.player.station_id = ""
	return {"type": "course_cancelled" if cancel else "course_set", "entity_ids": [payload.fleet_id],
			"payload": {"command_id": request.id, "arrival_min": nav.eta()}}


func _progress(from_min: int, to_min: int) -> void:
	if _service != null:
		_service.advance(to_min)
	if _galaxy.is_empty():
		return
	if _logistics == null:
		_logistics = Logistics.new()
	_logistics.advance(_galaxy.player, to_min - from_min)
	if _travel != null and _travel.active():
		if _galaxy.has("preset_id") and _sensors.scan_route(_galaxy.systems, _travel, from_min, to_min):
			_progression.observe(_sensors.snapshot())
	elif _local != null and _system_id() == _galaxy.hostile.system_id:
		if _sensors.scan_local(_galaxy.hostile.system_id, _local, from_min, to_min):
			_progression.observe(_sensors.snapshot())
	if _local != null and _local.active() and to_min == _local.deadline:
		_local.reset(_local.position_at(to_min))
	if _travel == null or not _travel.active():
		return
	_galaxy.player.fuel -= _travel.units_spent(to_min) - _travel.units_spent(from_min)
	if to_min == _travel.eta():
		_travel.stop(to_min)


func _validate_assignment(actor_id: String, payload: Dictionary) -> String:
	var error := Command.validate_assignment(payload)
	if not error.is_empty():
		return error
	if not _is_kind(payload.fleet_id, Kind.FLEET):
		return "invalid_fleet"
	if _entities[payload.fleet_id].controller_id != actor_id:
		return "not_controller"
	for ship_id in payload.ship_ids:
		if not _is_kind(ship_id, Kind.SHIP):
			return "invalid_ship"
		var ship := _entities[ship_id]
		if ship.legal_owner_id != actor_id:
			return "not_owner"
		if not ship.fleet_id.is_empty() or _condition.get(ship_id, {}).get("hull", 1) == 0:
			return "ship_unavailable"
	return ""


func _commit_assignment(request: Dictionary) -> Dictionary:
	var fleet_id: String = request.payload.fleet_id
	var ships: Array[String] = []
	ships.assign(request.payload.ship_ids)
	ships.sort()
	for ship_id in ships:
		_attach_ship(ship_id, fleet_id)

	return {
		"type": "ships_assigned",
		"entity_ids": [fleet_id] + ships,
		"payload": {"command_id": request.id, "actor_id": request.actor_id},
	}


## Trusted simulation inputs, independent of wall time and command revisions.
func now_min() -> int:
	return _clock.now_min()


func calendar() -> Dictionary:
	return _clock.calendar()


func set_paused(value: bool) -> void:
	_clock.set_paused(value)


func is_paused() -> bool:
	return _clock.is_paused() or _battle_active()


## Independent of the map pause preference. Preserve queued events and the
## requested campaign horizon until a result service leaves the active phase.
func _battle_active() -> bool:
	for id in _encounters:
		if _encounters[id].phase == Encounter.ACTIVE:
			return true
	return false


func schedule_event(tick: int, priority: int, event_type: String) -> Error:
	if event_type in [Local.ARRIVAL, Local.ENCOUNTER] or (_local != null and _local.active()
			and priority == Travel.PRIORITY and tick == _local.deadline):
		return ERR_INVALID_PARAMETER
	if event_type == Travel.ARRIVAL or (_travel != null and _travel.active()
			and priority == Travel.PRIORITY and tick == _travel.eta()):
		return ERR_INVALID_PARAMETER
	return _clock.schedule(tick, priority, event_type)


func advance_time(minutes: int, budget: int = Clock.DEFAULT_BUDGET,
		dispatch: Callable = Callable()) -> Dictionary:
	return _clock.advance(minutes, budget, dispatch, _progress, _battle_active())


func draw_random(stream_name: String) -> int:
	return _random.draw(stream_name)


func can_save() -> bool:
	return (_setup_complete and _front == null and _field == null and _boarding == null
			and not _clock.is_advancing() and _encounters.is_empty())


## The codec only receives detached data. Never persist indexes or scene objects.
func snapshot() -> Dictionary:
	return _canonical_state().duplicate(true)


func _canonical_state() -> Dictionary:
	var state := {
		"setup_complete": _setup_complete, "revision": _revision,
		"committed_ids": _committed_ids, "entities": _entities, "next_id": _next_id,
		"clock": _clock.snapshot(), "random": _random.snapshot(),
	}
	if _service != null:
		state.service = _service.snapshot()
	if _boarding != null:
		state.boarding_digest = _boarding.digest()
	if _field != null:
		state.field_digest = _field.digest()
	if _yard != null:
		state.yard = _yard.snapshot()
	if not _battles.is_empty():
		state.battles = _battles
	if _pending_minutes > 0:
		state.pending_battle_minutes = _pending_minutes
	if not _encounters.is_empty():
		state.encounters = _encounters
	if not _galaxy.is_empty():
		state.galaxy = _galaxy
		var recovery := _recovery.snapshot()
		if not recovery.is_empty():
			state.recovery = recovery
		var choices := _progression.choices()
		if not choices.is_empty():
			state.skills = choices
	if _logistics != null:
		state.supply_debt_min = _logistics.debt_min
	var observations := _sensors.snapshot()
	if not observations.is_empty():
		state.observations = observations
	if _local != null:
		state.local = _local.snapshot()
	if _travel != null:
		state.navigation = _travel.snapshot()
	return state


## Same-build regression fingerprint. Exclude derived indexes and presentation data.
func campaign_hash() -> String:
	return JSON.stringify(_canonical_state(), "", true, true).sha256_text()


## Close a freshly reconstructed world only after validating its continuation state.
func finish_restoration(next_id: int, commands: Array, clock: Dictionary, streams: Dictionary,
		components: Dictionary = {}, travel: Travel = null, logistics: Logistics = null,
		local_data: Dictionary = {}, observations: Dictionary = {}, battles: Array = [],
		catalogue: Registry = null, moves: Array = [], salvage_times: Array = [],
		skills: Array = [], recovery: Dictionary = {}) -> bool:
	if _setup_complete or _clock.is_advancing() or next_id < 1 or next_id > _entities.size() + 1:
		return false
	for i in range(1, next_id):
		if not _entities.has("e_%d" % i):
			return false
	var committed: Dictionary[String, bool] = {}
	for id in commands:
		if not id is String or id.is_empty() or id != id.strip_edges() or committed.has(id):
			return false
		committed[id] = true
	var local: Local
	if not local_data.is_empty():
		if travel == null or logistics == null or (travel.active() and not components.player.station_id.is_empty()):
			return false
		var system_id := "" if travel.active() else Local.system_at(components.systems, travel.position_at(clock.now_min))
		local = Local.restore(local_data, clock.now_min, components, _entities, system_id)
		if local == null:
			return false
	var deadline := -1
	var expected := ""
	if travel != null and travel.active():
		deadline = travel.eta()
		expected = Travel.ARRIVAL
	elif local != null and local.active():
		deadline = local.deadline
		expected = local.event_type
	var arrivals := 0
	for event in clock.queue:
		if event.type in [Travel.ARRIVAL, Local.ARRIVAL, Local.ENCOUNTER]:
			if event.type != expected or deadline != event.tick or event.priority != Travel.PRIORITY:
				return false
			arrivals += 1
		elif event.tick == deadline and event.priority == Travel.PRIORITY:
			return false
	if arrivals != (0 if expected.is_empty() else 1):
		return false
	var sensors := Sensors.new()
	if not sensors.restore(observations, components, clock.now_min):
		return false
	var restored_clock := Clock.new()
	if not restored_clock.restore(clock) or not _random.restore_states(streams):
		return false
	var used := {}
	var claims: Array = recovery.get("claims", [])
	if not components.is_empty():
		_recovery = Recovery.new(recovery.get("preset", Recovery.STANDARD), recovery.get("ironman", false))
	elif not recovery.is_empty():
		return false
	var latest := _condition.duplicate(true)
	var elapsed := 0
	# Reapply yard orders in their original position relative to battles.
	# Old results must match ownership at the time, even after later sales.
	var index := 0
	for count in range(battles.size() + 1):
		while index < moves.size() and moves[index].after_battles == count:
			var move: Dictionary = moves[index]
			if not committed.has(move.id) or used.has(move.id):
				return false
			if _service != null:
				var minute: int = move.payload.minute
				if minute < elapsed or minute > clock.now_min:
					return false
				elapsed = minute
				_service.advance(elapsed)
				if _service_order(move, elapsed, count, latest).has("error_code"):
					return false
				used[move.id] = true
				index += 1
				continue
			if _yard == null:
				return false
			if move.type in Yard.Repairs.ACTIONS or move.type in Yard.Salvage.ACTIONS:
				if move.minute < elapsed or move.minute > clock.now_min:
					return false
				elapsed = move.minute
			if _yard_move(move.id, move.type, move.payload, _yard.customer, latest, count, elapsed).has("error_code"):
				return false
			used[move.id] = true
			index += 1
		if count == battles.size():
			break
		var entry: Variant = battles[count]
		if (not entry is Dictionary or entry.size() != 2 or not entry.get("command_id") is String
				or not committed.has(entry.command_id) or used.has(entry.command_id)
				or not Result.valid(entry.get("result"), _entities, latest)):
			return false
		var data: Dictionary = entry.result
		used[entry.command_id] = true
		if (not committed.has(data.encounter_id) or used.has(data.encounter_id)
				or not _is_kind(data.system_id, Kind.TERRITORY)):
			return false
		used[data.encounter_id] = true
		if _service != null:
			elapsed = _service.earliest_deployment(data.ships, elapsed)
			_service.advance(elapsed)
			for ship in data.ships.values():
				if _service.blocked(ship.fleet_id):
					return false
		if data.minutes > clock.now_min - elapsed:
			return false
		elapsed += data.minutes
		if _yard != null:
			if count >= _yard.repairs.legacy_battles and not _yard.repairs.accepts(data):
				return false
			var offset := count - _yard.salvage.legacy_battles
			if offset >= 0:
				if offset >= salvage_times.size() or salvage_times[offset] < elapsed or salvage_times[offset] > clock.now_min:
					return false
				elapsed = salvage_times[offset]
			_yard.settle_battle(data, count, elapsed)
		latest.merge(data.ships, true)
		if _recovery != null:
			_recovery.observe(data, components.player.ship_id)
			if not _recovery.replay(claims, components.player, latest, committed, used):
				return false
	if index != moves.size() or elapsed > clock.now_min:
		return false
	for entry in battles:
		_index_battle(entry.command_id, entry.result.duplicate(true))
	if _recovery != null and not _recovery.matches(claims, components.player.credits_cr):
		return false
	if _yard != null or not claims.is_empty():
		_condition = latest
	if _service != null:
		_service.advance(clock.now_min)
	_clock = restored_clock
	_sensors = sensors
	_travel = travel
	_local = local
	_logistics = logistics
	_next_id = next_id
	_committed_ids = committed
	_revision = committed.size()
	if not finish_setup(components, catalogue):
		return false
	# A candidate is never published if any replayed purchase is invalid.
	for choice in skills:
		if (_progression == null or not choice is Dictionary or choice.size() != 2
				or not choice.get("command_id") is String or not choice.get("skill_id") is String
				or not committed.has(choice.command_id) or used.has(choice.command_id)
				or _progression.learn(choice.command_id, {"skill_id": choice.skill_id}) != ""):
			return false
		used[choice.command_id] = true
	return true


func _is_kind(id: String, kind: Kind) -> bool:
	return _entities.has(id) and _entities[id].kind == kind


func _is_actor(id: String) -> bool:
	return _is_kind(id, Kind.CHARACTER) or _is_kind(id, Kind.ORGANISATION)


func _valid_sovereign(id: String) -> bool:
	return id.is_empty() or _is_kind(id, Kind.ORGANISATION)


func _register(kind: Kind, id: String, fields: Dictionary) -> String:
	if _setup_complete:
		return ""
	if id.is_empty():
		# A previously registered record may already occupy a generated ID.
		while true:
			id = "e_%d" % _next_id
			_next_id += 1
			if not _entities.has(id):
				break
	elif not id.is_valid_ascii_identifier() or _entities.has(id):
		return ""

	fields.id = id
	fields.kind = kind
	_entities[id] = fields
	return id


## One authoritative result per encounter. Commands carry no player-supplied
## loss or reward fields. All guards precede the synchronous state change.
func commit_battle(result: Result, command_id: String, expected_revision: int) -> Dictionary:
	if result == null:
		return {"error_code": "unfinished_battle"}
	var data := result.record()
	var id: String = data.encounter_id
	if _resolved.has(id):
		return {"error_code": "duplicate_result"}
	var error := _encounter_guard(command_id, expected_revision)
	if not error.is_empty():
		return {"error_code": error}
	if (not _encounters.has(id) or not result.matches(_encounters[id])
			or not Result.valid(data, _entities, _condition, _boarding != null)):
		return {"error_code": "invalid_result"}
	var encounter: Dictionary = _encounters[id]
	for participant in encounter.fleets.keys() + encounter.ships.keys():
		if _reserved.get(participant) != id:
			return {"error_code": "invalid_result"}
	if Clock.MAX_MINUTE - now_min() - _pending_minutes < data.minutes:
		return {"error_code": "time_overflow"}

	if _yard != null:
		if not _yard.repairs.accepts(data):
			return {"error_code": "invalid_result"}
		_yard.settle_battle(data, _battles.size(), now_min() + _pending_minutes + data.minutes)
	_index_battle(command_id, data)
	if _boarding != null:
		_boarding.observe(data)
	if _progression != null:
		_recovery.observe(data, _galaxy.player.ship_id)
		_progression.battle(_galaxy.player.id, data)
		_reputation.battle(_galaxy.player.id, data, _organisations)
	_committed_ids[command_id] = true
	_revision += 1
	for participant in encounter.fleets.keys() + encounter.ships.keys():
		_reserved.erase(participant)
	_encounters.erase(id)
	_pending_minutes += data.minutes
	var events := []
	if not _battle_active():
		events = _clock.apply_battle_minutes(_pending_minutes, _progress)
		_pending_minutes = 0
	return {"error_code": "", "result_id": data.result_id, "events": events}


func _index_battle(command_id: String, data: Dictionary) -> void:
	var entry := {"command_id": command_id, "result": data}
	_freeze(entry)
	_battles.append(entry)
	_resolved[data.encounter_id] = true
	_condition.merge(data.ships, true)


## Trusted inspection. A disabled hull retains its ID and title, but cannot
## deploy until recovery. Award totals derive from the immutable history.
func battle_state(ship_id: String) -> Dictionary:
	if not _condition.has(ship_id) or not _condition[ship_id].has("armour"):
		return {}
	var state: Dictionary = _condition[ship_id].duplicate(true)
	state.xp = 0
	for entry in _battles:
		state.xp += entry.result.ships.get(ship_id, {}).get("xp", 0)
	return state


## Trusted settlement queries. Views never receive another fleet's history.
func battle_count() -> int:
	return _battles.size()


func committed_battle(index: int) -> Dictionary:
	if index < 0 or index >= _battles.size():
		return {}
	return _battles[index].result


func frontier_status(actor: String, fleet: String, target: String) -> String:
	if (_galaxy.is_empty() or _galaxy.player.id != actor or _galaxy.player.fleet_id != fleet
			or not _galaxy.has("preset_id")):
		return ""
	for system in _galaxy.systems:
		if system.id == target and system.role == "frontier":
			return "surveyed" if target in _sensors.snapshot().get("discovered", []) else "unknown"
	return ""


func yard_move_count() -> int:
	return _yard.moves.size() if _yard != null else 0


func committed_strip(actor: String, index: int) -> Dictionary:
	if _yard == null or actor != _yard.customer or index < 0 or index >= _yard.moves.size():
		return {}
	var move: Dictionary = _yard.moves[index]
	return move.duplicate(true) if move.type == Yard.Salvage.STRIP else {}


## Trusted in-memory exploration scenario. Field inventory has no save schema.
func configure_field(sites: Dictionary, teams: Dictionary, fits: Dictionary) -> bool:
	if _setup_complete or _service != null or _field != null or _yard != null or _boarding != null:
		return false
	for fleet in teams:
		if (not _is_kind(fleet, Kind.FLEET) or not _is_kind(teams[fleet].ship_id, Kind.SHIP)
				or _entities[teams[fleet].ship_id].fleet_id != fleet):
			return false
	for site in sites.values():
		if site.has("ship_id") and (not _is_kind(site.ship_id, Kind.SHIP) or not fits.has(site.ship_id)):
			return false
	_ship_fits = fits.duplicate(true)
	for site in sites.values():
		if site.has("ship_id"):
			_condition[site.ship_id] = {"hull": 0}
	_field = Field.new(sites, teams)
	return true


func field_view(actor: String) -> Dictionary:
	if _field == null:
		return {}
	var data := _field.view(actor, now_min(), _entities)
	if not data.is_empty():
		data.revision = _revision
		for team in data.teams.values():
			if team.tow_id != "":
				team.tow_hp = _condition[team.tow_id].hull
	_freeze(data)
	return data


func survey_status(actor: String, fleet: String, id: String) -> String:
	if _field != null:
		return _field.status(actor, fleet, id, _entities)
	return frontier_status(actor, fleet, id)


func preview_field(actor: String, kind: String, payload: Dictionary) -> Dictionary:
	if _field == null:
		return {"error_code": "unavailable"}
	var plan := _field.quote(actor, kind, payload, now_min(), _entities, _condition)
	_freeze(plan)
	return plan


func _field_action(actor: String, request: Dictionary) -> Dictionary:
	var plan := preview_field(actor, request.type, request.payload)
	if plan.error_code != "":
		return plan
	var clock := _clock.snapshot()
	var finish: int = now_min() + plan.minutes
	if (_clock.is_advancing() or clock.paused or clock.target_min != now_min() or not _encounters.is_empty()
			or (not clock.queue.is_empty() and clock.queue.back().tick <= finish)):
		return {"error_code": "clock_busy"}
	_clock.advance(plan.minutes, Clock.DEFAULT_BUDGET, Callable(), _progress)
	var stripped := _field.settle(actor, request.type, request.payload, plan, finish)
	if stripped != "":
		_ship_fits[stripped] = {}
	var fleet: String = request.payload.fleet_id
	var affected := [fleet, request.payload.site_id]
	if request.type == Field.TOW:
		_condition[plan.ship_id] = {"hull": plan.hull_hp, "status": "recovered"}
		_transfer_ship(request.type, {"ship_id": plan.ship_id, "legal_owner_id": actor,
				"from_id": "", "to_id": fleet})
		affected.append(plan.ship_id)
	return {"type": request.type, "entity_ids": affected, "payload": plan}


## Trusted formation and catalogue. The drill has its own replay format.
func configure_boarding(source: String, capacity: int, stores: int, roster: Dictionary, registry: Registry) -> bool:
	if (_setup_complete or _yard != null or _field != null or _boarding != null
			or _service != null or not roster.has(source) or capacity < 0 or stores < 0):
		return false
	var profiles := {}
	var fits := {}
	for id: String in roster:
		var spec: Dictionary = roster[id]
		if (not _is_kind(id, Kind.SHIP) or not spec.get("name") is String or not spec.get("hull_id") is String
				or not spec.get("surrender_percent") is int or spec.surrender_percent < 0 or spec.surrender_percent >= 100):
			return false
		var profile := registry.definition(spec.hull_id)
		var fit := registry.default_fit(spec.hull_id)
		if profile.get("kind") != "hull" or fit.error_code != "":
			return false
		profiles[id] = {"name": spec.name, "model": profile.display_name, "crew": profile.crew,
				"surrender_percent": spec.surrender_percent}
		fits[id] = fit.installed
	if capacity > profiles[source].crew:
		return false
	_ship_fits = fits
	_boarding = Boarding.new(source, capacity, stores, profiles)
	return true


func boarding_view(actor: String) -> Dictionary:
	if _boarding == null:
		return {}
	var view := _boarding.view(actor, _entities, _revision)
	_freeze(view)
	return view


func preview_boarding(actor: String, payload: Dictionary) -> Dictionary:
	if _boarding == null:
		return {"error_code": "boarding_unavailable"}
	if _clock.is_advancing() or not _encounters.is_empty() or _pending_minutes != 0:
		return {"error_code": "not_at_boundary"}
	var plan := _boarding.quote(actor, payload, _entities, _condition)
	_freeze(plan)
	return plan


func _board(actor: String, payload: Dictionary) -> Dictionary:
	var plan := preview_boarding(actor, payload)
	if plan.error_code != "":
		return plan
	var id: String = payload.ship_id
	var outcome := _boarding.settle(id, plan, draw_random("battles"))
	if not outcome.captured:
		return {"type": "boarding_repelled", "entity_ids": [id, payload.fleet_id], "payload": outcome}
	# The committed battle remains immutable. Retire any live wreck claim
	# and keep the prize out of combat pending crew and repair work.
	var state: Dictionary = _condition[id].duplicate(true)
	state.merge({"status": "captured", "wreck_id": "", "legal_owner_id": actor, "controller_id": actor,
			"fleet_id": payload.fleet_id}, true)
	_condition[id] = state
	outcome.merge({"from_id": _entities[id].fleet_id, "to_id": payload.fleet_id, "legal_owner_id": actor})
	return _transfer_ship("ship_captured", outcome)
