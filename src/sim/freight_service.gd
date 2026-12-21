extends RefCounted
## Trusted, in-memory logistics scheduler for registered single-Kestrel fleets.
## The caller supplies identity and station access. Commands carry no inventories.

const World := preload("res://src/core/world_state.gd")
const Market := preload("res://src/core/commodity_market.gd")
const Command := World.Command
const Travel := World.Travel
const Logistics := World.Logistics
const SEND := "dispatch_freight"
const CANCEL := "cancel_freight"
const RESUPPLY := "buy_stores"
const SEND_FIELDS := ["expected_min", "fleet_id", "destination_id", "commodity_id", "quantity", "origin_revision",
		"destination_revision"]
const STORE_FIELDS := ["expected_min", "fleet_id", "floor_cr", "fuel", "supplies", "budget_cr", "market_revision"]

var _world: World
var _clock := World.Clock.new()
var _markets := {}
var _positions := {}
var _fleets := {}
var _shipments := {}
var _revision := 0
var _committed := {}
var _log := []


func _init(world: World) -> void:
	_world = world


func serves(world: World) -> bool:
	return world == _world


func register_site(market: Market, position: Vector2i) -> bool:
	if _revision != 0 or now_min() != 0 or market == null:
		return false
	var site := market.site_id()
	if (_world.entity(site).get("kind") != World.Kind.HOLDING or _markets.has(site)
			or _positions.values().has(position) or absi(position.x) > Travel.MAX_COORD or absi(position.y) > Travel.MAX_COORD):
		return false
	for existing in _markets.values():
		if existing.market_id() == market.market_id():
			return false
	_markets[site] = market
	_positions[site] = position
	return true


func site_controller(id: String) -> String:
	return _world.entity(id).get("controller_id", "") if _markets.has(id) else ""


func register_courier(id: String, site: String, credits_cr: int, fuel: int, supplies: int) -> bool:
	if (_revision != 0 or now_min() != 0 or not _markets.has(site) or _fleets.has(id)
			or credits_cr < 0 or credits_cr > Market.MAX_CR or fuel < 0 or fuel > Logistics.FUEL_CAPACITY
			or supplies < 0 or supplies > Logistics.CARGO_CAPACITY):
		return false
	var entity := _world.entity(id)
	var members := _world.fleet_members(id)
	if entity.get("kind") != World.Kind.FLEET or members.size() != 1:
		return false
	var owner: String = entity.legal_owner_id
	if entity.controller_id != owner or _world.entity(members[0]).legal_owner_id != owner:
		return false
	_fleets[id] = {"ship_id": members[0], "account": {"owner_id": owner, "site_id": site, "cargo": {},
			"capacity": Logistics.CARGO_CAPACITY - supplies, "credits_cr": credits_cr},
			"stores": {"fuel": fuel, "supplies": supplies}, "active_id": "", "destroyed": false,
			"fuel_burned": 0, "supplies_used": 0, "route": Travel.new(_positions[site]), "upkeep": Logistics.new()}
	_fleets.sort()
	return true


func revision() -> int:
	return _revision


func now_min() -> int:
	return _clock.now_min()


func _access(actor: String, id: String) -> bool:
	if not _fleets.has(id) or _fleets[id].account.owner_id != actor:
		return false
	var fleet := _world.entity(id)
	var ship := _world.entity(_fleets[id].ship_id)
	return (fleet.controller_id == actor and fleet.legal_owner_id == actor and ship.legal_owner_id == actor
			and ship.fleet_id == id and _world.fleet_members(id).size() == 1)


func fleet_view(actor: String, id: String) -> Dictionary:
	if not _access(actor, id):
		return {}
	var fleet: Dictionary = _fleets[id]
	var view: Dictionary = fleet.account.duplicate(true)
	view.merge(fleet.stores)
	view.merge({"fuel_burned": fleet.fuel_burned, "supplies_used": fleet.supplies_used,
			"id": id, "ship_id": fleet.ship_id, "destroyed": fleet.destroyed, "active_id": fleet.active_id,
			"position_mly": fleet.route.position_at(now_min()), "fuel_debt_micro": fleet.route.debt_at(now_min()),
			"supply_debt_min": fleet.upkeep.debt_min})
	view.cargo.make_read_only()
	view.make_read_only()
	return view


func shipment_view(actor: String, id: String) -> Dictionary:
	if not _shipments.has(id) or _shipments[id].owner_id != actor:
		return {}
	var view: Dictionary = _shipments[id].duplicate()
	view.make_read_only()
	return view


## Only the simulation inspects all notices, including losses.
func journal() -> Array:
	return _log.duplicate(true)


func event_at(index: int) -> Dictionary:
	return _log[index].duplicate(true) if index >= 0 and index < _log.size() else {}


func _record(kind: String, id: String, fleet_id: String, data: Dictionary) -> Dictionary:
	_revision += 1
	var event := {"type": kind, "id": id, "fleet_id": fleet_id, "minute": now_min(),
			"revision": _revision, "payload": data.duplicate(true)}
	_log.append(event)
	return Command.accepted(_revision, event.duplicate(true))


func submit(actor: String, request: Variant) -> Dictionary:
	var issue := Command.validate_envelope(request)
	if issue != "":
		return Command.rejected(_revision, issue)
	if request.actor_id != actor:
		return Command.rejected(_revision, "unauthorised")
	if _committed.has(request.id):
		return Command.rejected(_revision, "duplicate_command")
	if request.expected_revision != _revision:
		return Command.rejected(_revision, "stale_revision")
	var payload: Dictionary = request.payload
	if not payload.get("fleet_id") is String or not _access(actor, payload.fleet_id):
		return Command.rejected(_revision, "unauthorised")
	if not payload.get("expected_min") is int or payload.expected_min != now_min():
		return Command.rejected(_revision, "stale_time")
	var id: String = payload.fleet_id
	var fleet: Dictionary = _fleets[id]
	if fleet.destroyed or _world.battle_state(fleet.ship_id).get("hull", 1) == 0:
		return Command.rejected(_revision, "fleet_destroyed")
	if _world.encounter_for(id) != "":
		return Command.rejected(_revision, "participant_reserved")
	var result: Dictionary
	if request.type == CANCEL:
		result = _cancel(fleet, payload)
	elif fleet.active_id != "":
		return Command.rejected(_revision, "in_transit")
	elif request.type == SEND:
		result = _send(request.id, fleet, payload)
	elif request.type == RESUPPLY:
		result = _resupply(request.id, fleet, payload)
	else:
		return Command.rejected(_revision, "unknown_command")
	if result.error_code != "":
		return Command.rejected(_revision, result.error_code)
	_committed[request.id] = true
	return _record(request.type, request.id, id, result)


## Quote a known route without revealing remote inventories or reserving
## stock. The scheduler checks both revisions again on dispatch.
func quote_dispatch(actor: String, id: String, payload: Dictionary) -> Dictionary:
	var key: Variant = payload.get("fleet_id")
	if not key is String or not _access(actor, key):
		return {"error_code": "unauthorised"}
	var fleet: Dictionary = _fleets[key]
	if (fleet.active_id != "" or fleet.destroyed or _world.encounter_for(key) != ""
			or _world.battle_state(fleet.ship_id).get("hull", 1) == 0):
		return {"error_code": "fleet_unavailable"}
	if payload.get("expected_min") != now_min() or _committed.has(id):
		return {"error_code": "stale_quote"}
	return _send(id, fleet, payload, true)


func _send(id: String, fleet: Dictionary, payload: Dictionary, preview := false) -> Dictionary:
	if (payload.size() != SEND_FIELDS.size() or not payload.has_all(SEND_FIELDS)
			or not payload.destination_id is String or not payload.commodity_id is String
			or not payload.quantity is int or not payload.origin_revision is int
			or not payload.destination_revision is int):
		return {"error_code": "invalid_payload"}
	var account: Dictionary = fleet.account
	var origin: String = account.site_id
	var dest: String = payload.destination_id
	if not _markets.has(dest) or dest == origin:
		return {"error_code": "invalid_destination"}
	var seller: Market = _markets[origin]
	var buyer: Market = _markets[dest]
	if payload.origin_revision != seller.revision() or payload.destination_revision != buyer.revision():
		return {"error_code": "stale_market"}
	var route: Dictionary = fleet.route.plan([_positions[dest]], [], now_min(), fleet.stores.fuel)
	if route.error_code != "":
		return {"error_code": route.error_code}
	var duration: int = route.arrival_min - now_min()
	if duration > Logistics.supply_minutes(fleet.stores, fleet.upkeep.debt_min):
		return {"error_code": "insufficient_supplies"}
	var actor: String = account.owner_id
	var order := {"market_id": seller.market_id(), "commodity_id": payload.commodity_id, "quantity": payload.quantity}
	var purchase := seller.quote(actor, account, Market.BUY, order)
	if purchase.error_code != "":
		return purchase
	var bid := buyer.inbound_quote(id, actor, payload.commodity_id, payload.quantity, now_min(), route.arrival_min)
	if bid.error_code != "":
		return bid
	if bid.total_cr > Market.MAX_CR - purchase.credits_after_cr:
		return {"error_code": "balance_limit"}
	if preview:
		return {"error_code": "", "arrival_min": route.arrival_min, "fuel_micro": route.fuel_micro,
				"purchase_cr": purchase.total_cr, "payout_cr": bid.total_cr}
	# Stage the clock before debiting the source. No scheduled arrival on a rejected load.
	var clock := World.Clock.new()
	if not clock.restore(_clock.snapshot()) or clock.schedule(route.arrival_min, Travel.PRIORITY, id) != OK:
		return {"error_code": "schedule_failed"}
	var loaded := seller.submit(actor, account, {"type": Market.BUY, "actor_id": actor, "id": "load_" + id,
			"expected_revision": payload.origin_revision, "payload": order}, now_min())
	if not loaded.accepted:
		return {"error_code": loaded.error_code}
	buyer.hold_delivery(id, bid, now_min())
	_clock = clock
	fleet.route.start(now_min(), route.legs)
	fleet.active_id = id
	account.site_id = ""
	var shipment := {"id": id, "owner_id": actor, "fleet_id": payload.fleet_id, "ship_id": fleet.ship_id,
			"origin_id": origin, "destination_id": dest, "commodity_id": payload.commodity_id,
			"quantity": payload.quantity, "depart_min": now_min(), "arrival_min": route.arrival_min,
			"purchase_cr": purchase.total_cr, "payout_cr": bid.total_cr, "status": "in_transit"}
	_shipments[id] = shipment
	return {"error_code": "", "shipment": shipment}


func _cancel(fleet: Dictionary, payload: Dictionary) -> Dictionary:
	if payload.size() != 3 or not payload.get("shipment_id") is String:
		return {"error_code": "invalid_payload"}
	if fleet.active_id == "" or fleet.active_id != payload.shipment_id:
		return {"error_code": "no_shipment"}
	var shipment: Dictionary = _shipments[fleet.active_id]
	if shipment.status != "in_transit":
		return {"error_code": "already_cancelled"}
	_markets[shipment.destination_id].release_delivery(shipment.id, "cancelled", now_min())
	shipment.status = "cancelled"
	return {"error_code": "", "shipment_id": shipment.id}


## A trusted loss notification, never a player command. Remove the event as
## well as the actual cargo. The carrier cannot be dispatched again.
func destroy_convoy(id: String, expected_revision: int) -> Dictionary:
	if expected_revision != _revision:
		return Command.rejected(_revision, "stale_revision")
	if not _shipments.has(id) or _shipments[id].status not in ["in_transit", "cancelled", "escorting"]:
		return Command.rejected(_revision, "no_shipment")
	var shipment: Dictionary = _shipments[id]
	var fleet: Dictionary = _fleets[shipment.fleet_id]
	if fleet.active_id != id:
		return Command.rejected(_revision, "no_shipment")
	_clock.cancel_type(id)
	if not shipment.has("escort_of"):
		_markets[shipment.destination_id].release_delivery(id, "destroyed", now_min())
	var loss := {"cargo": fleet.account.cargo.duplicate(), "fuel": fleet.stores.fuel,
			"supplies": fleet.stores.supplies, "position_mly": fleet.route.position_at(now_min()),
			"fuel_debt_micro": fleet.route.debt_at(now_min()), "supply_debt_min": fleet.upkeep.debt_min}
	fleet.route = Travel.new(loss.position_mly)
	fleet.upkeep = Logistics.new()
	fleet.stores = {"fuel": 0, "supplies": 0}
	fleet.account.cargo.clear()
	fleet.destroyed = true
	fleet.active_id = ""
	shipment.status = "destroyed"
	return _record("convoy_destroyed", id, shipment.fleet_id, loss)


func _resupply(id: String, fleet: Dictionary, payload: Dictionary) -> Dictionary:
	if (payload.size() != STORE_FIELDS.size() or not payload.has_all(STORE_FIELDS)
			or not payload.floor_cr is int or payload.floor_cr < 0
			or not payload.budget_cr is int or payload.budget_cr < 0 or not payload.market_revision is int):
		return {"error_code": "invalid_payload"}
	var account: Dictionary = fleet.account
	var market: Market = _markets[account.site_id]
	if payload.market_revision != market.revision():
		return {"error_code": "stale_market"}
	var staged: Dictionary = fleet.stores.duplicate()
	var offers: Dictionary = market.local_view(account.owner_id, account).offers
	var stock := {"id": market.site_id(), "fuel": offers.get("base:fuel", {}).get("available", 0),
			"supplies": offers.get("base:supplies", {}).get("available", 0)}
	var issue := Logistics.transfer(staged, stock, {"source_id": market.site_id(), "fleet_id": payload.fleet_id,
			"expected_min": now_min(), "fuel": payload.fuel, "supplies": payload.supplies})
	if issue != "":
		return {"error_code": issue}
	if staged.supplies + _cargo_units(account) > Logistics.CARGO_CAPACITY:
		return {"error_code": "capacity_exceeded"}
	var ceiling := mini(payload.budget_cr, account.credits_cr - payload.floor_cr)
	var result := market.buy_stores(account.owner_id, account, "stores_" + id, payload.fuel, payload.supplies,
			ceiling, now_min())
	if result.error_code == "":
		fleet.stores = staged
		account.capacity = Logistics.CARGO_CAPACITY - staged.supplies
	return result


static func _cargo_units(account: Dictionary) -> int:
	var units := 0
	for quantity in account.cargo.values():
		units += quantity
	return units


## The daily scheduler advances only as far as the next economic boundary.
## Arrivals at that minute run before production and consumption.
func advance(minutes: int) -> String:
	if minutes < 0 or minutes > World.Clock.MAX_MINUTE - now_min():
		return "invalid_time"
	for market: Market in _markets.values():
		if now_min() + minutes > market.next_settlement():
			return "settlement_due"
	# Never move a courier through an unresolved encounter. A committed
	# disabling result supersedes the queued arrival, even on a large step.
	for id in _fleets:
		if _fleets[id].active_id != "" and _world.encounter_for(id) != "":
			return "participant_reserved"
	for fleet in _fleets.values():
		if fleet.active_id != "" and _world.battle_state(fleet.ship_id).get("hull", 1) == 0:
			destroy_convoy(fleet.active_id, _revision)
	var result := _clock.advance(minutes, _fleets.size() + 1, _arrive, _progress)
	return "" if result.error == OK else "invalid_time"


func _progress(start: int, finish: int) -> void:
	for fleet in _fleets.values():
		if fleet.destroyed:
			continue
		var route: Travel = fleet.route
		# Accumulate whole-unit sinks separately from losses, independent of step size.
		var burn := route.units_spent(finish) - route.units_spent(start)
		var before: int = fleet.stores.supplies
		fleet.stores.fuel -= burn
		fleet.fuel_burned += burn
		fleet.upkeep.advance(fleet.stores, finish - start)
		fleet.supplies_used += before - fleet.stores.supplies
		fleet.account.capacity = Logistics.CARGO_CAPACITY - fleet.stores.supplies


func _arrive(event: Dictionary) -> void:
	var shipment: Dictionary = _shipments[event.type]
	var fleet: Dictionary = _fleets[shipment.fleet_id]
	if fleet.active_id != shipment.id:
		return
	fleet.route.stop(event.tick)
	fleet.account.site_id = shipment.destination_id
	fleet.active_id = ""
	if shipment.has("escort_of"):
		var arrived: bool = _shipments[shipment.escort_of].status == "delivered"
		shipment.status = "escorted" if arrived else "failed"
		_record("escort_arrived" if arrived else "escort_failed", shipment.id, shipment.fleet_id,
				{"shipment_id": shipment.escort_of, "destination_id": shipment.destination_id})
		return
	if shipment.status == "cancelled":
		_record("carrier_docked", shipment.id, shipment.fleet_id, {"site_id": shipment.destination_id})
		return
	var market: Market = _markets[shipment.destination_id]
	if not market.receive_delivery(shipment.id, fleet.account, event.tick):
		market.release_delivery(shipment.id, "rejected", event.tick)
		shipment.status = "rejected"
		_record("delivery_rejected", shipment.id, shipment.fleet_id, {})
		return
	shipment.status = "delivered"
	_record("freight_delivered", shipment.id, shipment.fleet_id, {"quantity": shipment.quantity,
			"commodity_id": shipment.commodity_id, "payout_cr": shipment.payout_cr})


## Trusted scheduler input. Sponsorship follows the registered station operator.
func shortage_report() -> Array[Dictionary]:
	var report: Array[Dictionary] = []
	for site: String in _markets:
		var operator: String = _world.entity(site).controller_id
		for gap: Dictionary in _markets[site].shortages():
			report.append(gap.merged({"sponsor_id": operator, "site_id": site}))
	return report


## Trusted contract scheduler only. A second hull must leave with the
## convoy, pay its own travel costs and survive to the same destination.
func join_escort(actor: String, fleet_id: String, target_id: String, assignment: String) -> String:
	var id := "escort_" + assignment
	var target: Dictionary = _shipments.get(target_id, {})
	if target.get("status") != "in_transit" or target.depart_min != now_min():
		return "convoy_unavailable"
	if not _access(actor, fleet_id) or _world.encounter_for(fleet_id) != "":
		return "fleet_unavailable"
	var fleet: Dictionary = _fleets[fleet_id]
	if (fleet.destroyed or fleet.active_id != "" or fleet.account.site_id != target.origin_id
			or _world.battle_state(fleet.ship_id).get("hull", 1) == 0 or _committed.has(id)):
		return "fleet_unavailable"
	var plan: Dictionary = fleet.route.plan([_positions[target.destination_id]], [], now_min(), fleet.stores.fuel)
	if plan.error_code != "":
		return plan.error_code
	if plan.arrival_min != target.arrival_min or plan.arrival_min - now_min() > Logistics.supply_minutes(
			fleet.stores, fleet.upkeep.debt_min):
		return "insufficient_endurance"
	if _clock.schedule(plan.arrival_min, Travel.PRIORITY, id) != OK:
		return "schedule_failed"
	fleet.route.start(now_min(), plan.legs)
	fleet.active_id = id
	fleet.account.site_id = ""
	_shipments[id] = {"id": id, "fleet_id": fleet_id, "owner_id": actor, "escort_of": target_id,
			"destination_id": target.destination_id, "arrival_min": plan.arrival_min, "status": "escorting"}
	_committed[id] = true
	_record("escort_departed", id, fleet_id, {"shipment_id": target_id})
	return ""


## Trusted scheduler handoff after arrival. Remove the courier from this
## clock before giving the local simulation the actual account and upkeep.
func release_courier(actor: String, id: String, site: String) -> Dictionary:
	if not _access(actor, id) or _world.encounter_for(id) != "":
		return {}
	var fleet: Dictionary = _fleets[id]
	if fleet.active_id != "" or fleet.destroyed or fleet.account.site_id != site:
		return {}
	_fleets.erase(id)
	_record("courier_released", fleet.ship_id, id, {"site_id": site})
	return fleet
