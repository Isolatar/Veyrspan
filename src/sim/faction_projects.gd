extends RefCounted
## A single controlled depot. Planning may earmark resources for future
## work or send an existing local reserve to the garrison. No ship launch,
## migration or territorial change occurs here.

const World := preload("res://src/core/world_state.gd")
const Planner := preload("res://src/core/faction_planner.gd")
const KESTREL := "base:frigate_patrol"
const DAY := 1440
const REQUIREMENTS := {
	Planner.BUILD: {"credits_cr": 8000, "base:metals": 180, "base:components": 90,
			"base:electronics": 20, "yard_days": 20},
	Planner.SETTLE: {"credits_cr": 6000, "colonists": 50, "base:supplies": 40,
			"base:components": 10, "infrastructure_kits": 1, "transport_berths": 50},
	Planner.REINFORCE: {"crew": 40, "base:fuel": 30, "base:supplies": 10},
}

var _world: World
var _actor: String
var _site: String
var _doctrine: String
var _free: Dictionary
var _floor_cr: int
var _assets: Dictionary
var _held := {}
var _assigned := {}
var _revision := 0
var _retry := {}


## Trusted opening stocks are disjoint from market tills and ship accounts.
func _init(world: World, actor: String, site: String, doctrine: String, stock: Dictionary,
		floor_cr: int, assets: Dictionary) -> void:
	_world = world
	_actor = actor
	_site = site
	_doctrine = doctrine
	_free = stock.duplicate()
	_floor_cr = floor_cr
	_assets = assets.duplicate(true)


func _controls(actor: String) -> bool:
	var depot := _world.entity(_site)
	return (actor == _actor and depot.get("kind") == World.Kind.HOLDING
			and depot.controller_id == actor and depot.legal_owner_id == actor)


func view(actor: String) -> Dictionary:
	if not _controls(actor):
		return {}
	return {"revision": _revision, "available": _free.duplicate(), "held": _held.duplicate(true),
			"assigned": _assigned.duplicate(true)}


func _eligible(kind: String) -> bool:
	if _held.has(kind) or _world.now_min() < _retry.get(kind, 0):
		return false
	for key in REQUIREMENTS[kind]:
		if _free.get(key, 0) < REQUIREMENTS[kind][key]:
			return false
	match kind:
		Planner.BUILD:
			return _assets.light_yard and KESTREL in _assets.blueprints
		Planner.SETTLE:
			var site: Dictionary = _assets.survey
			return (site.suitable and site.reachable and site.secured and site.unclaimed
					and site.expires_min > _world.now_min())
		Planner.REINFORCE:
			var fleet := _world.entity(_assets.garrison_id)
			var ship := _world.entity(_assets.reserve_id)
			return (fleet.get("kind") == World.Kind.FLEET and fleet.controller_id == _actor
					and fleet.legal_owner_id == _actor and ship.get("kind") == World.Kind.SHIP
					and ship.legal_owner_id == _actor and ship.fleet_id == ""
					and _assets.reserve_site == _site and _assets.garrison_site == _site
					and _world.encounter_for(_assets.garrison_id) == ""
					and _world.battle_state(_assets.reserve_id).get("hull", 1) > 0
					and not _assigned.has(_assets.reserve_id))
	return false


## Needs come from the organisation's own reports. Re-evaluate them before
## changing balances. The planner only sees the last site survey.
func decide(actor: String, needs: Dictionary) -> Dictionary:
	if not _controls(actor):
		return {}
	var options := []
	for kind: String in REQUIREMENTS:
		if needs.get(kind, 0) <= 0 or not _eligible(kind):
			continue
		options.append({"id": kind, "kind": kind, "benefit_cr": needs[kind], "risk_cr": 0,
				"spend_cr": REQUIREMENTS[kind].get("credits_cr", 0)})
	return Planner.choose(_doctrine, _free.get("credits_cr", 0), _floor_cr, options)


func allocate(actor: String, needs: Dictionary, revision: int) -> String:
	if not _controls(actor):
		return "unauthorised"
	if revision != _revision:
		return "stale_revision"
	var decision := decide(actor, needs)
	if decision.is_empty():
		return "no_feasible_project"
	var kind: String = decision.kind
	if kind == Planner.SETTLE and _world.entity(_assets.survey.system_id).get("sovereign_id") != "":
		return "site_unavailable"
	var cost: Dictionary = REQUIREMENTS[kind]
	if kind == Planner.REINFORCE:
		var id: String = _assets.reserve_id
		var receipt := _world.submit(actor, {"type": World.Command.ASSIGN_SHIPS, "actor_id": actor,
				"id": "reinforce_" + id, "expected_revision": _world.revision(),
				"payload": {"fleet_id": _assets.garrison_id, "ship_ids": [id]}})
		if not receipt.accepted:
			return receipt.error_code
		_assigned[id] = cost.duplicate()
	else:
		var target: String = KESTREL if kind == Planner.BUILD else _assets.survey.site_id
		_held[kind] = {"target_id": target, "reserved": cost.duplicate(), "minute": _world.now_min()}
	for key in cost:
		_free[key] -= cost[key]
	_revision += 1
	return ""


func release(actor: String, kind: String, revision: int) -> String:
	if not _controls(actor):
		return "unauthorised"
	if revision != _revision:
		return "stale_revision"
	if not _held.has(kind):
		return "not_reserved"
	for key in _held[kind].reserved:
		_free[key] += _held[kind].reserved[key]
	_held.erase(kind)
	_retry[kind] = _world.now_min() + DAY
	_revision += 1
	return ""
