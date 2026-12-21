extends RefCounted
## One post-battle opportunity per opposing hull. A failed attempt also
## commits its party and closes the opportunity.

const Standing := preload("res://src/core/player_reputation.gd")
const BOARD := "board_ship"
const PARTY := 4
const FIELDS := ["result_id", "fleet_id", "ship_id", "teams"]
const ELIGIBLE := ["disabled", "surrendered"]

var _source: String
var _capacity: int
var _stores: int
var _profiles: Dictionary
var _result := ""
var _actor := ""
var _fleet := ""
var _targets := {}
var _decisions := {}
var _standing := Standing.new()


func _init(source: String, capacity: int, stores: int, profiles: Dictionary) -> void:
	_source = source
	_capacity = capacity
	_stores = stores
	_profiles = profiles.duplicate(true)


func surrender_percent(id: String) -> int:
	return _profiles.get(id, {}).get("surrender_percent", 0)


## A live winner must have fought in this encounter. Do not offer an
## ally, a personal asset, a retreating ship or an undeployed reserve.
func observe(result: Dictionary) -> void:
	_targets.clear()
	_decisions.clear()
	_actor = ""
	_result = result.result_id
	var leader: Dictionary = result.ships.get(_source, {})
	if leader.get("status") != "survived" or leader.side != result.winner:
		return
	_actor = leader.controller_id
	_fleet = leader.fleet_id
	for id: String in result.ships:
		var ship: Dictionary = result.ships[id]
		if (ship.side == leader.side or ship.status not in ELIGIBLE or ship.legal_owner_id == _actor
				or not _profiles.has(id)):
			continue
		_targets[id] = ship


func view(actor: String, entities: Dictionary, revision: int) -> Dictionary:
	if actor.is_empty() or actor != _actor:
		return {}
	var targets := {}
	for id: String in _targets:
		var row: Dictionary = _targets[id]
		var profile: Dictionary = _profiles[id]
		var ship: Dictionary = entities[id]
		var disputed: bool = row.legal_owner_id != row.controller_id
		var target := {"ship_id": id, "name": profile.name, "model": profile.model,
				"status": row.status, "hull": row.hull, "initial_hull": row.initial_hull,
				"prior_owner": row.legal_owner_id, "operator": row.controller_id, "disputed": disputed,
				"owner": ship.legal_owner_id, "fleet_id": ship.fleet_id,
				"cost": Standing.seizure_cost(disputed), "decision": _decisions.get(id, {}).duplicate()}
		targets[id] = target
	return {"targets": targets, "revision": revision, "result_id": _result, "fleet_id": _fleet,
			"available": _capacity, "supplies": _stores, "source": _profiles[_source].name,
			"standing": _standing.view(revision).factions}


func quote(actor: String, payload: Dictionary, entities: Dictionary, condition: Dictionary) -> Dictionary:
	if (payload.size() != FIELDS.size() or not payload.has_all(FIELDS) or not payload.result_id is String
			or not payload.fleet_id is String or not payload.ship_id is String or not payload.teams is int
			or payload.teams < 1 or payload.teams > 3):
		return {"error_code": "invalid_payload"}
	if actor.is_empty() or actor != _actor or payload.fleet_id != _fleet:
		return {"error_code": "unauthorised"}
	if payload.result_id != _result or not _targets.has(payload.ship_id):
		return {"error_code": "ineligible_target"}
	var id: String = payload.ship_id
	if _decisions.has(id):
		return {"error_code": "already_resolved"}
	var row: Dictionary = _targets[id]
	var ship: Dictionary = entities[id]
	if (ship.fleet_id != row.fleet_id or ship.legal_owner_id != row.legal_owner_id
			or entities[row.fleet_id].controller_id != row.controller_id or condition.get(id) != row):
		return {"error_code": "target_changed"}
	if (entities[_source].fleet_id != _fleet or entities[_fleet].controller_id != actor
			or entities[_fleet].legal_owner_id != actor or entities[_source].legal_owner_id != actor
			or condition[_source].hull <= 0):
		return {"error_code": "source_unavailable"}
	var people: int = payload.teams * PARTY
	if people > _capacity:
		return {"error_code": "insufficient_boarders"}
	if payload.teams > _stores:
		return {"error_code": "insufficient_supplies"}
	var nominal := _resistance(id)
	var risk := "High" if people < nominal else ("Moderate" if people == nominal else "Low")
	return {"error_code": "", "risk": risk, "boarders": people, "supplies": payload.teams}


## Surrender reduces organised resistance. Estimate from the hull's crew
## complement. Only resolution consumes a campaign battle-stream draw.
func _resistance(id: String) -> int:
	var divisor := 8.0 if _targets[id].status == "surrendered" else 4.0
	return ceili(_profiles[id].crew / divisor)


func settle(id: String, plan: Dictionary, draw: int) -> Dictionary:
	var row: Dictionary = _targets[id]
	var resistance := _resistance(id) + (draw % 3) - 1
	var won: bool = plan.boarders >= resistance
	_capacity -= plan.boarders
	_stores -= plan.supplies
	var outcome := {"captured": won, "resistance": resistance, "boarders": plan.boarders,
			"supplies": plan.supplies, "ship_id": id, "result_id": _result}
	if won:
		_standing.seizure(row.legal_owner_id, row.legal_owner_id != row.controller_id)
	_decisions[id] = outcome
	return outcome.duplicate()


func digest() -> String:
	return JSON.stringify([_source, _capacity, _stores, _profiles, _result, _decisions,
			_standing.view(0).factions], "", true, true).sha256_text()
