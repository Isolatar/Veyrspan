extends RefCounted
## Bilateral relations. Each pair has its own revision, offers and history.
## Only the simulation supplies time, authority and opening appropriations.

const Command := preload("res://src/core/command.gd")
const OFFER := "offer_treaty"
const RELEASE := "offer_release"
const ACCEPT := "accept_treaty"
const DECLINE := "decline_treaty"
const WITHDRAW := "withdraw_offer"
const WAR := "declare_war"
const DEFEND := "honour_defence"
const TRADE := "trade"
const ACCESS := "military_access"
const PACT := "non_aggression"
const DEFENCE := "defence"
const ALLIANCE := "alliance"
const TRIBUTE := "tribute"
const PROTECTORATE := "protectorate"
const PEACE := "peace"
const TERMS := [TRADE, ACCESS, PACT, DEFENCE, ALLIANCE, TRIBUTE, PROTECTORATE, PEACE]
const PROTECTED := [PACT, DEFENCE, ALLIANCE, PROTECTORATE]
const AIMS := ["trade_route", "infrastructure", "independence", "tribute", "system", "regime_change"]
const TRUCE_MIN := 1440

var _funds: Dictionary
var _pairs := {}
var _committed := {}
var _sequence := 0


func _init(budgets: Dictionary, relations: Dictionary) -> void:
	_funds = budgets.duplicate()
	var ids := budgets.keys()
	ids.sort()
	for a: String in ids:
		for b: String in ids:
			if a < b:
				_pairs[_key(a, b)] = {"revision": 0, "relation": relations.get(a, {}).get(b, relations.get(b, {}).get(a, 0)),
						"treaties": {}, "offer": {}, "war": {}, "truce_until": 0, "history": []}


static func _key(a: String, b: String) -> String:
	return JSON.stringify([a, b] if a < b else [b, a])


func view(actor: String, other: String) -> Dictionary:
	var pair: Dictionary = _pairs.get(_key(actor, other), {})
	if pair.is_empty():
		return {}
	var state := pair.duplicate(true)
	# Global ordering is private. It must not reveal unrelated negotiations.
	state.erase("answered")
	state.war.erase("sequence")
	for treaty in state.treaties.values():
		treaty.erase("sequence")
	for event in state.history:
		event.erase("sequence")
	state.credits_cr = _funds[actor]
	state.protected = _protected(pair)
	state.trade = pair.treaties.has(TRADE) or pair.treaties.has(ALLIANCE)
	state.access = pair.treaties.has(ACCESS) or pair.treaties.has(ALLIANCE)
	return state


static func _protected(pair: Dictionary) -> bool:
	for kind in PROTECTED:
		if pair.treaties.has(kind):
			return true
	return false


func at_war(actor: String, other: String) -> bool:
	var row: Dictionary = _pairs.get(_key(actor, other), {})
	return not row.is_empty() and not row.war.is_empty() and not _protected(row)


## Only an obligation predating the attack can justify entering that war.
## The protected party offers a protectorate to its prospective protector.
func defence_calls(actor: String) -> Array:
	var calls := []
	if not _funds.has(actor):
		return calls
	for ally: String in _funds:
		if actor == ally:
			continue
		var treaties: Dictionary = _pairs[_key(actor, ally)].treaties
		for kind in [DEFENCE, ALLIANCE, PROTECTORATE]:
			var pact: Dictionary = treaties.get(kind, {})
			if pact.is_empty() or (kind == PROTECTORATE and pact.proposer != ally):
				continue
			for rival: String in _funds:
				if rival in [actor, ally]:
					continue
				var war: Dictionary = _pairs[_key(ally, rival)].war
				if (war.get("aggressor") == rival and war.aim != "defend_ally" and pact.sequence < war.sequence
						and not _pairs[_key(actor, rival)].get("answered", {}).has(war.id)):
					var call := {"ally": ally, "aggressor": rival, "war_id": war.id}
					if not calls.has(call):
						calls.append(call)
	calls.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.war_id < b.war_id)
	return calls


func submit(actor: String, request: Variant, minute: int) -> String:
	var error := Command.validate_envelope(request)
	if error != "":
		return error
	if request.actor_id != actor or not _funds.has(actor):
		return "unauthorised"
	if _committed.has(request.id):
		return "duplicate_command"
	var p: Dictionary = request.payload
	if not p.get("other") is String or not p.get("minute") is int:
		return "invalid_payload"
	var other: String = p.other
	var pair: Dictionary = _pairs.get(_key(actor, other), {})
	if pair.is_empty():
		return "invalid_party"
	if pair.revision != request.expected_revision:
		return "stale_revision"
	if p.minute != minute:
		return "stale_time"
	var event := {"id": request.id, "actor": actor, "other": other, "type": request.type,
			"minute": minute, "sequence": _sequence + 1}
	match request.type:
		OFFER, RELEASE:
			error = _offer(pair, p, event)
		ACCEPT, DECLINE, WITHDRAW:
			error = _reply(pair, p, event)
		WAR, DEFEND:
			error = _war(pair, p, event)
		_:
			return "unknown_command"
	if error != "":
		return error
	_sequence += 1
	pair.revision += 1
	_committed[request.id] = true
	event.relation = pair.relation
	pair.history.append(event)
	return ""


func _offer(pair: Dictionary, p: Dictionary, event: Dictionary) -> String:
	if (p.size() != 4 or not p.get("term") is String or p.term not in TERMS
			or not p.get("amount_cr") is int or p.amount_cr < 0 or (p.term == TRIBUTE) != (p.amount_cr > 0)):
		return "invalid_terms"
	var release: bool = event.type == RELEASE
	if release and not pair.treaties.has(p.term):
		return "no_treaty"
	if not pair.offer.is_empty() or (not release and pair.treaties.has(p.term)):
		return "already_pending_or_signed"
	if (p.term == PEACE) != (not pair.war.is_empty()):
		return "wrong_war_state"
	if p.amount_cr > _funds[event.actor]:
		return "insufficient_funds"
	event.term = p.term
	pair.offer = {"id": event.id, "proposer": event.actor, "term": p.term,
			"amount_cr": p.amount_cr, "release": release}
	return ""


func _reply(pair: Dictionary, p: Dictionary, event: Dictionary) -> String:
	var offer: Dictionary = pair.offer
	if p.size() != 3 or offer.is_empty() or not p.get("offer_id") is String or p.offer_id != offer.id:
		return "invalid_offer"
	if (offer.proposer == event.actor) != (event.type == WITHDRAW):
		return "unauthorised"
	if event.type == ACCEPT:
		if offer.release:
			event.ended = [offer.term]
			pair.treaties.erase(offer.term)
		elif offer.term == TRIBUTE:
			if _funds[offer.proposer] < offer.amount_cr:
				return "insufficient_funds"
			_funds[offer.proposer] -= offer.amount_cr
			_funds[event.actor] += offer.amount_cr
			event.amount_cr = offer.amount_cr
		elif offer.term == PEACE:
			event.war_id = pair.war.id
			pair.war = {}
			pair.truce_until = event.minute + TRUCE_MIN
		else:
			# Standing terms run until mutual release or a validated war.
			pair.treaties[offer.term] = {"proposer": offer.proposer, "signatory": event.actor,
					"since_min": event.minute, "sequence": event.sequence, "id": event.id}
		if not offer.release:
			pair.relation = mini(100, pair.relation + 10)
	event.offer_id = offer.id
	event.term = offer.term
	pair.offer = {}
	return ""


func _war(pair: Dictionary, p: Dictionary, event: Dictionary) -> String:
	if not pair.war.is_empty() or event.minute < pair.truce_until:
		return "war_or_truce"
	if event.type == DEFEND:
		if p.size() != 4 or not p.get("ally") is String or not p.get("war_id") is String:
			return "invalid_payload"
		var evidence := {"ally": p.ally, "aggressor": event.other, "war_id": p.war_id}
		if not defence_calls(event.actor).has(evidence):
			return "invalid_breach"
		pair.get_or_add("answered", {})[p.war_id] = true
		event.evidence = evidence
		event.aim = "defend_ally"
	else:
		if p.size() != 3 or not p.get("aim") is String or p.aim not in AIMS:
			return "invalid_aim"
		if _protected(pair):
			return "protected_treaty"
		event.aim = p.aim
	event.ended = pair.treaties.keys()
	event.ended.sort()
	pair.treaties = {}
	pair.offer = {}
	pair.relation = maxi(-100, pair.relation - 50)
	pair.war = {"id": event.id, "aggressor": event.actor, "aim": event.aim, "sequence": event.sequence}
	return ""
