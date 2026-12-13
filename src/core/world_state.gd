class_name WorldState
extends RefCounted
## Campaign-local identity and relationships. Only domain code may build or mutate this state.

enum Kind { CHARACTER, ORGANISATION, TERRITORY, HOLDING, FLEET, SHIP }

var _entities: Dictionary[String, Dictionary] = {}
var _next_id: int = 1
# Derived from ship.fleet_id. Never accept a second membership list as input.
var _ships_by_fleet: Dictionary[String, Array] = {}


## A detached record for domain inspection. Unknown IDs return an empty dictionary.
func entity(id: String) -> Dictionary:
	var record: Dictionary = _entities.get(id, {}).duplicate(true)
	record.make_read_only()
	return record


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
	if not _is_kind(ship_id, Kind.SHIP) or not _is_kind(fleet_id, Kind.FLEET):
		return ERR_INVALID_PARAMETER
	var ship := _entities[ship_id]
	if not ship.fleet_id.is_empty():
		return ERR_ALREADY_IN_USE

	ship.fleet_id = fleet_id
	_ships_by_fleet.get_or_add(fleet_id, []).append(ship_id)
	return OK


## Stable ID order makes the roster reproducible after rebuilding the index.
func fleet_members(fleet_id: String) -> Array[String]:
	var members: Array[String] = []
	members.assign(_ships_by_fleet.get(fleet_id, []))
	members.sort()
	return members


func _is_kind(id: String, kind: Kind) -> bool:
	return _entities.has(id) and _entities[id].kind == kind


func _is_actor(id: String) -> bool:
	return _is_kind(id, Kind.CHARACTER) or _is_kind(id, Kind.ORGANISATION)


func _valid_sovereign(id: String) -> bool:
	return id.is_empty() or _is_kind(id, Kind.ORGANISATION)


func _register(kind: Kind, id: String, fields: Dictionary) -> String:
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
