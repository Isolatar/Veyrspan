extends RefCounted
## Two registered ports, two owner-operated Kestrels and a daily fuel consumer.

const Freight := preload("res://src/sim/freight_service.gd")
const Market := Freight.Market
const World := Freight.World
const FUEL := "base:fuel"
const SUPPLIES := "base:supplies"
const OWNER := "couriers"
const FLEET := "runner"
const SOURCE := "source_port"
const DEST := "receiver_port"
const LOT := "fuel_run"
const DAY := Market.Production.DAY
const LINE := {"on_hand": 82, "reserved": 2, "target": 20, "legal": true}

var world := World.new()
var service := Freight.new(world)
var source := Market.new()
var receiver := Market.new()
var registry := Market.Registry.new()
var recipes := Market.Registry.new()
var stock := {}
var local := {}
var daily := {"facilities": {"fields": {"recipe_id": "base:farm", "capacity": 1,
		"workers": 3, "budget_cr": 24, "suitable": true}}, "deposits": {}, "demand": {FUEL: 10, "base:food": 24}}


func _init() -> void:
	registry.load_file(Market.CATALOGUE)
	recipes.load_file(Market.Production.CATALOGUE)
	for key in registry.ids():
		stock[key] = LINE.duplicate()
		local[key] = LINE.duplicate()
	local[FUEL].on_hand = 12
	world.create_organisation(OWNER)
	world.create_organisation("stations")
	world.create_territory("stations", "region")
	for port in [SOURCE, DEST]:
		world.create_holding("region", "stations", "stations", port)
	for id in [FLEET, "second"]:
		world.create_fleet(OWNER, OWNER, id)
		world.create_ship(OWNER, id + "_ship")
		world.assign_ship(id + "_ship", id)
	world.create_fleet("stations", "stations", "interceptor")
	world.assign_ship(world.create_ship("stations", "raider"), "interceptor")
	world.finish_setup()


func start(fuel: int = 60, supplies: int = 4, buyer_cr: int = 50000, distance: int = 12000,
		credits: int = 8000) -> bool:
	return (source.open(registry, "source", SOURCE, stock, 50000, 500, 0) == ""
			and receiver.open(registry, "receiver", DEST, local, buyer_cr, 500, 0, daily, recipes) == ""
			and service.register_site(source, Vector2i.ZERO)
			and service.register_site(receiver, Vector2i(distance, 0))
			and service.register_courier(FLEET, SOURCE, credits, fuel, supplies)
			and service.register_courier("second", SOURCE, 8000, 60, 4))


func request(kind: String, id: String, fields: Dictionary) -> Dictionary:
	return {"id": id, "actor_id": OWNER, "type": kind, "expected_revision": service.revision(),
			"payload": fields.merged({"fleet_id": FLEET, "expected_min": service.now_min()})}


func send(id: String = LOT, quantity: int = 15, fleet: String = FLEET) -> Dictionary:
	return request(Freight.SEND, id, {"fleet_id": fleet, "destination_id": DEST,
			"commodity_id": FUEL, "quantity": quantity, "origin_revision": source.revision(),
			"destination_revision": receiver.revision()})


func cancel() -> Dictionary:
	return request(Freight.CANCEL, "recall", {"shipment_id": LOT})


func stores(fuel: int, supplies: int, budget: int = 5000) -> Dictionary:
	var market := source if carrier().site_id == SOURCE else receiver
	return request(Freight.RESUPPLY, "service", {"fuel": fuel, "supplies": supplies, "budget_cr": budget, "floor_cr": 0,
			"market_revision": market.revision()})


func carrier() -> Dictionary:
	return service.fleet_view(OWNER, FLEET)


func offer(market: Market) -> Dictionary:
	return market.local_view(OWNER, {"owner_id": OWNER, "site_id": market.site_id()}).offers[FUEL]


func simulate(outcome: String) -> bool:
	if not start() or not receiver.reserve_day(0, 0).accepted or service.advance(720) != "":
		return false
	if not service.submit(OWNER, send()).accepted or service.advance(360) != "":
		return false
	if outcome == "cancelled" and not service.submit(OWNER, cancel()).accepted:
		return false
	if outcome == "destroyed" and not service.destroy_convoy(LOT, service.revision()).accepted:
		return false
	return (service.advance(360) == "" and receiver.settle_day(DAY, receiver.revision()).accepted
			and source.reconcile().balanced and receiver.reconcile().balanced
			and service.shipment_view(OWNER, LOT).status == outcome)
