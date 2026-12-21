extends "res://src/core/contract_book.gd"
## One trusted world per book. Inputs can claim or abandon an offer, never
## announce its completion. Resolve committed work before reassessing needs.

const Freight := preload("res://src/sim/freight_service.gd")
const World := Freight.World

var _world: World
var _freight: Freight
var _world_revision := -1
var _freight_revision := -1


func _init(world: World, freight: Freight = null) -> void:
	_world = world
	_freight = freight


func now_min() -> int:
	return _freight.now_min() if _freight != null else _world.now_min()


func _current() -> bool:
	return (_minute == now_min() and _world_revision == _world.revision()
			and (_freight == null or _freight_revision == _freight.revision()))


func _mark() -> void:
	_world_revision = _world.revision()
	if _freight != null:
		_freight_revision = _freight.revision()


func assess(rows: Array, minute: int, expected_revision: int) -> String:
	if _freight != null and not _freight.serves(_world):
		return "wrong_world"
	if minute != now_min():
		return "stale_time"
	if not _current() and _world_revision >= 0:
		return "sync_required"
	var issue := super(rows, minute, expected_revision)
	if issue == "":
		_mark()
	return issue


func submit(actor: String, request: Variant) -> Dictionary:
	return _submit(actor, request, {})


## Optional single-boundary acceptance and dispatch. A failed load must
## leave the offer open. No simulation time passes between the two orders.
func take_delivery(actor: String, request: Dictionary, shipment: Dictionary) -> Dictionary:
	if request.get("type") != ACCEPT or shipment.get("type") != Freight.SEND:
		return Command.rejected(_revision, "invalid_command")
	return _submit(actor, request, shipment)


func _submit(actor: String, request: Variant, shipment: Dictionary) -> Dictionary:
	var error := _check(actor, request)
	if error != "":
		return Command.rejected(_revision, error)
	if not _current():
		return Command.rejected(_revision, "sync_required")
	if request.type != ACCEPT:
		return super.submit(actor, request)
	var payload: Dictionary = request.payload
	var need: Dictionary = _contracts.get(payload.contract_id, {})
	if need.get("state") != "open":
		return Command.rejected(_revision, "not_open")
	var terms: Dictionary = need.terms
	var fleet_id: String = payload.fleet_id
	var fleet := _world.entity(fleet_id)
	if (actor == terms.sponsor_id or fleet.get("kind") != World.Kind.FLEET or fleet.controller_id != actor
			or not _live(fleet_id)):
		return Command.rejected(_revision, "ineligible_fleet")
	var wallet := commissions(actor)
	if terms.escrow_cr > Market.MAX_CR - wallet.available_cr - wallet.pending_cr:
		return Command.rejected(_revision, "balance_limit")
	if not shipment.is_empty():
		var load: Variant = shipment.get("payload")
		if (terms.template_id != "base:deliver_shortage" or not load is Dictionary
				or load.get("fleet_id") != fleet_id or load.get("destination_id") != terms.target_id
				or load.get("commodity_id") != terms.subject_id or load.get("quantity") != terms.quantity):
			return Command.rejected(_revision, "wrong_shipment")
	var binding := {"fleet_id": fleet_id}
	error = _bind(actor, terms, binding)
	if error != "":
		return Command.rejected(_revision, error)
	if not shipment.is_empty():
		var ticket := _freight.submit(actor, shipment)
		if not ticket.accepted:
			return Command.rejected(_revision, ticket.error_code)
	_mark()
	return _assign(need, request, binding)


func _live(fleet: String) -> bool:
	for ship in _world.fleet_members(fleet):
		if _world.battle_state(ship).get("hull", 1) > 0:
			return true
	return false


func _bind(actor: String, terms: Dictionary, binding: Dictionary) -> String:
	var target: String = terms.target_id
	var fleet: String = binding.fleet_id
	# Freight exercises own a separate clock. Never timestamp campaign
	# observations with the freight scheduler's time.
	if _freight != null and terms.template_id not in ["base:deliver_shortage", "base:escort_convoy"]:
		return "wrong_clock"
	match terms.template_id:
		"base:deliver_shortage":
			var carrier := {} if _freight == null else _freight.fleet_view(actor, fleet)
			if carrier.get("destroyed", true) or carrier.active_id != "":
				return "fleet_unavailable"
			for gap in _freight.shortage_report():
				if (gap.sponsor_id == terms.sponsor_id and gap.site_id == target
						and gap.commodity_id == terms.subject_id and gap.quantity - gap.inbound >= terms.quantity):
					binding.cursor = _freight.revision()
					binding.trips = {}
					return ""
			return "need_unavailable"
		"base:escort_convoy":
			if _freight == null:
				return "convoy_unavailable"
			var trip := _freight.shipment_view(terms.sponsor_id, target)
			if trip.get("destination_id") != terms.subject_id or trip.arrival_min > terms.deadline_min:
				return "convoy_unavailable"
			binding.cursor = _freight.revision()
			binding.escort_id = "escort_" + terms.id
			return _freight.join_escort(actor, fleet, target, terms.id)
		"base:hunt_raider":
			var enemy := _world.entity(target)
			if (enemy.get("kind") != World.Kind.FLEET or enemy.controller_id in [terms.sponsor_id, actor]
					or not _live(target)):
				return "target_unavailable"
			binding.cursor = _world.battle_count()
		"base:survey_site":
			if _world.survey_status(actor, fleet, target) != "unknown":
				return "site_unavailable"
		"base:recover_wreck":
			var yard := _world.yard_view(actor)
			if (yard.is_empty() or not yard.fleets.has(fleet)
					or _world.entity(yard.service.station_id).controller_id != terms.sponsor_id):
				return "yard_unavailable"
			var wreck: Dictionary = yard.salvage.wrecks.get(target, {})
			if wreck.is_empty():
				return "wreck_unavailable"
			binding.slots = []
			for slot in wreck.lots:
				if wreck.lots[slot].definition_id == terms.subject_id:
					binding.slots.append(slot)
			if binding.slots.is_empty():
				return "lot_unavailable"
			binding.cursor = _world.yard_move_count()
		_:
			return "unsupported_objective"
	return ""


## Run at each settlement boundary, including deadlines. A committed
## arrival at the deadline precedes expiry. Late arrivals never qualify.
func sync() -> void:
	var now := now_min()
	var changed := now != _minute
	for need: Dictionary in _needs.values():
		if need.state not in ACTIVE:
			continue
		match need.terms.template_id:
			"base:deliver_shortage", "base:escort_convoy":
				_freight_events(need)
			"base:hunt_raider":
				if now <= need.terms.deadline_min:
					_minute = now
					_battles(need)
			"base:survey_site":
				if now <= need.terms.deadline_min and _world.survey_status(need.claimant_id,
						need.binding.fleet_id, need.terms.target_id) == "surveyed":
					_minute = now
					_credit(need, "survey:" + need.terms.target_id, 1)
			"base:recover_wreck":
				_salvage(need)
	_minute = now
	for need: Dictionary in _needs.values():
		if (need.state == "open" or need.state in ACTIVE) and now >= need.terms.deadline_min:
			_close(need, "expired", "deadline")
			changed = true
	if changed:
		_revision += 1
	_mark()


func _fail(need: Dictionary, reason: String, id: String) -> void:
	_close(need, "failed", reason, id)
	_revision += 1


func _freight_events(need: Dictionary) -> void:
	var terms: Dictionary = need.terms
	var binding: Dictionary = need.binding
	while binding.cursor < _freight.revision() and need.state in ACTIVE:
		var event := _freight.event_at(binding.cursor)
		binding.cursor += 1
		if event.minute > terms.deadline_min:
			return
		_minute = event.minute
		if binding.has("escort_id"):
			if event.type == Freight.CANCEL and event.payload.shipment_id == terms.target_id:
				_fail(need, "convoy_cancelled", event.id)
			elif event.id == terms.target_id and event.type in ["convoy_destroyed", "delivery_rejected"]:
				_fail(need, "convoy_lost", event.id)
			elif event.id == binding.escort_id:
				if event.type in ["convoy_destroyed", "escort_failed"]:
					_fail(need, "escort_lost", event.id)
				elif (event.type == "escort_arrived" and event.fleet_id == binding.fleet_id
						and event.payload.shipment_id == terms.target_id and event.payload.destination_id == terms.subject_id):
					_credit(need, "escort:" + terms.target_id, 1)
			continue
		if event.fleet_id != binding.fleet_id:
			continue
		if event.type == Freight.SEND:
			var trip: Dictionary = event.payload.shipment
			if (trip.owner_id == need.claimant_id and trip.destination_id == terms.target_id
					and trip.commodity_id == terms.subject_id):
				binding.trips[event.id] = true
		elif event.type == "convoy_destroyed":
			_fail(need, "carrier_lost", event.id)
		elif event.type == "freight_delivered" and binding.trips.has(event.id):
			_credit(need, "delivery:" + event.id, event.payload.quantity)


func _battles(need: Dictionary) -> void:
	while need.binding.cursor < _world.battle_count() and need.state in ACTIVE:
		var result := _world.committed_battle(need.binding.cursor)
		need.binding.cursor += 1
		var won := false
		var claimant_present := false
		var target_present := false
		var target_survived := false
		for ship in result.ships.values():
			if ship.fleet_id == need.binding.fleet_id and ship.controller_id == need.claimant_id:
				claimant_present = true
				won = ship.side == result.winner
			if ship.fleet_id == need.terms.target_id:
				target_present = true
				if ship.side == result.winner or ship.status != "disabled":
					target_survived = true
		if target_present and not target_survived and not _live(need.terms.target_id):
			if won:
				_credit(need, "hunt:" + result.result_id + ":" + need.terms.target_id, 1)
			else:
				_fail(need, "target_lost", result.result_id)
		elif claimant_present and not _live(need.binding.fleet_id):
			_fail(need, "hunter_lost", result.result_id)


func _salvage(need: Dictionary) -> void:
	while need.binding.cursor < _world.yard_move_count() and need.state in ACTIVE:
		var move := _world.committed_strip(need.claimant_id, need.binding.cursor)
		need.binding.cursor += 1
		if move.is_empty() or move.minute > need.terms.deadline_min or move.payload.wreck_id != need.terms.target_id:
			continue
		_minute = move.minute
		# A committed strip deposits each selected lot at the sponsoring
		# station. The quote, a tow and the equipment already there do not count.
		if move.payload.fleet_id == need.binding.fleet_id:
			for slot in move.payload.items:
				if slot in need.binding.slots:
					_credit(need, "wreck:" + need.terms.target_id, 1)
					return
		_fail(need, "lot_not_delivered", move.id)
