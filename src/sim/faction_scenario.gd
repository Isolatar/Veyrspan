extends RefCounted
## One planning period. Two independent hauliers see the same shortages.
## The largest score acts first, then remaining actors get fresh quotes.

const Dispatch := preload("res://src/sim/faction_dispatch.gd")
const Projects := preload("res://src/sim/faction_projects.gd")
const Needs := preload("res://src/sim/contract_needs.gd")
const Planner := Dispatch.Planner
const Market := Dispatch.Market
const World := Needs.World
const FROM := "hearth_port"
const TO := "orchard_port"
const MAJORS := ["consortium", "directorate", "alliance"]
const FLEETS := {"consortium": "swift", "directorate": "relay", "alliance": "watch"}
const CAPITAL := {"credits_cr": 16000, "base:metals": 180, "base:components": 100,
		"base:electronics": 20, "yard_days": 20, "colonists": 50, "base:supplies": 50,
		"infrastructure_kits": 1, "transport_berths": 50, "crew": 40, "base:fuel": 30}
const DEPOT := {"light_yard": true, "blueprints": [Projects.KESTREL], "reserve_id": "shield",
		"garrison_id": "home_guard", "reserve_site": FROM, "garrison_site": FROM,
		"survey": {"site_id": "drift_prime", "system_id": "vs_07", "suitable": true,
				"reachable": true, "secured": true, "unclaimed": true, "expires_min": 1440}}
const PRIORITIES := {Planner.BUILD: 15000, Planner.SETTLE: 12000, Planner.REINFORCE: 11000}

var world := World.new()
var freight := Needs.Freight.new(world)
var book := Dispatch.Service.new(world, freight)
var origin := Market.new()
var port := Market.new()
var dispatcher := Dispatch.new(freight, book, {FROM: origin, TO: port})
var projects: Projects
var actions := []
var _convoys := {}
var _departed := false


func start() -> String:
	if projects != null:
		return "already_started"
	var goods := Market.Registry.new()
	var templates := Market.Registry.new()
	if (not goods.load_file(Market.CATALOGUE).is_empty()
			or not templates.load_file(Dispatch.Service.CATALOGUE).is_empty()):
		return "invalid_content"
	for actor: String in MAJORS:
		world.create_organisation(actor)
		var fleet: String = FLEETS[actor]
		world.create_fleet(actor, actor, fleet)
		world.assign_ship(world.create_ship(actor, "ship_" + fleet), fleet)
	world.create_organisation("raiders")
	world.create_territory("alliance", "vs_01")
	world.create_territory("alliance", "vs_06")
	world.create_territory("", "vs_07")
	world.create_holding("vs_01", "alliance", "alliance", FROM)
	world.create_holding("vs_06", "alliance", "alliance", TO)
	world.create_fleet("alliance", "alliance", "home_guard")
	world.create_ship("alliance", "shield")
	if not world.finish_setup():
		return "invalid_world"
	var stock := {}
	for key in [Dispatch.FUEL, Dispatch.SUPPLIES, "base:electronics"]:
		stock[key] = {"on_hand": 120, "target": 20, "reserved": 2, "legal": true}
	if origin.open(goods, "hearth", FROM, stock, 50000, 500, 0) != "":
		return "invalid_origin"
	stock[Dispatch.FUEL].on_hand = 7
	stock["base:electronics"].on_hand = 12
	if port.open(goods, "orchard", TO, stock, 50000, 500, 0) != "":
		return "invalid_port"
	if not freight.register_site(origin, Vector2i.ZERO) or not freight.register_site(port, Vector2i(3000, 4000)):
		return "invalid_route"
	for fleet: String in FLEETS.values():
		if not freight.register_courier(fleet, FROM, 2000, 10, 23):
			return "invalid_courier"
	if book.configure(templates, {"alliance": 1000, "consortium": 600, "directorate": 600, "raiders": 5000}) != "":
		return "invalid_funding"
	projects = Projects.new(world, "alliance", FROM, "base:alliance", CAPITAL, 2000, DEPOT)
	return assess()


func assess() -> String:
	book.sync()
	var needs := Needs.new()
	needs.markets(freight)
	for id in _convoys:
		needs.escort(freight, _convoys[id], id, true)
	return book.assess(needs.rows, freight.now_min(), book.revision())


static func policy(actor: String) -> Dictionary:
	return {"actor_id": actor, "fleet_id": FLEETS[actor], "doctrine": "base:" + actor,
			"floor_cr": 1000, "store_budget_cr": 250, "fuel": 20, "supplies": 25}


func bulletin() -> Dictionary:
	return {TO: {"from_id": FROM, "risk_cr": 25, "expires_min": 60, "minutes": 300,
			"fuel_micro": 15 * World.Travel.UNIT, "convoys": _convoys.keys()}}


func _act(actor: String) -> String:
	var result := dispatcher.commit(policy(actor), bulletin())
	if result.is_empty():
		return "no_order"
	if result.error_code != "":
		return result.error_code
	var decision: Dictionary = result.decision
	actions.append({"actor": actor, "kind": decision.kind, "id": decision.id, "spend_cr": decision.spend_cr,
			"score": decision.get("score", 0), "net_cr": decision.get("net_cr", 0),
			"travel_cr": decision.get("travel_cr", 0), "risk_cr": decision.get("risk_cr", 0)})
	if decision.kind == Planner.TRADE and decision.shipment.payload.commodity_id == "base:electronics":
		# Public exposure notice for high-value freight on this route.
		_convoys[decision.shipment.id] = actor
	return assess()


func depart() -> String:
	if _departed or projects == null or freight.now_min() != 0:
		return "unavailable"
	_departed = true
	# One procurement and one passage per fleet. Stable tie break even if
	# the registration order changes between runs.
	var actors := MAJORS.duplicate()
	actors.sort()
	for actor: String in actors:
		var choice := dispatcher.decide(policy(actor), bulletin())
		if choice.get("kind") == Planner.PROCURE:
			var issue := _act(actor)
			if issue != "":
				return issue
	while not actors.is_empty():
		var winner := ""
		var highest := 0
		for actor: String in actors:
			var choice := dispatcher.decide(policy(actor), bulletin())
			if choice.get("score", 0) > highest:
				winner = actor
				highest = choice.score
		if winner == "":
			break
		var issue := _act(winner)
		if issue != "":
			return issue
		actors.erase(winner)
	while not projects.decide("alliance", PRIORITIES).is_empty():
		var issue := projects.allocate("alliance", PRIORITIES, projects.view("alliance").revision)
		if issue != "":
			return issue
	book.sync()
	return ""


func advance(minutes: int) -> String:
	if not _departed or minutes < 0 or minutes > 300 - freight.now_min():
		return "outside_period"
	if world.is_paused() or world.now_min() != freight.now_min():
		return "clock_busy"
	var issue := freight.advance(minutes)
	if issue != "":
		return issue
	world.advance_time(minutes)
	return assess()
