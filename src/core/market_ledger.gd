extends RefCounted
## Private site journal. Rebuild the expected balances from postings, then
## compare against the owning market rather than trusting a running total.

const RESERVED := "production_reserved"
const SETTLED := "production_settled"
const BOOKED := "freight_booked"
const RELEASED := "freight_released"
const TRADE := "trade"

var _opening := {}
var _entries := []


func open(rows: Dictionary, cash_cr: int, deposits: Dictionary) -> void:
	_opening = {"cash_cr": cash_cr, "deposits": deposits.duplicate(), "stock": {}}
	for key in rows:
		_opening.stock[key] = {"on_hand": rows[key].on_hand, "reserved": rows[key].reserved}


func record(kind: String, revision: int, minute: int, posting: Dictionary) -> void:
	_entries.append({"type": kind, "revision": revision, "minute": minute, "data": posting.duplicate(true)})


func entries() -> Array:
	return _entries.duplicate(true)


func reconcile(rows: Dictionary, cash_cr: int, tariffs_cr: int, paid_cr: int, deposits: Dictionary,
		inbound: Dictionary = {}) -> Dictionary:
	var booked := {}
	var stock := {}
	for key in _opening.stock:
		stock[key] = {"opening": _opening.stock[key].on_hand, "produced": 0, "inputs": 0,
				"consumed": 0, "imports": 0, "exports": 0, "unmet": 0}
	var held := {}
	var extracted := {}
	var trader_change := 0
	var expected_cash: int = _opening.cash_cr
	var expected_paid := 0
	var expected_tax := 0
	for entry in _entries:
		var data: Dictionary = entry.data
		match entry.type:
			RESERVED:
				held = data.inputs
			SETTLED:
				held = {}
				for key in data.outputs:
					stock[key].produced += data.outputs[key]
				for key in data.inputs:
					stock[key].inputs += data.inputs[key]
				for key in data.consumed:
					stock[key].consumed += data.consumed[key]
				for key in data.unmet:
					stock[key].unmet += data.unmet[key]
				for key in data.extraction:
					extracted[key] = extracted.get(key, 0) + data.extraction[key]
				expected_paid += data.cost_cr
				expected_cash -= data.cost_cr
			BOOKED:
				booked[data.shipment_id] = data.order
			RELEASED:
				booked.erase(data.shipment_id)
			TRADE:
				if data.get("delivery_id", "") != "":
					booked.erase(data.delivery_id)
				var line: Dictionary = stock[data.commodity_id]
				if data.to_trader:
					line.exports += data.quantity
				else:
					line.imports += data.quantity
				trader_change += data.trader_change_cr
				expected_cash += data.market_change_cr
				expected_tax += data.tariff_cr
	var balanced := booked == inbound and expected_cash == cash_cr and expected_tax == tariffs_cr and expected_paid == paid_cr
	for key in stock:
		var row: Dictionary = stock[key]
		row.closing = rows[key].on_hand
		row.expected = row.opening + row.produced + row.imports - row.inputs - row.consumed - row.exports
		row.reserved = rows[key].reserved
		var reserved: int = _opening.stock[key].reserved + held.get(key, 0)
		if row.expected != row.closing or row.reserved != reserved or reserved < 0 or reserved > row.closing:
			balanced = false
	var reserves := {}
	for key in _opening.deposits:
		var initial: int = _opening.deposits[key]
		var used: int = extracted.get(key, 0)
		reserves[key] = {"opening": initial, "extracted": used, "closing": deposits[key]}
		if initial - used != deposits[key] or deposits[key] < 0:
			balanced = false
	var difference: int = cash_cr + tariffs_cr + paid_cr + trader_change - _opening.cash_cr
	return {"balanced": balanced and difference == 0, "entries": _entries.size(), "stock": stock, "deposits": reserves,
			"opening_cr": _opening.cash_cr, "cash_cr": cash_cr, "paid_cr": paid_cr, "tariffs_cr": tariffs_cr,
			"trader_change_cr": trader_change, "difference_cr": difference}
