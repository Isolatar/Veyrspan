extends RefCounted
## One voyage's immutable policy and ordered rescue history. Battle records
## stay immutable. Restoration applies repairs between their source results.

const MANIFEST := "base:defeat_recovery@1"
const RESCUE := "rescue_flagship"
const STANDARD := "standard"
const PRESETS := {
	"forgiving": {"fee_cr": 0, "hull_percent": 100, "stores_percent": 100},
	STANDARD: {"fee_cr": 2000, "hull_percent": 60, "stores_percent": 50},
	"hardcore": {"fee_cr": 10000, "hull_percent": 30, "stores_percent": 25},
}
const MIN_FUEL := 30
const MIN_SUPPLIES := 3

var preset: String
var ironman: bool
var _claims := []
var _debt_cr := 0
var _pending := ""


func _init(mode: String = STANDARD, single_slot: bool = false) -> void:
	preset = mode
	ironman = single_slot


func observe(result: Dictionary, ship_id: String) -> void:
	if result.ships.get(ship_id, {}).get("status") == "disabled":
		_pending = result.result_id


@warning_ignore("integer_division")
func _hull(row: Dictionary) -> int:
	return maxi(1, row.initial_hull * PRESETS[preset].hull_percent / 100)


@warning_ignore("integer_division")
func preview(player: Dictionary, condition: Dictionary) -> Dictionary:
	var view := {"preset": preset, "ironman": ironman, "pending": not _pending.is_empty(),
			"debt_cr": _debt_cr, "rescues": _claims.size()}
	if _pending.is_empty():
		return view
	var rule: Dictionary = PRESETS[preset]
	var paid := mini(player.credits_cr, rule.fee_cr)
	var fuel: int = player.fuel * rule.stores_percent / 100
	var supplies: int = player.supplies * rule.stores_percent / 100
	view.merge({"result_id": _pending, "ship_id": player.ship_id,
			"fee_cr": rule.fee_cr, "paid_cr": paid, "debt_after_cr": _debt_cr + rule.fee_cr - paid,
			"hull_after": _hull(condition[player.ship_id]), "fuel_lost": player.fuel - fuel,
			"supplies_lost": player.supplies - supplies, "fuel_after": maxi(MIN_FUEL, fuel),
			"supplies_after": maxi(MIN_SUPPLIES, supplies)})
	return view


func _repair(condition: Dictionary, ship_id: String, command_id: String, credits: int) -> void:
	var ship: Dictionary = condition[ship_id].duplicate(true)
	ship.hull = _hull(ship)
	ship.status = "recovered"
	ship.wreck_id = ""
	condition[ship_id] = ship
	_debt_cr += maxi(0, PRESETS[preset].fee_cr - credits)
	_claims.append({"command_id": command_id, "result_id": _pending, "credits_before_cr": credits})
	_pending = ""


func settle(player: Dictionary, condition: Dictionary, command_id: String, quote: Dictionary) -> void:
	_repair(condition, player.ship_id, command_id, player.credits_cr)
	player.credits_cr -= quote.paid_cr
	player.fuel = quote.fuel_after
	player.supplies = quote.supplies_after


func snapshot() -> Dictionary:
	if _claims.is_empty() and preset == STANDARD and not ironman:
		return {}
	return {"preset": preset, "ironman": ironman, "claims": _claims.duplicate(true)}


## Replay only against a matching loss. Voyage cash currently changes only
## through rescue. Other inventories also change through navigation and resupply.
func replay(claims: Array, player: Dictionary, condition: Dictionary,
		committed: Dictionary, used: Dictionary) -> bool:
	if _pending.is_empty() or _claims.size() == claims.size():
		return true
	var claim: Dictionary = claims[_claims.size()]
	if (claim.result_id != _pending or not committed.has(claim.command_id)
			or used.has(claim.command_id) or claim.credits_before_cr < 0):
		return false
	if not _claims.is_empty() and claim.credits_before_cr != _closing_cash():
		return false
	used[claim.command_id] = true
	_repair(condition, player.ship_id, claim.command_id, claim.credits_before_cr)
	return true


func _closing_cash() -> int:
	return maxi(0, _claims.back().credits_before_cr - PRESETS[preset].fee_cr)


func matches(claims: Array, credits: int) -> bool:
	return _claims == claims and (_claims.is_empty() or _closing_cash() == credits)
