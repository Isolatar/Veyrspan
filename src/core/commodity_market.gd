extends RefCounted
## One site's inventory and till. The simulation supplies the actual local
## trader account separately from the untrusted command, as for resupply.

const Registry := preload("res://src/content/content_registry.gd")
const Command := preload("res://src/core/command.gd")
const Prices := preload("res://src/core/market_prices.gd")
const Production := preload("res://src/core/daily_production.gd")
const Ledger := preload("res://src/core/market_ledger.gd")
const CATALOGUE := "res://content/base/commodities.json"
const BUY := "buy_commodity"
const SELL := "sell_commodity"
const MAX_STOCK := Production.MAX_STOCK
const MAX_ORDER := 10000
const MAX_CR := Production.MAX_CR
const LINE := ["on_hand", "reserved", "target", "legal"]
const ORDER := ["market_id", "commodity_id", "quantity"]

var _id := ""
var _site_id := ""
var _rows := {}
var _cash_cr := 0
var _tariff_bps := 0
var _tariffs_cr := 0
var _updated_min := 0
var _revision := 0
var _committed := {}
var _production: Production
var _ledger := Ledger.new()


static func _within(value: Variant, maximum: int) -> bool:
	return value is int and value >= 0 and value <= maximum


## Trusted opening balances. Stage the complete local assortment before publishing it.
func open(registry: Registry, market_id: String, site_id: String, stock: Dictionary,
		cash_cr: int, tariff_bps: int, minute: int, daily: Dictionary = {}, recipes: Registry = null) -> String:
	if not _id.is_empty():
		return "already_open"
	if (not market_id.is_valid_ascii_identifier() or not site_id.is_valid_ascii_identifier()
			or not _within(cash_cr, MAX_CR) or not _within(tariff_bps, 5000) or minute < 0 or stock.is_empty()):
		return "invalid_market"
	var staged := {}
	for key in registry.ids():
		if not stock.has(key):
			continue
		var item := registry.definition(key)
		if item.kind != "commodity" or item.stage != "prototype":
			return "invalid_commodity"
		var line: Variant = stock[key]
		if (not line is Dictionary or line.size() != LINE.size() or not line.has_all(LINE)
				or not _within(line.on_hand, MAX_STOCK) or not _within(line.reserved, line.on_hand)
				or not _within(line.target, MAX_STOCK) or line.target == 0 or not line.legal is bool):
			return "invalid_stock"
		staged[key] = {"name": item.display_name, "base_price_cr": item.base_price_cr,
				"half_spread_bps": item.half_spread_bps, "updated_min": minute,
				"on_hand": line.on_hand, "reserved": line.reserved, "target": line.target, "legal": line.legal}
	if staged.size() != stock.size():
		return "invalid_commodity"
	if not daily.is_empty():
		var production := Production.new()
		var issue := production.configure(recipes, daily, staged, minute)
		if issue != "":
			return issue
		_production = production
	_ledger.open(staged, cash_cr, _production.deposits if _production != null else {})
	_rows = staged
	_id = market_id
	_site_id = site_id
	_cash_cr = cash_cr
	_tariff_bps = tariff_bps
	_updated_min = minute
	return ""


func _free_storage(key: String) -> int:
	var held := _production.storage_held(key) if _production != null else 0
	return MAX_STOCK - _rows[key].on_hand - held


func _access(actor: String, account: Dictionary) -> String:
	if _id.is_empty() or actor.is_empty() or not account.get("owner_id") is String or account.owner_id != actor:
		return "unauthorised"
	if not account.get("site_id") is String or account.site_id != _site_id:
		return "not_local"
	return ""


## Observer projection excludes the till, tariff receipts and command history.
func local_view(actor: String, account: Dictionary) -> Dictionary:
	if _access(actor, account) != "":
		return {}
	var offers := {}
	for key in _rows:
		var row: Dictionary = _rows[key]
		var available: int = row.on_hand - row.reserved
		var offer := row.duplicate()
		offer.available = available
		offer.price_cr = Prices.reference_price(row.base_price_cr, row.target, available)
		if row.legal and available > 0:
			offer.ask_cr = Prices.order(row, true, 1, _tariff_bps).total_cr
		if row.legal and _free_storage(key) > 0:
			offer.bid_cr = Prices.order(row, false, 1, _tariff_bps).total_cr
		offer.make_read_only()
		offers[key] = offer
	offers.make_read_only()
	var view := {"market_id": _id, "site_id": _site_id, "revision": _revision,
			"tariff_bps": _tariff_bps, "updated_min": _updated_min, "offers": offers}
	view.make_read_only()
	return view


## Check every cargo line, including goods this market does not sell.
static func _space(account: Dictionary) -> int:
	if (account.is_read_only() or not _within(account.get("credits_cr"), MAX_CR)
			or not _within(account.get("capacity"), MAX_STOCK)
			or not account.get("cargo") is Dictionary or account.cargo.is_read_only()):
		return -1
	if (account.cargo.get_typed_key_builtin() not in [TYPE_NIL, TYPE_STRING]
			or account.cargo.get_typed_value_builtin() not in [TYPE_NIL, TYPE_INT]):
		return -1
	var free: int = account.capacity
	for key in account.cargo:
		if not key is String or not _within(account.cargo[key], free):
			return -1
		free -= account.cargo[key]
	return free


func quote(actor: String, account: Dictionary, kind: String, payload: Dictionary) -> Dictionary:
	var plan := _prepare(actor, account, kind, payload)
	plan.make_read_only()
	return plan


func _prepare(actor: String, account: Dictionary, kind: String, payload: Dictionary) -> Dictionary:
	var issue := _access(actor, account)
	if issue != "":
		return {"error_code": issue}
	if kind not in [BUY, SELL]:
		return {"error_code": "unknown_command"}
	if (payload.size() != ORDER.size() or not payload.has_all(ORDER)
			or not payload.market_id is String or not payload.commodity_id is String):
		return {"error_code": "invalid_payload"}
	if payload.market_id != _id:
		return {"error_code": "wrong_market"}
	if not _within(payload.quantity, MAX_ORDER) or payload.quantity == 0:
		return {"error_code": "invalid_quantity"}
	var key: String = payload.commodity_id
	if not _rows.has(key):
		return {"error_code": "unknown_commodity"}
	var row: Dictionary = _rows[key]
	if not row.legal:
		return {"error_code": "restricted"}
	var free := _space(account)
	if free < 0:
		return {"error_code": "invalid_account"}
	var units: int = payload.quantity
	var held: int = account.cargo.get(key, 0)
	var buying := kind == BUY
	if buying:
		if units > row.on_hand - row.reserved:
			return {"error_code": "insufficient_stock"}
		if units > free:
			return {"error_code": "cargo_full"}
	else:
		if units > held:
			return {"error_code": "insufficient_cargo"}
		if units > _free_storage(key):
			return {"error_code": "stock_full"}
	var plan := Prices.order(row, buying, units, _tariff_bps)
	var change: int = units if buying else -units
	plan.credits_after_cr = account.credits_cr - plan.total_cr if buying else account.credits_cr + plan.total_cr
	var till: int = _cash_cr + plan.gross_cr if buying else _cash_cr - plan.gross_cr
	if plan.credits_after_cr < 0:
		return {"error_code": "insufficient_funds"}
	if till < (_production.held_cr() if _production != null else 0):
		return {"error_code": "market_funds"}
	if plan.credits_after_cr > MAX_CR or till > MAX_CR or plan.tariff_cr > MAX_CR - _tariffs_cr:
		return {"error_code": "balance_limit"}
	plan.merge({"error_code": "", "market_id": _id, "commodity_id": key, "quantity": units,
			"type": kind, "revision": _revision, "cargo_after": held + change, "on_hand_after": row.on_hand - change})
	return plan


func submit(actor: String, account: Dictionary, request: Variant, minute: int) -> Dictionary:
	var issue := Command.validate_envelope(request)
	if issue != "":
		return Command.rejected(_revision, issue)
	if request.actor_id != actor:
		return Command.rejected(_revision, "unauthorised")
	if _committed.has(request.id):
		return Command.rejected(_revision, "duplicate_command")
	if request.expected_revision != _revision:
		return Command.rejected(_revision, "stale_revision")
	if minute < _updated_min:
		return Command.rejected(_revision, "stale_time")
	if _production != null and minute >= _production.due_min:
		return Command.rejected(_revision, "settlement_due")
	var plan := _prepare(actor, account, request.type, request.payload)
	if plan.error_code != "":
		return Command.rejected(_revision, plan.error_code)

	# No callbacks or fallible operations after this point.
	var row: Dictionary = _rows[plan.commodity_id]
	row.on_hand = plan.on_hand_after
	row.updated_min = minute
	_updated_min = minute
	_cash_cr += plan.gross_cr if request.type == BUY else -plan.gross_cr
	_tariffs_cr += plan.tariff_cr
	account.credits_cr = plan.credits_after_cr
	account.cargo[plan.commodity_id] = plan.cargo_after
	_committed[request.id] = true
	_revision += 1
	_ledger.record(Ledger.TRADE, _revision, minute, {"command_id": request.id, "actor_id": actor,
			"commodity_id": plan.commodity_id, "quantity": plan.quantity, "to_trader": request.type == BUY,
			"market_change_cr": plan.gross_cr if request.type == BUY else -plan.gross_cr,
			"trader_change_cr": -plan.total_cr if request.type == BUY else plan.total_cr, "tariff_cr": plan.tariff_cr})
	return Command.accepted(_revision, {"type": request.type, "command_id": request.id,
			"entity_ids": [_id, actor], "minute": minute, "payload": plan})


## Trusted scheduler only. A cycle begins with explicit holds and ends exactly
## at the next 1,440-minute boundary. Trading between these steps is allowed.
func reserve_day(minute: int, expected_revision: int) -> Dictionary:
	return _advance_day(false, minute, expected_revision)


func settle_day(minute: int, expected_revision: int) -> Dictionary:
	return _advance_day(true, minute, expected_revision)


func _advance_day(settle: bool, minute: int, expected_revision: int) -> Dictionary:
	if _production == null:
		return Command.rejected(_revision, "no_production")
	if expected_revision != _revision:
		return Command.rejected(_revision, "stale_revision")
	if minute < _updated_min or minute > _production.due_min or (settle and minute != _production.due_min):
		return Command.rejected(_revision, "invalid_time")
	if settle and _production.pending.is_empty():
		return Command.rejected(_revision, "no_reservation")
	if not settle and not _production.pending.is_empty():
		return Command.rejected(_revision, "already_reserved")
	var kind := Ledger.SETTLED if settle else Ledger.RESERVED
	var posting: Dictionary
	if settle:
		posting = _production.settle(_rows)
		_cash_cr -= posting.cost_cr
	else:
		posting = _production.reserve(_rows, _cash_cr, minute)
	_updated_min = minute
	_revision += 1
	_ledger.record(kind, _revision, minute, posting)
	return Command.accepted(_revision, {"type": kind, "entity_ids": [_id], "minute": minute,
			"payload": posting.duplicate(true)})


## Trusted inspection only. Views never receive other parties' transactions.
func ledger() -> Array:
	return _ledger.entries()


func reconcile() -> Dictionary:
	if _id.is_empty():
		return {"balanced": false, "error_code": "not_open"}
	var paid := _production.paid_cr if _production != null else 0
	var deposits := _production.deposits if _production != null else {}
	return _ledger.reconcile(_rows, _cash_cr, _tariffs_cr, paid, deposits)


## Detached, trusted accounting inspection. Not a player view or a campaign save.
func snapshot() -> Dictionary:
	var state := {"market_id": _id, "site_id": _site_id, "revision": _revision, "updated_min": _updated_min,
			"stock": _rows.duplicate(true), "cash_cr": _cash_cr, "tariffs_cr": _tariffs_cr,
			"tariff_bps": _tariff_bps, "commands": _committed.keys()}
	if _production != null:
		state.production = _production.snapshot()
	return state
