extends RefCounted
## One claim per wreck. Only surveyed Exchange releases and the customer's
## own disabled ships enter this ledger. Contents are derived from actual fits.

const Clock := preload("res://src/core/campaign_clock.gd")
const STRIP := "salvage_parts"
const RECOVER := "recover_hull"
const ACTIONS := [STRIP, RECOVER]
const MATERIAL := "base:ship_components"

var opening: bool
var legacy_battles: int
var _rules: Dictionary
var _hulls: Dictionary
var _fits: Dictionary
var _wrecks := {}
var _equipment := {}
var _settled_at := []


func _init(rules: Dictionary, hulls: Dictionary, fits: Dictionary, condition: Dictionary,
		fresh: bool, prior: int) -> void:
	_rules = rules
	_hulls = hulls
	_fits = fits
	opening = fresh
	legacy_battles = prior
	if fresh:
		for key in rules.intake:
			var spec: Dictionary = rules.intake[key]
			condition[spec.ship_id] = {"hull": 0}
			_register(key, spec.ship_id, spec.expires_min)


func _register(key: String, id: String, expires: int) -> void:
	var lots := {}
	for slot in _fits[id]:
		var definition: String = _fits[id][slot]
		if _rules.lots.has(definition):
			lots[slot] = _lot(definition)
	lots["frames"] = _lot(MATERIAL)
	_wrecks[key] = {"ship_id": id, "model": _hulls[id].display_name,
			"hull_class": _hulls[id].hull_class, "expires_min": expires,
			"lots": lots, "claim": ""}


func _lot(definition: String) -> Dictionary:
	var item: Dictionary = _rules.lots[definition].duplicate()
	item.definition_id = definition
	return item


func settle_battle(result: Dictionary, customer: String, index: int, minute: int) -> void:
	if index < legacy_battles:
		return
	_settled_at.append(str(minute))
	for id in result.ships:
		var row: Dictionary = result.ships[id]
		if row.hull == 0 and row.legal_owner_id == customer and row.controller_id == customer:
			var ttl := mini(_rules.lifetime, Clock.MAX_MINUTE - minute)
			_register(row.wreck_id, id, minute + ttl)


func active() -> bool:
	return opening or not _settled_at.is_empty()


func snapshot() -> Dictionary:
	var state := [_wrecks, _equipment, _settled_at]
	return {"opening": opening, "legacy_battles": str(legacy_battles), "settled_at": _settled_at.duplicate(),
			"digest": JSON.stringify(state, "", true, true).sha256_text()}


func view(minute: int) -> Dictionary:
	var available := {}
	var closed := []
	var expired := 0
	var claimed := 0
	for key in _wrecks:
		var wreck: Dictionary = _wrecks[key]
		if wreck.claim != "":
			claimed += 1
		elif minute >= wreck.expires_min:
			expired += 1
		else:
			available[key] = wreck.duplicate(true)
			continue
		closed.append({"ship_id": wreck.ship_id, "model": wreck.model, "claim": wreck.claim})
	return {"wrecks": available, "closed": closed, "expired": expired, "claimed": claimed,
			"equipment": _equipment.duplicate(true), "minute": minute}


## Rank by value per cargo unit with stable tie-breaking. The materials
## priority reserves room for the component pack before ranking equipment.
static func recommend(lots: Dictionary, capacity: int, materials_first: bool) -> Array:
	var keys := lots.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		if materials_first and (a == "frames" or b == "frames") and a != b:
			return a == "frames"
		var difference: int = lots[a].value_cr * lots[b].cargo - lots[b].value_cr * lots[a].cargo
		return a < b if difference == 0 else difference > 0)
	var items := []
	for key in keys:
		if lots[key].cargo <= capacity:
			items.append(key)
			capacity -= lots[key].cargo
	return items


func capacity(members: Array, condition: Dictionary, supplies: int) -> int:
	var free := -supplies
	for id in members:
		if condition.get(id, {}).get("hull", 1) > 0:
			free += _hulls[id].cargo
	return clampi(free, 0, _rules.hold)


## The order carries only IDs. Re-evaluate the entire selection and all
## resource and title checks even if the player already saw a valid quote.
func quote(kind: String, payload: Dictionary, minute: int, context: Dictionary) -> Dictionary:
	if (kind not in ACTIONS or not payload.get("wreck_id") is String
			or not payload.get("fleet_id") is String or payload.size() != (3 if kind == STRIP else 2)):
		return {"error_code": "invalid_payload"}
	var fleet: String = payload.fleet_id
	var wreck: Dictionary = _wrecks.get(payload.wreck_id, {})
	if wreck.is_empty() or wreck.claim != "":
		return {"error_code": "wreck_unavailable"}
	if minute >= wreck.expires_min:
		return {"error_code": "wreck_expired"}
	var id: String = wreck.ship_id
	var ship: Dictionary = context.entities[id]
	var src: String = ship.fleet_id
	if not context.stores.has(fleet) or context.entities[fleet].controller_id != context.actor:
		return {"error_code": "not_controller"}
	var intake: bool = _rules.intake.has(payload.wreck_id)
	if (ship.legal_owner_id != (context.dealer if intake else context.actor)
			or context.entities[fleet].legal_owner_id != context.actor):
		return {"error_code": "not_owner"}
	if context.reserved.has(id) or context.reserved.has(src) or context.reserved.has(fleet):
		return {"error_code": "participant_reserved"}
	if context.condition.get(id, {}).get("hull") != 0:
		return {"error_code": "wreck_unavailable"}
	var members: Array = context.members.get(fleet, [])
	var supplies: int = context.stores[fleet].supplies
	var plan := {"ship_id": id, "wreck_id": payload.wreck_id, "fleet_id": fleet, "from_id": src,
			"price_cr": 0, "cargo": 0, "capacity": capacity(members, context.condition, supplies),
			"supplies": _rules.strip_supplies, "items": [], "error_code": ""}
	if kind == STRIP:
		if not payload.get("items") is Array or payload.items.is_empty():
			return {"error_code": "empty_selection"}
		for slot in payload.items:
			if not slot is String or not wreck.lots.has(slot) or slot in plan.items:
				return {"error_code": "invalid_selection"}
			plan.items.append(slot)
			plan.cargo += wreck.lots[slot].cargo
		plan.items.sort()
		if plan.cargo > plan.capacity:
			plan.error_code = "cargo_full"
	else:
		plan.price_cr = _rules.tow_price_cr
		plan.supplies = _rules.tow_supplies
		plan.hull = maxi(1, floori(_hulls[id].hull_hp * _rules.recovery_percent / 100.0))
		if fleet != src and members.size() >= context.berths[fleet]:
			plan.error_code = "fleet_full"
		elif context.credits < plan.price_cr:
			plan.error_code = "insufficient_funds"
	if supplies < plan.supplies:
		plan.error_code = "insufficient_supplies"
	return plan


## Settlement is synchronous and runs only after quote succeeds. A stripped
## ship is retired and loses its fit. A tow retains the original fit and ID.
func settle(kind: String, plan: Dictionary, condition: Dictionary) -> int:
	var wreck: Dictionary = _wrecks[plan.wreck_id]
	var id: String = plan.ship_id
	var components := 0
	if kind == STRIP:
		for slot in plan.items:
			var lot: Dictionary = wreck.lots[slot]
			if lot.definition_id == MATERIAL:
				components += lot.quantity
			else:
				_equipment[lot.definition_id] = _equipment.get(lot.definition_id, 0) + lot.quantity
		_fits[id] = {}
	else:
		var state: Dictionary = condition[id].duplicate(true)
		state.hull = plan.hull
		if state.has("status"):
			state.status = "recovered"
			state.wreck_id = ""
		condition[id] = state
	wreck.claim = kind
	wreck.lots = {}
	return components
