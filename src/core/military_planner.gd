extends RefCounted
## All decisions use detached observations, never the opposing roster.

const Planner := preload("res://src/core/faction_planner.gd")
const Front := preload("res://src/core/military_front.gd")
const INTERCEPT := "intercept"
const SHADOW := "shadow"
const GUARD := "guard"
const HOLD := "hold"


static func objective(view: Dictionary, policy: Dictionary) -> Dictionary:
	if view.is_empty() or policy.supplies <= policy.reserve or policy.strength < 1:
		return {"kind": HOLD, "reason": "insufficient_readiness"}
	var options := [{"kind": GUARD, "id": view.fleet, "spend_cr": 0, "benefit_cr": 10,
			"risk_cr": 0, "reason": "protect_route"}]
	for contact: Dictionary in view.contacts:
		if not contact.live or not contact.hostile or contact.system != view.system:
			continue
		if contact.estimated_size > policy.strength:
			continue
		var close: bool = view.point.distance_squared_to(contact.point) <= Front.ENGAGE_KM * Front.ENGAGE_KM
		options.append({"kind": INTERCEPT if close else SHADOW, "id": contact.id,
				"spend_cr": policy.sortie_cr if close else 0, "benefit_cr": 600 if close else 200,
				"risk_cr": contact.estimated_size * 50, "reason": "hostile_in_range" if close else "track_contact"})
	var best := Planner.choose(policy.doctrine, policy.budget_cr, policy.floor_cr, options)
	return best if not best.is_empty() else {"kind": HOLD, "reason": "budget_floor"}


## Prefer the ally with the strongest relationship among outstanding calls.
## Refuse a call if the patrol cannot afford a sortie or has no reserves.
static func answer_call(calls: Array, ally_relations: Dictionary, policy: Dictionary) -> Dictionary:
	if (policy.strength < 1 or policy.supplies <= policy.reserve
			or policy.budget_cr - policy.sortie_cr < policy.floor_cr):
		return {}
	var best := {}
	for call: Dictionary in calls:
		var standing: int = ally_relations.get(call.ally, -100)
		if standing >= 0 and (best.is_empty() or standing > ally_relations[best.ally]):
			best = call
	return best.duplicate()


## Provisional offer thresholds. Assess the patrol's readiness and the
## observed opposing force, never its hidden reserves.
static func reply(pair: Dictionary, view: Dictionary, policy: Dictionary) -> String:
	var ready: bool = policy.supplies > policy.reserve and policy.budget_cr - policy.sortie_cr >= policy.floor_cr
	var opposing := 0
	for contact in view.get("contacts", []):
		if contact.live and contact.controller == pair.offer.proposer:
			opposing += contact.estimated_size
	# Retain agreements with friendly parties.
	if pair.offer.release:
		return Front.Diplomacy.DECLINE if pair.relation >= 0 else Front.Diplomacy.ACCEPT
	var accept := false
	match pair.offer.term:
		Front.Diplomacy.PEACE:
			accept = not ready or opposing == 0 or opposing >= policy.strength
		Front.Diplomacy.TRADE, Front.Diplomacy.PACT:
			accept = pair.relation >= -30
		Front.Diplomacy.ACCESS:
			accept = pair.relation >= 0
		Front.Diplomacy.DEFENCE, Front.Diplomacy.ALLIANCE, Front.Diplomacy.PROTECTORATE:
			accept = ready and pair.relation >= 20
		Front.Diplomacy.TRIBUTE:
			accept = true
	return Front.Diplomacy.ACCEPT if accept else Front.Diplomacy.DECLINE
