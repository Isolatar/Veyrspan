extends RefCounted
## One local market. Entity records are the only stock and title ledger.
## Trusted setup supplies the participants, berths, price list and opening cash.

const BUY := "buy_ship"
const SELL := "sell_ship"
const TRANSFER := "transfer_ship"
const ACTIONS := [BUY, SELL, TRANSFER]
const FIELDS := ["station_id", "ship_id", "from_id", "to_id"]
const MOVE_FIELDS := ["id", "type", "payload", "after_battles", "price_cr", "hull_id"]

var station_id: String
var customer: String
var dealer: String
var stock_id: String
var berths: Dictionary
var hulls: Dictionary
var balances: Dictionary
var moves: Array = []


func _init(config: Dictionary, profiles: Dictionary) -> void:
	station_id = config.station_id
	customer = config.customer
	dealer = config.dealer
	stock_id = config.stock_id
	berths = config.berths.duplicate()
	hulls = profiles.duplicate(true)
	balances = config.balances.duplicate()


## All checks run before touching credits, membership, history or command IDs.
func validate(actor: String, kind: String, payload: Dictionary, entities: Dictionary,
		members: Dictionary, condition: Dictionary, reserved: Dictionary) -> String:
	if actor != customer:
		return "not_customer"
	if kind not in ACTIONS or payload.size() != FIELDS.size() or not payload.has_all(FIELDS):
		return "invalid_payload"
	for key in FIELDS:
		if not payload[key] is String or payload[key].is_empty():
			return "invalid_payload"
	if payload.station_id != station_id or entities[station_id].controller_id != dealer:
		return "yard_unavailable"
	var id: String = payload.ship_id
	var src: String = payload.from_id
	var dst: String = payload.to_id
	if not hulls.has(id) or entities[id].fleet_id != src:
		return "ship_unavailable"
	if src == dst or not berths.has(src) or not berths.has(dst):
		return "invalid_fleet"
	if (src == stock_id) != (kind == BUY) or (dst == stock_id) != (kind == SELL):
		return "invalid_route"
	var owner := dealer if kind == BUY else customer
	var recipient := dealer if kind == SELL else customer
	if entities[id].legal_owner_id != owner:
		return "not_owner"
	if entities[src].legal_owner_id != owner or entities[dst].legal_owner_id != recipient:
		return "fleet_restricted"
	if entities[src].controller_id != owner or entities[dst].controller_id != recipient:
		return "not_controller"
	if reserved.has(src) or reserved.has(dst) or reserved.has(id):
		return "participant_reserved"
	if condition.get(id, {}).get("hull", 1) == 0:
		return "ship_disabled"
	if members.get(dst, []).size() >= berths[dst]:
		return "fleet_full"
	if kind != TRANSFER and balances[recipient] < hulls[id].price_cr:
		return "insufficient_funds" if kind == BUY else "dealer_funds"
	return ""


## Return the new legal owner. Transfer between personal fleets preserves title.
func settle(id: String, kind: String, payload: Dictionary, battle_count: int) -> Dictionary:
	var seller := dealer if kind == BUY else customer
	var buyer := dealer if kind == SELL else customer
	var price: int = 0 if kind == TRANSFER else hulls[payload.ship_id].price_cr
	balances[buyer] -= price
	balances[seller] += price
	moves.append({"id": id, "type": kind, "payload": payload.duplicate(), "after_battles": battle_count,
			"price_cr": price, "hull_id": hulls[payload.ship_id].id})
	return {"command_id": id, "ship_id": payload.ship_id, "from_id": payload.from_id, "to_id": payload.to_id,
			"old_owner_id": seller, "legal_owner_id": buyer, "price_cr": price}


func snapshot() -> Dictionary:
	return {"balances": balances.duplicate(), "moves": moves.duplicate(true)}
