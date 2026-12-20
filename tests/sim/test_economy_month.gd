extends RefCounted

const Month := preload("res://tests/sim/economy_month.gd")
const Audit := Month.Audit
const FUEL := Month.FUEL
const FOOD := Month.FOOD
const SUPPLIES := Month.SUPPLIES


static func run(check: Callable) -> void:
	var demo := Month.new()
	var issue := demo.run_month()
	check.call(issue == "" and demo.days.size() == 30 and demo.service.now_min() == 43200,
			"Close both ports for 30 consecutive days. " + issue)
	if issue != "" or demo.days.size() != 30:
		return
	_daily(check, demo)
	_freight(check, demo)
	_totals(check, demo)
	_detection(check, demo)
	var split := Month.new()
	split.step_min = 37
	check.call(split.run_month() == "" and split.days == demo.days
			and split.service.journal() == demo.service.journal() and split.fleets() == demo.fleets()
			and split.source.ledger() == demo.source.ledger() and split.receiver.ledger() == demo.receiver.ledger(),
			"Shorter clock steps reproduce every posting, arrival, loss and close")


static func _daily(check: Callable, demo: Month) -> void:
	var previous: int = demo.opening.money.merchant
	for day in demo.days:
		check.call(day.money.total == 124000 and day.money.merchant < previous,
				"Day %d conserves credits and the immediate round trip loses money" % day.day)
		previous = day.money.merchant
		check.call(day.markets[0].balanced and day.markets[1].balanced and day.goods.size() == 8
				and day.freight.delivered + day.freight.destroyed + day.freight.cancelled + day.freight.in_transit == day.day,
				"Day %d reconciles both books and accounts for every dispatch" % day.day)
		var fuel: Dictionary = day.goods[FUEL]
		check.call(fuel.consumed + fuel.unmet == 17 * day.day and day.markets[1].stock[FUEL].reserved == 2
				and day.receiver_available >= 0, "Day %d counts actual demand and protects reserves" % day.day)


static func _freight(check: Callable, demo: Month) -> void:
	var control := Month.new()
	var issue := control.run_month(1, false)
	check.call(issue == "", "Run first day again with the same convoy surviving")
	if issue != "":
		return
	var safe: Dictionary = control.days.front()
	var lost: Dictionary = demo.days.front()
	check.call(safe.receiver_available == 14 and safe.receiver_price_cr == 42 and safe.goods[FUEL].unmet == 0
			and lost.receiver_available == 0 and lost.receiver_price_cr == 120 and lost.goods[FUEL].unmet == 2,
			"Losing the first 16-unit load exhausts available fuel and raises its price")
	check.call(safe.money.couriers - lost.money.couriers == safe.shipment.payout_cr
			and lost.freight.losses[FUEL] == 16 + 54 and lost.freight.losses[SUPPLIES] == 4,
			"No payment for lost cargo or replacement of the destroyed tank and supplies")
	var cancelled: Dictionary = demo.days[Month.CANCEL_DAY - 1]
	check.call(cancelled.shipment.status == "cancelled" and cancelled.goods[FOOD].cargo == 8
			and demo.carrier().cargo[FOOD] == 8, "Cancelled food stays aboard through later deliveries")
	var late: Dictionary = demo.days[Month.LATE_DAY - 1]
	var next: Dictionary = demo.days[Month.LATE_DAY]
	check.call(late.freight.in_transit == 1 and late.goods[FUEL].cargo == 18 and late.receiver_available == 0
			and late.shipment.status == "in_transit", "Midnight inventory includes cargo in flight once")
	check.call(next.freight.in_transit == 0 and next.goods[FUEL].cargo == 0 and next.receiver_available == 8
			and next.freight.delivered == late.freight.delivered + 2, "Late fuel and same-day return both settle")
	check.call(demo.source.snapshot().inbound.is_empty() and demo.receiver.snapshot().inbound.is_empty()
			and demo.days.back().freight.delivered == 28 and demo.days.back().freight.cancelled == 1
			and demo.days.back().freight.destroyed == 1, "No unresolved purchases or deliveries at month end")


static func _totals(check: Callable, demo: Month) -> void:
	var end: Dictionary = demo.days.back()
	check.call(end.money == {"tills": 83573, "operations": 7164, "tariffs": 2354,
			"merchant": 7584, "couriers": 23325, "total": 124000}, "All opening credits have named destinations")
	check.call(end.markets[0].entries == 192 and end.markets[1].entries == 106
			and demo.service.journal().size() == 75, "Expected postings across three journals")
	var fuel: Dictionary = end.goods[FUEL]
	check.call(fuel.opening == 930 and fuel.produced == 240 and fuel.inputs == 16 and fuel.consumed == 480
			and fuel.upkeep == 441 and fuel.unmet == 30 and fuel.ports == 118 and fuel.stores == 45,
			"Distinguish unfilled fuel demand, production, travel and ending inventory")
	check.call(end.goods[SUPPLIES].upkeep == 30 and end.goods[SUPPLIES].stores == 2
			and end.goods[SUPPLIES].lost == 4, "Ship supplies reconcile across 14 refills and a loss")
	for key in end.goods:
		check.call(end.goods[key].produced > 0, "Exercise production of " + key)
	for key in [Month.Industry.ORE, Month.Industry.GAS]:
		var deposit: Dictionary = end.markets[0].deposits[key]
		check.call(deposit.closing == 0 and deposit.opening == end.goods[key].produced, "Exhaust finite " + key)


static func _detection(check: Callable, demo: Month) -> void:
	var markets := [demo.source, demo.receiver]
	var events := demo.service.journal()
	var merchant := demo.merchant.duplicate(true)
	merchant.credits_cr += 1
	check.call(Audit.close(demo.opening, markets, demo.fleets(), merchant, events).error_code == "unbalanced_credits",
			"Detect an extra credit outside both market books")
	merchant = demo.merchant.duplicate(true)
	merchant.cargo[FOOD] = 1
	check.call(Audit.close(demo.opening, markets, demo.fleets(), merchant, events).error_code == "unbalanced_" + FOOD,
			"Detect phantom inventory outside the markets")
	var fleets := demo.fleets().duplicate(true)
	fleets[0].credits_cr -= 1
	fleets[1].credits_cr += 1
	check.call(Audit.close(demo.opening, markets, fleets, demo.merchant, events).error_code == "wallet_mismatch",
			"An equal and opposite wallet error cannot hide in the grand total")
	events[1].payload.fuel -= 1
	check.call(Audit.close(demo.opening, markets, demo.fleets(), demo.merchant, events).error_code == "unbalanced_" + FUEL,
			"Detect an incomplete loss record")
	events = demo.service.journal()
	events.append(events.back())
	check.call(Audit.close(demo.opening, markets, demo.fleets(), demo.merchant, events).error_code == "unmatched_delivery",
			"Detect a duplicated arrival even when the market ledger still balances")
	check.call(demo.audit().error_code == "", "Negative checks only changed detached evidence")
