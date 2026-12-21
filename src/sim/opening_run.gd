extends "res://src/sim/hearth_contracts.gd"
## The freight scheduler owns the outward passage. Once the player chooses
## to intercept, the local clock and ship take over at the paid arrival.

const Loadout := preload("res://src/battle/delegated_loadout.gd")
const Field := World.Field
const SHIP := "starter_ship"
const SCOUT := "thorn"
const SYSTEM := "vs_06"
const ROSTER := {
	SHIP: {"name": "Kestrel", "hull_id": Starter.Galaxy.HULL, "surrender_percent": 0},
	SCOUT: {"name": "Thorn", "hull_id": "base:frigate_scout", "surrender_percent": 0},
}
const GOODS := "base:electronics"
const INTERCEPT := "intercept"
const SAFE := "stay_in_port"
const SELL := "sell_salvage"
const END := "complete"
const MANIFEST := {"cases": {"id": "thorn_cases", "name": "Electronics", "definition_id": GOODS,
		"quantity": 8, "cargo": 8, "value_cr": 640}}

var _ships := World.Registry.new()
var _stage := ""
var _arrival := {}
var _local := {}
var _field: Field
var _wreck := ""
var _sale := {}
var _revision := 0
var _arrival_revision := -1


func _prepare_ships() -> bool:
	if (_opening.ship_id != SHIP or _opening.hull_id != ROSTER[SHIP].hull_id
			or not _ships.load_file(Starter.Galaxy.SHIPS).is_empty()):
		return false
	world.create_organisation("raiders")
	world.create_fleet("raiders", "raiders", "outrider")
	if world.assign_ship(world.create_ship("raiders", SCOUT), "outrider") != OK:
		return false
	# Use actual default fits. No boarding team or surrender in this encounter.
	return world.configure_boarding(SHIP, 0, 0, ROSTER, _ships)


func advance() -> String:
	if _stage != "":
		return "passage_finished"
	if world.is_paused() or world.now_min() != freight.now_min():
		return "clock_busy"
	var issue := super()
	if issue != "":
		return issue
	world.advance_time(freight.now_min() - world.now_min())
	var state := super.view()
	if state.site_id == TO and state.contract.get("state") == "paid":
		_arrival = state
		_arrival_revision = world.revision()
		_stage = INTERCEPT
	return ""


func view() -> Dictionary:
	if _stage == "":
		return super()
	var state := _arrival.duplicate(true)
	state.merge({"stage": _stage, "revision": _revision,
			"recovered": 0, "sale_cr": 0, "traded_cr": _arrival.credits_cr - _opening.credits_cr})
	if not _local.is_empty():
		var ship := world.battle_state(SHIP)
		var target := world.battle_state(SCOUT)
		state.minute = world.now_min()
		state.fuel = _local.stores.fuel
		state.credits_cr = _local.account.credits_cr
		state.supplies = _local.stores.supplies
		state.recovered = _local.account.cargo.get(GOODS, 0)
		state.merge({"status": ship.status, "hull": ship.hull, "max_hp": ship.initial_hull, "xp": ship.xp,
				"enemy": target.status, "enemy_hp": target.hull, "wreck_id": _wreck})
		if _stage in [Field.SURVEY, Field.TAKE]:
			var report := _field.view(ACTOR, state.minute, _entities())
			state.contact = report.contacts[_wreck]
			state.free = report.teams[FLEET].free
			state.cost = Field.COSTS[_stage]
		if _stage == SELL:
			state.quote = destination.quote(ACTOR, _local.account, Market.SELL, _order_for_sale())
		if not _sale.is_empty():
			state.sale_cr = _sale.total_cr
			state.sold = _sale.quantity
	state.make_read_only()
	return state


## The caller chooses an action, never a payout, result, cargo or elapsed time.
func act(action: String, revision: int, market_revision := -1) -> String:
	if revision != _revision:
		return "stale_revision"
	if _stage in ["", END] or (action != _stage and not (_stage == INTERCEPT and action == SAFE)):
		return "unavailable"
	var issue := ""
	match action:
		SAFE:
			_stage = END
		INTERCEPT:
			issue = _intercept()
		Field.SURVEY, Field.TAKE:
			issue = _work(action)
		SELL:
			issue = _sell(market_revision)
	if issue == "":
		_revision += 1
	return issue


func _intercept() -> String:
	var courier := freight.fleet_view(ACTOR, FLEET)
	if (courier.get("site_id") != TO or courier.ship_id != SHIP or courier.active_id != ""
			or freight.now_min() != _arrival.minute or world.now_min() != _arrival.minute or world.is_paused()
			or world.encounter_for(FLEET) != "" or world.encounter_for("outrider") != ""
			or world.revision() != _arrival_revision or courier.destroyed or courier.credits_cr != _arrival.credits_cr
			or courier.capacity != World.Logistics.CARGO_CAPACITY - courier.supplies):
		return "fleet_unavailable"
	for quantity in courier.cargo.values():
		if quantity != 0:
			return "hold_occupied"
	var sides := {"blue": [FLEET], "red": ["outrider"]}
	var fight := "orchard_patrol"
	if (world.reserve_encounter(fight, SYSTEM, Vector2i.ZERO, sides, world.revision(), world.now_min()) != ""
			or world.advance_encounter(fight, "deploy", world.revision(), "deployment") != ""
			or world.advance_encounter(fight, "engage", world.revision(), "active") != ""):
		return "invalid_encounter"
	var policies := {FLEET: {"distance_m": 200, "retreat_percent": 25},
			"outrider": {"distance_m": 200, "retreat_percent": 0}}
	var result := Loadout.resolve(world.encounter(fight), _ships, ROSTER, policies)
	var receipt := world.commit_battle(result, "settle_patrol", world.revision())
	if receipt.error_code != "":
		return receipt.error_code
	# The encounter released its locks. No other dispatch is possible between
	# validating the docked courier and taking over its account.
	_local = freight.release_courier(ACTOR, FLEET, TO)
	if _local.is_empty():
		return "fleet_unavailable"
	var battle := world.committed_battle(world.battle_count() - 1)
	_local.upkeep.advance(_local.stores, battle.minutes)
	var target: Dictionary = battle.ships[SCOUT]
	if battle.ships[SHIP].status != "survived" or target.status != "disabled":
		_stage = END
		return ""
	_wreck = target.wreck_id
	var site := {"system_id": SYSTEM, "signal": "Fading transponder", "hazard": "Drifting debris",
			"name": "Thorn", "finding": "Sealed freight cases", "definition_id": ROSTER[SCOUT].hull_id,
			"exclusive": false, "lots": MANIFEST, "expires_min": world.now_min() + 120}
	var team := {"system_id": SYSTEM, "ship_id": SHIP, "supplies": _local.stores.supplies,
			"capacity": World.Logistics.CARGO_CAPACITY}
	_field = Field.new({_wreck: site}, {FLEET: team})
	_stage = Field.SURVEY
	return ""


func _entities() -> Dictionary:
	return {FLEET: world.entity(FLEET), SHIP: world.entity(SHIP)}


func _work(kind: String) -> String:
	if (world.battle_state(SCOUT).get("wreck_id") != _wreck or world.encounter_for(FLEET) != ""
			or world.encounter_for(SCOUT) != ""):
		return "wreck_unavailable"
	var command := {"fleet_id": FLEET, "site_id": _wreck, "expected_min": world.now_min()}
	if kind == Field.TAKE:
		command.items = MANIFEST.keys()
	var plan := _field.quote(ACTOR, kind, command, world.now_min(), _entities(), {SHIP: world.battle_state(SHIP)})
	if plan.error_code != "":
		return plan.error_code
	if world.is_paused() or world.advance_time(plan.minutes).error != OK:
		return "clock_busy"
	_field.settle(ACTOR, kind, command, plan, world.now_min())
	_local.stores.supplies = _field.view(ACTOR, world.now_min(), _entities()).teams[FLEET].supplies
	_local.upkeep.advance(_local.stores, plan.minutes)
	_local.account.capacity = World.Logistics.CARGO_CAPACITY - _local.stores.supplies
	if kind == Field.SURVEY:
		_stage = Field.TAKE
	else:
		for lot: Dictionary in _field.unload(FLEET):
			_local.account.cargo[lot.definition_id] = lot.quantity
		_stage = SELL
	return ""


func _order_for_sale() -> Dictionary:
	return {"market_id": destination.market_id(), "commodity_id": GOODS, "quantity": _local.account.cargo[GOODS]}


func _sell(market_revision: int) -> String:
	if (world.entity(FLEET).controller_id != ACTOR or world.entity(SHIP).fleet_id != FLEET
			or world.entity(SHIP).legal_owner_id != ACTOR or world.encounter_for(FLEET) != ""):
		return "fleet_unavailable"
	var receipt := destination.submit(ACTOR, _local.account, {"actor_id": ACTOR, "id": "orchard_salvage",
			"type": Market.SELL, "expected_revision": market_revision, "payload": _order_for_sale()}, world.now_min())
	if receipt.accepted:
		_sale = receipt.events[0].payload
		_stage = END
	return receipt.error_code
