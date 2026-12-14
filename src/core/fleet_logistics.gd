extends RefCounted
## Kestrel upkeep. Whole items live in player inventory. The current supply
## lasts 1,440 campaign minutes, so no fractional day needs floating point.

const FUEL_CAPACITY := 60
const CARGO_CAPACITY := 40
const FUEL_PER_LY := 3
const FUEL_UNIT := 1000000
const MIN_PER_SUPPLY := 1440
const LOW_FUEL := 2 * FUEL_PER_LY * FUEL_UNIT
const LOW_SUPPLIES := 2 * MIN_PER_SUPPLY

var debt_min := 0


static func supply_minutes(player: Dictionary, elapsed: int) -> int:
	return player.supplies * MIN_PER_SUPPLY - elapsed


func advance(player: Dictionary, minutes: int) -> void:
	# Compare before adding to avoid overflowing on a very long time advance.
	if minutes >= supply_minutes(player, debt_min):
		player.supplies = 0
		debt_min = 0
		return
	var used := debt_min + minutes
	@warning_ignore("integer_division")
	player.supplies -= used / MIN_PER_SUPPLY
	debt_min = used % MIN_PER_SUPPLY


## Range is a clear-space upper bound. Use the actual route for storm costs.
static func reserves(fuel_micro: int, supply_min: int, in_space: bool) -> Dictionary:
	var warnings: Array[String] = []
	if fuel_micro <= LOW_FUEL:
		warnings.append("low_fuel")
	if supply_min <= LOW_SUPPLIES:
		warnings.append("low_supplies")
	@warning_ignore("integer_division")
	var range_mly := maxi(0, fuel_micro) * 1000 / (FUEL_UNIT * FUEL_PER_LY)
	return {"range_mly": range_mly, "supply_min": supply_min, "warnings": warnings,
			"stranded": in_space and range_mly == 0, "out_of_supplies": supply_min <= 0}


## A trusted service owns the source inventory and authorises access.
## Validate the whole delivery before touching either balance.
static func transfer(player: Dictionary, stock: Dictionary, payload: Dictionary) -> String:
	if (payload.size() != 5 or not payload.get("source_id") is String
			or payload.source_id.is_empty() or payload.source_id != payload.source_id.strip_edges()
			or not payload.get("fuel") is int or not payload.get("supplies") is int
			or payload.fuel < 0 or payload.supplies < 0 or (payload.fuel == 0 and payload.supplies == 0)):
		return "invalid_payload"
	if (stock.is_read_only() or not stock.get("id") is String or stock.id != payload.source_id
			or not stock.get("fuel") is int or not stock.get("supplies") is int):
		return "invalid_source"
	if payload.fuel > stock.fuel or payload.supplies > stock.supplies:
		return "insufficient_stock"
	if payload.fuel > FUEL_CAPACITY - player.fuel or payload.supplies > CARGO_CAPACITY - player.supplies:
		return "capacity_exceeded"
	stock.fuel -= payload.fuel
	stock.supplies -= payload.supplies
	player.fuel += payload.fuel
	player.supplies += payload.supplies
	return ""
