extends RefCounted

const Demo := preload("res://src/app/faction_example.gd")
const Scenario := Demo.Scenario
const Planner := Scenario.Planner
const Projects := Scenario.Projects
const ACTOR := "consortium"
const HOME := "alliance"
const FEES := {"consortium": 250, "directorate": 375, "alliance": 600}
const CASH := {"consortium": 2479, "directorate": 2277, "alliance": 1820}


static func run(check: Callable) -> void:
	var first := example(check)
	var replay := Scenario.new()
	replay.start()
	replay.depart()
	replay.advance(300)
	check.call(Demo.report(replay) == first, "Uninterrupted and split passage produce identical results")
	_competition(check)
	_projects(check)
	_loss(check)


static func example(check: Callable) -> Dictionary:
	var s := Scenario.new()
	check.call(s.start() == "", "Start two markets, three funded majors and the hostile minor")
	var opening := Demo.balances(s)
	var entities := s.world.entity_count()
	check.call(opening.credits_cr == 129200 and s.book.account("raiders").available_cr == 5000,
			"Count finite allocations including hostile funds")
	check.call(s.book.offers().size() == 2 and s.book.account(HOME).escrow_cr == 625,
			"Two real deficits backed by the sponsor")
	check.call(s.depart() == "" and s.actions.size() == 6, "Three purchases and three competing departures")
	check.call(s.depart() == "unavailable" and s.book.offers().is_empty(), "No second dispatch")
	check.call(s.actions[3].actor == ACTOR and s.actions[3].id == "contract_1"
			and s.actions[4].kind == Planner.PATROL and s.actions[5].actor == "directorate",
			"Commercial priority wins electronics, patrol joins, rival replans for fuel")
	check.call(s.world.entity_count() == entities and s.world.fleet_members("home_guard") == ["shield"],
			"Reinforce with a pre-existing hull")
	check.call(Demo.balances(s) == opening, "No funds, stores or people created by commitments")
	for actor: String in Scenario.MAJORS:
		var fleet := s.freight.fleet_view(actor, Scenario.FLEETS[actor])
		check.call(fleet.active_id != "" and fleet.credits_cr >= 1000 and fleet.fuel == 20 and fleet.supplies == 25,
				actor + " buys up to target and protects operating reserve")
		check.call(s.dispatcher.decide(Scenario.policy(actor), s.bulletin()).is_empty(),
				actor + " honours the active passage")
		check.call(s.book.commissions(actor) == {"available_cr": 0, "pending_cr": FEES[actor]},
				actor + " cannot spend the promised fee")
	s.world.set_paused(true)
	check.call(s.advance(1) == "clock_busy" and s.freight.now_min() == 0, "Both clocks wait together")
	s.world.set_paused(false)
	check.call(s.advance(299) == "" and s.port.snapshot().stock["base:fuel"].on_hand == 7,
			"No remote delivery one minute early")
	check.call(Demo.balances(s) == opening, "In-flight totals include real cargo and burnt fuel")
	check.call(s.advance(1) == "" and s.world.now_min() == 300, "Resolve the arrival boundary")
	for actor: String in Scenario.MAJORS:
		var fleet := s.freight.fleet_view(actor, Scenario.FLEETS[actor])
		check.call(fleet.site_id == Scenario.TO and fleet.fuel_burned == 15 and fleet.fuel == 5
				and fleet.supply_debt_min == 300, actor + " used its own tank and supply time")
		check.call(fleet.credits_cr == CASH[actor] and s.book.commissions(actor) == {
				"available_cr": FEES[actor], "pending_cr": 0}, actor + " receives verified proceeds once")
	check.call(s.port.shortages().is_empty() and s.port.snapshot().inbound.is_empty(),
			"Both shortages physically cleared")
	check.call(s.origin.reconcile().balanced and s.port.reconcile().balanced, "Both market ledgers agree")
	check.call(Demo.balances(s) == opening and s.world.entity_count() == entities, "Conserve every tracked balance")
	var report := Demo.report(s)
	check.call(s.advance(0) == "" and Demo.report(s) == report, "Repeated settlement cannot create a fee")
	check.call(s.book.offers().is_empty() and s.book.account(ACTOR).escrow_cr == 0
			and s.book.account(HOME).escrow_cr == 0, "No duplicate needs or lingering reservations")
	return report


static func _competition(check: Callable) -> void:
	var s := Scenario.new()
	s.start()
	var policy := Scenario.policy(ACTOR)
	var cheap := policy.duplicate()
	cheap.store_budget_cr = 179
	check.call(s.dispatcher.commit(cheap, s.bulletin()).is_empty() and s.freight.revision() == 0,
			"Do not overrun a store allowance")
	cheap = policy.duplicate()
	cheap.fleet_id = "relay"
	check.call(s.dispatcher.decide(cheap, s.bulletin()).is_empty(), "No decisions for another fleet")
	for actor in Scenario.MAJORS:
		s.dispatcher.commit(Scenario.policy(actor), s.bulletin())
	var rival := Scenario.policy("directorate")
	check.call(s.dispatcher.decide(policy, {}).is_empty(), "Unknown route is not actionable")
	var chart := s.bulletin()
	chart[Scenario.TO].expires_min = 0
	check.call(s.dispatcher.decide(policy, chart).is_empty(), "Expire observations")
	chart = s.bulletin()
	chart[Scenario.TO].risk_cr = 5000
	check.call(s.dispatcher.decide(policy, chart).is_empty(), "Risk can outweigh a funded contract")
	cheap = policy.duplicate()
	cheap.floor_cr = 1700
	check.call(s.dispatcher.decide(cheap, s.bulletin()).is_empty(), "Never depend on a future fee to buy cargo")
	var before := [s.book.journal(), s.freight.journal(), s.origin.snapshot(), s.port.snapshot()]
	var a := s.dispatcher.decide(policy, s.bulletin())
	var b := s.dispatcher.decide(rival, s.bulletin())
	check.call(a.id == b.id and a.net_cr == b.net_cr and a.score > b.score,
			"Competing actors see the same opportunity with distinct priorities")
	check.call(before == [s.book.journal(), s.freight.journal(), s.origin.snapshot(), s.port.snapshot()],
			"Planning does not touch escrow, stock, transport or bids")
	var wrong: Dictionary = a.shipment.duplicate(true)
	wrong.payload.quantity -= 1
	check.call(s.book.take_delivery(ACTOR, a.order, wrong).error_code == "wrong_shipment",
			"Cannot bind an unrelated shipment")
	wrong = a.shipment.duplicate(true)
	wrong.payload.origin_revision -= 1
	check.call(s.book.take_delivery(ACTOR, a.order, wrong).error_code == "stale_market",
			"Expired purchase rejected before assignment")
	check.call(before == [s.book.journal(), s.freight.journal(), s.origin.snapshot(), s.port.snapshot()],
			"Failed claims leave both offers and all balances untouched")
	check.call(s.book.take_delivery(ACTOR, a.order, a.shipment).accepted, "First rival can actually commit")
	check.call(not s.book.take_delivery("directorate", b.order, b.shipment).accepted
			and s.freight.fleet_view("directorate", "relay").credits_cr == 1820,
			"Stale competitor cannot also load the cargo")
	s.book.sync()
	check.call(s.dispatcher.decide(rival, s.bulletin()).id == "contract_2", "Replan against remaining offers")
	var tie := {"kind": Planner.TRADE, "spend_cr": 5, "benefit_cr": 10, "risk_cr": 1}
	var x := tie.merged({"id": "a"})
	var y := tie.merged({"id": "b"})
	check.call(Planner.choose(policy.doctrine, 20, 0, [y, x]).id == "a"
			and Planner.choose(policy.doctrine, 20, 0, [x, y]).id == "a", "Stable ties across orderings")
	var trade := Scenario.new()
	trade.start()
	var owner := Scenario.policy(HOME)
	trade.dispatcher.commit(owner, trade.bulletin())
	chart = trade.bulletin()
	chart[Scenario.TO].lots = {"base:electronics": 10}
	var result := trade.dispatcher.commit(owner, chart)
	check.call(result.error_code == "" and not result.decision.has("order"), "Trade without a commission")
	trade.freight.advance(300)
	trade.assess()
	check.call(trade.freight.fleet_view(HOME, "watch").credits_cr == 2479
			and trade.book.commissions(HOME).available_cr == 0 and trade.book.account(HOME).escrow_cr == 375,
			"Independent trade clears the need and refunds the unused fee")


static func _projects(check: Callable) -> void:
	var s := Scenario.new()
	s.start()
	var p := s.projects
	check.call(p.view(ACTOR).is_empty() and p.allocate(ACTOR, Scenario.PRIORITIES, 0) == "unauthorised",
			"Private depot, no unauthorised allocation")
	var before := p.view(HOME)
	var build := {Planner.BUILD: 15000}
	var settle := {Planner.SETTLE: 12000}
	check.call(p.allocate(HOME, build, 0) == "" and p.view(HOME).available.credits_cr == 8000,
			"Reserve the Kestrel recipe and yard fee")
	check.call(p.allocate(HOME, settle, 0) == "stale_revision" and p.decide(HOME, build).is_empty(),
			"Reject stale allocations and a second use of the light yard")
	check.call(p.release(ACTOR, Planner.BUILD, 1) == "unauthorised"
			and p.release(HOME, Planner.BUILD, 1) == "", "Only the owner may release")
	check.call(p.view(HOME).available == before.available and p.release(HOME, Planner.BUILD, 2) == "not_reserved",
			"Releasing returns exactly the original stores once")
	check.call(p.decide(HOME, build).is_empty(), "Cooldown prevents immediate rebooking")
	s.world.advance_time(1440)
	check.call(not p.decide(HOME, build).is_empty() and p.decide(HOME, settle).is_empty(),
			"Cooldown ends but the site survey expires")
	var other := Scenario.new()
	other.start()
	var assets := Scenario.DEPOT.duplicate(true)
	assets.blueprints = []
	assets.survey.secured = false
	assets.reserve_site = "elsewhere"
	var blocked := Projects.new(other.world, HOME, Scenario.FROM, "base:alliance", Scenario.CAPITAL, 0, assets)
	check.call(blocked.decide(HOME, Scenario.PRIORITIES).is_empty(), "No blueprint, secure site or local reserve")
	var scarce := Scenario.CAPITAL.duplicate()
	scarce.colonists -= 1
	scarce["base:components"] -= 11
	blocked = Projects.new(other.world, HOME, Scenario.FROM, "base:alliance", scarce, 0, Scenario.DEPOT)
	check.call(blocked.decide(HOME, build).is_empty() and blocked.decide(HOME, settle).is_empty(),
			"Missing components or settlers prevent plans")
	assets = Scenario.DEPOT.duplicate(true)
	assets.survey.system_id = "vs_01"
	blocked = Projects.new(other.world, HOME, Scenario.FROM, "base:alliance", Scenario.CAPITAL, 0, assets)
	check.call(not blocked.decide(HOME, settle).is_empty() and blocked.allocate(HOME, settle, 0) == "site_unavailable"
			and blocked.view(HOME).available == Scenario.CAPITAL, "Recheck stale site rights only on commitment")
	blocked = Projects.new(other.world, HOME, Scenario.FROM, "base:alliance", Scenario.CAPITAL, 9000, assets)
	check.call(blocked.decide(HOME, build).is_empty(), "Preserve the depot cash floor")
	check.call(other.depart() == "", "Run the competing priorities")
	var depot := other.projects.view(HOME)
	check.call(depot.held.size() == 2 and depot.held.construct.reserved.yard_days == 20
			and depot.held.settle.reserved.colonists == 50 and depot.available.credits_cr == 2000,
			"Plans hold finite labour, berth space and funds")
	check.call(other.world.entity("vs_07").sovereign_id == "" and other.world.entity("drift_prime").is_empty(),
			"No colony or sovereignty created by a reservation")


static func _loss(check: Callable) -> void:
	var s := Scenario.new()
	s.start()
	s.depart()
	var id := str(s.freight.fleet_view(ACTOR, "swift").active_id)
	check.call(s.freight.destroy_convoy(id, s.freight.revision()).accepted, "Lose the contracted shipment")
	s.advance(300)
	check.call(s.book.commissions(ACTOR).available_cr == 0 and s.book.commissions(HOME).available_cr == 0,
			"No payout for lost cargo or failed protection")
	check.call(s.book.commissions("directorate").available_cr == 375 and s.port.shortages().size() == 1,
			"The other shipment settles independently")
	check.call(s.freight.fleet_view(ACTOR, "swift").destroyed and s.port.snapshot().stock["base:electronics"].on_hand == 12,
			"No replacement hull or recreated lost cargo")
