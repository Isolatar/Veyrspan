extends RefCounted

const Demo := preload("res://tests/sim/freight_fixture.gd")
const Battle := preload("res://tests/battle/test_battle_results.gd")
const Freight := Demo.Freight
const Market := Demo.Market
const FUEL := Demo.FUEL
const SUPPLIES := Demo.SUPPLIES
const OWNER := Demo.OWNER
const FLEET := Demo.FLEET
const LOT := Demo.LOT
const DAY := Demo.DAY


static func run(check: Callable) -> void:
	_setup(check)
	_delivery(check)
	_guards(check)
	_cancel(check)
	_loss(check)
	_interception(check)
	_resupply(check)
	_competition(check)
	_travel(check)


static func _state(demo: Demo) -> Array:
	return [demo.source.snapshot(), demo.source.ledger(), demo.receiver.snapshot(), demo.receiver.ledger(),
			demo.carrier(), demo.service.fleet_view(OWNER, "second"), demo.service.shipment_view(OWNER, LOT),
			demo.service.revision(), demo.service.now_min(), demo.service.journal()]


static func _reject(check: Callable, demo: Demo, order: Variant, code: String, actor: String = OWNER) -> void:
	var before := _state(demo)
	var receipt := demo.service.submit(actor, order)
	check.call(not receipt.accepted and receipt.error_code == code and receipt.events.is_empty() and before == _state(demo),
			"Atomic freight rejection of %s, got %s" % [code, receipt.error_code])


static func _setup(check: Callable) -> void:
	var demo := Demo.new()
	check.call(demo.start() and demo.carrier().ship_id == "runner_ship", "Register real fleet and ports")
	check.call(not demo.service.register_site(demo.source, Vector2i.ONE)
			and not demo.service.register_courier(FLEET, Demo.SOURCE, 8000, 60, 4), "Reject duplicate registration")
	check.call(not demo.service.register_courier("stations", Demo.SOURCE, 1, 1, 1), "Reject non-fleet carrier")
	check.call(demo.carrier().is_read_only() and demo.carrier().cargo.is_read_only()
			and demo.service.fleet_view("stations", FLEET).is_empty(), "Read-only owner view")
	check.call(demo.service.advance(-1) == "invalid_time" and demo.service.advance(DAY + 1) == "settlement_due"
			and demo.service.now_min() == 0, "Cannot skip daily settlement")
	check.call(demo.service.advance(720) == "" and demo.carrier().supply_debt_min == 720,
			"Idle time incurs supply debt")


static func _delivery(check: Callable) -> void:
	var demo := Demo.new()
	demo.start()
	demo.receiver.reserve_day(0, 0)
	demo.service.advance(720)
	var order := demo.send()
	var result := demo.service.submit(OWNER, order)
	check.call(result.accepted and result.events[0].payload.shipment.arrival_min == DAY,
			"Book arrival at the end of the production cycle")
	result.events[0].payload.shipment.quantity = 500
	var shipment := demo.service.shipment_view(OWNER, LOT)
	check.call(shipment.is_read_only() and shipment.quantity == 15 and shipment.fleet_id == FLEET
			and shipment.ship_id == "runner_ship" and demo.service.shipment_view("stations", LOT).is_empty(),
			"Receipt cannot alter the manifest or disclose it to another actor")
	check.call(demo.offer(demo.source).on_hand == 67 and demo.carrier().cargo[FUEL] == 15
			and demo.carrier().site_id == "" and demo.carrier().credits_cr == 7790, "Paid physical load")
	check.call(demo.offer(demo.receiver).on_hand == 12 and demo.offer(demo.receiver).available == 10
			and demo.receiver.snapshot().cash_cr == 50000 and demo.receiver.snapshot().inbound.has(LOT)
			and demo.receiver.reconcile().balanced, "Buyer holds do not create goods or pay early")
	_reject(check, demo, order, "duplicate_command")
	_reject(check, demo, demo.send("more"), "in_transit")
	_reject(check, demo, demo.stores(1, 1), "in_transit")
	check.call(demo.receiver.settle_day(DAY, demo.receiver.revision()).error_code == "arrival_due",
			"Arrival precedes daily production at an equal timestamp")
	var before := _state(demo)
	check.call(not demo.receiver.receive_delivery(LOT, {}, DAY - 1) and before == _state(demo),
			"Reject early arrival without consuming a hold")
	demo.service.advance(360)
	check.call(demo.carrier().position_mly == Vector2i(6000, 0) and demo.carrier().fuel == 42
			and demo.carrier().cargo[FUEL] == 15 and demo.carrier().supplies == 4,
			"Cargo is separate from fuel burned along the route")
	demo.service.advance(359)
	check.call(demo.offer(demo.receiver).on_hand == 12 and demo.carrier().site_id == "", "No release before ETA")
	demo.service.advance(1)
	check.call(demo.carrier().site_id == Demo.DEST and demo.carrier().cargo[FUEL] == 0
			and demo.offer(demo.receiver).on_hand == 27 and demo.carrier().credits_cr == 8248
			and demo.carrier().fuel == 24 and demo.carrier().supplies == 3, "Unload, settle and burn stores once")
	check.call(demo.receiver.snapshot().inbound.is_empty() and demo.receiver.reconcile().balanced
			and demo.service.shipment_view(OWNER, LOT).status == "delivered", "Release receiving hold")
	before = _state(demo)
	check.call(not demo.receiver.receive_delivery(LOT, {}, DAY) and demo.service.advance(0) == ""
			and before == _state(demo), "Repeated arrival cannot pay or transfer again")
	check.call(not demo.service.destroy_convoy(LOT, demo.service.revision()).accepted, "No loss after delivery")
	_reject(check, demo, demo.cancel(), "no_shipment")
	check.call(demo.receiver.settle_day(DAY, demo.receiver.revision()).accepted
			and demo.offer(demo.receiver).available == 15, "Demand uses actual arrivals")


static func _guards(check: Callable) -> void:
	var demo := Demo.new()
	demo.start()
	_reject(check, demo, null, "invalid_command")
	_reject(check, demo, demo.send(), "unauthorised", "stations")
	_reject(check, demo, demo.send().merged({"expected_revision": 3}, true), "stale_revision")
	_reject(check, demo, demo.request("destroy_convoy", "bad", {}), "unknown_command")
	for pair in [[{"fleet_id": "absent"}, "unauthorised"], [{"expected_min": 1}, "stale_time"],
			[{"destination_id": Demo.SOURCE}, "invalid_destination"], [{"destination_id": "missing"}, "invalid_destination"],
			[{"origin_revision": 1}, "stale_market"], [{"destination_revision": 1}, "stale_market"],
			[{"commodity_id": "fake"}, "unknown_commodity"], [{"quantity": -1}, "invalid_quantity"],
			[{"quantity": 0}, "invalid_quantity"], [{"quantity": true}, "invalid_payload"],
			[{"quantity": 37}, "cargo_full"], [{"quantity": 81}, "insufficient_stock"],
			[{"price_cr": 1}, "invalid_payload"], [{"arrival_min": 2}, "invalid_payload"]]:
		var bad := demo.send()
		bad.payload.merge(pair[0], true)
		_reject(check, demo, bad, pair[1])
	check.call(demo.service.submit(OWNER, demo.send()).accepted, "Rejected orders never consume a shipment ID")
	for pair in [[[35, 4], "insufficient_fuel"], [[60, 0], "insufficient_supplies"],
			[[60, 4, 0], "market_funds"], [[60, 4, 50000, 12000, 0], "insufficient_funds"],
			[[60, 4, 50000, 12000, Market.MAX_CR], "balance_limit"]]:
		demo = Demo.new()
		demo.start.callv(pair[0])
		_reject(check, demo, demo.send(), pair[1])
	for pair in [[{"legal": false}, "unavailable_goods"], [{"on_hand": Market.MAX_STOCK - 14}, "stock_full"]]:
		demo = Demo.new()
		demo.local[FUEL].merge(pair[0], true)
		demo.start()
		_reject(check, demo, demo.send(), pair[1])


static func _cancel(check: Callable) -> void:
	var demo := Demo.new()
	demo.start()
	demo.service.submit(OWNER, demo.send())
	demo.service.advance(360)
	_reject(check, demo, demo.cancel(), "unauthorised", "other")
	_reject(check, demo, demo.cancel().merged({"payload": {"fleet_id": "second", "shipment_id": LOT,
			"expected_min": 360}}, true), "no_shipment")
	var order := demo.cancel()
	check.call(demo.service.submit(OWNER, order).accepted and demo.receiver.snapshot().inbound.is_empty()
			and demo.receiver.reconcile().balanced and demo.carrier().cargo[FUEL] == 15
			and demo.offer(demo.source).on_hand == 67, "Cancel the sale without teleporting or refunding goods")
	_reject(check, demo, order, "duplicate_command")
	_reject(check, demo, demo.cancel().merged({"id": "again"}, true), "already_cancelled")
	demo.service.advance(360)
	check.call(demo.carrier().site_id == Demo.DEST and demo.carrier().cargo[FUEL] == 15
			and demo.service.shipment_view(OWNER, LOT).status == "cancelled" and demo.carrier().credits_cr == 7790
			and demo.receiver.reconcile().stock[FUEL].imports == 0, "Carrier docks with unpaid cargo")
	_reject(check, demo, demo.stores(0, 22), "capacity_exceeded")
	check.call(not demo.service.destroy_convoy(LOT, demo.service.revision()).accepted, "Docked carrier is no longer en route")
	demo = Demo.new()
	demo.start()
	demo.service.submit(OWNER, demo.send())
	demo.service.submit(OWNER, demo.cancel())
	check.call(demo.service.destroy_convoy(LOT, demo.service.revision()).accepted
			and demo.receiver.ledger().size() == 2 and demo.carrier().cargo.is_empty(),
			"Loss after cancellation cannot release the hold twice")


static func _loss(check: Callable) -> void:
	var demo := Demo.new()
	demo.start()
	demo.service.submit(OWNER, demo.send())
	demo.service.advance(360)
	var before := _state(demo)
	check.call(not demo.service.destroy_convoy(LOT, 0).accepted and before == _state(demo), "Stale loss ignored")
	var lost := demo.service.destroy_convoy(LOT, demo.service.revision())
	check.call(lost.accepted and lost.events[0].payload.cargo == {FUEL: 15}
			and lost.events[0].payload.fuel == 42 and lost.events[0].payload.position_mly == Vector2i(6000, 0),
			"Loss records remaining stores, position and actual cargo")
	check.call(demo.carrier().destroyed and demo.carrier().cargo.is_empty() and demo.carrier().fuel == 0
			and demo.receiver.snapshot().inbound.is_empty(), "Clear carrier and release buyer")
	before = _state(demo)
	check.call(not demo.service.destroy_convoy(LOT, demo.service.revision()).accepted and before == _state(demo),
			"Repeated loss changes nothing")
	demo.service.advance(720)
	check.call(demo.offer(demo.receiver).on_hand == 12 and demo.offer(demo.source).on_hand == 67
			and demo.receiver.reconcile().balanced and demo.receiver.reconcile().stock[FUEL].imports == 0
			and demo.carrier().credits_cr == 7790, "Destroyed cargo cannot arrive after the old deadline")
	_reject(check, demo, demo.send("retry"), "fleet_destroyed")
	_reject(check, demo, demo.stores(1, 1), "fleet_destroyed")
	for outcome in ["delivered", "cancelled", "destroyed"]:
		demo = Demo.new()
		var ok := demo.simulate(outcome)
		var offer := demo.offer(demo.receiver)
		check.call(ok and offer.price_cr == (39 if outcome == "delivered" else 120)
				and offer.available == (15 if outcome == "delivered" else 0), "Daily shortage after " + outcome)
		_check_balances(check, demo, outcome)


static func _check_balances(check: Callable, demo: Demo, outcome: String) -> void:
	var fleet := demo.carrier()
	var lost := {"cargo": {}, "fuel": 0, "supplies": 0}
	if fleet.destroyed:
		lost = demo.service.journal().back().payload
	# Two 50,000 CR markets and the participating courier's 8,000 CR.
	var credits: int = fleet.credits_cr
	var fuel: int = fleet.fuel + fleet.fuel_burned + fleet.cargo.get(FUEL, 0) + lost.fuel + lost.cargo.get(FUEL, 0)
	var supplies: int = fleet.supplies + fleet.supplies_used + lost.supplies
	for market in [demo.source, demo.receiver]:
		var report: Dictionary = market.reconcile()
		credits += report.cash_cr + report.paid_cr + report.tariffs_cr
		fuel += report.stock[FUEL].closing + report.stock[FUEL].consumed
	check.call(credits == 108000, "Market, tariff, operating and carrier credits after " + outcome)
	check.call(fuel == 82 + 12 + 60 and supplies == 4 and fleet.fuel_burned == (18 if fleet.destroyed else 36)
			and fleet.supplies_used == (0 if fleet.destroyed else 1), "Separate upkeep and battle losses after " + outcome)


static func _resupply(check: Callable) -> void:
	var demo := Demo.new()
	demo.simulate("delivered")
	_reject(check, demo, demo.stores(0, 0), "invalid_payload")
	_reject(check, demo, demo.stores(-1, 1), "invalid_payload")
	_reject(check, demo, demo.stores(1, 38), "capacity_exceeded")
	_reject(check, demo, demo.stores(16, 1), "insufficient_stock")
	_reject(check, demo, demo.stores(5, 1, 275), "budget_exceeded")
	var order := demo.stores(5, 1, 276)
	order.payload.floor_cr = 7973
	_reject(check, demo, order, "budget_exceeded")
	order.payload.floor_cr = 7972
	var receipt := demo.service.submit(OWNER, order)
	check.call(receipt.accepted and receipt.events[0].payload.total_cr == 276
			and demo.carrier().credits_cr == 7972 and demo.carrier().fuel == 29 and demo.carrier().supplies == 4,
			"Exact budget and cash floor allow both purchases")
	var report := demo.receiver.reconcile()
	check.call(report.balanced and report.stock[FUEL].exports == 5 and report.stock[SUPPLIES].exports == 1
			and report.stock[SUPPLIES].closing == 81 and report.stock[FUEL].closing == 12,
			"Resupply draws real market goods and preserves reservations")
	_reject(check, demo, order, "duplicate_command")
	demo = Demo.new()
	demo.stock[SUPPLIES].legal = false
	demo.start(50)
	_reject(check, demo, demo.stores(5, 1), "restricted")
	demo = Demo.new()
	demo.start(50, 4, 50000, 12000, 85)
	_reject(check, demo, demo.stores(5, 1), "insufficient_funds")
	demo = Demo.new()
	demo.start(50)
	_reject(check, demo, demo.stores(11, 0), "capacity_exceeded")
	check.call(demo.service.submit(OWNER, demo.stores(10, 0)).accepted and demo.carrier().fuel == 60,
			"Refuel without buying supplies")


static func _competition(check: Callable) -> void:
	var demo := Demo.new()
	demo.start()
	var second := demo.send("two", 15, "second")
	demo.service.submit(OWNER, demo.send())
	second.expected_revision = demo.service.revision()
	_reject(check, demo, second, "stale_market")
	check.call(demo.service.submit(OWNER, demo.send("two", 15, "second")).accepted
			and demo.service.shipment_view(OWNER, "two").payout_cr < demo.service.shipment_view(OWNER, LOT).payout_cr,
			"Price the second lot after the first commitment")
	demo.service.advance(720)
	check.call(demo.receiver.reconcile().balanced and demo.receiver.reconcile().stock[FUEL].imports == 30
			and demo.service.journal()[2].id == LOT and demo.service.journal()[3].id == "two",
			"Two simultaneous arrivals settle in dispatch order")
	demo = Demo.new()
	demo.start(60, 4, 500)
	demo.service.submit(OWNER, demo.send())
	_reject(check, demo, demo.send("two", 15, "second"), "market_funds")
	var trader := {"owner_id": OWNER, "site_id": Demo.DEST, "credits_cr": 0, "cargo": {FUEL: 5}, "capacity": 5}
	var payload := {"market_id": "receiver", "commodity_id": FUEL, "quantity": 5}
	check.call(demo.receiver.quote(OWNER, trader, Market.SELL, payload).error_code == "market_funds",
			"Local sales cannot consume inbound payment")
	var plan := demo.receiver.reserve_day(0, demo.receiver.revision())
	check.call(plan.accepted and plan.events[0].payload.cost_cr == 0,
			"Operating budget cannot consume inbound payment")
	demo.service.submit(OWNER, demo.cancel())
	check.call(demo.receiver.quote(OWNER, trader, Market.SELL, payload).error_code == "",
			"Cancellation restores purchasing power")
	demo = Demo.new()
	demo.local[FUEL].on_hand = Market.MAX_STOCK - 15
	demo.daily.facilities.fields.recipe_id = "base:refinery_fuel"
	demo.daily.facilities.fields.budget_cr = 32
	demo.start()
	demo.service.submit(OWNER, demo.send())
	plan = demo.receiver.reserve_day(0, demo.receiver.revision())
	check.call(not demo.offer(demo.receiver).has("bid_cr") and plan.events[0].payload.jobs.fields.limited_by == "storage",
			"Local sales and production cannot take committed storage")
	demo.service.advance(720)
	check.call(demo.offer(demo.receiver).on_hand == Market.MAX_STOCK and demo.receiver.reconcile().balanced,
			"Final unit of promised space remains available")


static func _travel(check: Callable) -> void:
	var bulk := Demo.new()
	var split := Demo.new()
	for demo in [bulk, split]:
		demo.start(60, 4, 50000, 4125)
		demo.service.submit(OWNER, demo.send())
	bulk.service.advance(400)
	for minute in 400:
		split.service.advance(1)
	check.call(_state(bulk) == _state(split) and bulk.carrier().fuel == 48 and bulk.carrier().fuel_debt_micro == 375000,
			"Fuel, position, payment and arrival are invariant to clock step size")
	var back := bulk.request(Freight.SEND, "return", {"destination_id": Demo.SOURCE, "commodity_id": SUPPLIES,
			"quantity": 2, "origin_revision": bulk.receiver.revision(), "destination_revision": bulk.source.revision()})
	check.call(bulk.service.submit(OWNER, back).accepted, "Reuse a docked courier on the reverse route")
	bulk.service.advance(248)
	check.call(bulk.carrier().site_id == Demo.SOURCE and bulk.carrier().fuel_debt_micro == 750000
			and bulk.carrier().supply_debt_min == 648 and bulk.source.reconcile().balanced,
			"Fractional costs carry across legs and docking")


static func _interception(check: Callable) -> void:
	var demo := Demo.new()
	demo.start()
	demo.service.submit(OWNER, demo.send())
	demo.service.advance(360)
	var world := demo.world
	world.advance_time(360)
	var sides := {"red": ["interceptor"], "blue": [FLEET]}
	check.call(world.reserve_encounter("raid", "region", Vector2i.ZERO, sides, 0, 360) == "",
			"Lock courier during interception")
	check.call(demo.service.advance(360) == "participant_reserved" and demo.service.now_min() == 360,
			"Pending combat blocks freight arrival")
	_reject(check, demo, demo.cancel(), "participant_reserved")
	world.advance_encounter("raid", "plan", 1, "deployment")
	world.advance_encounter("raid", "begin", 2, "active")
	var fits := {"raider": Battle.Fixtures._fit(), "runner_ship": Battle.Fixtures._fit()}
	fits.raider.mounts["front"] = Battle.Fixtures._slot()
	fits.runner_ship.hull = 10
	var result := Battle.Auto.resolve(world.encounter("raid"), Battle.Fixtures._catalogue(), fits)
	check.call(world.commit_battle(result, "resolve", 3).error_code == ""
			and world.battle_state("runner_ship").hull == 0, "Commit a real disabled courier")
	check.call(demo.service.advance(360) == "" and demo.carrier().destroyed
			and demo.offer(demo.receiver).on_hand == 12 and demo.receiver.snapshot().inbound.is_empty()
			and demo.receiver.reconcile().balanced, "Committed defeat supersedes pending delivery")
