extends RefCounted
## Private purchase commitments at a receiving market. Cargo is never held
## here. The carrier owns it until a confirmed delivery.

var _orders := {}
var space := {}
var cash_cr := 0
var tariff_cr := 0


func order_for(id: String) -> Dictionary:
	return _orders.get(id, {}).duplicate()


func hold(id: String, order: Dictionary) -> void:
	var key: String = order.commodity_id
	_orders[id] = order.duplicate()
	space[key] = space.get(key, 0) + order.quantity
	cash_cr += order.gross_cr
	tariff_cr += order.tariff_cr


func release(id: String) -> Dictionary:
	var order: Dictionary = _orders.get(id, {})
	if not order.is_empty():
		var key: String = order.commodity_id
		space[key] -= order.quantity
		if space[key] == 0:
			space.erase(key)
		cash_cr -= order.gross_cr
		tariff_cr -= order.tariff_cr
		_orders.erase(id)
	return order


func due(minute: int) -> bool:
	for order in _orders.values():
		if order.arrival_min <= minute:
			return true
	return false


func snapshot() -> Dictionary:
	return _orders.duplicate(true)
