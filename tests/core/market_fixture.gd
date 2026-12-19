extends RefCounted
## One isolated station and a funded local trader. No voyage state is used.

const Market := preload("res://src/core/commodity_market.gd")
const FUEL := "base:fuel"
const ACTOR := "merchant"
const SITE := "test_port"
const ID := "test_market"
const ACCOUNT := {"owner_id": ACTOR, "site_id": SITE, "capacity": 80, "credits_cr": 8000, "cargo": {}}
const LINE := {"on_hand": 22, "target": 20, "reserved": 2, "legal": true}

var registry := Market.Registry.new()
var market := Market.new()
var account := ACCOUNT.duplicate(true)


func start(tariff_bps: int = 500, funds: int = 50000, stock: Dictionary = {}) -> String:
	if not registry.load_file(Market.CATALOGUE).is_empty():
		return "invalid_catalogue"
	if stock.is_empty():
		for id in registry.ids():
			stock[id] = LINE.duplicate()
	return market.open(registry, ID, SITE, stock, funds, tariff_bps, 0)


func request(kind: String, key: String, units: int) -> Dictionary:
	var revision: int = market.local_view(ACTOR, account).revision
	return {"id": "trade_%d" % revision, "actor_id": ACTOR, "type": kind, "expected_revision": revision,
			"payload": {"market_id": ID, "commodity_id": key, "quantity": units}}


func trade(kind: String, key: String, units: int, minute: int = 0) -> Dictionary:
	return market.submit(ACTOR, account, request(kind, key, units), minute)


func offer(key: String) -> Dictionary:
	return market.local_view(ACTOR, account).offers[key]
