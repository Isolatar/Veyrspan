extends RefCounted

const Book := preload("res://src/core/contract_book.gd")
const Needs := preload("res://src/sim/contract_needs.gd")
const Route := preload("res://tests/sim/freight_fixture.gd")
const Salvage := preload("res://tests/core/test_salvage.gd")
const PORTS := "stations"
const DELIVERY := "base:deliver_shortage"


static func run(check: Callable) -> void:
	_catalogue(check)
	var example := convoy(check)
	check.call(not example.is_empty(), "Reproduce the lost convoy scenario")
	_targets(check)
	_budget(check)
	_boundaries(check)
	_rejections(check)


static func _book(budgets: Dictionary) -> Book:
	var registry := Book.Registry.new()
	var book := Book.new()
	if not registry.load_file(Book.CATALOGUE).is_empty() or book.configure(registry, budgets) != "":
		return null
	return book


static func _catalogue(check: Callable) -> void:
	var registry := Book.Registry.new()
	check.call(registry.load_file(Book.CATALOGUE).is_empty() and registry.ids().size() == 5, "Five contract templates")
	var original := registry.definition(DELIVERY)
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(Book.CATALOGUE))
	for edit in [{"fee_cr": 0}, {"fee_cr": 1.2}, {"duration_min": -1}, {"duration_min": 525601},
			{"objective": "paid"}, {"id": "base:unknown"}, {"script": "pay"}]:
		var changed := rows.duplicate(true)
		changed[0].merge(edit, true)
		check.call(not registry.load_json(JSON.stringify(changed)).is_empty()
				and registry.definition(DELIVERY) == original, "Reject invalid template " + str(edit))
	var book := Book.new()
	for amount in [-1, 1.5, Book.Market.MAX_CR + 1]:
		check.call(book.configure(registry, {PORTS: amount}) == "invalid_budget", "Bound sponsor account")
	rows.pop_back()
	check.call(registry.load_json(JSON.stringify(rows)).is_empty()
			and book.configure(registry, {PORTS: 500}) == "missing_template", "No incomplete commissioning catalogue")


static func _markets(book: Book, route: Route) -> bool:
	var needs := Needs.new()
	needs.markets(route.service)
	return book.assess(needs.rows, route.service.now_min(), book.revision()) == ""


## The receiver starts at target. A lost shipment leaves the day's demand
## uncovered. A separate courier can resolve it before anyone claims the job.
static func convoy(check: Callable) -> Dictionary:
	var control := Route.new()
	var loss := Route.new()
	for route: Route in [control, loss]:
		route.local[Route.FUEL].on_hand = 22
		if not route.simulate("delivered" if route == control else "destroyed"):
			return {}
	var baseline := control.offer(control.receiver)
	var shortage := loss.offer(loss.receiver)
	var book := _book({PORTS: 1000})
	if book == null:
		return {}
	check.call(_markets(book, control) and book.needs().is_empty() and book.offers().is_empty()
			and baseline.available == 25, "An intact shipment covers demand without a commission")
	check.call(shortage.available == 10 and shortage.price_cr > baseline.price_cr
			and loss.receiver.reconcile().stock[Route.FUEL].imports == 0, "Loss raises price without phantom imports")
	if not _markets(book, loss) or book.offers().size() != 1:
		return {}
	var terms: Dictionary = book.offers()[0]
	check.call(terms.template_id == DELIVERY and terms.sponsor_id == PORTS and terms.target_id == Route.DEST
			and terms.subject_id == Route.FUEL and terms.quantity == 10 and terms.deadline_min == 4320,
			"Fund the actual shortage at the receiving holding")
	check.call(book.account(PORTS) == {"available_cr": 750, "escrow_cr": 250} and terms.escrow_cr == 250
			and terms.fee_cr == 25, "Separate sponsor fees from the goods bid")
	var revision := book.revision()
	check.call(_markets(book, loss) and book.revision() == revision and book.journal().size() == 1,
			"Repeated assessment holds the fee once")
	if not loss.receiver.reserve_day(Route.DAY, loss.receiver.revision()).accepted:
		return {}
	if not loss.service.submit(Route.OWNER, loss.send("relief", 10, "second")).accepted:
		return {}
	check.call(_markets(book, loss) and book.offers() == [terms], "Goods en route cannot resolve physical scarcity")
	var covered := _book({PORTS: 1000})
	check.call(_markets(covered, loss) and covered.offers().is_empty(), "No new job for an existing inbound order")
	if loss.service.advance(720) != "" or not _markets(book, loss):
		return {}
	var restored := loss.offer(loss.receiver)
	check.call(restored.available == 20 and loss.receiver.reconcile().balanced and loss.source.reconcile().balanced,
			"Physical arrival restores the target and balances both markets")
	check.call(book.needs().is_empty() and book.offers().is_empty() and book.journal().back().reason == "need_resolved"
			and book.account(PORTS) == {"available_cr": 1000, "escrow_cr": 0}, "Release all unused escrow to the sponsor")
	check.call(_markets(book, loss) and book.journal().size() == 2 and book.journal()[1].escrow_delta_cr == -250
			and terms.escrow_cr == 250, "No duplicate refund or mutation of the original offer")
	return {"intact": baseline, "lost": shortage, "restored": restored, "offer": terms, "journal": book.journal()}


static func _targets(check: Callable) -> void:
	var route := Route.new()
	var book := _book({Route.OWNER: 2200, "player": 800})
	check.call(route.start() and route.service.submit(Route.OWNER, route.send()).accepted, "Register an actual convoy")
	var yard: Salvage.World = Salvage.Scenario.create().world
	var sites := {"echo": {"surveyed": false, "of_interest": true, "private_contents": "hidden"}}
	var needs := Needs.new()
	needs.escort(route.service, Route.OWNER, "absent", true)
	needs.escort(route.service, Route.OWNER, Route.LOT, false)
	needs.hunt(route.world, Route.OWNER, Route.FLEET, true)
	needs.hunt(route.world, Route.OWNER, "interceptor", false)
	needs.hunt(route.world, Route.OWNER, "absent", true)
	needs.survey(Route.OWNER, sites, "absent")
	needs.wreck(yard, "player", "haven_01", "absent")
	check.call(needs.rows.is_empty(), "No fabricated, friendly, unknown or unthreatened objectives")
	needs.escort(route.service, Route.OWNER, Route.LOT, true)
	needs.hunt(route.world, Route.OWNER, "interceptor", true)
	needs.survey(Route.OWNER, sites, "echo")
	needs.wreck(yard, "player", "haven_01", "reactor")
	check.call(book.assess(needs.rows, 0, 0) == "" and book.offers().size() == 4, "Fund all four non-delivery types")
	var offers := {}
	for terms in book.offers():
		offers[terms.template_id] = terms
	check.call(offers["base:escort_convoy"].deadline_min == 720
			and offers["base:escort_convoy"].subject_id == Route.DEST, "Escort cannot outlive the shipment")
	check.call(offers["base:hunt_raider"].target_id == "interceptor"
			and offers["base:recover_wreck"].subject_id == "base:reactor_standard", "Use existing fleet and component")
	check.call(not JSON.stringify(offers).contains("hidden") and book.offers().is_read_only()
			and book.offers()[0].is_read_only() and book.account("player").is_read_only()
			and book.account("other").is_empty(), "Publish only detached offer terms")
	check.call(book.account("player").escrow_cr == 800 and book.account(Route.OWNER).escrow_cr == 2200,
			"Separate sponsor balances")
	check.call(route.service.destroy_convoy(Route.LOT, route.service.revision()).accepted
			and Salvage.Fleet._order(yard, Salvage.S.STRIP, Salvage.PARTS.duplicate(true)), "Remove the convoy and wreck")
	sites.echo.surveyed = true
	var next := Needs.new()
	next.escort(route.service, Route.OWNER, Route.LOT, true)
	next.wreck(yard, "player", "haven_01", "reactor")
	next.survey(Route.OWNER, sites, "echo")
	next.hunt(route.world, Route.OWNER, "interceptor", false)
	check.call(next.rows.is_empty() and book.assess(next.rows, 1, book.revision()) == ""
			and book.offers().is_empty() and book.account("player").available_cr == 800
			and book.account(Route.OWNER).available_cr == 2200, "Resolved needs release only their sponsor's funds")


static func _gap(item: String, units: int) -> Dictionary:
	return {"sponsor_id": PORTS, "template_id": DELIVERY, "target_id": Route.DEST,
			"subject_id": item, "quantity": units, "inbound": 0, "until_min": Book.Clock.MAX_MINUTE}


static func _budget(check: Callable) -> void:
	var book := _book({PORTS: 250})
	var other := _book({PORTS: 250})
	var fuel := _gap(Route.FUEL, 10)
	var supplies := _gap(Route.SUPPLIES, 5)
	check.call(book.assess([supplies, fuel, fuel], 0, 0) == "" and other.assess([fuel, supplies], 0, 0) == ""
			and book.journal() == other.journal() and book.needs().size() == 2 and book.offers().size() == 1,
			"Canonical allocation independent of observation order and duplicates")
	var first: Dictionary = book.offers()[0]
	check.call(first.subject_id == Route.FUEL and book.account(PORTS).available_cr == 0, "Never overcommit cash")
	fuel.quantity = 4
	check.call(book.assess([supplies, fuel], 100, book.revision()) == "" and book.offers().size() == 2
			and book.account(PORTS).available_cr == 25, "Lower quantity releases funds for a waiting problem")
	fuel.quantity = 5
	check.call(book.assess([fuel, supplies], 200, book.revision()) == "" and book.offers()[0].id == first.id
			and book.offers()[0].deadline_min == first.deadline_min and book.account(PORTS).available_cr == 0,
			"Fund growth without renewing the deadline")
	check.call(book.assess([fuel], first.deadline_min - 1, book.revision()) == "" and book.offers().size() == 1,
			"Offer survives until the last minute")
	check.call(book.assess([fuel], first.deadline_min, book.revision()) == "" and book.offers().is_empty()
			and book.journal().back().state == "expired" and book.account(PORTS).available_cr == 250,
			"Deadline expires and refunds the remaining offer")
	var count := book.journal().size()
	check.call(book.assess([fuel], 3000, book.revision()) == "" and book.journal().size() == count,
			"No automatic renewal or second refund")
	check.call(book.assess([], 3001, book.revision()) == "" and book.assess([fuel], 3002, book.revision()) == ""
			and book.offers()[0].id != first.id, "A new shortage receives a new persistent ID")
	var net := 0
	for entry in book.journal():
		net += entry.escrow_delta_cr
	check.call(net == book.account(PORTS).escrow_cr and net + book.account(PORTS).available_cr == 250,
			"Reconcile every hold and refund to the original appropriation")


static func _boundaries(check: Callable) -> void:
	var book := _book({PORTS: 250})
	var fuel := _gap(Route.FUEL, 10)
	var supplies := _gap(Route.SUPPLIES, 10)
	check.call(book.assess([fuel, supplies], 0, 0) == "" and book.offers()[0].state == "open",
			"Two competing needs share one finite budget")
	var deadline: int = book.offers()[0].deadline_min
	# The second problem also persists, but is still waiting at the deadline.
	check.call(book.assess([supplies], deadline, book.revision()) == "" and book.journal()[1].state == "expired"
			and book.offers().size() == 1 and book.offers()[0].subject_id == Route.SUPPLIES
			and book.account(PORTS).available_cr == 0, "Expiry wins a resolution tie and funds the waiting offer")
	var detached := book.needs()
	detached.values()[0].terms.quantity = 999
	var events := book.journal()
	events.clear()
	check.call(book.offers()[0].quantity == 10 and book.journal().size() == 3, "Detached scheduler records")
	var start := Book.Clock.MAX_MINUTE - 1
	check.call(book.assess([fuel], start, book.revision()) == "" and book.offers()[0].deadline_min == start + 1,
			"Clip lifetime to the last representable campaign minute")
	check.call(book.assess([], start + 1, book.revision()) == "" and book.offers().is_empty()
			and book.account(PORTS).escrow_cr == 0, "Release the last hold at the clock boundary")
	var broke := _book({PORTS: 0})
	check.call(broke.assess([fuel], 0, 0) == "" and broke.needs().size() == 1 and broke.offers().is_empty()
			and broke.journal().is_empty(), "An unfunded need can never appear on the board")
	var route := Route.new()
	route.local[Route.FUEL].legal = false
	check.call(route.start() and route.service.shortage_report().is_empty(), "No illegal delivery offers")


static func _rejections(check: Callable) -> void:
	var book := _book({PORTS: 250, "other": 0})
	var gap := _gap(Route.FUEL, 10)
	book.assess([gap], 42, 0)
	var original := book.needs()
	var revision := book.revision()
	for change in [{"sponsor_id": "unknown"}, {"quantity": 0}, {"quantity": 1.5}, {"fee_cr": 1},
			{"until_min": 42}, {"target_id": ""}, {"inbound": -1}, {"template_id": "absent"}]:
		check.call(book.assess([gap.merged(change, true)], 42, revision) == "invalid_need",
				"Reject malformed assessment " + str(change))
	check.call(book.assess([gap, _gap(Route.FUEL, 2)], 42, revision) == "conflicting_need"
			and book.assess([], 41, revision) == "stale_time" and book.assess([], 44, 0) == "stale_revision",
			"Reject conflicting or stale observations before mutation")
	var request := {"type": Book.CANCEL, "id": "withdraw", "expected_revision": revision,
			"actor_id": PORTS, "payload": {"contract_id": book.offers()[0].id, "expected_min": 42}}
	for pair in [[{"actor_id": "other"}, "unauthorised"], [{"expected_revision": 0}, "stale_revision"],
			[{"type": "pay"}, "unknown_command"], [{"payload": request.payload.merged({"fee_cr": 0})}, "invalid_payload"],
			[{"payload": request.payload.merged({"expected_min": 41}, true)}, "stale_time"]]:
		var forged := request.merged(pair[0], true)
		check.call(book.submit(forged.actor_id, forged).error_code == pair[1], "Reject withdrawal " + str(pair[0]))
	check.call(book.submit("other", request).error_code == "unauthorised" and book.needs() == original
			and book.revision() == revision and book.account(PORTS).available_cr == 0 and book.journal().size() == 1,
			"Rejected assessments and commands cannot release escrow")
	check.call(book.submit(PORTS, request).accepted and book.offers().is_empty()
			and book.account(PORTS).available_cr == 250, "Sponsor withdraws once")
	check.call(book.submit(PORTS, request).error_code == "duplicate_command"
			and book.assess([gap], 43, book.revision()) == "" and book.journal().size() == 2,
			"Withdrawal remains closed while the same need persists")
