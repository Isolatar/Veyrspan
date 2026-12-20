extends "res://tests/core/market_fixture.gd"
## Local industrial site. One batch per facility per day unless constrained.

const ORE := "base:ore"
const METALS := "base:metals"
const FOOD := "base:food"
const GAS := "base:volatiles"
const PARTS := "base:components"
const CHIPS := "base:electronics"
const SUPPLIES := "base:supplies"

var recipes := Market.Registry.new()
var stock := {}
var daily := {"facilities": {}, "demand": {FOOD: 25, FUEL: 7, SUPPLIES: 6, PARTS: 4},
		"deposits": {ORE: 400, GAS: 540}}


func _init() -> void:
	if not registry.load_file(Market.CATALOGUE).is_empty() or not recipes.load_file(Market.Production.CATALOGUE).is_empty():
		return
	for id in registry.ids():
		stock[id] = {"on_hand": 80, "reserved": 2, "target": 78, "legal": true}
	for key in recipes.ids():
		daily.facilities[key.get_slice(":", 1)] = {"recipe_id": key, "capacity": 1, "workers": 4,
				"budget_cr": 50, "suitable": true}


func open_site(cash: int = 50000) -> String:
	return market.open(registry, ID, SITE, stock, cash, 500, 0, daily, recipes)


func revision() -> int:
	return market.local_view(ACTOR, account).revision


func simulate(days: int) -> String:
	var issue := open_site()
	if issue != "":
		return issue
	for day in days:
		var minute := day * Market.Production.DAY
		var plan := market.reserve_day(minute, revision())
		if not plan.accepted:
			return plan.error_code
		if day in [0, 1]:
			var trade_result := trade(Market.BUY if day == 0 else Market.SELL, FUEL, 15 if day == 0 else 3, minute + 60)
			if not trade_result.accepted:
				return trade_result.error_code
		var result := market.settle_day(minute + Market.Production.DAY, revision())
		if not result.accepted:
			return result.error_code
		if not market.reconcile().balanced:
			return "unbalanced"
	return ""
