extends RefCounted

const Demo := preload("res://tests/core/production_fixture.gd")
const Market := Demo.Market
const DAY := Market.Production.DAY
const ORE := Demo.ORE
const GAS := Demo.GAS
const METALS := Demo.METALS
const FOOD := Demo.FOOD
const FUEL := Demo.FUEL
const PARTS := Demo.PARTS
const CHIPS := Demo.CHIPS
const SUPPLIES := Demo.SUPPLIES


static func run(check: Callable) -> void:
	_content(check)
	_setup(check)
	_timing(check)
	_reservations(check)
	_constraints(check)
	_priority(check)
	_month(check)
	_audit(check)


static func _content(check: Callable) -> void:
	var demo := Demo.new()
	var recipes := demo.recipes
	check.call(recipes.ids().size() == 8, "Load eight production recipes")
	for line in [
			["mine_ore", "deposit", {}, ORE, 20], ["extract_volatiles", "deposit", {}, GAS, 20],
			["farm", "renewable", {}, FOOD, 24], ["refinery_metal", "process", {ORE: 10}, METALS, 6],
			["refinery_fuel", "process", {GAS: 10}, FUEL, 8],
			["plant_electronics", "process", {METALS: 5, GAS: 2}, CHIPS, 3],
			["factory_supply", "process", {METALS: 4, CHIPS: 1, FUEL: 2}, SUPPLIES, 8],
			["factory_components", "process", {METALS: 6, CHIPS: 3}, PARTS, 4]]:
		var recipe := recipes.definition("base:" + line[0])
		check.call(recipe.source == line[1] and recipe.inputs == line[2] and recipe.output_id == line[3]
				and recipe.output_units == line[4], "Content Bible batch " + line[0])
	var original := recipes.definition("base:refinery_metal")
	for patch in [{"source": "free"}, {"source": "deposit"}, {"inputs": {}}, {"inputs": [1]},
			{"inputs": {ORE: -1}}, {"inputs": {ORE: 1.5}}, {"inputs": {METALS: 1}},
			{"output_id": "fuel"}, {"output_id": null}, {"output_id": 3}, {"output_id": []}, {"output_id": {}},
			{"output_units": 0}, {"workers": false}, {"cost_cr": 0},
			{"output_units": 1000001}, {"status": "final"}, {"extra": true}]:
		var errors := recipes.load_json(JSON.stringify([original.merged(patch, true)]))
		check.call(not errors.is_empty() and recipes.definition(original.id) == original,
				"Bad recipe preserves previous catalogue " + str(patch))


static func _setup(check: Callable) -> void:
	var demo := Demo.new()
	check.call(demo.market.reconcile().error_code == "not_open", "No balances before market setup")
	var original := demo.daily.duplicate(true)
	for patch in [{"facilities": {}}, {"deposits": {ORE: -1}}, {"demand": {"other": 0}}, {"demand": {FOOD: 0.5}}]:
		demo.daily = original.merged(patch, true)
		check.call(demo.open_site() != "" and demo.market.snapshot().stock.is_empty(), "Invalid site " + str(patch))
	for patch in [{"workers": -1}, {"capacity": 1.5}, {"budget_cr": -1}, {"suitable": 1}, {"recipe_id": "base:none"}]:
		demo.daily = original.duplicate(true)
		demo.daily.facilities.farm.merge(patch, true)
		check.call(demo.open_site() != "" and demo.market.snapshot().stock.is_empty(), "Invalid facility " + str(patch))
	demo.daily = original
	demo.stock.erase(CHIPS)
	check.call(demo.open_site() == "unknown_commodity", "Require local stock for every recipe reference")
	demo = Demo.new()
	check.call(demo.start() == "" and demo.market.reserve_day(0, 0).error_code == "no_production",
			"Trade-only station retains original behaviour")
	check.call(demo.trade(Market.BUY, FUEL, 1, DAY * 3).accepted and demo.market.reconcile().balanced,
			"Trade-only station needs no daily scheduler")


static func _deny(check: Callable, demo: Demo, action: Callable, reason: String) -> void:
	var state := demo.market.snapshot()
	var journal := demo.market.ledger()
	var account := demo.account.duplicate(true)
	var result: Dictionary = action.call()
	check.call(not result.accepted and result.error_code == reason and result.events.is_empty()
			and demo.market.snapshot() == state and demo.market.ledger() == journal and demo.account == account,
			"Atomic rejection of %s, got %s" % [reason, result.error_code])


static func _timing(check: Callable) -> void:
	var demo := Demo.new()
	demo.open_site()
	var market := demo.market
	_deny(check, demo, market.settle_day.bind(DAY, 0), "no_reservation")
	_deny(check, demo, market.reserve_day.bind(-1, 0), "invalid_time")
	_deny(check, demo, market.reserve_day.bind(DAY + 1, 0), "invalid_time")
	_deny(check, demo, market.reserve_day.bind(0, 1), "stale_revision")
	var order := demo.request(Market.BUY, FUEL, 1)
	var result := market.reserve_day(5, 0)
	check.call(result.accepted and result.revision == 1 and result.events[0].type == "production_reserved",
			"One hold invalidates outstanding quotes")
	_deny(check, demo, market.submit.bind(Demo.ACTOR, demo.account, order, 6), "stale_revision")
	_deny(check, demo, market.reserve_day.bind(6, 1), "already_reserved")
	_deny(check, demo, market.settle_day.bind(DAY - 1, 1), "invalid_time")
	_deny(check, demo, market.settle_day.bind(DAY + 1, 1), "invalid_time")
	_deny(check, demo, market.settle_day.bind(DAY, 0), "stale_revision")
	_deny(check, demo, demo.trade.bind(Market.BUY, FUEL, 1, DAY), "settlement_due")
	check.call(market.settle_day(DAY, 1).accepted and market.snapshot().production.due_min == 2 * DAY,
			"Advance exactly one day at the boundary")
	_deny(check, demo, market.settle_day.bind(DAY, 2), "invalid_time")
	_deny(check, demo, market.settle_day.bind(2 * DAY, 2), "no_reservation")
	check.call(demo.trade(Market.BUY, FUEL, 1, DAY).accepted, "Trade resumes at the settled minute")


static func _reservations(check: Callable) -> void:
	var demo := Demo.new()
	demo.open_site(282)
	var market := demo.market
	demo.daily.facilities.clear()
	demo.daily.deposits.clear()
	var result := market.reserve_day(0, 0)
	var plan: Dictionary = result.events[0].payload
	check.call(plan.cost_cr == 282 and plan.jobs.size() == 8 and plan.inputs == {ORE: 10, GAS: 12,
			METALS: 15, FUEL: 2, CHIPS: 4}, "Lock all required inputs and operating costs")
	check.call(demo.offer(METALS).reserved == 17 and demo.offer(METALS).price_cr > 35
			and market.snapshot().cash_cr == 282 and market.snapshot().production.deposits[ORE] == 400
			and market.reconcile().balanced, "Holds change availability without spending funds or deposits")
	plan.inputs[ORE] = 0
	var log := market.ledger()
	log[0].data.cost_cr = 0
	check.call(market.ledger()[0].data.cost_cr == 282 and market.snapshot().production.pending.inputs[ORE] == 10,
			"No aliases from scheduler receipts or journal copies")
	var view := market.local_view(Demo.ACTOR, demo.account)
	check.call(not view.has("ledger") and not view.has("production") and not view.has("cash_cr"),
			"Keep budgets and facility plans private")
	demo.account.cargo[FOOD] = 1
	_deny(check, demo, demo.trade.bind(Market.SELL, FOOD, 1, 60), "market_funds")
	_deny(check, demo, demo.trade.bind(Market.BUY, METALS, 64, 60), "insufficient_stock")
	check.call(demo.trade(Market.BUY, METALS, 63, 60).accepted and demo.offer(METALS).available == 0,
			"Trade may exhaust free stock but cannot spend production inputs")
	check.call(market.settle_day(DAY, 2).accepted and demo.offer(METALS).on_hand == 8
			and demo.offer(METALS).reserved == 2 and demo.offer(METALS).available == 6,
			"Post all metal consumption and output while retaining unrelated holds")
	var state := market.snapshot()
	check.call(state.production.paid_cr == 282 and state.production.deposits == {ORE: 380, GAS: 520}
			and state.production.pending.is_empty() and market.reconcile().balanced,
			"Actual operating payments and finite deposits settle once")


static func _constraints(check: Callable) -> void:
	for pair in [[{"capacity": 0}, "capacity"], [{"workers": 2}, "workers"], [{"budget_cr": 23}, "budget"],
			[{"suitable": false}, "site"]]:
		var demo := Demo.new()
		demo.daily.facilities.farm.merge(pair[0], true)
		demo.open_site()
		var plan: Dictionary = demo.market.reserve_day(0, 0).events[0].payload
		check.call(plan.jobs.farm.limited_by == pair[1] and not plan.outputs.has(FOOD)
				and plan.cost_cr == 258, "Skip unavailable farm " + pair[1])
	var demo := Demo.new()
	demo.daily.deposits[ORE] = 19
	demo.stock[FOOD].on_hand = Market.MAX_STOCK - 24
	demo.account.cargo[FOOD] = 1
	demo.open_site()
	var plan: Dictionary = demo.market.reserve_day(0, 0).events[0].payload
	check.call(plan.jobs.mine_ore.limited_by == "deposit" and not demo.offer(FOOD).has("bid_cr"),
			"Insufficient deposit and protected output space")
	_deny(check, demo, demo.trade.bind(Market.SELL, FOOD, 1), "stock_full")
	demo.market.settle_day(DAY, 1)
	check.call(demo.market.snapshot().production.deposits[ORE] == 19 and demo.offer(FOOD).on_hand == Market.MAX_STOCK - 25,
			"Production fills storage before consumption")
	demo = Demo.new()
	demo.stock[SUPPLIES].on_hand = Market.MAX_STOCK - 7
	demo.stock[FOOD].on_hand = 2
	demo.daily.demand[FOOD] = 50
	demo.open_site(1000)
	plan = demo.market.reserve_day(0, 0).events[0].payload
	check.call(plan.jobs.factory_supply.limited_by == "storage" and not plan.inputs.has(FUEL),
			"Insufficient space skips the entire batch")
	var settled: Dictionary = demo.market.settle_day(DAY, 1).events[0].payload
	check.call(settled.consumed[FOOD] == 24 and settled.unmet[FOOD] == 26 and demo.offer(FOOD).on_hand == 2,
			"Consumption can use today's food but cannot take reserved goods")
	demo = Demo.new()
	demo.open_site(40)
	plan = demo.market.reserve_day(0, 0).events[0].payload
	check.call(plan.cost_cr == 40 and plan.jobs.mine_ore.limited_by == "funds" and plan.inputs.is_empty(),
			"Shared cash limits independent facility budgets")
	demo.market.settle_day(DAY, 1)
	plan = demo.market.reserve_day(DAY, 2).events[0].payload
	check.call(plan.outputs.is_empty() and demo.market.snapshot().cash_cr == 0, "Daily limits never mint credits")


static func _priority(check: Callable) -> void:
	var demo := Demo.new()
	demo.stock[METALS].on_hand = 7
	demo.stock[CHIPS].on_hand = 2
	demo.stock[ORE].on_hand = 2
	demo.open_site()
	var plan: Dictionary = demo.market.reserve_day(0, 0).events[0].payload
	check.call(plan.jobs.factory_components.batches == 0 and plan.jobs.factory_supply.batches == 0
			and plan.jobs.plant_electronics.batches == 1 and plan.inputs[METALS] == 5,
			"Blocked multi-input batches never lock a subset")
	check.call(plan.jobs.refinery_metal.batches == 0 and plan.outputs[ORE] == 20,
			"New extraction cannot fund another batch in the same cycle")
	demo.market.settle_day(DAY, 1)
	plan = demo.market.reserve_day(DAY, 2).events[0].payload
	check.call(plan.jobs.refinery_metal.batches == 1, "Yesterday's output is available today")
	demo = Demo.new()
	var mine: Dictionary = demo.daily.facilities.mine_ore.duplicate()
	mine.merge({"capacity": 4, "workers": 12, "budget_cr": 160}, true)
	demo.daily.facilities = {"z_last": mine, "a_first": mine}
	demo.daily.deposits[ORE] = 91
	demo.open_site()
	plan = demo.market.reserve_day(0, 0).events[0].payload
	check.call(plan.jobs.a_first.batches == 3 and plan.jobs.a_first.limited_by == "workers"
			and plan.jobs.z_last.batches == 1 and plan.jobs.z_last.limited_by == "deposit",
			"Stable IDs allocate complete batches from shared deposits")
	demo.market.settle_day(DAY, 1)
	check.call(demo.offer(ORE).on_hand == 160 and demo.market.snapshot().production.deposits[ORE] == 11,
			"Combined extraction matches deposit depletion")


static func _month(check: Callable) -> void:
	var demo := Demo.new()
	check.call(demo.simulate(30) == "", "Reconcile all 30 daily closing balances")
	var report := demo.market.reconcile()
	var expected := {PARTS: 80, CHIPS: 6, FOOD: 50, FUEL: 82, METALS: 8, ORE: 180, SUPPLIES: 2, GAS: 304}
	for key in expected:
		var row: Dictionary = report.stock[key]
		check.call(row.opening == 80 and row.closing == expected[key] and row.reserved == 2
				and row.closing == 80 + row.produced + row.imports - row.inputs - row.consumed - row.exports,
				"Material balance " + key)
	check.call(report.stock[SUPPLIES].unmet == 38 and report.stock[SUPPLIES].consumed == 142
			and report.stock[SUPPLIES].produced == 64, "Count actual consumption separately from unmet demand")
	check.call(report.deposits[ORE].extracted == 400 and report.deposits[GAS].extracted == 540
			and report.deposits[ORE].closing == 0 and report.deposits[GAS].closing == 0, "Both deposits depleted")
	check.call(report.stock[FUEL].imports == 3 and report.stock[FUEL].exports == 15
			and demo.account.cargo[FUEL] == 12, "Ledger tracks both sides of local trade")
	check.call(report.cash_cr == 43988 and report.paid_cr == 6444 and report.tariffs_cr == 36
			and report.trader_change_cr == -468 and demo.account.credits_cr == 7532
			and report.cash_cr + report.paid_cr + report.tariffs_cr + demo.account.credits_cr == 58000,
			"Operating costs, market, trader and tariffs conserve all credits")
	var entries := demo.market.ledger()
	var ordered := entries.size() == 62
	var last := 0
	for i in entries.size():
		ordered = ordered and entries[i].revision == i + 1 and entries[i].minute >= last
		last = entries[i].minute
	check.call(ordered and last == 30 * DAY and entries[1].data.actor_id == Demo.ACTOR,
			"One chronological posting per successful action")
	var replay := Demo.new()
	var ids: Array = replay.daily.facilities.keys()
	ids.reverse()
	var facilities := {}
	for id in ids:
		facilities[id] = replay.daily.facilities[id]
	replay.daily.facilities = facilities
	check.call(replay.simulate(30) == "" and replay.market.ledger() == entries
			and replay.market.snapshot() == demo.market.snapshot(), "Reverse setup order gives identical results")


static func _audit(check: Callable) -> void:
	var ledger := Market.Ledger.new()
	var rows := {ORE: {"on_hand": 15, "reserved": 2}}
	ledger.open(rows, 100, {ORE: 20})
	check.call(ledger.reconcile(rows, 100, 0, 0, {ORE: 20}).balanced, "Opening ledger balances")
	rows[ORE].on_hand -= 1
	check.call(not ledger.reconcile(rows, 100, 0, 0, {ORE: 20}).balanced, "Detect unlogged stock loss")
	rows[ORE].on_hand += 1
	check.call(not ledger.reconcile(rows, 99, 1, 0, {ORE: 20}).balanced, "Detect unlogged transfers at equal total cash")
	check.call(not ledger.reconcile(rows, 100, 0, 0, {ORE: 19}).balanced, "Detect unlogged depletion")
	rows[ORE].reserved += 1
	check.call(not ledger.reconcile(rows, 100, 0, 0, {ORE: 20}).balanced, "Detect unexpected reservation")
