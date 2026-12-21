extends RefCounted
## One AI assignment decision. No privileges beyond a local market ticket,
## observed routes, funded offers and the organisation's own fleet.

const Diplomacy := preload("res://src/core/diplomacy.gd")
const Planner := preload("res://src/core/faction_planner.gd")
const Service := preload("res://src/sim/contract_service.gd")
const Freight := Service.Freight
const Market := Service.Market
const FUEL := "base:fuel"
const SUPPLIES := "base:supplies"
const DELIVERY := "base:deliver_shortage"
const ESCORT := "base:escort_convoy"

var _freight: Freight
var _book: Service
var _markets: Dictionary
var _relations: Diplomacy


func _init(freight: Freight, book: Service, markets: Dictionary, relations: Diplomacy = null) -> void:
	_relations = relations
	_freight = freight
	_book = book
	_markets = markets


func _order(actor: String, kind: String, id: String, revision: int, payload: Dictionary) -> Dictionary:
	payload.expected_min = _freight.now_min()
	return {"actor_id": actor, "type": kind, "id": id, "expected_revision": revision, "payload": payload}


func _procure(fleet: Dictionary, policy: Dictionary, local: Dictionary, id: String) -> Dictionary:
	var fuel := maxi(0, policy.fuel - fleet.fuel)
	var supplies := maxi(0, policy.supplies - fleet.supplies)
	var free: int = fleet.capacity
	for units in fleet.cargo.values():
		free -= units
	if (fuel + supplies == 0 or supplies > free or policy.fuel > Freight.Logistics.FUEL_CAPACITY):
		return {}
	var price := 0
	for key in [FUEL, SUPPLIES]:
		var quantity := fuel if key == FUEL else supplies
		if quantity == 0:
			continue
		if not local.offers.has(key) or not local.offers[key].has("ask_cr") or local.offers[key].available < quantity:
			return {}
		price += Market.Prices.order(local.offers[key], true, quantity, local.tariff_bps).total_cr
	if price > mini(policy.store_budget_cr, fleet.credits_cr - policy.floor_cr):
		return {}
	var payload := {"fleet_id": fleet.id, "fuel": fuel, "supplies": supplies, "floor_cr": policy.floor_cr,
			"budget_cr": price, "market_revision": local.revision}
	return {"id": id, "kind": Planner.PROCURE, "spend_cr": price,
			"order": _order(fleet.owner_id, Freight.RESUPPLY, id, _freight.revision(), payload)}


## Route bulletins contain known endpoints, expiry and exposure estimates.
## A convoy's departure is advertised with its escort notice.
func decide(policy: Dictionary, routes: Dictionary) -> Dictionary:
	var actor: String = policy.actor_id
	var fleet := _freight.fleet_view(actor, policy.fleet_id)
	if (fleet.is_empty() or fleet.destroyed or fleet.active_id != "" or policy.floor_cr < 0
			or not _markets.has(fleet.site_id) or not Planner.DOCTRINE.has(policy.doctrine)):
		return {}
	var local: Dictionary = _markets[fleet.site_id].local_view(actor, fleet)
	var id := "dispatch_%d_%s" % [_freight.revision(), fleet.id]
	if fleet.fuel < policy.fuel or fleet.supplies < policy.supplies:
		return _procure(fleet, policy, local, id)
	if not local.offers.get(FUEL, {}).has("ask_cr") or not local.offers.get(SUPPLIES, {}).has("ask_cr"):
		return {}
	var options := []
	var offers := _book.offers()
	for port: String in routes:
		var route: Dictionary = routes[port]
		if (route.get("from_id") != fleet.site_id or route.expires_min <= _freight.now_min()
				or route.risk_cr < 0 or not _markets.has(port)):
			continue
		var can_trade := true
		var patrol := true
		if _relations != null:
			var host := _freight.site_controller(port)
			if actor != host:
				var agreement := _relations.view(actor, host)
				can_trade = agreement.get("trade", false)
				patrol = agreement.get("access", false)
		# Advertised commercial lots also work without a contract or subsidy.
		var lots: Dictionary = route.get("lots", {}) if can_trade else {}
		for key: String in lots:
			var trade := _trade(fleet, local, id, port, key, route.lots[key])
			if not trade.is_empty():
				_consider(options, trade, fleet, local, route)
		for offer in offers:
			if offer.sponsor_id == actor or (_relations != null and _relations.at_war(actor, offer.sponsor_id)):
				continue
			var choice: Dictionary
			if can_trade and offer.template_id == DELIVERY and offer.target_id == port:
				choice = _trade(fleet, local, id, port, offer.subject_id, offer.quantity)
				if choice.is_empty():
					continue
			elif patrol and offer.template_id == ESCORT and offer.subject_id == port and offer.target_id in route.convoys:
				choice = {"kind": Planner.PATROL, "spend_cr": 0, "benefit_cr": 0,
						"minutes": route.minutes, "fuel_micro": route.fuel_micro}
			else:
				continue
			if choice.minutes > offer.deadline_min - _freight.now_min():
				continue
			choice.id = offer.id
			choice.order = _order(actor, Service.ACCEPT, "accept_" + id, _book.revision(),
					{"fleet_id": fleet.id, "contract_id": offer.id})
			choice.benefit_cr += offer.escrow_cr
			_consider(options, choice, fleet, local, route)
	return Planner.choose(policy.doctrine, fleet.credits_cr, policy.floor_cr, options)


func _trade(fleet: Dictionary, local: Dictionary, id: String, port: String, key: String, count: int) -> Dictionary:
	var cargo := {"fleet_id": fleet.id, "commodity_id": key, "quantity": count,
			"destination_id": port, "origin_revision": local.revision,
			"destination_revision": _markets[port].revision()}
	var shipment := _order(fleet.owner_id, Freight.SEND, id, _freight.revision(), cargo)
	var quote := _freight.quote_dispatch(fleet.owner_id, id, cargo)
	if quote.error_code != "":
		return {}
	return {"kind": Planner.TRADE, "id": JSON.stringify([port, key]), "shipment": shipment,
			"minutes": quote.arrival_min - _freight.now_min(), "fuel_micro": quote.fuel_micro,
			"spend_cr": quote.purchase_cr, "benefit_cr": quote.payout_cr}


static func _consider(options: Array, choice: Dictionary, fleet: Dictionary, local: Dictionary,
		route: Dictionary) -> void:
	if (choice.minutes <= 0 or choice.fuel_micro <= 0
			or choice.fuel_micro > fleet.fuel * Freight.Travel.UNIT - fleet.fuel_debt_micro
			or choice.minutes > Freight.Logistics.supply_minutes(fleet, fleet.supply_debt_min)):
		return
	var fuel_cost := ceili(float(choice.fuel_micro) * local.offers[FUEL].ask_cr / Freight.Travel.UNIT)
	var supply_cost := ceili(float(choice.minutes) * local.offers[SUPPLIES].ask_cr / Freight.Logistics.MIN_PER_SUPPLY)
	choice.travel_cr = fuel_cost + supply_cost
	choice.risk_cr = route.risk_cr
	choice.benefit_cr -= choice.travel_cr
	options.append(choice)


## Only the scheduler supplies policies and observations. Never execute a
## proposal sent back by a view. Re-evaluate at the commitment boundary.
func commit(policy: Dictionary, routes: Dictionary) -> Dictionary:
	var decision := decide(policy, routes)
	if decision.is_empty():
		return {}
	var actor: String = policy.actor_id
	var receipt: Dictionary
	match decision.kind:
		Planner.PROCURE:
			receipt = _freight.submit(actor, decision.order)
		Planner.TRADE:
			if decision.has("order"):
				receipt = _book.take_delivery(actor, decision.order, decision.shipment)
			else:
				receipt = _freight.submit(actor, decision.shipment)
		Planner.PATROL:
			receipt = _book.submit(actor, decision.order)
	if receipt.accepted:
		_book.sync()
	return {"decision": decision, "error_code": receipt.error_code}
