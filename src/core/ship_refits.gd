extends RefCounted
## The exchange supplies complete weapon swaps. Installed systems and the
## ship's identity, ammunition, damage and crew are outside this transaction.

const Registry := preload("res://src/content/content_registry.gd")
const INSTALL := "exchange_weapon"
const FIELDS := ["station_id", "ship_id", "slot_id", "definition_id"]

var _registry: Registry
var _fits: Dictionary
var _stock := {}
var _weapons := {}
var _history := {}
var _fee: int


func _init(registry: Registry, fits: Dictionary, rules: Dictionary) -> void:
	_registry = registry
	_fits = fits
	_fee = rules.fee_cr
	for key in registry.ids():
		var item := registry.definition(key)
		if item.kind == "weapon":
			_weapons[key] = item
			_stock[key] = rules.copies


func _preview(id: String, hull: Dictionary, slot: String = "", replacement: String = "") -> Dictionary:
	var lines := []
	for key in _fits[id]:
		lines.append({"slot_id": key, "definition_id": replacement if key == slot else _fits[id][key]})
	return _registry.preview_fit(hull.id, lines)


func inspect_ship(id: String, hull: Dictionary) -> Dictionary:
	var result := _preview(id, hull)
	result.history = _history.get(id, []).duplicate(true)
	result.slots = {}
	for slot in _fits[id]:
		if _weapons.has(_fits[id][slot]):
			result.slots[slot] = hull.slots[slot]
	return result


func armed(id: String, ammo: Dictionary) -> bool:
	for slot in _fits[id]:
		var item: Dictionary = _weapons.get(_fits[id][slot], {})
		if not item.is_empty() and item.family != "point_defence" and ammo.get(slot, 1) > 0:
			return true
	return false


func catalogue() -> Dictionary:
	return {"fee_cr": _fee, "stock": _stock.duplicate(), "weapons": _weapons.duplicate(true)}


func quote(id: String, hull: Dictionary, slot: String, key: String, funds: int) -> Dictionary:
	if not _weapons.has(_fits[id].get(slot, "")):
		return {"error_code": "unknown_hardpoint"}
	if not _weapons.has(key):
		return {"error_code": "unknown_weapon"}
	if _fits[id][slot] == key:
		return {"error_code": "already_installed"}
	var plan := _preview(id, hull, slot, key)
	if plan.error_code != "":
		return plan
	plan.price_cr = _fee
	plan.previous = _fits[id][slot]
	if _stock[key] <= 0:
		plan.error_code = "out_of_stock"
	elif funds < _fee:
		plan.error_code = "insufficient_funds"
	return plan


func apply(payload: Dictionary, plan: Dictionary) -> void:
	var id: String = payload.ship_id
	_stock[plan.previous] += 1
	_stock[payload.definition_id] -= 1
	_fits[id] = plan.installed.duplicate()
	_history.get_or_add(id, []).append({"slot_id": payload.slot_id, "before": plan.previous,
			"after": payload.definition_id, "price_cr": _fee})


func assignments() -> Dictionary:
	var records := {}
	for id in _history:
		records[id] = _fits[id].duplicate()
	return records
