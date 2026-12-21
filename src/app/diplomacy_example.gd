extends RefCounted
## Reproducible incident from the Alliance patrol's perspective.

const Scenario := preload("res://src/sim/diplomacy_scenario.gd")
const Treaty := Scenario.Treaty
const HOME := Scenario.HOME
const RIVAL := Scenario.RIVAL
const ALLY := Scenario.ALLY


static func _row(s: Scenario, event: String) -> Dictionary:
	var contact: Dictionary = s.observe().contacts[0]
	return {"minute": s.world.now_min(), "event": event, "contact": contact.id,
			"live": contact.live, "seen_min": contact.seen_min, "last_x_km": contact.point.x,
			"objective": s.objective().kind, "relation": s.book.view(HOME, RIVAL).relation}


static func _offer(s: Scenario, actor: String, term: String) -> bool:
	return s.order(actor, HOME, Treaty.OFFER, {"term": term, "amount_cr": 0}) == "" and s.reply(actor) == ""


static func example() -> Dictionary:
	var s := Scenario.new()
	if s.start() != "" or not _offer(s, ALLY, Treaty.DEFENCE) or not _offer(s, RIVAL, Treaty.PACT):
		return {}
	if s.order(HOME, RIVAL, Treaty.WAR, {"aim": "system"}) != "protected_treaty":
		return {}
	var rows := [_row(s, "Pact blocks war")]
	if s.order(RIVAL, ALLY, Treaty.WAR, {"aim": "trade_route"}) != "" or s.answer() != "":
		return {}
	rows.append(_row(s, "Ally attacked"))
	if s.move_scout(2500) != "" or s.intercept() != "no_intercept":
		return {}
	rows.append(_row(s, "Contact lost"))
	if s.move_scout(500) != "":
		return {}
	rows.append(_row(s, "Reacquired"))
	if s.move_scout(80) != "":
		return {}
	rows.append(_row(s, "In range"))
	if s.intercept() != "" or s.world.battle_count() != 1:
		return {}
	if not _offer(s, RIVAL, Treaty.PEACE) or s.order(HOME, RIVAL, Treaty.WAR, {"aim": "system"}) != "war_or_truce":
		return {}
	var pair := s.book.view(HOME, RIVAL)
	if not pair.war.is_empty() or pair.truce_until <= s.world.now_min():
		return {}
	rows.append(_row(s, "Bilateral peace"))
	return {"observer": HOME, "patrol": Scenario.WATCH, "opponent": RIVAL, "ally": ALLY,
			"events": rows, "battles": s.world.battle_count(), "supplies": s.policy.supplies,
			"budget_cr": s.policy.budget_cr, "truce_until_min": pair.truce_until}


static func run(json: bool) -> int:
	var result := example()
	if result.is_empty():
		return 1
	if json:
		print(JSON.stringify(result))
		return 0
	print("Veyrspan M08.02   |   Alliance patrol   |   Directorate contact")
	print("The Alliance signed a pact with the Directorate and pledged to defend the Consortium.")
	print("The Directorate then declared war on the Consortium over a trade route.\n")
	print("Min  Event             Relation   Last fix (km)   Seen at   Sensor   Order")
	for row in result.events:
		print("%3d  %-17s %8d %15d %9d   %-7s  %s" % [row.minute, row.event, row.relation,
				row.last_x_km, row.seen_min, "live" if row.live else "lost", row.objective])
	print("\nPatrol remaining    %d CR and %d supplies" % [result.budget_cr, result.supplies])
	print("Alliance and Directorate truce until minute %d." % result.truce_until_min)
	print("PASS: Pact enforced, lost contact rejected, one battle committed and peace accepted.")
	return 0
