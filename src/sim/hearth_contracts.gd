extends RefCounted
## Opening exercise with isolated ships, market accounts and commissioning funds.
## The captain can take one outbound job. Closing discards only this exercise.

const Starter := preload("res://src/sim/starter_scenario.gd")
const Service := preload("res://src/sim/contract_service.gd")
const Needs := preload("res://src/sim/contract_needs.gd")
const Freight := Service.Freight
const Market := Service.Market
const World := Service.World
const ACTOR := "player"
const FLEET := "player_fleet"
const FROM := "hearth_port"
const TO := "orchard_port"
const CONVOY := "orchard_convoy"
const DELIVERY := "base:deliver_shortage"
const ESCORT := "base:escort_convoy"
const LOT := "base:fuel"
const SPONSOR := "alliance"
const SHIPPER := "consortium"

var world := World.new()
var freight := Freight.new(world)
var book := Service.new(world, freight)
var source := Market.new()
var destination := Market.new()
var selected := ""
var _serial := 0
var _opening := {}


func start() -> String:
	if not _opening.is_empty():
		return "already_started"
	var setup := Starter.load_fixture()
	if setup.error_code != "":
		return setup.error_code
	var galaxy: Dictionary = setup.world.galaxy()
	var player: Dictionary = galaxy.player
	if (player.id != ACTOR or player.fleet_id != FLEET or player.station_id != FROM
			or setup.neighbour.station_id != TO or setup.neighbour.system_id != "vs_06"):
		return "invalid_ports"
	_opening = player
	var points := {}
	for system in galaxy.systems:
		points[system.id] = Vector2i(system.x_ly, system.y_ly) * World.Travel.MLY_PER_LY
	var goods := Market.Registry.new()
	var templates := Market.Registry.new()
	if not goods.load_file(Market.CATALOGUE).is_empty() or not templates.load_file(Service.CATALOGUE).is_empty():
		return "invalid_content"
	world.create_character(ACTOR)
	world.create_organisation(SPONSOR)
	world.create_organisation(SHIPPER)
	world.create_territory(SPONSOR, "vs_01")
	world.create_territory(SPONSOR, "vs_06")
	world.create_holding("vs_01", SPONSOR, SPONSOR, FROM)
	world.create_holding("vs_06", SPONSOR, SPONSOR, TO)
	world.create_fleet(ACTOR, ACTOR, FLEET)
	world.create_fleet(SHIPPER, SHIPPER, "courier")
	world.assign_ship(world.create_ship(ACTOR, player.ship_id), FLEET)
	world.assign_ship(world.create_ship(SHIPPER, "merchant_ship"), "courier")
	if not _prepare_ships() or not world.finish_setup():
		return "invalid_world"
	var stock := {}
	for key in [LOT, "base:electronics"]:
		stock[key] = {"on_hand": 80, "target": 20, "reserved": 0, "legal": true}
	if source.open(goods, "hearth", FROM, stock, 50000, 500, 0) != "":
		return "invalid_origin"
	stock[LOT].on_hand = 10
	if destination.open(goods, "orchard", TO, stock, 50000, 500, 0) != "":
		return "invalid_destination"
	if (not freight.register_site(source, points.vs_01) or not freight.register_site(destination, points.vs_06)
			or not freight.register_courier(FLEET, FROM, player.credits_cr, player.fuel, player.supplies)
			or not freight.register_courier("courier", FROM, 8000, 60, 25)):
		return "invalid_courier"
	var issue := book.configure(templates, {SPONSOR: 1000, SHIPPER: 1000})
	if issue != "":
		return issue
	issue = _send(SHIPPER, "courier", CONVOY, "base:electronics", 10)
	return assess() if issue == "" else issue


func _prepare_ships() -> bool:
	return true


func _send(actor: String, fleet: String, id: String, item: String, quantity: int) -> String:
	var order := {"type": Freight.SEND, "id": id, "actor_id": actor, "expected_revision": freight.revision(),
			"payload": {"fleet_id": fleet, "expected_min": freight.now_min(), "destination_id": TO,
			"commodity_id": item, "quantity": quantity, "origin_revision": source.revision(),
			"destination_revision": destination.revision()}}
	return freight.submit(actor, order).error_code


func assess() -> String:
	book.sync()
	var needs := Needs.new()
	needs.markets(freight)
	needs.escort(freight, SHIPPER, CONVOY, true)
	return book.assess(needs.rows, freight.now_min(), book.revision())


func view() -> Dictionary:
	var ship := freight.fleet_view(ACTOR, FLEET)
	var wallet := book.commissions(ACTOR)
	var state := {"offers": book.offers(), "contract": book.contract(ACTOR, selected),
			"minute": freight.now_min(), "site_id": ship.site_id, "in_transit": ship.active_id != "",
			"supplies": ship.supplies, "credits_cr": ship.credits_cr, "fuel": ship.fuel, "fee_cr": wallet.available_cr,
			"cargo": ship.cargo.get(LOT, 0), "pending_cr": wallet.pending_cr}
	if ship.site_id == FROM:
		var terms: Dictionary = state.contract
		for offer in state.offers:
			if offer.template_id == DELIVERY:
				terms = offer
		if terms.get("template_id") == DELIVERY:
			var quote := source.quote(ACTOR, ship.duplicate(true), Market.BUY, {"market_id": source.market_id(),
					"commodity_id": terms.subject_id, "quantity": terms.quantity})
			state.purchase_cr = quote.get("total_cr", 0)
	state.make_read_only()
	return state


func _order(kind: String, payload: Dictionary) -> String:
	_serial += 1
	payload.expected_min = freight.now_min()
	return book.submit(ACTOR, {"type": kind, "id": "request_%d" % _serial, "actor_id": ACTOR,
			"expected_revision": book.revision(), "payload": payload}).error_code


func accept(id: String) -> String:
	if selected != "":
		return "already_assigned"
	var issue := _order(Service.ACCEPT, {"contract_id": id, "fleet_id": FLEET})
	if issue == "":
		selected = id
	return issue


func abandon() -> String:
	return _order(Service.ABANDON, {"contract_id": selected})


func dispatch() -> String:
	var offer := book.contract(ACTOR, selected)
	if offer.get("state") != "accepted" or offer.template_id != DELIVERY:
		return "not_assigned"
	var issue := _send(ACTOR, FLEET, "fuel_delivery", offer.subject_id, offer.quantity)
	if issue == "":
		book.sync()
	return issue


func advance() -> String:
	if not view().in_transit:
		return "not_in_transit"
	var issue := freight.advance(150)
	return assess() if issue == "" else issue
