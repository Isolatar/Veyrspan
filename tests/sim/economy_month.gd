extends "res://tests/sim/freight_fixture.gd"
## M05 acceptance scenario. Both ports and both carriers persist for the entire run.

const Industry := preload("res://tests/core/production_fixture.gd")
const Audit := preload("res://tests/sim/month_audit.gd")
const DAYS := 30
const FOOD := Industry.FOOD
const SECOND := "second"
const LATE_DAY := 12
const CANCEL_DAY := 9

var merchant := Industry.ACCOUNT.duplicate(true)
var days := []
var opening := {}
var step_min := DAY


func _open() -> String:
	var industry := Industry.new()
	# The industrial port supplies the route. The farm sends food back.
	industry.stock[FUEL].on_hand = 800
	industry.stock[SUPPLIES].on_hand = 160
	industry.stock[FOOD].on_hand = 40
	industry.daily.demand[FOOD] = 28
	local[FUEL].on_hand = 10
	daily.demand[FOOD] = 16
	merchant.site_id = SOURCE
	var issue := source.open(registry, "source", SOURCE, industry.stock, 50000, 500, 0, industry.daily, recipes)
	if issue != "":
		return issue
	issue = receiver.open(registry, "receiver", DEST, local, 50000, 500, 0, daily, recipes)
	if issue != "":
		return issue
	if (not service.register_site(source, Vector2i.ZERO) or not service.register_site(receiver, Vector2i(3000, 4000))
			or not service.register_courier(FLEET, SOURCE, 8000, 60, 4)
			or not service.register_courier(SECOND, SOURCE, 8000, 60, 4)):
		return "registration_failed"
	opening = Audit.inventory([source.reconcile(), receiver.reconcile()], fleets(), merchant)
	return ""


func fleets() -> Array:
	return [carrier(), service.fleet_view(OWNER, SECOND)]


func _until(minute: int) -> String:
	if minute < service.now_min():
		return "time_reversal"
	while service.now_min() < minute:
		var issue := service.advance(mini(step_min, minute - service.now_min()))
		if issue != "":
			return issue
	return ""


## The same station buys back the unit immediately, with no intervening event.
func _round_trip(day: int) -> String:
	var ids := registry.ids()
	var board: Dictionary = source.local_view(Industry.ACTOR, merchant).offers
	var item := ""
	for offset in ids.size():
		var candidate := ids[(day - 1 + offset) % ids.size()]
		if board[candidate].available > 0:
			item = candidate
			break
	if item == "":
		return "no_free_stock"
	var before: int = merchant.credits_cr
	for kind in [Market.BUY, Market.SELL]:
		var order := {"id": "%s_%d" % [kind, day], "actor_id": Industry.ACTOR, "type": kind,
				"expected_revision": source.revision(),
				"payload": {"market_id": source.market_id(), "quantity": 1, "commodity_id": item}}
		var receipt := source.submit(Industry.ACTOR, merchant, order, service.now_min())
		if not receipt.accepted:
			return receipt.error_code
	if merchant.credits_cr > before or merchant.cargo[item] != 0:
		return "round_trip_gain"
	return ""


func _dispatch(day: int, lose_first: bool) -> String:
	var id := "leg_%02d" % day
	var order: Dictionary
	if day == 1:
		order = send(id, 16, SECOND)
	elif day % 2 == 0:
		if day >= 4:
			var refill := stores(30, 2)
			refill.id = "refill_%02d" % day
			var receipt := service.submit(OWNER, refill)
			if not receipt.accepted:
				return receipt.error_code
		order = send(id, 18)
	else:
		order = request(Freight.SEND, id, {"destination_id": SOURCE, "commodity_id": FOOD, "quantity": 8,
				"origin_revision": receiver.revision(), "destination_revision": source.revision()})
	var result := service.submit(OWNER, order)
	if not result.accepted:
		return result.error_code
	if (day == 1 and lose_first) or day == CANCEL_DAY:
		var issue := _until(service.now_min() + 120)
		if issue != "":
			return issue
		if day == 1:
			result = service.destroy_convoy(id, service.revision())
		else:
			result = service.submit(OWNER, request(Freight.CANCEL, "cancel_sale", {"shipment_id": id}))
		if not result.accepted:
			return result.error_code
	return ""


func _day(day: int, lose_first: bool) -> String:
	for market: Market in [source, receiver]:
		var plan := market.reserve_day(service.now_min(), market.revision())
		if not plan.accepted:
			return plan.error_code
	var issue := _round_trip(day)
	if issue != "":
		return issue
	# Most arrivals tie with settlement. One load crosses a daily boundary.
	issue = _until(day * DAY - (120 if day == LATE_DAY else 300))
	if issue != "":
		return issue
	issue = _dispatch(day, lose_first)
	if issue != "":
		return issue
	issue = _until(day * DAY)
	if issue != "":
		return issue
	for market: Market in [source, receiver]:
		var settlement := market.settle_day(service.now_min(), market.revision())
		if not settlement.accepted:
			return settlement.error_code
	var report := audit()
	if report.error_code != "":
		return report.error_code
	report.day = day
	report.receiver_price_cr = offer(receiver).price_cr
	report.receiver_available = offer(receiver).available
	report.shipment = service.shipment_view(OWNER, "leg_%02d" % day)
	days.append(report)
	return ""


func audit() -> Dictionary:
	return Audit.close(opening, [source, receiver], fleets(), merchant, service.journal())


func run_month(count := DAYS, lose_first := true) -> String:
	if count < 1 or count > DAYS or step_min < 1:
		return "invalid_duration"
	var issue := _open()
	if issue != "":
		return issue
	for day in range(1, count + 1):
		issue = _day(day, lose_first)
		if issue != "":
			return "day %d / %s" % [day, issue]
	return ""
