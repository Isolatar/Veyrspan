extends RefCounted

const Example := preload("res://src/app/campaign_example.gd")
const Campaign := Example.Campaign
const Route := Campaign.Route
const DAY := Campaign.DAY


static func run(check: Callable) -> void:
	_options(check)
	_boundaries(check)
	_failures(check)
	_decade(check)


static func _options(check: Callable) -> void:
	check.call(Example.options(["--campaign-report"]).seeds == [42, 137, 2180], "Three reproducible campaign seeds")
	check.call(Example.options(["--campaign-report", "--seed=-9", "--log"]).seeds == [-9], "Single replay seed")
	for arg in ["--seed=", "--seed=01", "--seed=9223372036854775808", "--seed=none", "--unknown"]:
		check.call(Example.options(["--campaign-report", arg]).is_empty(), "Reject " + arg)
	check.call(Example.options(["--seed=1", "--seed=2"]).is_empty(), "No ambiguous seed")
	check.call(Example.options(["--log", "--json"]).is_empty(), "Unambiguous output format")


static func _boundaries(check: Callable) -> void:
	var fresh := Campaign.new()
	check.call(fresh.advance_day() == "inactive_run", "Cannot advance before setup")
	check.call(fresh.start(42) == "" and fresh.start(137) == "already_started", "No mid-run reseed")
	check.call(fresh.world.calendar().year == 2180 and fresh.world.now_min() == 0, "Gregorian epoch")
	check.call(fresh.world.fleet_members("picket").is_empty()
			and fresh.world.entity("picket_00").legal_owner_id == "alliance", "Existing reserve awaiting assignment")
	check.call(fresh.patrol.relations.at_war("raiders", "alliance")
			and fresh.patrol.relations.view("alliance", "consortium").trade, "Diplomatic permissions")
	check.call(not fresh.world.can_save(), "Harness cannot write an incomplete voyage")
	var opening := fresh.route.balances()
	check.call(opening.cash_cr == 6300000, "Opening market and courier funds")
	check.call(fresh.advance_day() == "" and fresh.world.now_min() == DAY
			and fresh.route.freight.now_min() == DAY, "Synchronize freight and world clocks")
	check.call(fresh.route.cargo > 0 and fresh.route.contested == 1, "Real bids and competing deliveries")
	check.call(fresh.route.balances().cash_cr == opening.cash_cr, "Count taxes and production costs once")
	var second := Campaign.new()
	second.start(137)
	second.advance_day()
	check.call(second.route.freight.event_at(0) != fresh.route.freight.event_at(0), "Seed affects freight operations")
	var detached := fresh.route.summary()
	detached.ports.hearth_port.stock.clear()
	check.call(fresh.route.audit() == "" and fresh.route.markets.hearth_port.reconcile().balanced, "Reports cannot mutate stock")


static func _failures(check: Callable) -> void:
	var rows := []
	var run := Campaign.new()
	run.start(137, func(row: Dictionary) -> void: rows.append(row))
	run.route.markets.hearth_port._cash_cr += 1
	check.call(run.advance_day() == "credit_mismatch", "Detect one unearned credit")
	check.call(rows.back().event == "failure" and rows.back().seed == 137
			and rows.back().minute == DAY and rows.back().data.error_code == "credit_mismatch",
			"Failure identifies seed, minute and cause")
	check.call(run.advance_day() == "inactive_run", "Stop after first failed invariant")
	run = Campaign.new()
	run.start(42)
	run.route.markets.ember_port._rows[Route.STORES].on_hand += 1
	check.call(run.route.audit() == "goods_mismatch", "Detect one unearned supply")
	run = Campaign.new()
	run.start(42)
	run.world._ships_by_fleet.picket = ["picket_00"]
	check.call(run.audit() == "orphan:picket_00", "Detect disagreement with reverse membership")
	run.world._ships_by_fleet.picket = ["picket_00", "picket_00"]
	check.call(run.audit() == "duplicate_or_foreign:picket_00", "Detect repeated hull")
	run = Campaign.new()
	run.start(42)
	run.world._entities.picket_00.legal_owner_id = "raiders"
	check.call(run.audit() == "ownership:picket_00", "Detect an unauthorized transfer")
	run = Campaign.new()
	run.start(42)
	run.patrol._funds.corsair += 1
	check.call(run.audit() == "sortie_budget", "Detect military budget drift")
	run = Campaign.new()
	run.start(42)
	run.world.advance_time(1)
	check.call(run.route.audit() == "clock_drift", "Clock drift cannot pass audit")


static func _decade(check: Callable) -> void:
	var run := Campaign.new()
	var events := []
	var report := run.run(42, func(row: Dictionary) -> void: events.append(row))
	check.call(report.error_code == "", "Full seeded campaign")
	if report.error_code != "":
		return
	check.call(report.days == 3653 and report.end.year == 2190 and report.end.month == 1
			and report.end.day == 1 and run.world.now_min() == 3653 * DAY, "Include all three leap days")
	check.call(report.years.size() == 10 and report.years[0].days == 366 and report.years[-1].year == 2189,
			"Ten complete calendar years")
	check.call(report.entities == events[0].data.entities and report.entities == run.world.entity_count(),
			"No ship creation after setup")
	check.call(events.size() == report.events and events[0].event == "opening", "Complete operational log")
	var counts := {}
	var shipments := {}
	var ordered := true
	var digest := ""
	var minute := 0
	var cargo := 0
	for i in events.size():
		var row: Dictionary = events[i]
		digest = (digest + JSON.stringify(row)).sha256_text()
		ordered = ordered and row.sequence == i + 1 and row.seed == 42 and row.minute >= minute
		minute = row.minute
		counts[row.event] = counts.get(row.event, 0) + 1
		if row.event == "delivery":
			var delivery: Dictionary = row.data
			shipments[delivery.id] = true
			cargo += delivery.quantity
			ordered = ordered and delivery.depart_min < delivery.arrival_min and delivery.arrival_min <= minute
	check.call(ordered and digest == report.log_hash, "Chronological and reproducible event stream")
	check.call(counts.month_close == 120 and counts.year_end == 10, "Fiscal and annual checkpoints")
	check.call(counts.delivery == shipments.size() and cargo == report.economy.cargo
			and counts.delivery == report.economy.deliveries, "Count unique settled cargo")
	check.call(counts.reopened == report.reopenings and counts.intercept == report.battles
			and counts.stand_down == 1, "No unpaid sortie after raiders run out of supplies")
	check.call(report.years.back().security.supplies.corsair == 0 and run.patrol.respond().error_code == "raid_exhausted",
			"Exhausted reserves stay exhausted")
	var first := run.world.committed_battle(0)
	var second := run.world.committed_battle(1)
	check.call(first.ships.picket_00.hull < first.ships.picket_00.initial_hull
			and second.ships.picket_00.initial_hull == first.ships.picket_00.hull
			and second.ships.picket_00.initial_ammo == first.ships.picket_00.ammo,
			"Delegation retains real damage and ammunition on redeployment")
	check.call(run.world.fleet_members("picket").size() > 1 and run.audit() == "", "Reinforce from original hulls")
	for actor in Route.Factions.MAJORS:
		var fleet: Dictionary = report.economy.carriers[actor]
		check.call(fleet.deliveries > 0 and fleet.fuel_burned > 0 and fleet.supplies_used == report.days,
				actor + " competes and pays upkeep")
	for site in Route.PORTS:
		check.call(report.economy.ports[site].balanced and report.economy.ports[site].difference_cr == 0,
				"Reconcile " + site)
	check.call(report.economy.unmet == 0 and report.economy.contested > 0, "Funded route stays viable")
	check.call(run.advance_day() == "inactive_run", "Stop at 2190 boundary")
	check.call(Campaign.new().run(42) == report, "Same seed reproduces all ten years without a log observer")
