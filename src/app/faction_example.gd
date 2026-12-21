extends RefCounted
## Explicit headless entry point. Never read a player save or active session.

const Scenario := preload("res://src/sim/faction_scenario.gd")


static func run(json: bool) -> int:
	var demo := Scenario.new()
	if demo.start() != "":
		return 1
	var opening := balances(demo)
	if demo.depart() != "" or demo.advance(300) != "" or balances(demo) != opening:
		return 1
	var result := report(demo)
	if result.jobs.size() != 3 or not demo.origin.reconcile().balanced or not demo.port.reconcile().balanced:
		return 1
	for job in result.jobs:
		if job.state != "paid":
			return 1
	if json:
		print(JSON.stringify(result))
	else:
		print("Veyrspan M08.01   |   Hearth to Pale Orchard   |   Minute %d" % result.minute)
		print("Faction       Fleet    Contract     Task     Status   Wallet CR  Fee CR  Fuel used")
		for job in result.jobs:
			print("%-13s %-8s %-12s %-8s %-7s %9d %7d %10d" % [job.actor.capitalize(), job.fleet_id,
					job.contract, job.kind, job.state, job.cash_cr, job.fee_cr, job.fuel_used])
		print("\nAlliance depot")
		for id in result.depot.assigned:
			print("Reinforcement   %s joins the home guard with %d crew" % [id, result.depot.assigned[id].crew])
		for hold in result.depot.held.values():
			print("Reserved        %-22s %d CR" % [hold.target_id, hold.reserved.credits_cr])
		print("Uncommitted     %d CR" % result.depot.available.credits_cr)
		print("\nPASS: Three contracts paid. Credits conserved across all accounts: %d CR." % opening.credits_cr)
	return 0


## Trusted audit only. No competitor sees these balances in its observations.
static func balances(s: Scenario) -> Dictionary:
	var totals := {"credits_cr": 0, "base:fuel": 0, "base:supplies": 0, "base:electronics": 0}
	for port in [s.origin, s.port]:
		var state: Dictionary = port.snapshot()
		totals.credits_cr += state.cash_cr + state.tariffs_cr
		for key in state.stock:
			totals[key] += state.stock[key].on_hand
	for actor: String in Scenario.MAJORS:
		var ship := s.freight.fleet_view(actor, Scenario.FLEETS[actor])
		totals.credits_cr += ship.credits_cr + s.book.commissions(actor).available_cr
		totals["base:fuel"] += ship.fuel + ship.fuel_burned
		totals["base:supplies"] += ship.supplies + ship.supplies_used
		for key in ship.cargo:
			totals[key] += ship.cargo[key]
	for actor in Scenario.MAJORS + ["raiders"]:
		var account := s.book.account(actor)
		totals.credits_cr += account.available_cr + account.escrow_cr
	var depot := s.projects.view("alliance")
	var stores: Array = [depot.available] + depot.assigned.values()
	for hold in depot.held.values():
		stores.append(hold.reserved)
	for stock in stores:
		for key in stock:
			totals[key] = totals.get(key, 0) + stock[key]
	return totals


static func report(s: Scenario) -> Dictionary:
	var rows := []
	for action in s.actions:
		if action.kind == Scenario.Planner.PROCURE:
			continue
		var ship := s.freight.fleet_view(action.actor, Scenario.FLEETS[action.actor])
		var job := s.book.contract(action.actor, action.id)
		rows.append({"actor": action.actor, "fleet_id": ship.id, "kind": action.kind,
				"contract": action.id, "subject": job.subject_id, "quantity": job.progress,
				"fee_cr": job.paid_cr, "cash_cr": ship.credits_cr, "fuel_used": ship.fuel_burned,
				"state": job.state})
	return {"minute": s.freight.now_min(), "actions": s.actions, "jobs": rows,
			"depot": s.projects.view("alliance"), "balances_including_consumption": balances(s)}
