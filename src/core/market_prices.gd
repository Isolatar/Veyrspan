extends RefCounted
## Whole credits. The same stock transition always uses the same reference
## price in either direction, including when an order is split across fills.

const BPS := 10000


## Clamp (target + 1) / (available + 1) to [0.4, 4] and round half up.
## Stock and catalogue bounds keep all intermediates within signed 64 bits.
@warning_ignore("integer_division")
static func reference_price(base_cr: int, target: int, available: int) -> int:
	var numerator := target + 1
	var denominator := available + 1
	if numerator * 5 < denominator * 2:
		numerator = 2
		denominator = 5
	elif numerator > denominator * 4:
		return 4 * base_cr
	return (2 * base_cr * numerator + denominator) / (2 * denominator)


@warning_ignore("integer_division")
static func _charge(amount: int, rate_bps: int) -> int:
	return (amount * rate_bps + BPS - 1) / BPS


## For an edge between N and N-1 available units, use N on both sides.
## Charge each unit independently so rounding never rewards order splitting.
static func order(row: Dictionary, buying: bool, units: int, tariff_bps: int) -> Dictionary:
	var available: int = row.on_hand - row.reserved
	var direction := 1 if buying else -1
	var gross := 0
	var tariff := 0
	for i in units:
		var edge := available - i if buying else available + i + 1
		var price := reference_price(row.base_price_cr, row.target, edge)
		var unit := price + direction * _charge(price, row.half_spread_bps)
		gross += unit
		tariff += _charge(unit, tariff_bps)
	var remaining := available - direction * units
	return {"gross_cr": gross, "tariff_cr": tariff, "total_cr": gross + direction * tariff,
			"available_after": remaining, "price_after_cr": reference_price(row.base_price_cr, row.target, remaining)}
