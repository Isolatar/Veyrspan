extends RefCounted
## A single character's service record. Government fleet membership and
## title live in WorldState. Only the employer may promote or cede assets.

const Reputation := preload("res://src/core/player_reputation.gd")
const JOIN := "join_service"
const START := "begin_watch"
const PROMOTE := "promote_officer"
const RESIGN := "resign_service"
const DEFECT := "defect_service"
const SETTLE := "settle_custody"
const ACTIONS := [JOIN, START, PROMOTE, RESIGN, DEFECT, SETTLE]
const RANKS := ["", "Lieutenant", "Commander", "Captain", "Commodore", "Rear Admiral", "Fleet Admiral"]
const WATCH_MIN := 1440
const PAY_CR := [80, 120, 160, 200, 250, 300, 400]
const REQUIRED := [1, 2, 2, 2, 2, 2, 0]
const MAX_MIN := 9223372036854775807

var officer: String
var reputation := Reputation.new()
var _personal: String
var _fleets: Dictionary
var _funds: Dictionary
var _employer := ""
var _grade := 0
var _completed := 0
var _wallet := 0
var _watch := {}
var _claim := {}
var _orders := []


func _init(character: String, personal: String, postings: Dictionary, budgets: Dictionary) -> void:
	officer = character
	_personal = personal
	_fleets = postings.duplicate()
	_funds = budgets.duplicate()


func _assigned() -> String:
	return _fleets[_employer] if _grade > 0 else ""


func blocked(fleet: String) -> bool:
	return _watch.get("fleet_id") == fleet or _claim.get("fleet_id") == fleet


## Battle history stores duration but no absolute start time. A watch
## constrains the earliest possible deployment of its own participants.
func earliest_deployment(ships: Dictionary, minute: int) -> int:
	for ship in ships.values():
		if _watch.get("fleet_id") == ship.fleet_id:
			return maxi(minute, _watch.due_min)
	return minute


func view(actor: String, revision: int, minute: int) -> Dictionary:
	if actor != officer:
		return {}
	var status := "independent"
	if _employer != "":
		status = "commissioned" if _grade > 0 else "contractor"
	return {"revision": revision, "minute": minute, "officer_id": officer,
			"faction_id": _employer, "status": status, "rank": RANKS[_grade],
			"personal_fleet": _personal, "assigned_fleet": _assigned(), "wallet_cr": _wallet,
			"pay_cr": PAY_CR[_grade] if _employer != "" else 0,
			"completed": _completed, "required": REQUIRED[_grade] if _employer != "" else 0,
			"duty": _watch.duplicate(), "dispute": _claim.duplicate()}


func payroll(actor: String) -> Dictionary:
	if not _funds.has(actor):
		return {}
	return {"available_cr": _funds[actor],
			"escrow_cr": _watch.get("escrow_cr", 0) if actor == _employer else 0}


func snapshot() -> Dictionary:
	# Only evidence crosses the save boundary. Recompute the closing balances,
	# standing and duty from the journal on load.
	var closing := [view(officer, 0, 0), _funds, reputation.view(0)]
	return {"orders": _orders.duplicate(true), "digest": JSON.stringify(closing).sha256_text()}


## Each watch is funded in advance. Crossing the deadline once releases
## exactly one payment, even when time advances in a single large batch.
func advance(minute: int) -> void:
	if _watch.is_empty() or minute < _watch.due_min:
		return
	_wallet += _watch.escrow_cr
	_completed += 1
	reputation.watch_completed(_employer)
	_watch = {}


func _validate(actor: String, kind: String, p: Dictionary, minute: int) -> String:
	if not p.get("minute") is int or p.minute != minute:
		return "stale_time"
	var authority := officer
	if kind == PROMOTE:
		authority = _employer
	elif kind == SETTLE:
		authority = _claim.get("owner_id", "")
	if actor == "" or actor != authority:
		return "unauthorised"
	if kind in [JOIN, DEFECT]:
		if p.size() != 2 or not p.get("faction_id") is String or not _fleets.has(p.faction_id):
			return "invalid_faction"
		if p.faction_id == _employer or not _claim.is_empty():
			return "invalid_transition"
		if reputation.view(0).factions.get(p.faction_id, {}).get("relations", 0) < -20:
			return "entry_refused"
	elif kind == SETTLE:
		if p.size() != 2 or not p.get("decision") is String or p.decision not in ["return", "cede"]:
			return "invalid_settlement"
	elif p.size() != 1:
		return "invalid_payload"
	if (kind == JOIN) != (_employer == ""):
		return "invalid_transition"
	if not _watch.is_empty() and kind != DEFECT:
		return "on_duty"
	if not _claim.is_empty() and kind != SETTLE:
		return "contested"
	return ""


func _ready_fleet(id: String, owner: String, controller: String, entities: Dictionary,
		members: Dictionary, condition: Dictionary) -> bool:
	var fleet: Dictionary = entities[id]
	if fleet.legal_owner_id != owner or fleet.controller_id != controller:
		return false
	for ship in members.get(id, []):
		var state: Dictionary = condition.get(ship, {})
		if (entities[ship].legal_owner_id == owner and state.get("hull", 1) > 0
				and state.get("status") not in ["surrendered", "captured"]):
			return true
	return false


## WorldState has checked command identity, time boundary and battle locks.
## All checks precede changes. Only a signed cession returns title changes.
func apply(request: Dictionary, minute: int, battles: int, entities: Dictionary,
		members: Dictionary, condition: Dictionary) -> Dictionary:
	var p: Dictionary = request.payload
	var kind: String = request.type
	var error := _validate(request.actor_id, kind, p, minute)
	if error != "":
		return {"error_code": error}
	var affected := [officer]
	var changes := []
	var former := _employer
	match kind:
		JOIN:
			_employer = p.faction_id
		START:
			var fleet := _assigned() if _grade > 0 else _personal
			var owner := _employer if _grade > 0 else officer
			if not _ready_fleet(fleet, owner, officer, entities, members, condition):
				return {"error_code": "fleet_unavailable"}
			if minute > MAX_MIN - WATCH_MIN:
				return {"error_code": "time_overflow"}
			if _funds[_employer] < PAY_CR[_grade]:
				return {"error_code": "unfunded"}
			_funds[_employer] -= PAY_CR[_grade]
			_watch = {"id": request.id, "fleet_id": fleet, "due_min": minute + WATCH_MIN,
					"escrow_cr": PAY_CR[_grade], "task": "port_watch" if _grade == 0 else "patrol_watch"}
			affected.append(fleet)
		PROMOTE:
			if _grade == RANKS.size() - 1 or _completed < REQUIRED[_grade]:
				return {"error_code": "not_eligible"}
			var fleet: String = _fleets[_employer]
			var current := officer if _grade > 0 else _employer
			if not _ready_fleet(fleet, _employer, current, entities, members, condition):
				return {"error_code": "fleet_unavailable"}
			entities[fleet].controller_id = officer
			_grade += 1
			_completed = 0
			affected.append(fleet)
		RESIGN, DEFECT:
			var defecting := kind == DEFECT
			if not _watch.is_empty():
				_funds[former] += _watch.escrow_cr
				_watch = {}
			if _grade > 0:
				var fleet := _assigned()
				entities[fleet].controller_id = former
				affected.append(fleet)
				if defecting:
					_claim = {"fleet_id": fleet, "owner_id": former, "recipient_id": p.faction_id}
			reputation.departure(former, defecting)
			_employer = p.faction_id if defecting else ""
			_grade = 0
			_completed = 0
		SETTLE:
			var source: String = _claim.fleet_id
			var target: String = _fleets[_employer]
			affected.append(source)
			if p.decision == "cede":
				affected.append(target)
				for ship in members[source]:
					if entities[ship].legal_owner_id != _claim.owner_id:
						return {"error_code": "title_mismatch"}
					changes.append({"ship_id": ship, "from_id": source, "to_id": target, "legal_owner_id": _employer})
					affected.append(ship)
			_claim = {}
		_:
			return {"error_code": "unknown_command"}
	_orders.append({"id": request.id, "type": kind, "actor_id": request.actor_id,
			"payload": p.duplicate(), "after_battles": battles})
	return {"type": kind, "entity_ids": affected, "transfers": changes,
			"payload": {"command_id": request.id, "former_id": former, "faction_id": _employer,
					"rank": RANKS[_grade], "decision": p.get("decision", "")}}
