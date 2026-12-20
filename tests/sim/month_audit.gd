extends RefCounted
## Independent, cumulative checks across both markets and the off-market balances.
## Goods in transit, docked cargo and ship stores remain part of physical inventory.

const Freight := preload("res://src/sim/freight_service.gd")
const FUEL := "base:fuel"
const SUPPLIES := "base:supplies"


static func inventory(markets: Array, fleets: Array, merchant: Dictionary) -> Dictionary:
	var money := {"tills": 0, "tariffs": 0, "operations": 0, "merchant": merchant.credits_cr, "couriers": 0}
	var goods := {}
	var wallets := {}
	for key in markets[0].stock:
		goods[key] = {"ports": 0, "cargo": merchant.cargo.get(key, 0), "stores": 0}
	for market in markets:
		money.tills += market.cash_cr
		money.tariffs += market.tariffs_cr
		money.operations += market.paid_cr
		for key in goods:
			goods[key].ports += market.stock[key].closing
	for fleet in fleets:
		wallets[fleet.id] = fleet.credits_cr
		money.couriers += fleet.credits_cr
		goods[FUEL].stores += fleet.fuel
		goods[SUPPLIES].stores += fleet.supplies
		for key in fleet.cargo:
			goods[key].cargo += fleet.cargo[key]
	for row in goods.values():
		row.total = row.ports + row.cargo + row.stores
	var total := 0
	for amount in money.values():
		total += amount
	money.total = total
	return {"money": money, "goods": goods, "wallets": wallets}


## Check the buyer's actual settlements against the carrier's journal, by ID.
## All dispatches must end in one sale, a release, or a matching live reservation.
static func _shipments(markets: Array, events: Array, fleets: Array, wallets: Dictionary) -> Dictionary:
	var pending := {}
	var paid := {}
	for market in markets:
		for id in market.snapshot().inbound:
			if pending.has(id):
				return {"error_code": "duplicate_hold"}
			pending[id] = market.site_id()
		for entry in market.ledger():
			var id: String = entry.data.get("delivery_id", "")
			if id == "":
				continue
			if paid.has(id):
				return {"error_code": "duplicate_payment"}
			paid[id] = {"port": market.site_id(), "key": entry.data.commodity_id,
					"quantity": entry.data.quantity, "payout": entry.data.trader_change_cr, "minute": entry.minute}
	var orders := {}
	var losses := {FUEL: 0, SUPPLIES: 0}
	var delivered := 0
	var cancelled := 0
	var destroyed := 0
	var spending := {}
	for event in events:
		var id: String = event.id
		var actor: String = event.fleet_id
		var data: Dictionary = event.payload
		spending[actor] = spending.get(actor, 0)
		match event.type:
			Freight.SEND:
				orders[id] = data.shipment
				spending[actor] += data.shipment.purchase_cr
			Freight.RESUPPLY:
				spending[actor] += data.total_cr
			Freight.CANCEL:
				if not orders.erase(data.shipment_id):
					return {"error_code": "unexpected_cancellation"}
				cancelled += 1
			"convoy_destroyed":
				if not orders.erase(id):
					return {"error_code": "unexpected_loss"}
				destroyed += 1
				losses[FUEL] += data.fuel
				losses[SUPPLIES] += data.supplies
				for key in data.cargo:
					losses[key] = losses.get(key, 0) + data.cargo[key]
			"freight_delivered":
				if not orders.has(id) or not paid.has(id):
					return {"error_code": "unmatched_delivery"}
				var shipment: Dictionary = orders[id]
				var payment: Dictionary = paid[id]
				if (data.quantity != shipment.quantity or data.commodity_id != shipment.commodity_id
						or shipment.fleet_id != actor or shipment.arrival_min != event.minute or event.minute != payment.minute
						or shipment.destination_id != payment.port or payment.key != shipment.commodity_id
						or payment.quantity != shipment.quantity or payment.payout != shipment.payout_cr
						or data.payout_cr != payment.payout):
					return {"error_code": "incorrect_delivery"}
				spending[actor] -= payment.payout
				orders.erase(id)
				paid.erase(id)
				delivered += 1
	if not paid.is_empty() or pending.size() != orders.size():
		return {"error_code": "orphan_payment_or_hold"}
	for fleet in fleets:
		if fleet.credits_cr != wallets[fleet.id] - spending.get(fleet.id, 0):
			return {"error_code": "wallet_mismatch"}
		var id: String = fleet.active_id
		if id == "":
			continue
		if not orders.has(id) or orders[id].fleet_id != fleet.id or pending.get(id) != orders[id].destination_id:
			return {"error_code": "missing_hold"}
		var shipment: Dictionary = orders[id]
		if fleet.cargo.get(shipment.commodity_id, 0) < shipment.quantity:
			return {"error_code": "missing_cargo"}
		orders.erase(id)
	if not orders.is_empty():
		return {"error_code": "missing_carrier"}
	return {"error_code": "", "delivered": delivered, "cancelled": cancelled, "destroyed": destroyed,
			"in_transit": pending.size(), "losses": losses}


static func close(opening: Dictionary, markets: Array, fleets: Array, merchant: Dictionary, events: Array) -> Dictionary:
	var reports := []
	for market in markets:
		var report: Dictionary = market.reconcile()
		if not report.balanced:
			return {"error_code": "unbalanced_market"}
		reports.append(report)
	var freight := _shipments(markets, events, fleets, opening.wallets)
	if freight.error_code != "":
		return freight
	var closing := inventory(reports, fleets, merchant)
	if closing.money.total != opening.money.total:
		return {"error_code": "unbalanced_credits"}
	for key in closing.goods:
		var row: Dictionary = closing.goods[key]
		row.opening = opening.goods[key].total
		row.produced = 0
		row.inputs = 0
		row.consumed = 0
		row.unmet = 0
		row.upkeep = 0
		row.lost = freight.losses.get(key, 0)
		for report in reports:
			var stock: Dictionary = report.stock[key]
			if report.deposits.has(key) and report.deposits[key].extracted != stock.produced:
				return {"error_code": "extraction_mismatch"}
			row.produced += stock.produced
			row.inputs += stock.inputs
			row.consumed += stock.consumed
			row.unmet += stock.unmet
		for fleet in fleets:
			if key == FUEL:
				row.upkeep += fleet.fuel_burned
			elif key == SUPPLIES:
				row.upkeep += fleet.supplies_used
		if row.opening + row.produced - row.inputs - row.consumed - row.upkeep - row.lost != row.total:
			return {"error_code": "unbalanced_" + key}
	return {"error_code": "", "markets": reports, "freight": freight, "money": closing.money, "goods": closing.goods}
