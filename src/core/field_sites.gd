extends RefCounted
## Local sensor contacts and one-use inventories. The scenario places a
## survey team in each system. Observations belong to the observing actor.

const Salvage := preload("res://src/core/salvage.gd")
const SURVEY := "survey_contact"
const TAKE := "recover_lots"
const TOW := "tow_freighter"
const ACTIONS := [SURVEY, TAKE, TOW]
const COSTS := {
	SURVEY: {"minutes": 20, "supplies": 1},
	TAKE: {"minutes": 30, "supplies": 2},
	TOW: {"minutes": 45, "supplies": 5},
}

var _sites: Dictionary
var _teams: Dictionary
var _observations := {}


func _init(sites: Dictionary, teams: Dictionary) -> void:
	_sites = sites.duplicate(true)
	_teams = teams.duplicate(true)
	for team in _teams.values():
		team.hold = {}
		team.used = 0
		team.tow_id = ""
	for site in _sites.values():
		site.claim = ""


## Include the private choices in replay comparisons without exposing loot.
func digest() -> String:
	return JSON.stringify([_sites, _teams, _observations], "", true, true).sha256_text()


func _local(actor: String, fleet: String, id: String, entities: Dictionary) -> bool:
	return (_teams.has(fleet) and entities[fleet].controller_id == actor
			and _sites.has(id) and _sites[id].system_id == _teams[fleet].system_id)


func status(actor: String, fleet: String, id: String, entities: Dictionary) -> String:
	if not _local(actor, fleet, id, entities):
		return ""
	return "surveyed" if _observations.get(actor, {}).has(id) else "unknown"


static func _free(team: Dictionary) -> int:
	return team.capacity - team.supplies - team.used


func view(actor: String, minute: int, entities: Dictionary) -> Dictionary:
	var teams := {}
	var contacts := {}
	for fleet: String in _teams:
		if entities[fleet].controller_id != actor:
			continue
		var team: Dictionary = _teams[fleet]
		teams[fleet] = team.duplicate(true)
		teams[fleet].free = _free(team)
		for id: String in _sites:
			if not _local(actor, fleet, id, entities):
				continue
			var site: Dictionary = _sites[id]
			var contact := {"id": id, "fleet_id": fleet, "signal": site.signal,
					"hazard": site.hazard, "status": status(actor, fleet, id, entities)}
			if contact.status == "surveyed":
				contact.merge({"seen_min": _observations[actor][id], "name": site.name,
						"finding": site.finding, "definition_id": site.definition_id,
						"expires_min": site.expires_min, "lots": {}})
				if site.has("coordinates_ly"):
					contact.coordinates_ly = site.coordinates_ly
				if site.claim != "":
					contact.status = "recovered" if site.claim == actor else "depleted"
				elif minute >= site.expires_min:
					contact.status = "expired"
				else:
					contact.lots = site.lots.duplicate(true)
					contact.exclusive = site.exclusive
					if site.has("ship_id"):
						contact.tow = {"ship_id": site.ship_id, "hull_hp": site.tow_hp}
			contacts[id] = contact
	return {"teams": teams, "contacts": contacts, "minute": minute} if not teams.is_empty() else {}


## No definition, selection validation or tow information before survey.
func quote(actor: String, kind: String, payload: Dictionary, minute: int, entities: Dictionary,
		condition: Dictionary) -> Dictionary:
	if (kind not in ACTIONS or not payload.get("fleet_id") is String or not payload.get("site_id") is String
			or not payload.get("expected_min") is int or payload.size() != (4 if kind == TAKE else 3)):
		return {"error_code": "invalid_payload"}
	if payload.expected_min != minute:
		return {"error_code": "stale_time"}
	var fleet: String = payload.fleet_id
	var id: String = payload.site_id
	if not _local(actor, fleet, id, entities):
		return {"error_code": "unavailable"}
	var team: Dictionary = _teams[fleet]
	if (entities[team.ship_id].fleet_id != fleet or condition.get(team.ship_id, {}).get("hull", 1) <= 0):
		return {"error_code": "ship_unavailable"}
	var known := status(actor, fleet, id, entities) == "surveyed"
	if not known and kind != SURVEY:
		return {"error_code": "survey_required"}
	if known and kind == SURVEY:
		return {"error_code": "already_surveyed"}
	var site: Dictionary = _sites[id]
	var plan: Dictionary = COSTS[kind].duplicate()
	plan.merge({"error_code": "", "cargo": 0, "items": [], "free": _free(team)})
	if plan.supplies > team.supplies:
		return {"error_code": "insufficient_supplies"}
	if minute > Salvage.Clock.MAX_MINUTE - plan.minutes:
		return {"error_code": "time_limit"}
	if kind == SURVEY:
		return plan
	if site.claim != "":
		return {"error_code": "depleted"}
	if minute + plan.minutes >= site.expires_min:
		return {"error_code": "site_expired"}
	if kind == TOW:
		if not site.has("ship_id") or team.tow_id != "":
			return {"error_code": "tow_unavailable"}
		var hull: Dictionary = entities[site.ship_id]
		if (hull.legal_owner_id != site.custodian or hull.fleet_id != ""
				or condition[site.ship_id].hull != 0):
			return {"error_code": "hull_unavailable"}
		plan.ship_id = site.ship_id
		plan.hull_hp = site.tow_hp
		return plan
	if not payload.get("items") is Array or payload.items.is_empty():
		return {"error_code": "empty_selection"}
	for key in payload.items:
		if not key is String or not site.lots.has(key) or key in plan.items:
			return {"error_code": "invalid_selection"}
		plan.items.append(key)
		plan.cargo += site.lots[key].cargo
	plan.items.sort()
	if site.exclusive and plan.items.size() > 1:
		plan.error_code = "choose_one"
	elif plan.cargo > plan.free:
		plan.error_code = "cargo_full"
	return plan


## Called once by the world after validating the entire action and its clock.
func settle(actor: String, kind: String, payload: Dictionary, plan: Dictionary, minute: int) -> String:
	var team: Dictionary = _teams[payload.fleet_id]
	var site: Dictionary = _sites[payload.site_id]
	team.supplies -= plan.supplies
	if kind == SURVEY:
		_observations.get_or_add(actor, {})[payload.site_id] = minute
		return ""
	if kind == TOW:
		team.tow_id = site.ship_id
	else:
		for key in plan.items:
			var lot: Dictionary = site.lots[key]
			team.hold[lot.id] = lot
		team.used += plan.cargo
	site.lots = {}
	site.claim = actor
	return site.get("ship_id", "") if kind == TAKE else ""


## Trusted local handoff. Move the lots out of the survey team's hold once.
func unload(fleet: String) -> Array:
	var team: Dictionary = _teams[fleet]
	var lots: Array = team.hold.values()
	team.hold.clear()
	team.used = 0
	return lots
