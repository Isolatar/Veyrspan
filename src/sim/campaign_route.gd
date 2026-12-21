extends RefCounted
## Two persistent markets on the generated Hearth–Ember route.
## The freight clock resolves every arrival before daily settlement.

const Factions := preload("res://src/sim/faction_scenario.gd")
const World := Factions.World
const Dispatch := Factions.Dispatch
const Market := Dispatch.Market
const Industry := Market.Production
const DAY := Industry.DAY
const HEARTH := "hearth_port"
const EMBER := "ember_port"
const FOOD := "base:food"
const GAS := "base:volatiles"
const FUEL := Dispatch.FUEL
const STORES := Dispatch.SUPPLIES
const PRODUCTS := {HEARTH: FOOD, EMBER: GAS}
const PORTS := {HEARTH: EMBER, EMBER: HEARTH}
const MAX_LOT := 30
const FUNDS := 3000000
const WALLET := 100000
const DEPOSIT := 100000

var markets := {HEARTH: Market.new(), EMBER: Market.new()}
var freight: Dispatch.Freight
var _world: World
var _dispatch: Dispatch
var _positions := {}
var _expected := {}
var _cash := 0
var _shipments := {}
var _departures := 0
var _extracted := 0
var deliveries := {}
var bids := 0
var contested := 0
var cargo := 0
var unmet := 0


func open(world: World, positions: Dictionary, book: Dispatch.Diplomacy) -> String:
	_world = world
	_positions = positions.duplicate()
	freight = Dispatch.Freight.new(world)
	var goods := Market.Registry.new()
	var recipes := Market.Registry.new()
	if not goods.load_file(Market.CATALOGUE).is_empty() or not recipes.load_file(Industry.CATALOGUE).is_empty():
		return "missing_content"
	for site: String in markets:
		var market: Market = markets[site]
		var output: String = PRODUCTS[site]
		var imported: String = PRODUCTS[PORTS[site]]
		var stock := {output: _line(150, 40), imported: _line(16, 120),
				FUEL: _line(30000, 100), STORES: _line(12000, 100)}
		var recipe := "base:farm" if site == HEARTH else "base:extract_volatiles"
		var facility := {"recipe_id": recipe, "capacity": 1, "workers": 4, "budget_cr": 40, "suitable": true}
		var config := {"facilities": {"local": facility}, "deposits": {} if site == HEARTH else {GAS: DEPOSIT},
				"demand": {output: 20 if site == HEARTH else 16, imported: 4}}
		var issue := market.open(goods, site, site, stock, FUNDS, 500, 0, config, recipes)
		if issue != "" or not freight.register_site(market, positions[site]):
			return "market_setup"
	for actor: String in Factions.MAJORS:
		var start := EMBER if actor == "consortium" else HEARTH
		if not freight.register_courier(Factions.FLEETS[actor], start, WALLET, 30, 10):
			return "courier_setup"
		deliveries[actor] = 0
	# Public spot lots only. No sponsor subsidy or contract payout is introduced.
	_dispatch = Dispatch.new(freight, Dispatch.Service.new(world, freight), markets, book)
	var opening := balances()
	if opening.has("error_code"):
		return opening.error_code
	_expected = opening.units
	_cash = opening.cash_cr
	return ""


static func _line(units: int, target: int) -> Dictionary:
	return {"on_hand": units, "target": target, "reserved": 0, "legal": true}


func reserve_day() -> String:
	for market: Market in markets.values():
		var receipt := market.reserve_day(_world.now_min(), market.revision())
		if not receipt.accepted:
			return receipt.error_code
	return ""


## One weekly lot per direction. Replenish before bidding. Risk estimates
## vary by observer. Rank feasible bids and revalidate the winner at dispatch.
func plan() -> Dictionary:
	var winners := {}
	var counts := {HEARTH: 0, EMBER: 0}
	var purchases := {}
	var scores := {}
	var lots := {}
	# Buyers post only the quantity wanted. Restock to eleven days of
	# cover with a small seeded margin, within one courier's free hold.
	for site: String in PORTS:
		var buyer: Market = markets[PORTS[site]]
		var available: int = buyer.snapshot(false).stock[PRODUCTS[site]].on_hand
		var desired := 42 + _world.draw_random("economy") % 5
		lots[site] = clampi(desired - available, 0, MAX_LOT)
	for actor: String in Factions.MAJORS:
		var policy := Factions.policy(actor)
		policy.merge({"fuel": 30, "supplies": 10, "store_budget_cr": 1000}, true)
		var fleet := freight.fleet_view(actor, policy.fleet_id)
		if fleet.is_empty() or not PORTS.has(fleet.site_id):
			return {"error_code": "carrier_unavailable"}
		var source: String = fleet.site_id
		var route := {PORTS[source]: {"from_id": source, "risk_cr": _world.draw_random("ai") % 900,
				"expires_min": _world.now_min() + DAY, "lots": {PRODUCTS[source]: lots[source]}}}
		if fleet.fuel < policy.fuel or fleet.supplies < policy.supplies:
			var stores := _dispatch.commit(policy, {})
			if stores.is_empty() or stores.error_code != "":
				return {"error_code": "stores_unavailable"}
			purchases[actor] = stores.decision.spend_cr
		var bid := _dispatch.decide(policy, route)
		if bid.is_empty():
			continue
		if bid.kind != Factions.Planner.TRADE:
			return {"error_code": "unexpected_bid"}
		scores[actor] = bid.score
		bids += 1
		counts[source] += 1
		if bid.score > winners.get(source, {}).get("score", 0):
			winners[source] = {"policy": policy, "route": route, "score": bid.score}
	for source: String in PORTS:
		if not winners.has(source):
			continue
		if counts[source] > 1:
			contested += 1
		var choice: Dictionary = winners[source]
		var receipt := _dispatch.commit(choice.policy, choice.route)
		if receipt.is_empty() or receipt.error_code != "":
			return {"error_code": "dispatch_rejected"}
		var id: String = receipt.decision.shipment.id
		_shipments[id] = {"actor": choice.policy.actor_id, "source": source, "units": lots[source]}
		_departures += 1
	return {"error_code": "", "bids": counts, "scores": scores, "stores_cr": purchases,
			"lots": lots, "departures": _shipments.duplicate(true)}


func close_day(until: int) -> Dictionary:
	if _world.now_min() > until or freight.now_min() != until - DAY:
		return {"error_code": "clock_drift"}
	var issue := freight.advance(until - freight.now_min())
	if issue != "":
		return {"error_code": issue}
	if _world.advance_time(until - _world.now_min()).error != OK or _world.now_min() != until:
		return {"error_code": "clock_stalled"}
	var arrivals := []
	for id: String in _shipments:
		var order: Dictionary = _shipments[id]
		var actor: String = order.actor
		var shipment := freight.shipment_view(actor, id)
		if (shipment.get("status") != "delivered" or shipment.quantity != order.units
				or shipment.commodity_id != PRODUCTS[order.source] or shipment.destination_id != PORTS[order.source]
				or shipment.fleet_id != Factions.FLEETS[actor] or shipment.arrival_min > until):
			return {"error_code": "missing_delivery"}
		deliveries[actor] += 1
		cargo += shipment.quantity
		arrivals.append(shipment)
	_shipments.clear()
	for market: Market in markets.values():
		var result := market.settle_day(until, market.revision())
		if not result.accepted:
			return {"error_code": result.error_code}
		var entry: Dictionary = result.events[0].payload
		for key in entry.outputs:
			_expected[key] += entry.outputs[key]
		for key in entry.consumed:
			_expected[key] -= entry.consumed[key]
		for amount in entry.unmet.values():
			unmet += amount
		_extracted += entry.extraction.get(GAS, 0)
	return {"error_code": audit(), "arrivals": arrivals}


## Independent of the market journals. Count taxes, production payments,
## ship stores and cumulative propulsion/upkeep sinks exactly once.
func balances() -> Dictionary:
	var units := {FOOD: 0, GAS: 0, FUEL: 0, STORES: 0}
	var cash := 0
	for site: String in markets:
		var state: Dictionary = markets[site].snapshot(false)
		if (state.cash_cr < 0 or not state.inbound.is_empty() or not state.production.pending.is_empty()
				or state.production.due_min != freight.now_min() + DAY):
			return {"error_code": "market_boundary"}
		if site == EMBER and state.production.deposits[GAS] + _extracted != DEPOSIT:
			return {"error_code": "deposit_mismatch"}
		cash += state.cash_cr + state.tariffs_cr + state.production.paid_cr
		for key in units:
			var line: Dictionary = state.stock[key]
			if line.on_hand < 0 or line.reserved != 0 or line.on_hand > Market.MAX_STOCK:
				return {"error_code": "invalid_inventory"}
			units[key] += line.on_hand
	for actor: String in Factions.MAJORS:
		var fleet := freight.fleet_view(actor, Factions.FLEETS[actor])
		if (fleet.is_empty() or fleet.destroyed or fleet.active_id != "" or not _positions.has(fleet.site_id)
				or fleet.position_mly != _positions[fleet.site_id] or fleet.credits_cr < 1000
				or fleet.fuel < 0 or fleet.fuel > World.Logistics.FUEL_CAPACITY
				or fleet.supplies < 0 or fleet.supplies > World.Logistics.CARGO_CAPACITY):
			return {"error_code": "invalid_carrier"}
		for amount in fleet.cargo.values():
			if amount != 0:
				return {"error_code": "stranded_cargo"}
		cash += fleet.credits_cr
		units[FUEL] += fleet.fuel + fleet.fuel_burned
		units[STORES] += fleet.supplies + fleet.supplies_used
	return {"units": units, "cash_cr": cash}


func audit() -> String:
	var completed := 0
	for amount in deliveries.values():
		completed += amount
	if completed != _departures:
		return "delivery_mismatch"
	if _world.now_min() != freight.now_min():
		return "clock_drift"
	var result := balances()
	if result.has("error_code"):
		return result.error_code
	if result.cash_cr != _cash:
		return "credit_mismatch"
	if result.units != _expected:
		return "goods_mismatch"
	return ""


func summary() -> Dictionary:
	var fleets := {}
	for actor: String in Factions.MAJORS:
		var fleet := freight.fleet_view(actor, Factions.FLEETS[actor])
		fleets[actor] = {"wallet_cr": fleet.credits_cr, "site": fleet.site_id, "fuel_burned": fleet.fuel_burned,
				"supplies_used": fleet.supplies_used, "deliveries": deliveries[actor]}
	var ports := {}
	for site in markets:
		ports[site] = markets[site].reconcile()
	return {"carriers": fleets, "ports": ports, "unmet": unmet, "bids": bids, "contested": contested,
			"cargo": cargo, "deliveries": _departures, "credits_cr": _cash}
