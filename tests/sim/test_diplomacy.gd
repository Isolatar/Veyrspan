extends RefCounted

const Demo := preload("res://src/app/diplomacy_example.gd")
const Trade := preload("res://src/sim/faction_scenario.gd")
const D := Demo.Scenario
const T := D.Treaty
const A := D.HOME
const B := D.RIVAL
const C := D.ALLY
const WAR := {"aim": "trade_route"}


static func run(check: Callable) -> void:
	_offers(check)
	_release(check)
	_defence(check)
	_routes(check)
	_contacts(check)
	_deployment(check)
	var report := Demo.example()
	check.call(not report.is_empty() and report == Demo.example(), "Repeatable diplomacy exercise")
	check.call(report.battles == 1 and report.budget_cr == 400 and report.supplies == 11,
			"Only the live sortie expends stores")
	check.call(report.events[2].last_x_km == 887 and report.events[2].seen_min == 1
			and not report.events[2].live and report.events[2].objective == D.AI.GUARD,
			"Report only an earlier fix during the blackout")
	check.call(report.truce_until_min == 1447 and report.events.back().relation == -60,
			"Peace improves relations but does not erase the cost of war")


static func _offers(check: Callable) -> void:
	var s := D.new()
	var request := {"id": "proposal", "actor_id": A, "type": T.OFFER, "expected_revision": 0,
			"payload": {"other": B, "term": T.PACT, "amount_cr": 0, "minute": 0}}
	var before := s.book.view(A, B)
	check.call(s.book.submit(B, request, 0) == "unauthorised", "Cannot impersonate a proposer")
	check.call(s.book.submit(A, request, 1) == "stale_time", "Expired minute")
	check.call(s.order(A, B, T.OFFER, {"term": T.TRADE, "amount_cr": 1}) == "invalid_terms",
			"No extra payment attached to trade")
	check.call(s.book.view(A, B) == before, "Malformed offers change nothing")
	check.call(s.book.submit(A, request, 0) == "", "Submit proposal")
	check.call(s.book.submit(A, request, 0) == "duplicate_command", "Reject replay")
	request.id = "other"
	check.call(s.book.submit(A, request, 0) == "stale_revision", "Pair revision checked independently")
	check.call(s.order(A, B, T.ACCEPT, {"offer_id": "proposal"}) == "unauthorised", "No unilateral pact")
	check.call(s.order(B, A, T.WITHDRAW, {"offer_id": "proposal"}) == "unauthorised", "Only proposer withdraws")
	check.call(s.order(B, A, T.ACCEPT, {"offer_id": 3}) == "invalid_offer", "Typed reply ID")
	check.call(s.order(A, B, T.WITHDRAW, {"offer_id": "proposal"}) == "", "Withdrawal")
	check.call(s.order(B, A, T.ACCEPT, {"offer_id": "proposal"}) == "invalid_offer", "No late consent")
	check.call(s.order(B, A, T.OFFER, {"term": T.DEFENCE, "amount_cr": 0}) == ""
			and s.reply(B) == "" and s.book.view(A, B).history.back().type == T.DECLINE, "Decline low-trust defence")
	check.call(s.agree(A, B, T.TRIBUTE, 1201) == "insufficient_funds", "No unfunded tribute")
	var terms := {"term": T.TRIBUTE, "amount_cr": 800}
	check.call(s.order(A, B, T.OFFER, terms) == "" and s.order(A, C, T.OFFER, terms) == "", "Separate pending offers")
	var reply := {"offer_id": s.book.view(B, A).offer.id}
	check.call(s.order(B, A, T.ACCEPT, reply) == "" and s.order(B, A, T.ACCEPT, reply) == "invalid_offer",
			"One-time transfer cannot be collected twice")
	check.call(s.order(C, A, T.ACCEPT, {"offer_id": s.book.view(C, A).offer.id}) == "insufficient_funds",
			"Recheck balance at acceptance")
	check.call(s.book.view(A, B).credits_cr == 400 and s.book.view(B, A).credits_cr == 1800
			and s.book.view(C, A).credits_cr == 1500, "Conserve appropriations, expose own balance")
	check.call(s.book.view(B, C).history.is_empty() and not s.book.view(A, B).history.back().has("sequence"),
			"Unrelated history and global sequence are private")


static func _release(check: Callable) -> void:
	var s := D.new()
	var terms := {"term": T.PACT, "amount_cr": 0}
	check.call(s.order(A, B, T.RELEASE, terms) == "no_treaty", "Cannot end an unsigned agreement")
	s.agree(A, B, T.PACT)
	s.order(A, B, T.RELEASE, terms)
	check.call(s.order(A, B, T.WAR, WAR) == "protected_treaty", "Proposing release keeps the pact in force")
	var reply := {"offer_id": s.book.view(B, A).offer.id}
	check.call(s.order(B, A, T.ACCEPT, reply) == "" and not s.book.view(A, B).protected,
			"Release requires both signatures")
	var state := s.book.view(B, A)
	check.call(state.relation == -20 and state.history.back().ended == [T.PACT], "No relation bonus for release")
	check.call(s.order(B, A, T.WAR, WAR) == "", "Former parties can declare war")


static func _defence(check: Callable) -> void:
	for term in T.PROTECTED:
		var pair := D.new()
		check.call(pair.agree(A, B, term) == "" and pair.order(B, A, T.WAR, WAR) == "protected_treaty",
				term + " protects both signatories")
	var s := D.new()
	s.start()
	s.agree(A, B, T.PACT)
	var before := s.world.campaign_hash()
	check.call(_reserve(s) == "attack_prohibited" and before == s.world.campaign_hash()
			and s.world.encounter_for(D.WATCH) == "", "No pact bypass, seed consumption or lock")
	check.call(s.order(A, B, T.WAR, {"aim": "system", "breach": true}) == "invalid_aim",
			"Cannot self-certify a breach")
	s.agree(C, A, T.PROTECTORATE)
	s.order(B, C, T.WAR, WAR)
	var evidence := {"ally": C, "war_id": s.book.view(C, B).war.id}
	check.call(s.order(A, B, T.DEFEND, {"ally": C, "war_id": "fake"}) == "invalid_breach",
			"Need the actual war against the protected party")
	s.policy.supplies = s.policy.reserve
	check.call(s.answer() == "no_commitment" and s.book.view(A, B).protected, "Unready patrol declines a call")
	s.policy.supplies += 1
	check.call(s.answer() == "" and s.book.at_war(B, A) and s.book.defence_calls(A).is_empty(),
			"Protector intervenes once")
	var result := s.book.view(A, B)
	check.call(result.history.back().evidence.war_id == evidence.war_id and result.history.back().ended == [T.PACT],
			"Record the breach and the ended pact")
	result.war.clear()
	check.call(s.book.at_war(A, B), "Treaty views are detached")
	check.call(s.agree(A, B, T.PEACE) == "" and not s.book.at_war(B, A) and s.book.at_war(B, C),
			"Bilateral peace only")
	check.call(s.order(B, A, T.WAR, WAR) == "war_or_truce", "Truce binds both sides")
	s.world.advance_time(T.TRUCE_MIN)
	check.call(s.order(A, B, T.DEFEND, evidence) == "invalid_breach", "Cannot recycle an answered call")
	check.call(s.order(B, A, T.WAR, WAR) == "", "Truce expires on the boundary")
	for late in [true, false]:
		var other := D.new()
		if not late:
			other.agree(A, C, T.PROTECTORATE)
		other.order(B, C, T.WAR, WAR)
		if late:
			other.agree(A, C, T.ALLIANCE)
		check.call(other.book.defence_calls(A).is_empty(), "No retroactive or reversed protector duty")
	var expired := D.new()
	expired.agree(A, C, T.DEFENCE)
	expired.order(B, C, T.WAR, WAR)
	expired.agree(B, C, T.PEACE)
	check.call(expired.answer() == "no_commitment", "No call for a settled war")


static func _routes(check: Callable) -> void:
	var s := Trade.new()
	s.start()
	var d := D.new()
	var dispatch := Trade.Dispatch.new(s.freight, s.book, {Trade.FROM: s.origin, Trade.TO: s.port}, d.book)
	var policy := Trade.policy(C)
	var routes := s.bulletin()
	routes[Trade.TO].operator = C
	dispatch.commit(policy, routes)
	check.call(dispatch.decide(policy, routes).is_empty(), "A bulletin cannot forge host rights")
	d.agree(A, C, T.ACCESS)
	check.call(dispatch.decide(policy, routes).is_empty(), "Military access is not commercial permission")
	d.agree(A, C, T.TRADE)
	check.call(dispatch.decide(policy, routes).get("kind") == Trade.Planner.TRADE, "Signed trade opens a route")
	d.order(A, C, T.WAR, WAR)
	check.call(dispatch.commit(policy, routes).is_empty() and not d.book.view(A, C).access,
			"War revokes both permissions before commitment")


static func _reserve(s: D, target := D.SCOUT) -> String:
	return s.world.reserve_encounter("incident", D.SYSTEM, Vector2i.ZERO,
			{"attack": [D.WATCH], "defend": [target]}, s.world.revision(), s.world.now_min())


static func _contacts(check: Callable) -> void:
	var s := D.new()
	check.call(s.start() == "" and not s.world.can_save(), "Isolated exercise")
	s.order(B, A, T.WAR, WAR)
	check.call(s.front.view(B, D.WATCH, 0).is_empty() and s.observe().contacts.size() == 1,
			"Each fleet has a private sensor picture")
	check.call(_reserve(s, "reserve") == "no_live_contact", "Cannot target hidden fleet by known ID")
	var view := s.observe()
	view.contacts[0].id = "reserve"
	check.call(s.objective().id == D.SCOUT and not s.observe().contacts[0].has("ships"), "Detached readings without roster")
	view.contacts[0].estimated_size = 3
	check.call(D.AI.objective(view, s.policy).kind == D.AI.GUARD, "Avoid superior contact")
	s.policy.budget_cr = 199
	check.call(s.objective().kind == D.AI.GUARD, "Honour the budget floor")
	s.policy.budget_cr = 500
	s.policy.supplies = 5
	check.call(s.objective().kind == D.AI.HOLD, "Protect reserve supplies")
	s.policy.supplies = 12
	s.world.advance_time(60)
	var stale: Dictionary = s.observe().contacts[0]
	check.call(stale.confidence == 0.5 and stale.uncertainty_km > 0 and not stale.live, "Age unrefreshed intel")
	check.call(_reserve(s) == "no_live_contact" and s.intercept() == "no_intercept", "No attack on stale fix in range")
	s.scan()
	check.call(s.objective().kind == D.AI.INTERCEPT, "Live fix restores authority")
	s.move_scout(2500)
	var merchant := s.front.view(C, "swift", s.world.now_min())
	check.call(merchant.contacts[0].live and merchant.contacts[0].point.x == 2500
			and s.observe().contacts[0].point.x == 887, "Another observer cannot update the patrol")
	s.move_scout(500)
	check.call(s.objective().kind == D.AI.SHADOW and _reserve(s) == "no_live_contact", "Track beyond engagement range")
	s.move_scout(80)
	check.call(s.intercept() == "" and s.world.battle_state("warden").hull == 624, "Resolve delegated combat")
	check.call(s.intercept() == "no_intercept" and s.world.battle_count() == 1, "No repeat attack on disabled contact")


static func _deployment(check: Callable) -> void:
	var lost := D.new()
	lost.start()
	lost.order(A, B, T.WAR, WAR)
	_reserve(lost)
	var station := {"actor": A, "point": Vector2i.ZERO, "system": D.SYSTEM, "size_estimate": 1}
	lost.front.sample({D.WATCH: station}, 0)
	check.call(lost.world.advance_encounter("incident", "deploy", 1, "deployment") == "no_live_contact",
			"Loss within the same minute prevents deployment")
	station.actor = C
	lost.front.sample({D.WATCH: station}, 0)
	check.call(lost.front.view(C, D.WATCH, 0).contacts.is_empty(), "No inherited reports on control change")
	for deploy in [false, true]:
		var s := D.new()
		s.start()
		s.order(A, B, T.WAR, WAR)
		check.call(_reserve(s) == "", "Reserve live hostile")
		if deploy:
			check.call(s.world.advance_encounter("incident", "deploy", 1, "deployment") == "", "Deploy")
		s.agree(A, B, T.PEACE)
		var phase := "active" if deploy else "deployment"
		check.call(s.world.advance_encounter("incident", "start", s.world.revision(), phase) == "attack_prohibited",
				"Peace prevents " + phase)
		check.call(s.world.advance_encounter("incident", "release", s.world.revision(), "cancelled") == ""
				and s.world.encounter_for(D.SCOUT) == "", "Always allow release after peace")
