class_name WorldState
extends RefCounted
## Campaign-local identity and relationships. Only domain code may build or mutate this state.

enum Kind { CHARACTER, ORGANISATION, TERRITORY, HOLDING, FLEET, SHIP }

const Clock := preload("res://src/core/campaign_clock.gd")
const RandomStreams := preload("res://src/core/random_streams.gd")
const Travel := preload("res://src/core/hyperspace.gd")
const Logistics := preload("res://src/core/fleet_logistics.gd")
const Command := preload("res://src/core/command.gd")

var _logistics: Logistics
var _travel: Travel
var _clock := Clock.new()
var _random: RandomStreams
var _setup_complete := false
var _galaxy := {}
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


## Close trusted construction permanently. The initial snapshot has revision zero.
func finish_setup(components: Dictionary = {}) -> void:
	if _setup_complete:
		return
	_galaxy = components.duplicate(true)
	_setup_complete = true


func galaxy() -> Dictionary:
	return _galaxy.duplicate(true)


func revision() -> int:
	return _revision


## The trusted caller supplies actor_id independently of the submitted envelope.
func submit(actor_id: String, request: Variant, known_storms: Array = []) -> Dictionary:
	return _submit(actor_id, request, known_storms, {})


## The service supplies the actual accessible inventory independently of the request.
func resupply(actor_id: String, request: Variant, stock: Dictionary) -> Dictionary:
	if not request is Dictionary or not request.get("type") is String or request.type != Command.RESUPPLY:
		return Command.rejected(_revision, "invalid_command")
	return _submit(actor_id, request, [], stock)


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

	# Validate the entire batch. Nothing may yield or call out during commit.
	var event: Dictionary
	match request.type:
		Command.RESUPPLY:
			if stock.is_empty():
				return Command.rejected(_revision, "source_required")
			error = _resupply(actor_id, request.payload, stock)
			if not error.is_empty():
				return Command.rejected(_revision, error)
			event = {"type": "fleet_resupplied", "entity_ids": [request.payload.fleet_id],
					"payload": {"command_id": request.id, "source_id": request.payload.source_id,
							"fuel": request.payload.fuel, "supplies": request.payload.supplies}}
		Command.SET_COURSE, Command.CANCEL_COURSE:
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
	var system_id: String = _entities[_galaxy.player.station_id].territory_id
	for system in _galaxy.systems:
		if system.id == system_id:
			return Travel.new(Vector2i(system.x_ly, system.y_ly) * Travel.MLY_PER_LY)
	return null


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
	if _travel != null and _travel.active():
		return "in_transit"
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
		_galaxy.player.station_id = ""
	return {"type": "course_cancelled" if cancel else "course_set", "entity_ids": [payload.fleet_id],
			"payload": {"command_id": request.id, "arrival_min": nav.eta()}}


func _progress(from_min: int, to_min: int) -> void:
	if _galaxy.is_empty():
		return
	if _logistics == null:
		_logistics = Logistics.new()
	_logistics.advance(_galaxy.player, to_min - from_min)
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
		if not ship.fleet_id.is_empty():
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
	return _clock.is_paused()


func schedule_event(tick: int, priority: int, event_type: String) -> Error:
	if event_type == Travel.ARRIVAL or (_travel != null and _travel.active()
			and priority == Travel.PRIORITY and tick == _travel.eta()):
		return ERR_INVALID_PARAMETER
	return _clock.schedule(tick, priority, event_type)


func advance_time(minutes: int, budget: int = Clock.DEFAULT_BUDGET,
		dispatch: Callable = Callable()) -> Dictionary:
	return _clock.advance(minutes, budget, dispatch, _progress)


func draw_random(stream_name: String) -> int:
	return _random.draw(stream_name)


func can_save() -> bool:
	return _setup_complete and not _clock.is_advancing()


## The codec only receives detached data. Never persist indexes or scene objects.
func snapshot() -> Dictionary:
	return _canonical_state().duplicate(true)


func _canonical_state() -> Dictionary:
	var state := {
		"setup_complete": _setup_complete, "revision": _revision,
		"committed_ids": _committed_ids, "entities": _entities, "next_id": _next_id,
		"clock": _clock.snapshot(), "random": _random.snapshot(),
	}
	if not _galaxy.is_empty():
		state.galaxy = _galaxy
	if _logistics != null:
		state.supply_debt_min = _logistics.debt_min
	if _travel != null:
		state.navigation = _travel.snapshot()
	return state


## Same-build regression fingerprint. Exclude derived indexes and presentation data.
func campaign_hash() -> String:
	return JSON.stringify(_canonical_state(), "", true, true).sha256_text()


## Close a freshly reconstructed world only after validating its continuation state.
func finish_restoration(next_id: int, commands: Array, clock: Dictionary, streams: Dictionary,
		components: Dictionary = {}, travel: Travel = null, logistics: Logistics = null) -> bool:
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
	var arrivals := 0
	for event in clock.queue:
		if event.type == Travel.ARRIVAL:
			if travel == null or not travel.active() or travel.eta() != event.tick or event.priority != Travel.PRIORITY:
				return false
			arrivals += 1
		elif travel != null and travel.active() and event.tick == travel.eta() and event.priority == Travel.PRIORITY:
			return false
	if arrivals != (1 if travel != null and travel.active() else 0):
		return false
	var restored_clock := Clock.new()
	if not restored_clock.restore(clock) or not _random.restore_states(streams):
		return false
	_clock = restored_clock
	_travel = travel
	_logistics = logistics
	_next_id = next_id
	_committed_ids = committed
	_revision = committed.size()
	finish_setup(components)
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
