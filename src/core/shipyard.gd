extends RefCounted
## One local market. Entity records are the only stock and title ledger.
## Trusted setup supplies the participants, berths, price list and opening cash.

const Reputation := preload("res://src/core/player_reputation.gd")
const Refits := preload("res://src/core/ship_refits.gd")
const Salvage := preload("res://src/core/salvage.gd")
const Repairs := preload("res://src/core/ship_repairs.gd")
const Fleet := preload("res://src/core/fleet_command.gd")
const Personnel := preload("res://src/core/fleet_personnel.gd")
const BUY := "buy_ship"
const SELL := "sell_ship"
const TRANSFER := "transfer_ship"
const TRADES := [BUY, SELL, TRANSFER]
const ACTIONS := TRADES + Personnel.ACTIONS + Fleet.ACTIONS + Repairs.ACTIONS + Salvage.ACTIONS + [Refits.INSTALL]
const FIELDS := ["station_id", "ship_id", "from_id", "to_id"]
const ORDER_FIELDS := ["id", "type", "payload", "after_battles"]
const MOVE_FIELDS := ORDER_FIELDS + ["price_cr", "hull_id"]

var station_id: String
var customer: String
var dealer: String
var stock_id: String
var berths: Dictionary
var hulls: Dictionary
var balances: Dictionary
var moves: Array = []
var reputation := Reputation.new()
var personnel: Personnel
var command: Fleet
var repairs: Repairs
var salvage: Salvage
var refits: Refits
var _has_plans := false
var _has_orders := false


func _init(config: Dictionary, profiles: Dictionary, fits: Dictionary, condition: Dictionary,
		fresh: bool, legacy_battles: int, intake: bool, pre_salvage: int,
		registry: Refits.Registry) -> void:
	station_id = config.station_id
	customer = config.customer
	dealer = config.dealer
	stock_id = config.stock_id
	berths = config.berths.duplicate()
	hulls = profiles.duplicate(true)
	balances = config.balances.duplicate()
	refits = Refits.new(registry, fits, config.refit)
	repairs = Repairs.new(config.service, hulls, condition, fresh, legacy_battles)
	salvage = Salvage.new(config.salvage, hulls, fits, condition, intake, pre_salvage)
	command = Fleet.new(config.command, hulls, fits)
	personnel = Personnel.new(config.personnel, hulls, berths.keys())


func refit_quote(actor: String, payload: Dictionary, entities: Dictionary, condition: Dictionary,
		reserved: Dictionary) -> Dictionary:
	if actor != customer:
		return {"error_code": "not_customer"}
	if payload.size() != Refits.FIELDS.size():
		return {"error_code": "invalid_payload"}
	for field in Refits.FIELDS:
		if not payload.get(field) is String:
			return {"error_code": "invalid_payload"}
	if payload.station_id != station_id or entities[station_id].controller_id != dealer:
		return {"error_code": "yard_unavailable"}
	var id: String = payload.ship_id
	if not hulls.has(id):
		return {"error_code": "ship_unavailable"}
	var fleet: String = entities[id].fleet_id
	if fleet == "" or entities[fleet].controller_id != actor:
		return {"error_code": "not_controller"}
	if entities[id].legal_owner_id != actor:
		return {"error_code": "not_owner"}
	if reserved.has(id) or reserved.has(fleet):
		return {"error_code": "participant_reserved"}
	if repairs.busy(id):
		return {"error_code": "in_service"}
	if condition.get(id, {}).get("hull", 1) == 0:
		return {"error_code": "ship_disabled"}
	return refits.quote(id, hulls[id], payload.slot_id, payload.definition_id, balances[actor])


func refit(id: String, payload: Dictionary, actor: String, entities: Dictionary, condition: Dictionary,
		reserved: Dictionary, count: int) -> Dictionary:
	var plan := refit_quote(actor, payload, entities, condition, reserved)
	if plan.error_code != "":
		return plan
	refits.apply(payload, plan)
	balances[customer] -= plan.price_cr
	balances[dealer] += plan.price_cr
	moves.append({"id": id, "type": Refits.INSTALL, "payload": payload.duplicate(),
			"after_battles": count, "price_cr": plan.price_cr})
	return {"type": Refits.INSTALL, "entity_ids": [payload.ship_id], "payload": plan}


func salvage_quote(actor: String, kind: String, payload: Dictionary, minute: int, entities: Dictionary,
		members: Dictionary, condition: Dictionary, reserved: Dictionary) -> Dictionary:
	if actor != customer:
		return {"error_code": "not_customer"}
	return salvage.quote(kind, payload, minute, {"actor": actor, "dealer": dealer, "entities": entities,
			"members": members, "condition": condition, "stores": command.stores, "berths": berths,
			"credits": balances[actor], "reserved": reserved})


func claim(id: String, kind: String, payload: Dictionary, plan: Dictionary,
		condition: Dictionary, count: int, minute: int) -> Dictionary:
	command.stores[plan.fleet_id].supplies -= plan.supplies
	balances[customer] -= plan.price_cr
	balances[dealer] += plan.price_cr
	repairs.components += salvage.settle(kind, plan, condition)
	if kind == Salvage.RECOVER:
		repairs.recover(plan.ship_id, plan.wreck_id)
	moves.append({"id": id, "type": kind, "payload": payload.duplicate(true), "after_battles": count, "minute": minute})
	plan.command_id = id
	plan.to_id = plan.fleet_id if kind == Salvage.RECOVER else ""
	plan.legal_owner_id = customer if kind == Salvage.RECOVER else dealer
	plan.erase("error_code")
	return plan


func service_view(id: String, entities: Dictionary, condition: Dictionary, reserved: Dictionary,
		minute: int) -> Dictionary:
	var state := repairs.inspect(id, condition)
	var request := {"station_id": station_id, "ship_id": id}
	state.repair = service_quote(customer, Repairs.REPAIR, request, entities, condition, reserved, minute)
	for fault in state.faults:
		request.fault_id = fault
		state.faults[fault].quote = service_quote(customer, Repairs.RESTORE, request, entities, condition, reserved, minute)
	return state


func service_quote(actor: String, kind: String, payload: Dictionary, entities: Dictionary,
		condition: Dictionary, reserved: Dictionary, minute: int) -> Dictionary:
	if actor != customer:
		return {"error_code": "not_customer"}
	if (payload.size() != (3 if kind == Repairs.RESTORE else 2)
			or not payload.get("ship_id") is String or not payload.get("station_id") is String
			or (kind == Repairs.RESTORE and not payload.get("fault_id") is String)):
		return {"error_code": "invalid_payload"}
	var id: String = payload.ship_id
	if payload.station_id != station_id or entities[station_id].controller_id != dealer:
		return {"error_code": "yard_unavailable"}
	if not hulls.has(id):
		return {"error_code": "ship_unavailable"}
	var fleet: String = entities[id].fleet_id
	if fleet.is_empty() or entities[fleet].controller_id != actor:
		return {"error_code": "not_controller"}
	if entities[id].legal_owner_id != actor:
		return {"error_code": "not_owner"}
	if reserved.has(id) or reserved.has(fleet):
		return {"error_code": "participant_reserved"}
	if condition.get(id, {}).get("hull", 1) == 0:
		return {"error_code": "ship_disabled"}
	if kind == Repairs.FINISH:
		if not repairs.busy(id):
			return {"error_code": "no_job"}
		if minute < repairs.job.due_min:
			return {"error_code": "work_pending"}
		return repairs.job.duplicate()
	var plan := repairs.quote(id, kind, payload.get("fault_id", ""), condition)
	if not repairs.job.is_empty():
		plan.error_code = "bay_occupied"
	elif plan.error_code == "":
		if minute > Repairs.Clock.MAX_MINUTE - plan.duration:
			plan.error_code = "time_overflow"
		elif command.stores[fleet].supplies < plan.supplies:
			plan.error_code = "insufficient_supplies"
		elif balances[customer] < plan.price_cr:
			plan.error_code = "insufficient_funds"
		elif repairs.components < plan.components:
			plan.error_code = "insufficient_components"
	return plan


func service_order(id: String, kind: String, payload: Dictionary, actor: String, entities: Dictionary,
		condition: Dictionary, reserved: Dictionary, count: int, minute: int) -> Dictionary:
	var plan := service_quote(actor, kind, payload, entities, condition, reserved, minute)
	if plan.error_code != "":
		return plan
	if kind == Repairs.FINISH:
		repairs.finish(minute, condition)
	else:
		balances[customer] -= plan.price_cr
		balances[dealer] += plan.price_cr
		repairs.book(id, plan, minute, command.stores[entities[payload.ship_id].fleet_id])
	moves.append({"id": id, "type": kind, "payload": payload.duplicate(), "after_battles": count, "minute": minute})
	return {"type": kind, "entity_ids": [payload.ship_id], "payload": plan}


func preview(actor: String, kind: String, payload: Dictionary, entities: Dictionary,
		condition: Dictionary, reserved: Dictionary) -> Dictionary:
	if actor != customer:
		return {"error_code": "not_customer"}
	var proposal := command.prepare(kind, payload, actor, entities, condition, reserved)
	if proposal.error_code != "":
		return proposal
	var fleet: String = payload.fleet_id
	var report := command.view(fleet, proposal.ids, personnel.fleet_view(fleet), proposal.plan)
	return {"error_code": "", "report": report}


func organise(id: String, kind: String, payload: Dictionary, actor: String, entities: Dictionary,
		condition: Dictionary, reserved: Dictionary, battle_count: int) -> Dictionary:
	if actor != customer:
		return {"error_code": "not_customer"}
	var proposal := command.prepare(kind, payload, actor, entities, condition, reserved)
	if proposal.error_code != "":
		return proposal
	command.commit(payload.fleet_id, proposal.plan)
	_has_orders = true
	_has_plans = true
	moves.append({"id": id, "type": kind, "payload": payload.duplicate(true), "after_battles": battle_count})
	return {"type": kind, "entity_ids": [payload.fleet_id], "payload": payload.duplicate(true)}


func settle_battle(result: Dictionary, index: int, minute: int) -> void:
	salvage.settle_battle(result, customer, index, minute)
	repairs.settle_battle(result, index)
	reputation.service(customer, result, personnel.roster().officers)
	personnel.settle_battle(result, customer)
	for id in result.ships:
		var row: Dictionary = result.ships[id]
		if row.hull == 0:
			command.departure(row.fleet_id, id)


func order(id: String, kind: String, payload: Dictionary, actor: String, entities: Dictionary,
		condition: Dictionary, reserved: Dictionary, battle_count: int) -> Dictionary:
	if actor != customer:
		return {"error_code": "not_customer"}
	var error := personnel.validate(kind, payload, customer, entities, condition, reserved)
	if error != "":
		return {"error_code": error}
	personnel.apply(kind, payload, entities)
	if kind == Personnel.ASSIGN:
		reputation.appoint(payload.officer_id)
	_has_orders = true
	moves.append({"id": id, "type": kind, "payload": payload.duplicate(), "after_battles": battle_count})
	return {"type": kind, "entity_ids": [payload.target_id], "payload": payload.duplicate()}


## All checks run before touching credits, membership, history or command IDs.
func validate(actor: String, kind: String, payload: Dictionary, entities: Dictionary,
		members: Dictionary, condition: Dictionary, reserved: Dictionary) -> String:
	if actor != customer:
		return "not_customer"
	if kind not in TRADES or payload.size() != FIELDS.size() or not payload.has_all(FIELDS):
		return "invalid_payload"
	for key in FIELDS:
		if not payload[key] is String or payload[key].is_empty():
			return "invalid_payload"
	if payload.station_id != station_id or entities[station_id].controller_id != dealer:
		return "yard_unavailable"
	var id: String = payload.ship_id
	var src: String = payload.from_id
	var dst: String = payload.to_id
	if not hulls.has(id) or entities[id].fleet_id != src:
		return "ship_unavailable"
	if src == dst or not berths.has(src) or not berths.has(dst):
		return "invalid_fleet"
	if (src == stock_id) != (kind == BUY) or (dst == stock_id) != (kind == SELL):
		return "invalid_route"
	var owner := dealer if kind == BUY else customer
	var recipient := dealer if kind == SELL else customer
	if entities[id].legal_owner_id != owner:
		return "not_owner"
	if entities[src].legal_owner_id != owner or entities[dst].legal_owner_id != recipient:
		return "fleet_restricted"
	if entities[src].controller_id != owner or entities[dst].controller_id != recipient:
		return "not_controller"
	if reserved.has(src) or reserved.has(dst) or reserved.has(id):
		return "participant_reserved"
	if repairs.busy(id):
		return "in_service"
	if condition.get(id, {}).get("hull", 1) == 0:
		return "ship_disabled"
	if members.get(dst, []).size() >= berths[dst]:
		return "fleet_full"
	if kind != TRANSFER and balances[recipient] < hulls[id].price_cr:
		return "insufficient_funds" if kind == BUY else "dealer_funds"
	return ""


## Return the new legal owner. Transfer between personal fleets preserves title.
func settle(id: String, kind: String, payload: Dictionary, battle_count: int) -> Dictionary:
	var seller := dealer if kind == BUY else customer
	var buyer := dealer if kind == SELL else customer
	var price: int = 0 if kind == TRANSFER else hulls[payload.ship_id].price_cr
	command.departure(payload.from_id, payload.ship_id)
	personnel.departure(payload.ship_id, payload.from_id, kind == SELL)
	balances[buyer] -= price
	balances[seller] += price
	if price > 0:
		reputation.ship_trade(dealer, payload.ship_id)
	moves.append({"id": id, "type": kind, "payload": payload.duplicate(), "after_battles": battle_count,
			"price_cr": price, "hull_id": hulls[payload.ship_id].id})
	return {"command_id": id, "ship_id": payload.ship_id, "from_id": payload.from_id, "to_id": payload.to_id,
			"old_owner_id": seller, "legal_owner_id": buyer, "price_cr": price}


func snapshot() -> Dictionary:
	var state := {"balances": balances.duplicate(), "moves": moves.duplicate(true)}
	var fitted := refits.assignments()
	if not fitted.is_empty():
		state.loadouts = fitted
	if salvage.active():
		state.salvage = salvage.snapshot()
	if repairs.active:
		state.service = repairs.snapshot(command.stores)
	if _has_orders or repairs.active:
		state.personnel_hash = personnel.digest()
	if _has_plans or repairs.active:
		state.command_hash = command.digest()
	return state
