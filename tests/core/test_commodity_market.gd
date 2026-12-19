extends RefCounted

const Fixture := preload("res://tests/core/market_fixture.gd")
const Market := Fixture.Market
const BUY := Market.BUY
const SELL := Market.SELL
const FUEL := Fixture.FUEL
const ACTOR := Fixture.ACTOR
const BASE := {"base:fuel": 30, "base:supplies": 45, "base:food": 18, "base:ore": 12,
		"base:metals": 35, "base:volatiles": 20, "base:electronics": 90, "base:components": 120}


static func run(check: Callable) -> void:
	_catalogue(check)
	_opening(check)
	_shortage(check)
	_rejections(check)
	_limits(check)
	_funds_change(check)
	_round_trips(check)


static func _catalogue(check: Callable) -> void:
	var registry := Market.Registry.new()
	check.call(registry.load_file(Market.CATALOGUE).is_empty() and registry.ids().size() == BASE.size(),
			"Load exactly the eight prototype commodities")
	for key in BASE:
		var item := registry.definition(key)
		check.call(item.kind == "commodity" and item.stage == "prototype" and item.status == "provisional"
				and item.base_price_cr is int and item.base_price_cr == BASE[key] and item.half_spread_bps == 500,
				"Content Bible price for " + key)
	var original := registry.definition(FUEL)
	for pair in [["base_price_cr", 0], ["base_price_cr", 1000001], ["base_price_cr", 1.5],
			["base_price_cr", null], ["half_spread_bps", false], ["half_spread_bps", 2501],
			["half_spread_bps", 0], ["display_name", " "], ["stage", "fixture"], ["status", "published"]]:
		var copy := original.duplicate()
		copy[pair[0]] = pair[1]
		var errors := registry.load_json(JSON.stringify([copy]))
		check.call(not errors.is_empty() and registry.definition(FUEL) == original,
				"Malformed commodity preserves previous catalogue " + str(pair))
	var missing := original.duplicate()
	missing.erase("base_price_cr")
	check.call(not registry.load_json(JSON.stringify([missing])).is_empty(), "Price is required on a prototype")


static func _opening(check: Callable) -> void:
	var demo := Fixture.new()
	for patch in [{"on_hand": -1}, {"on_hand": 1}, {"reserved": -1}, {"target": 0},
			{"target": 1.0}, {"legal": 1}, {"on_hand": Market.MAX_STOCK + 1}, {"extra": 0}]:
		var stock := {"base:food": Fixture.LINE, FUEL: Fixture.LINE.merged(patch, true)}
		check.call(demo.start(0, 50, stock) == "invalid_stock" and demo.market.snapshot().stock.is_empty(),
				"Reject entire opening stock " + str(patch))
	check.call(demo.start(0, 50, {"base:unknown": Fixture.LINE}) == "invalid_commodity", "Reject unregistered goods")
	check.call(demo.start(5001) == "invalid_market" and demo.start(0, -1) == "invalid_market",
			"Bound tariffs and require funded opening balance")
	var source := {FUEL: Fixture.LINE.duplicate()}
	check.call(demo.start(0, 1000, source) == "" and demo.start() == "already_open", "Open market only once")
	source[FUEL].reserved = 22
	var view := demo.market.local_view(ACTOR, demo.account)
	check.call(view.is_read_only() and view.offers.is_read_only() and view.offers[FUEL].is_read_only()
			and view.offers[FUEL].available == 20 and not view.has("cash_cr") and not view.has("commands"),
			"Detached market stock and scoped read-only offers")
	check.call(demo.market.local_view("other", demo.account).is_empty()
			and demo.market.local_view(ACTOR, demo.account.merged({"site_id": "remote"}, true)).is_empty(),
			"Do not disclose local quotes to remote or unauthorised observers")
	check.call(demo.offer(FUEL).ask_cr == 32 and demo.offer(FUEL).bid_cr == 27, "Bid and ask without tariff")
	check.call(Market.Prices.reference_price(30, 20, 0) == 120
			and Market.Prices.reference_price(30, 20, 999) == 12
			and Market.Prices.reference_price(35, 20, 41) == 18, "Price cap, floor and half-up rounding")


static func _shortage(check: Callable) -> void:
	var demo := Fixture.new()
	demo.start()
	var before := demo.market.snapshot()
	var opening := demo.offer(FUEL)
	var order := demo.request(BUY, FUEL, 15)
	var preview := demo.market.quote(ACTOR, demo.account, BUY, order.payload)
	check.call(opening.price_cr == 30 and opening.ask_cr == 34 and opening.bid_cr == 25,
			"Tariff affects offers without altering the stock signal")
	check.call(preview.is_read_only() and preview.gross_cr == 797 and preview.tariff_cr == 46
			and preview.total_cr == 843 and preview.total_cr > opening.ask_cr * 15
			and demo.market.snapshot() == before and demo.account == Fixture.ACCOUNT, "Marginal quote has no effects")
	var receipt := demo.market.submit(ACTOR, demo.account, order, 12)
	check.call(receipt.accepted and receipt.revision == 1 and receipt.events.size() == 1
			and receipt.events[0].payload == preview and receipt.events[0].minute == 12,
			"One committed order settles exactly its quote")
	var shortage := demo.offer(FUEL)
	check.call(shortage.available == 5 and shortage.on_hand == 7 and shortage.reserved == 2
			and shortage.price_cr == 105 and shortage.updated_min == 12 and shortage.bid_cr > opening.bid_cr
			and shortage.ask_cr > opening.ask_cr and demo.offer("base:ore").updated_min == 0,
			"Real shortage raises both offers for the affected commodity only")
	check.call(demo.account.credits_cr == 7157 and demo.account.cargo[FUEL] == 15
			and demo.market.snapshot().cash_cr == 50797 and demo.market.snapshot().tariffs_cr == 46,
			"Separate market proceeds from tariffs")
	_reject(check, demo, order, "duplicate_command")
	order.id = "new_id"
	_reject(check, demo, order, "stale_revision")
	_reject(check, demo, demo.request(SELL, FUEL, 15), "stale_time", 11)
	check.call(demo.trade(SELL, FUEL, 15, 13).accepted and demo.offer(FUEL).price_cr == 30
			and demo.account.credits_cr == 7824 and demo.market.snapshot().cash_cr == 50088
			and demo.market.snapshot().tariffs_cr == 88, "Sell replenishes stock and conserves 58,000 CR")
	check.call(demo.trade(BUY, FUEL, 20, 14).accepted and demo.offer(FUEL).on_hand == 2
			and not demo.offer(FUEL).has("ask_cr") and demo.offer(FUEL).has("bid_cr"), "Only reserved units remain")
	_reject(check, demo, demo.request(BUY, FUEL, 1), "insufficient_stock")


static func _reject(check: Callable, demo: Fixture, order: Variant, reason: String, minute: int = 20) -> void:
	var before := demo.market.snapshot()
	var wallet := demo.account.duplicate(true)
	var receipt := demo.market.submit(ACTOR, demo.account, order, minute)
	check.call(not receipt.accepted and receipt.error_code == reason and receipt.events.is_empty()
			and before == demo.market.snapshot() and wallet == demo.account,
			"Atomic rejection expected %s, got %s" % [reason, receipt.error_code])


static func _rejections(check: Callable) -> void:
	var demo := Fixture.new()
	demo.start()
	var order := demo.request(BUY, FUEL, 1)
	_reject(check, demo, null, "invalid_command")
	_reject(check, demo, order.merged({"actor_id": "other"}, true), "unauthorised")
	_reject(check, demo, order.merged({"type": "mint"}, true), "unknown_command")
	for amount in [0, -1, true, "2", 1.0, Market.MAX_ORDER + 1, 9223372036854775807]:
		var bad := order.duplicate(true)
		bad.payload.quantity = amount
		_reject(check, demo, bad, "invalid_quantity")
	for pair in [[{"price_cr": 0}, "invalid_payload"], [{"market_id": "elsewhere"}, "wrong_market"],
			[{"commodity_id": "base:other"}, "unknown_commodity"], [{"quantity": 21}, "insufficient_stock"]]:
		var bad := order.duplicate(true)
		bad.payload.merge(pair[0], true)
		_reject(check, demo, bad, pair[1])
	_reject(check, demo, demo.request(SELL, FUEL, 1), "insufficient_cargo")
	for pair in [[{"owner_id": "other"}, "unauthorised"], [{"site_id": "away"}, "not_local"],
			[{"credits_cr": 33}, "insufficient_funds"], [{"credits_cr": -1}, "invalid_account"],
			[{"cargo": {"base:ore": 80}}, "cargo_full"], [{"cargo": {FUEL: -1}}, "invalid_account"]]:
		demo.account = Fixture.ACCOUNT.merged(pair[0], true).duplicate(true)
		_reject(check, demo, order, pair[1])
	var wrong_type: Dictionary[String, String] = {}
	demo.account.cargo = wrong_type
	_reject(check, demo, order, "invalid_account")
	demo.account = Fixture.ACCOUNT.duplicate(true)
	demo.account.cargo.make_read_only()
	_reject(check, demo, order, "invalid_account")
	demo.account = Fixture.ACCOUNT.duplicate(true)
	check.call(demo.market.submit(ACTOR, demo.account, order, 20).accepted, "Failed requests did not consume the ID")
	demo = Fixture.new()
	demo.start(500, 0, {FUEL: Fixture.LINE.merged({"legal": false}, true)})
	check.call(not demo.offer(FUEL).has("ask_cr") and not demo.offer(FUEL).has("bid_cr"), "No restricted offers")
	for side in [BUY, SELL]:
		_reject(check, demo, demo.request(side, FUEL, 1), "restricted")


static func _limits(check: Callable) -> void:
	var demo := Fixture.new()
	demo.start(0, 0)
	demo.account.cargo[FUEL] = 1
	_reject(check, demo, demo.request(SELL, FUEL, 1), "market_funds")
	demo = Fixture.new()
	demo.start(0, Market.MAX_CR)
	_reject(check, demo, demo.request(BUY, FUEL, 1), "balance_limit")
	demo.account.cargo[FUEL] = 1
	demo.account.credits_cr = Market.MAX_CR
	_reject(check, demo, demo.request(SELL, FUEL, 1), "balance_limit")
	demo = Fixture.new()
	demo.start(5000, 50000, {FUEL: Fixture.LINE.merged({"on_hand": Market.MAX_STOCK}, true)})
	demo.account.cargo[FUEL] = 1
	_reject(check, demo, demo.request(SELL, FUEL, 1), "stock_full")
	demo.account.capacity = Market.MAX_STOCK
	demo.account.credits_cr = Market.MAX_CR
	check.call(demo.trade(BUY, FUEL, Market.MAX_ORDER).accepted
			and demo.offer(FUEL).on_hand == Market.MAX_STOCK - Market.MAX_ORDER, "Maximum legal batch at maximum tariff")


static func _funds_change(check: Callable) -> void:
	var demo := Fixture.new()
	demo.start(5000)
	var order := demo.request(BUY, "base:components", 20)
	_reject(check, demo, order, "insufficient_funds")
	demo.account.credits_cr = 8442
	var plan := demo.market.quote(ACTOR, demo.account, BUY, order.payload)
	check.call(plan.total_cr == 8442 and plan.credits_after_cr == 0, "Exact funding includes the full tariff")
	demo.account.credits_cr -= 1
	_reject(check, demo, order, "insufficient_funds")
	demo.account.credits_cr += 1
	check.call(demo.market.submit(ACTOR, demo.account, order, 20).accepted and demo.account.credits_cr == 0,
			"Revalidate external cash at settlement and allow exact payment")


static func _round_trips(check: Callable) -> void:
	for key in BASE:
		for tariff in [0, 500, 5000]:
			var bulk := Fixture.new()
			var split := Fixture.new()
			bulk.start(tariff)
			split.start(tariff)
			bulk.account.credits_cr = 10000
			split.account.credits_cr = 10000
			var ok := true
			for side in [BUY, SELL]:
				ok = ok and bulk.trade(side, key, 20).accepted
				for units in [3, 1, 9, 7]:
					ok = ok and split.trade(side, key, units).accepted
				var a := bulk.market.snapshot()
				var b := split.market.snapshot()
				ok = ok and bulk.account == split.account and a.cash_cr == b.cash_cr and a.stock == b.stock
				ok = ok and a.tariffs_cr == b.tariffs_cr and a.cash_cr + a.tariffs_cr + bulk.account.credits_cr == 60000
				ok = ok and bulk.account.cargo[key] + bulk.offer(key).on_hand == 22
			check.call(ok and bulk.offer(key).available == 20 and bulk.account.credits_cr < 10000,
					"Split and bulk round trips conserve goods and cash for %s at %d bps" % [key, tariff])
		var surplus := Fixture.new()
		surplus.start(0)
		surplus.account.cargo[key] = 30
		var sold := surplus.trade(SELL, key, 30)
		check.call(sold.accepted and surplus.offer(key).price_cr < BASE[key]
				and surplus.trade(BUY, key, 30).accepted and surplus.account.cargo[key] == 30
				and surplus.account.credits_cr < 8000 and surplus.offer(key).price_cr == BASE[key],
				"Sell first and buy back through a surplus without profit " + key)
