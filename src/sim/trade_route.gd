extends RefCounted
## A self-contained safe training run. The validated starter supplies identity and geography.
## Only this session owns the practice wallet, hold, markets and clock.

const Reputation := preload("res://src/core/player_reputation.gd")
const Starter := preload("res://src/sim/starter_scenario.gd")
const Market := preload("res://src/core/commodity_market.gd")
const Travel := preload("res://src/core/hyperspace.gd")
const Logistics := Travel.Logistics
const Command := Market.Command
const FLY := "fly_to_port"
const REFUEL := "refill_tank"
const FUEL := "base:fuel"
const SUPPLIES := "base:supplies"
const TARIFF_BPS := 500
# Available stock at Hearth and Pale Orchard, respectively. Both protect two units.
const STOCK := {
	"base:electronics": [80, 4], "base:food": [5, 90], "base:ore": [35, 28],
	"base:metals": [28, 15], "base:volatiles": [14, 18], "base:components": [20, 10],
	FUEL: [100, 100], SUPPLIES: [60, 45],
}

var _reputation := Reputation.new()
var _ports := {}
var _reports := {}
var _opening_cr := 0
var _account := {}
var _stores := {}
var _upkeep := Logistics.new()
var _course: Travel
var _minute := 0
var _revision := 0
var _committed := {}


func start() -> String:
	if not _ports.is_empty():
		return "already_open"
	var source := Starter.read_template()
	if source.error_code != "":
		return source.error_code
	var setup := Starter.assemble(Starter.World.new(), source.data)
	if setup.error_code != "":
		return setup.error_code
	var player: Dictionary = source.data.player
	var registry := Market.Registry.new()
	if not registry.load_file(Market.CATALOGUE).is_empty():
		return "invalid_catalogue"
	var ports := {}
	var reports := {}
	for site in [player.station_id, setup.neighbour.station_id]:
		var station: Dictionary = setup.world.entity(site)
		var system_id: String = station.territory_id
		var market := Market.new()
		var rows := {}
		var bulletin := {}
		for key in STOCK:
			rows[key] = {"on_hand": STOCK[key][ports.size()] + 2, "reserved": 2, "target": 30, "legal": true}
			# Opening bulletins are public fixture data. Never impersonate a visitor.
			var item := registry.definition(key)
			if item.is_empty():
				return "invalid_catalogue"
			bulletin[key] = rows[key].merged({"base_price_cr": item.base_price_cr,
					"half_spread_bps": item.half_spread_bps})
		reports[site] = {"minute": 0, "source": "Bulletin", "offers": bulletin}
		var issue := market.open(registry, "exchange_" + site, site, rows, 100000, TARIFF_BPS, 0)
		if issue != "":
			return issue
		for system in source.data.systems:
			if system.id == system_id:
				ports[site] = {"market": market, "name": system.name,
						"operator_id": station.controller_id, "opening": rows,
						"point": Vector2i(system.x_ly, system.y_ly) * Travel.MLY_PER_LY}
	if ports.size() != 2:
		return "invalid_ports"
	_ports = ports
	_course = Travel.new(_ports[player.station_id].point)
	_account = {"site_id": player.station_id, "owner_id": player.id, "credits_cr": player.credits_cr,
			"capacity": Logistics.CARGO_CAPACITY - player.supplies, "cargo": {}}
	_stores = {"fuel": player.fuel, "supplies": player.supplies}
	_reports = reports
	_opening_cr = player.credits_cr
	return ""


func _market() -> Market:
	return _ports[_account.site_id].market


func _other() -> String:
	for site in _ports:
		if site != _account.site_id:
			return site
	return ""


func _leg() -> Dictionary:
	var plan := _course.plan([_ports[_other()].point], [], _minute, _stores.fuel)
	if plan.error_code == "" and plan.arrival_min - _minute > Logistics.supply_minutes(_stores, _upkeep.debt_min):
		plan.error_code = "insufficient_supplies"
	return plan


func _order(key: String, quantity: Variant) -> Dictionary:
	return {"market_id": _market().market_id(), "commodity_id": key, "quantity": quantity}


func _refill() -> Dictionary:
	var units: int = Logistics.FUEL_CAPACITY - _stores.fuel
	if units == 0:
		return {"error_code": "tank_full"}
	# Fuel goes directly into the tank, independent of the cargo hold.
	var tank := _account.duplicate()
	tank.capacity = units
	tank.cargo = {}
	return _market().quote(_account.owner_id, tank, Market.BUY, _order(FUEL, units))


func player_reputation(actor: String) -> Dictionary:
	return _reputation.view(_revision) if _account.get("owner_id") == actor else {}


func view(actor: String) -> Dictionary:
	if _account.get("owner_id") != actor:
		return {}
	var market := _market().local_view(actor, _account)
	var report: Dictionary = _reports[_other()]
	var leg := _leg()
	var refill := _refill()
	var cargo: Dictionary = _account.cargo.duplicate()
	cargo.make_read_only()
	var free: int = _account.capacity
	for units in cargo.values():
		free -= units
	var result := {"revision": _revision, "minute": _minute, "credits_cr": _account.credits_cr,
			"site_id": _account.site_id, "port": _ports[_account.site_id].name, "market": market,
			"change_cr": _account.credits_cr - _opening_cr, "cargo": cargo, "free": free, "capacity": _account.capacity,
			"fuel": _stores.fuel, "supplies": _stores.supplies, "destination_id": _other(),
			"destination": _ports[_other()].name, "report_min": report.minute, "source": report.source,
			"fly_error": leg.error_code, "distance_ly": leg.distance_uly / float(Travel.UNIT),
			"minutes": leg.arrival_min - _minute, "fuel_cost": ceili(leg.fuel_micro / float(Travel.UNIT)),
			"supply_cost": floori((_upkeep.debt_min + leg.arrival_min - _minute) / float(Logistics.MIN_PER_SUPPLY)),
			"refill_error": refill.error_code, "refill_cr": refill.get("total_cr", 0),
			"refill_units": refill.get("quantity", 0)}
	result.make_read_only()
	return result


## Estimate resale using only the last report, including replacement fuel
## and a proportional allowance for supplies at the destination.
func preview(actor: String, kind: String, key: String, units: Variant) -> Dictionary:
	if _account.get("owner_id") != actor:
		return {"error_code": "unauthorised"}
	var quote := _market().quote(actor, _account, kind, _order(key, units))
	if quote.error_code != "":
		return quote
	var result := quote.duplicate()
	if kind == Market.BUY:
		var offers: Dictionary = _reports[_other()].offers
		var leg := _leg()
		var fuel := ceili(leg.fuel_micro / float(Travel.UNIT))
		var sale := Market.Prices.order(offers[key], false, units, TARIFF_BPS)
		result.sale_cr = sale.total_cr
		var tank_stock: Dictionary = offers[FUEL].duplicate()
		var supply_stock: Dictionary = offers[SUPPLIES].duplicate()
		if key == FUEL:
			tank_stock.on_hand += units
		if key == SUPPLIES:
			supply_stock.on_hand += units
		if tank_stock.on_hand - tank_stock.reserved < fuel or supply_stock.on_hand <= supply_stock.reserved:
			result.make_read_only()
			return result
		var refill := Market.Prices.order(tank_stock, true, fuel, TARIFF_BPS)
		var supply := Market.Prices.order(supply_stock, true, 1, TARIFF_BPS)
		var upkeep := ceili(supply.total_cr * (leg.arrival_min - _minute) / float(Logistics.MIN_PER_SUPPLY))
		result.travel_cr = refill.total_cr + upkeep
		result.margin_cr = sale.total_cr - quote.total_cr - result.travel_cr
	result.make_read_only()
	return result


func submit(actor: String, request: Variant) -> Dictionary:
	var issue := Command.validate_envelope(request)
	if issue != "":
		return Command.rejected(_revision, issue)
	if _account.get("owner_id") != actor or request.actor_id != actor:
		return Command.rejected(_revision, "unauthorised")
	if _committed.has(request.id):
		return Command.rejected(_revision, "duplicate_command")
	if request.expected_revision != _revision:
		return Command.rejected(_revision, "stale_revision")
	var payload: Dictionary = request.payload
	if not payload.get("market_revision") is int or payload.market_revision != _market().revision():
		return Command.rejected(_revision, "stale_market")
	var result: Dictionary
	match request.type:
		Market.BUY, Market.SELL:
			var order: Dictionary = request.duplicate()
			order.expected_revision = payload.market_revision
			order.payload.erase("market_revision")
			var receipt := _market().submit(actor, _account, order, _minute)
			if not receipt.accepted:
				return Command.rejected(_revision, receipt.error_code)
			result = receipt.events[0].payload
			if request.type == Market.SELL:
				var port: Dictionary = _ports[_account.site_id]
				_reputation.delivery(port.operator_id, result, port.opening[result.commodity_id])
		FLY:
			if payload.size() != 2 or payload.get("destination_id") != _other():
				return Command.rejected(_revision, "invalid_destination")
			var leg := _leg()
			if leg.error_code != "":
				return Command.rejected(_revision, leg.error_code)
			_reports[_account.site_id] = {"minute": _minute, "source": "Visited",
					"offers": _market().local_view(actor, _account).offers}
			_course.start(_minute, leg.legs)
			_stores.fuel -= _course.units_spent(leg.arrival_min)
			_upkeep.advance(_stores, leg.arrival_min - _minute)
			_account.capacity = Logistics.CARGO_CAPACITY - _stores.supplies
			_minute = leg.arrival_min
			_course.stop(_minute)
			_account.site_id = payload.destination_id
			result = {"site_id": _account.site_id, "fuel": _stores.fuel, "supplies": _stores.supplies}
		REFUEL:
			if payload.size() != 1:
				return Command.rejected(_revision, "invalid_payload")
			var refill := _refill()
			if refill.error_code != "":
				return Command.rejected(_revision, refill.error_code)
			result = _market().buy_stores(actor, _account, request.id, refill.quantity, 0, refill.total_cr, _minute)
			if result.error_code != "":
				return Command.rejected(_revision, result.error_code)
			_stores.fuel += refill.quantity
		_:
			return Command.rejected(_revision, "unknown_command")
	_committed[request.id] = true
	_revision += 1
	return Command.accepted(_revision, {"type": request.type, "id": request.id, "minute": _minute,
			"payload": result})
