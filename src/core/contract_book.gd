extends RefCounted
## One campaign's sponsor budgets and unclaimed offers. Only the scheduler
## assesses needs. A sponsor can withdraw an offer but cannot set its price.

const Market := preload("res://src/core/commodity_market.gd")
const Registry := Market.Registry
const Command := Market.Command
const Clock := preload("res://src/core/campaign_clock.gd")
const CATALOGUE := "res://content/base/contracts.json"
const CANCEL := "cancel_offer"
const FIELDS := ["sponsor_id", "template_id", "target_id", "subject_id", "quantity", "inbound", "until_min"]

var _templates := {}
var _accounts := {}
var _needs := {}
var _journal := []
var _committed := {}
var _serial := 0
var _revision := 0
var _minute := 0


## Finite scenario appropriations, separate from the market's goods purchases.
func configure(registry: Registry, budgets: Dictionary) -> String:
	if not _accounts.is_empty() or budgets.is_empty() or registry == null:
		return "invalid_setup"
	var templates := {}
	for id: String in Registry.Validation.CONTRACT_OBJECTIVES:
		var row := registry.definition(id)
		if row.get("kind") != "contract_template":
			return "missing_template"
		templates[id] = row
	var accounts := {}
	for id in budgets:
		if (not id is String or not id.is_valid_ascii_identifier() or not budgets[id] is int
				or budgets[id] < 0 or budgets[id] > Market.MAX_CR):
			return "invalid_budget"
		accounts[id] = {"available_cr": budgets[id], "escrow_cr": 0}
	_templates = templates
	_accounts = accounts
	return ""


func revision() -> int:
	return _revision


func account(sponsor: String) -> Dictionary:
	var view: Dictionary = _accounts.get(sponsor, {}).duplicate()
	view.make_read_only()
	return view


## Public terms only. Never publish unfunded needs, inbound orders or budgets.
func offers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for need: Dictionary in _needs.values():
		if need.state == "open":
			var terms: Dictionary = need.terms.duplicate()
			terms.state = need.state
			terms.make_read_only()
			result.append(terms)
	result.make_read_only()
	return result


## Private scheduler diagnostics. Each escrow delta has an equal opposite
## change to sponsor cash. Closed offers remain traceable by instance ID.
func journal() -> Array:
	return _journal.duplicate(true)


func needs() -> Dictionary:
	return _needs.duplicate(true)


func _valid(row: Variant, minute: int) -> bool:
	if (not row is Dictionary or row.size() != FIELDS.size() or not row.has_all(FIELDS)
			or not row.sponsor_id is String or not _accounts.has(row.sponsor_id)
			or not row.template_id is String or not _templates.has(row.template_id)
			or not row.target_id is String or row.target_id.is_empty() or row.target_id.strip_edges() != row.target_id
			or not row.subject_id is String or row.subject_id.strip_edges() != row.subject_id
			or not row.quantity is int or row.quantity < 1
			or row.quantity > Market.MAX_STOCK or not row.inbound is int
			or row.inbound < 0 or row.inbound > Market.MAX_STOCK
			or not row.until_min is int or row.until_min <= minute):
		return false
	if row.template_id == "base:deliver_shortage":
		return row.subject_id != ""
	if row.quantity != 1 or row.inbound != 0:
		return false
	return (row.subject_id != "") == (row.template_id in ["base:escort_convoy", "base:recover_wreck"])


## A complete, trusted assessment. Validate the entire set before releasing
## funds. Repeated observations of one problem do not reset its deadline.
func assess(rows: Array, minute: int, expected_revision: int) -> String:
	if _accounts.is_empty():
		return "not_configured"
	if expected_revision != _revision:
		return "stale_revision"
	if minute < _minute:
		return "stale_time"
	var current := {}
	for row in rows:
		if not _valid(row, minute):
			return "invalid_need"
		var key := JSON.stringify([row.sponsor_id, row.template_id, row.target_id, row.subject_id])
		if current.has(key) and current[key] != row:
			return "conflicting_need"
		current[key] = row.duplicate()
	current.sort()
	var changed := minute != _minute
	_minute = minute
	# Expiration wins ties. Release closed or excess reservations before
	# allocating scarce funds in canonical need-key order.
	for key in _needs.keys():
		var need: Dictionary = _needs[key]
		if need.state == "open" and minute >= need.terms.deadline_min:
			_close(need, "expired", "deadline")
			changed = true
		if not current.has(key):
			if need.state == "open":
				_close(need, "cancelled", "need_resolved")
			_needs.erase(key)
			changed = true
			continue
		var row: Dictionary = current[key]
		if need.fact != row:
			need.fact = row
			changed = true
			if need.state == "open":
				need.terms.deadline_min = mini(need.terms.deadline_min, row.until_min)
				if row.quantity < need.terms.quantity:
					_resize(need, row.quantity, "reduced")
	for key in current:
		if not _needs.has(key):
			_needs[key] = {"fact": current[key], "state": "waiting", "terms": {}}
			changed = true
		if _fund(_needs[key]):
			changed = true
	_needs.sort()
	if changed:
		_revision += 1
	return ""


func _fund(need: Dictionary) -> bool:
	if need.state not in ["waiting", "open"]:
		return false
	var fact: Dictionary = need.fact
	var template: Dictionary = _templates[fact.template_id]
	var quantity: int = fact.quantity - fact.inbound
	# A replacement in transit can prevent new work. It cannot cancel an
	# existing promise before goods physically arrive.
	var extra: int = quantity - need.terms.get("quantity", 0)
	if extra <= 0 or extra * template.fee_cr > _accounts[fact.sponsor_id].available_cr:
		return false
	if need.state == "open":
		_resize(need, quantity, "increased")
		return true
	var duration := mini(template.duration_min, fact.until_min - _minute)
	_serial += 1
	need.state = "open"
	need.terms = {"id": "contract_%d" % _serial, "template_id": fact.template_id,
			"sponsor_id": fact.sponsor_id, "target_id": fact.target_id, "subject_id": fact.subject_id,
			"objective": template.objective, "opened_min": _minute, "deadline_min": _minute + duration,
			"quantity": 0, "fee_cr": template.fee_cr, "escrow_cr": 0}
	_resize(need, quantity, "published")
	return true


func _resize(need: Dictionary, quantity: int, reason: String, command_id := "") -> void:
	var terms: Dictionary = need.terms
	var reserve: int = quantity * terms.fee_cr if need.state == "open" else 0
	var delta: int = reserve - terms.escrow_cr
	var funds: Dictionary = _accounts[terms.sponsor_id]
	funds.available_cr -= delta
	funds.escrow_cr += delta
	terms.quantity = quantity
	terms.escrow_cr += delta
	_journal.append({"contract_id": terms.id, "command_id": command_id, "sponsor_id": terms.sponsor_id,
			"template_id": terms.template_id, "deadline_min": terms.deadline_min,
			"target_id": terms.target_id, "subject_id": terms.subject_id, "minute": _minute, "state": need.state,
			"reason": reason, "quantity": quantity, "escrow_delta_cr": delta, "available_cr": funds.available_cr})


func _close(need: Dictionary, state: String, reason: String, command_id := "") -> void:
	need.state = state
	_resize(need, need.terms.quantity, reason, command_id)


func submit(actor: String, request: Variant) -> Dictionary:
	var issue := Command.validate_envelope(request)
	if issue != "":
		return Command.rejected(_revision, issue)
	if request.actor_id != actor or not _accounts.has(actor):
		return Command.rejected(_revision, "unauthorised")
	if _committed.has(request.id):
		return Command.rejected(_revision, "duplicate_command")
	if request.expected_revision != _revision:
		return Command.rejected(_revision, "stale_revision")
	if request.type != CANCEL:
		return Command.rejected(_revision, "unknown_command")
	var payload: Dictionary = request.payload
	if payload.size() != 2 or not payload.get("contract_id") is String or not payload.get("expected_min") is int:
		return Command.rejected(_revision, "invalid_payload")
	if payload.expected_min != _minute:
		return Command.rejected(_revision, "stale_time")
	for need: Dictionary in _needs.values():
		if need.state != "open" or need.terms.id != payload.contract_id:
			continue
		if need.terms.sponsor_id != actor:
			return Command.rejected(_revision, "unauthorised")
		_close(need, "cancelled", "sponsor_withdrawal", request.id)
		_committed[request.id] = true
		_revision += 1
		return Command.accepted(_revision, _journal.back().duplicate())
	return Command.rejected(_revision, "not_open")
