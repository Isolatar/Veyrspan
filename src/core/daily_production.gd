extends RefCounted
## Schedule one simultaneous production cycle against a market's existing rows.
## Allocations are internal to the site. No view can choose a price or payment.

const Registry := preload("res://src/content/content_registry.gd")
const CATALOGUE := "res://content/base/production.json"
const DAY := 1440
const MAX_MINUTE := preload("res://src/core/campaign_clock.gd").MAX_MINUTE
const MAX_STOCK := 1000000
const MAX_CR := 9007199254740991
const SITE_FIELDS := ["facilities", "deposits", "demand"]
const FACILITY_FIELDS := ["recipe_id", "capacity", "workers", "budget_cr", "suitable"]

var due_min := 0
var paid_cr := 0
var deposits := {}
var pending := {}
var _facilities := {}
var _demand := {}


static func _amount(value: Variant, limit: int) -> bool:
	return value is int and value >= 0 and value <= limit


func configure(registry: Registry, config: Dictionary, rows: Dictionary, minute: int) -> String:
	if (registry == null or config.size() != SITE_FIELDS.size() or not config.has_all(SITE_FIELDS)
			or not config.facilities is Dictionary or config.facilities.is_empty()
			or not config.deposits is Dictionary or not config.demand is Dictionary
			or minute > MAX_MINUTE - DAY):
		return "invalid_site"
	for table: Dictionary in [config.deposits, config.demand]:
		for key in table:
			if not key is String or not rows.has(key) or not _amount(table[key], MAX_STOCK):
				return "invalid_site_stock"
	for id in config.facilities:
		var facility: Variant = config.facilities[id]
		if (not id is String or not id.is_valid_ascii_identifier() or not facility is Dictionary
				or facility.size() != FACILITY_FIELDS.size() or not facility.has_all(FACILITY_FIELDS)
				or not facility.recipe_id is String or not facility.suitable is bool
				or not _amount(facility.capacity, MAX_STOCK) or not _amount(facility.workers, MAX_STOCK)
				or not _amount(facility.budget_cr, MAX_CR)):
			return "invalid_facility"
		var recipe := registry.definition(facility.recipe_id)
		if recipe.get("kind") != "production_recipe":
			return "unknown_recipe"
		if not rows.has(recipe.output_id) or not rows.has_all(recipe.inputs.keys()):
			return "unknown_commodity"
		_facilities[id] = {"limits": facility.duplicate(), "recipe": recipe}
	_facilities.sort()
	deposits = config.deposits.duplicate()
	deposits.sort()
	_demand = config.demand.duplicate()
	_demand.sort()
	due_min = minute + DAY
	return ""


func held_cr() -> int:
	return pending.get("cost_cr", 0)


func storage_held(key: String) -> int:
	return pending.get("outputs", {}).get(key, 0)


## Whole batches only. Every constraint is checked before locking any resource.
## Stable facility IDs break ties when sites compete for the same stock.
@warning_ignore("integer_division")
func reserve(rows: Dictionary, cash_cr: int, minute: int, inbound: Dictionary = {}) -> Dictionary:
	var inputs := {}
	var outputs := {}
	var extraction := {}
	var jobs := {}
	var cost := 0
	for id in _facilities:
		var facility: Dictionary = _facilities[id].limits
		var recipe: Dictionary = _facilities[id].recipe
		var key: String = recipe.output_id
		var space: int = MAX_STOCK - rows[key].on_hand - outputs.get(key, 0) - inbound.get(key, 0)
		var limits := {
			"site": facility.capacity if facility.suitable else 0,
			"workers": facility.workers / recipe.workers,
			"budget": facility.budget_cr / recipe.cost_cr,
			"funds": (cash_cr - cost) / recipe.cost_cr,
			"payment_limit": (MAX_CR - paid_cr - cost) / recipe.cost_cr,
			"storage": space / recipe.output_units,
		}
		if recipe.source == "deposit":
			var remaining: int = deposits.get(key, 0) - extraction.get(key, 0)
			limits.deposit = remaining / recipe.output_units
		for item in recipe.inputs:
			var free: int = rows[item].on_hand - rows[item].reserved
			limits[item] = free / recipe.inputs[item]
		var count: int = facility.capacity
		var reason := "capacity" if count == 0 else ""
		for constraint in limits:
			if limits[constraint] < count:
				count = limits[constraint]
				reason = constraint
		var job := {"recipe_id": recipe.id, "source": recipe.source, "batches": count, "limited_by": reason,
				"cost_cr": count * recipe.cost_cr, "inputs": {}, "output_id": key,
				"output_units": count * recipe.output_units}
		jobs[id] = job
		if count == 0:
			continue
		for item in recipe.inputs:
			var used: int = count * recipe.inputs[item]
			job.inputs[item] = used
			inputs[item] = inputs.get(item, 0) + used
			rows[item].reserved += used
			rows[item].updated_min = minute
		outputs[key] = outputs.get(key, 0) + job.output_units
		if recipe.source == "deposit":
			extraction[key] = extraction.get(key, 0) + job.output_units
		cost += job.cost_cr
	pending = {"jobs": jobs, "inputs": inputs, "outputs": outputs, "extraction": extraction, "cost_cr": cost}
	return pending


## Only the owning market can touch the reserved quantities or commit this plan.
func settle(rows: Dictionary) -> Dictionary:
	for key in pending.inputs:
		rows[key].reserved -= pending.inputs[key]
		rows[key].on_hand -= pending.inputs[key]
	for key in pending.extraction:
		deposits[key] -= pending.extraction[key]
	for key in pending.outputs:
		rows[key].on_hand += pending.outputs[key]
	paid_cr += pending.cost_cr
	var consumed := {}
	var unmet := {}
	for key in _demand:
		var amount := mini(_demand[key], rows[key].on_hand - rows[key].reserved)
		rows[key].on_hand -= amount
		consumed[key] = amount
		if amount < _demand[key]:
			unmet[key] = _demand[key] - amount
	for row in rows.values():
		row.updated_min = due_min
	var result := pending
	result.consumed = consumed
	result.unmet = unmet
	pending = {}
	due_min = due_min + DAY if due_min <= MAX_MINUTE - DAY else -1
	return result


func snapshot() -> Dictionary:
	return {"due_min": due_min, "paid_cr": paid_cr, "pending": pending.duplicate(true),
			"deposits": deposits.duplicate(), "demand": _demand.duplicate(true)}
