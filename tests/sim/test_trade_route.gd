extends RefCounted

const Route := preload("res://src/sim/trade_route.gd")
const Market := Route.Market
const ACTOR := "player"
const ITEM := "base:electronics"


static func _request(route: Route, kind: String, units: Variant = 10, key := ITEM) -> Dictionary:
	var view := route.view(ACTOR)
	var payload := {"market_revision": view.market.revision}
	if kind == Route.FLY:
		payload.destination_id = view.destination_id
	elif kind != Route.REFUEL:
		payload.merge({"commodity_id": key, "market_id": view.market.market_id, "quantity": units})
	return {"id": "order_%d" % view.revision, "actor_id": ACTOR, "type": kind,
			"expected_revision": view.revision, "payload": payload}


static func _state(route: Route) -> Array:
	var result := [route.view(ACTOR)]
	for port in route._ports.values():
		result.append(port.market.snapshot())
		result.append(port.market.ledger())
	return result


static func _reject(check: Callable, route: Route, order: Variant, code: String, actor := ACTOR) -> void:
	var before := _state(route)
	var result := route.submit(actor, order)
	check.call(not result.accepted and result.error_code == code and result.events.is_empty()
			and _state(route) == before, "No trade changes on %s (got %s)" % [code, result.error_code])


static func run(check: Callable) -> void:
	var route := Route.new()
	check.call(route.start() == "" and route.start() == "already_open", "Open the safe fixture only once")
	var opening := route.view(ACTOR)
	check.call(opening.port == "Hearth" and opening.destination == "Pale Orchard" and opening.distance_ly == 5
			and opening.minutes == 300 and opening.fuel_cost == 15 and opening.supplies == 25
			and opening.free == 15 and opening.credits_cr == 8000, "Starter identity, endurance and geometry")
	check.call(opening.market.offers.size() == 8 and opening.market.offers[ITEM].available == 80
			and opening.market.offers[ITEM].reserved == 2 and opening.market.offers[ITEM].ask_cr == 40,
			"Catalogue quotes separate available and protected stock")
	check.call(opening.is_read_only() and opening.cargo.is_read_only() and opening.market.offers[ITEM].is_read_only()
			and not opening.market.has("cash_cr") and not opening.has("reports"), "Owner projection hides private records")
	check.call(route.view("guest").is_empty() and route.preview("guest", Market.BUY, ITEM, 1).error_code == "unauthorised",
			"Foreign observer cannot inspect the wallet or preview orders")
	var before := _state(route)
	var quote := route.preview(ACTOR, Market.BUY, ITEM, 10)
	check.call(quote.is_read_only() and quote.total_cr == 410 and quote.tariff_cr == 21 and quote.credits_after_cr == 7590
			and quote.available_after == 70 and quote.cargo_after == 10 and _state(route) == before,
			"Preview accounts for the moving price of every unit without buying")
	check.call(quote.sale_cr == 2468 and quote.travel_cr == 218 and quote.margin_cr == 1840,
			"Estimate deducts both tariffs, refill and proportional supply expense")
	var buy := _request(route, Market.BUY)
	_reject(check, route, buy, "unauthorised", "other")
	_reject(check, route, buy.merged({"actor_id": "other"}, true), "unauthorised")
	_reject(check, route, null, "invalid_command")
	_reject(check, route, _request(route, "gift"), "unknown_command")
	_reject(check, route, _request(route, Route.REFUEL), "tank_full")
	for pair in [["total_cr", 1, "invalid_payload"], ["market_id", "exchange_orchard_port", "wrong_market"],
			["market_revision", 5, "stale_market"], ["commodity_id", "base:none", "unknown_commodity"]]:
		var bad := buy.duplicate(true)
		bad.payload[pair[0]] = pair[1]
		_reject(check, route, bad, pair[2])
	var fly := _request(route, Route.FLY)
	fly.payload.destination_id = "hearth_port"
	_reject(check, route, fly, "invalid_destination")
	for n in [0, -1, 0.5, null, "3", true, 9223372036854775807]:
		check.call(route.preview(ACTOR, Market.BUY, ITEM, n).error_code == "invalid_quantity", "Reject invalid preview")
		_reject(check, route, _request(route, Market.BUY, n), "invalid_quantity")
	_reject(check, route, _request(route, Market.SELL), "insufficient_cargo")
	_reject(check, route, _request(route, Market.BUY, 16), "cargo_full")
	_reject(check, route, _request(route, Market.BUY, 6, "base:food"), "insufficient_stock")
	var result := route.submit(ACTOR, buy)
	check.call(result.accepted and result.events[0].payload.total_cr == quote.total_cr, "Pay quoted amount once")
	result.events[0].payload.total_cr = 0
	var loaded := route.view(ACTOR)
	check.call(loaded.credits_cr == 7590 and loaded.free == 5 and loaded.market.offers[ITEM].available == 70
			and opening.market.offers[ITEM].available == 80, "Detached receipts and previous observations")
	_reject(check, route, buy, "duplicate_command")
	_reject(check, route, buy.merged({"id": "late"}, true), "stale_revision")
	fly = _request(route, Route.FLY)
	check.call(route.submit(ACTOR, fly).accepted, "Fly the safe leg")
	_reject(check, route, fly, "duplicate_command")
	var arrived := route.view(ACTOR)
	check.call(arrived.minute == 300 and arrived.fuel == 45 and arrived.cargo[ITEM] == 10
			and arrived.credits_cr == 7590 and arrived.market.offers[ITEM].available == 4
			and arrived.source == "Visited" and arrived.report_min == 0, "Arrival preserves cargo until manual sale")
	var sale := route.preview(ACTOR, Market.SELL, ITEM, 10)
	check.call(sale.total_cr == quote.sale_cr and sale.available_after == 14
			and route.submit(ACTOR, _request(route, Market.SELL)).accepted, "Execute sale at destination")
	var sold := route.view(ACTOR)
	check.call(sold.free == 15 and sold.market.offers[ITEM].available == 14 and sold.credits_cr == 10058,
			"Local stock, hold and wallet reconcile")
	var refill := _request(route, Route.REFUEL)
	check.call(sold.refill_cr == 210 and route.submit(ACTOR, refill).accepted, "Pay the local refill quote")
	_reject(check, route, refill, "duplicate_command")
	var full := route.view(ACTOR)
	check.call(full.change_cr == 1848 and full.credits_cr == 9848 and full.fuel == 60
			and full.market.offers[Route.FUEL].available == 85 and full.free == 15,
			"Profitable without fighting even after replacing fuel")
	var credits: int = full.credits_cr
	for port in route._ports.values():
		var ledger: Dictionary = port.market.reconcile()
		check.call(ledger.balanced, "Local market ledger balances after round of trades")
		credits += ledger.cash_cr + ledger.tariffs_cr
	check.call(credits == 208000, "Both tills, tariffs and wallet balance")
	_endurance(check)
	_observations(check)


static func _endurance(check: Callable) -> void:
	var route := Route.new()
	route.start()
	check.call(route.submit(ACTOR, _request(route, Market.BUY, 15)).accepted, "Fill hold exactly")
	for i in 4:
		check.call(route.submit(ACTOR, _request(route, Route.FLY)).accepted, "Fly while fuel lasts")
	check.call(route.view(ACTOR).fly_error == "insufficient_fuel", "Empty tank blocks travel")
	_reject(check, route, _request(route, Route.FLY), "insufficient_fuel")
	check.call(route.submit(ACTOR, _request(route, Route.REFUEL)).accepted
			and route.view(ACTOR).free == 0, "Refill a tank even with a full hold")
	check.call(route.view(ACTOR).supply_cost == 1 and route.submit(ACTOR, _request(route, Route.FLY)).accepted
			and route.view(ACTOR).supplies == 24 and route.view(ACTOR).free == 1, "Fractional upkeep carries across legs")


static func _observations(check: Callable) -> void:
	var route := Route.new()
	route.start()
	var initial := route.preview(ACTOR, Market.BUY, ITEM, 10)
	# Change the unvisited destination independently. The bulletin must stay unchanged.
	var receiver: Market = route._ports.orchard_port.market
	var account := {"owner_id": "local", "site_id": "orchard_port", "credits_cr": 0,
			"capacity": 10, "cargo": {ITEM: 10}}
	var order := {"id": "local_sale", "type": Market.SELL, "actor_id": "local", "expected_revision": 0,
			"payload": {"market_id": receiver.market_id(), "commodity_id": ITEM, "quantity": 10}}
	check.call(receiver.submit("local", account, order, 0).accepted
			and route.preview(ACTOR, Market.BUY, ITEM, 10) == initial, "No live remote quote leak")
	route.submit(ACTOR, _request(route, Market.BUY))
	route.submit(ACTOR, _request(route, Route.FLY))
	check.call(route.preview(ACTOR, Market.SELL, ITEM, 10).total_cr < initial.sale_cr,
			"New local quote replaces the estimate on docking")
