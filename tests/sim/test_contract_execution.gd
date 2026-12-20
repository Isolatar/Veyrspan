extends RefCounted

const Demo := preload("res://src/sim/hearth_contracts.gd")
const Service := Demo.Service
const Needs := Demo.Needs
const Battle := preload("res://tests/battle/test_battle_results.gd")
const Salvage := preload("res://tests/core/test_salvage.gd")
const PLAYER := Demo.ACTOR
const FLEET := Demo.FLEET
const FRONTIER := "sys_193c11501569ad16"


static func run(check: Callable) -> void:
	var rows := examples(check)
	check.call(rows.size() == 5, "Execute all five contract objectives")
	_competition(check)
	_delivery_guards(check)
	_escort_guards(check)
	_world_guards(check)


static func examples(check: Callable) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for kind in [Demo.DELIVERY, Demo.ESCORT]:
		var demo := Demo.new()
		if demo.start() != "":
			return []
		var offer := _offer(demo.book, kind)
		var fee := 250 if kind == Demo.DELIVERY else 600
		check.call(demo.accept(offer.id) == "" and demo.view().pending_cr == fee
				and demo.view().fee_cr == 0, "Acceptance reserves the " + kind + " fee")
		if kind == Demo.DELIVERY:
			var price: int = demo.view().purchase_cr
			check.call(price > 0 and demo.dispatch() == "" and demo.view().cargo == 10 and demo.view().credits_cr == 8000 - price,
					"Delivery carrier pays for cargo before travel")
		check.call(demo.advance() == "" and demo.view().fee_cr == 0 and demo.view().fuel < 60
				and demo.view().contract.progress == 0, "No payment in transit for " + kind)
		check.call(demo.advance() == "" and demo.view().fuel == 45 and demo.view().site_id == Demo.TO,
				"Actual ship reaches Pale Orchard for " + kind)
		check.call(demo.view().credits_cr == (8207 if kind == Demo.DELIVERY else 8000)
				and demo.source.reconcile().balanced and demo.destination.reconcile().balanced,
				"Market receipts stay separate from " + kind)
		rows.append(_paid(demo.book, offer, fee, check))
	rows.append(_hunt(check))
	rows.append(_survey(check))
	rows.append(_wreck(check))
	return rows


static func _offer(book: Service, kind: String) -> Dictionary:
	for offer in book.offers():
		if offer.template_id == kind:
			return offer
	return {}


static func _paid(book: Service, offer: Dictionary, fee: int, check: Callable) -> Dictionary:
	var before := book.journal()
	var revision := book.revision()
	book.sync()
	var row := book.contract(PLAYER, offer.id)
	var states := []
	for event in before:
		if event.contract_id == offer.id:
			states.append(event.state)
	check.call(states == ["open", "accepted", "in_progress", "completed", "paid"],
			"One verified transition sequence for " + offer.template_id)
	var opening := 2000 if offer.sponsor_id == "directorate" else 1000
	check.call(row.state == "paid" and row.progress == offer.quantity and row.paid_cr == fee and row.escrow_cr == 0
			and book.commissions(PLAYER) == {"available_cr": fee, "pending_cr": 0}
			and book.account(offer.sponsor_id) == {"available_cr": opening - fee, "escrow_cr": 0},
			"Conserve sponsor and claimant funds for " + offer.template_id)
	check.call(book.revision() == revision and book.journal() == before and row.is_read_only()
			and book.contract("unrelated", offer.id).is_empty(), "No replay or unrelated disclosure for " + offer.template_id)
	return {"template": offer.template_id, "minute": book.now_min(), "state": row.state,
			"progress": row.progress, "fee_cr": row.paid_cr, "escrow_cr": row.escrow_cr,
			"available_cr": book.account(offer.sponsor_id).available_cr, "transitions": states}


static func _open(world: Battle.World, needs: Needs, sponsor: String) -> Service:
	var book := Service.new(world)
	var registry := Service.Registry.new()
	var budget := 2000 if sponsor == "directorate" else 1000
	if (not registry.load_file(Service.CATALOGUE).is_empty() or book.configure(registry, {sponsor: budget}) != ""
			or book.assess(needs.rows, world.now_min(), 0) != ""):
		return null
	return book


static func _request(book: Service, id: String, fleet := FLEET, actor := PLAYER) -> Dictionary:
	return {"type": Service.ACCEPT, "id": "claim_" + id, "actor_id": actor, "expected_revision": book.revision(),
			"payload": {"expected_min": book.now_min(), "contract_id": id, "fleet_id": fleet}}


static func _hunt(check: Callable) -> Dictionary:
	var session := Battle.Session.new()
	var trial := Battle.cinder(session)
	var needs := Needs.new()
	needs.hunt(trial.world, "directorate", "test_patrol", true)
	var book := _open(trial.world, needs, "directorate")
	var offer: Dictionary = book.offers()[0]
	check.call(book.submit(PLAYER, _request(book, offer.id)).accepted, "Bind the player fleet to the raider")
	book.sync()
	check.call(book.commissions(PLAYER).available_cr == 0, "An uncommitted battle result cannot pay")
	check.call(session.commit_battle(trial.result, "commit", 5).error_code == "", "Commit the actual patrol defeat")
	book.sync()
	return _paid(book, offer, 1200, check)


static func _survey_book(world: Battle.World) -> Service:
	var needs := Needs.new()
	needs.survey("alliance", {FRONTIER: {"of_interest": true, "surveyed": false}}, FRONTIER)
	return _open(world, needs, "alliance")


static func _survey(check: Callable) -> Dictionary:
	var world: Battle.World = Battle.Session.Generator.generate("base:systems_30", 1).world
	var session := Battle.Session.new()
	session.activate("survey", world)
	var book := _survey_book(world)
	var offer: Dictionary = book.offers()[0]
	check.call(book.submit(PLAYER, _request(book, offer.id)).accepted, "Take the unknown frontier survey")
	var course := {"waypoints_mly": [Vector2i(-3000, 3000)]}
	session.player_preview(course.waypoints_mly)
	book.sync()
	check.call(book.commissions(PLAYER).available_cr == 0, "A plotted course earns no survey fee")
	session.player_order("set_course", course, 0, 0)
	session.advance_time(120)
	book.sync()
	var old := _survey_book(world)
	check.call(old.submit(PLAYER, _request(old, old.offers()[0].id)).error_code == "site_unavailable",
			"Cannot claim a previously observed star")
	return _paid(book, offer, 400, check)


static func _wreck_book(world: Battle.World) -> Service:
	var needs := Needs.new()
	needs.wreck(world, "exchange", "haven_01", "reactor", PLAYER)
	return _open(world, needs, "exchange")


static func _wreck(check: Callable) -> Dictionary:
	var world: Battle.World = Salvage.Scenario.create().world
	var book := _wreck_book(world)
	var offer: Dictionary = book.offers()[0]
	check.call(book.submit(PLAYER, _request(book, offer.id, "aurora")).accepted, "Claim the Haven reactor job")
	world.preview_salvage(PLAYER, Salvage.S.STRIP, Salvage.PARTS)
	book.sync()
	check.call(book.commissions(PLAYER).available_cr == 0, "A salvage preview earns nothing")
	check.call(Salvage.Fleet._order(world, Salvage.S.STRIP, Salvage.PARTS.duplicate(true))
			and world.yard_view(PLAYER).salvage.equipment[offer.subject_id] == 1, "Deposit one actual reactor at Haven")
	book.sync()
	return _paid(book, offer, 800, check)


static func _competition(check: Callable) -> void:
	var demo := Demo.new()
	demo.start()
	var book := demo.book
	var offer := _offer(book, Demo.DELIVERY)
	var order := _request(book, offer.id)
	var before := book.journal()
	for pair in [[{"type": "complete_contract"}, "unknown_command"],
			[{"payload": order.payload.merged({"payout": 10000})}, "invalid_payload"],
			[{"payload": order.payload.merged({"fleet_id": "courier"}, true)}, "ineligible_fleet"],
			[{"expected_revision": 0}, "stale_revision"], [{"actor_id": "other"}, "unauthorised"]]:
		var result := book.submit(PLAYER, order.merged(pair[0], true))
		check.call(result.error_code == pair[1] and book.journal() == before, "Reject " + str(pair[1]) + " atomically")
	check.call(demo.accept(offer.id) == "" and book.offers().size() == 1, "First eligible claimant removes the offer")
	var other := Demo.new()
	other.start()
	var mismatch := Service.new(demo.world, other.freight)
	check.call(mismatch.assess([], 0, 0) == "wrong_world", "Reject mismatched shipment history")
	var rival := _request(book, offer.id, "courier", "consortium")
	check.call(book.submit("consortium", rival).error_code == "not_open", "No competing assignment")
	var abandon := {"id": "release", "actor_id": "consortium", "expected_revision": book.revision(),
			"type": Service.ABANDON, "payload": {"contract_id": offer.id, "expected_min": 0}}
	check.call(book.submit("consortium", abandon).error_code == "unauthorised", "No rival abandonment")
	check.call(demo.abandon() == "" and demo.abandon() == "not_active" and demo.view().pending_cr == 0
			and book.account(Demo.SPONSOR).available_cr == 1000, "Refund abandonment once")
	check.call(demo.dispatch() == "not_assigned" and demo.view().credits_cr == 8000, "Cannot load after withdrawal")


static func _delivery_guards(check: Callable) -> void:
	var demo := Demo.new()
	demo.start()
	var offer := _offer(demo.book, Demo.DELIVERY)
	demo.accept(offer.id)
	demo._send(PLAYER, FLEET, "partial", Demo.LOT, 4)
	demo.freight.advance(300)
	demo.assess()
	check.call(demo.view().contract.state == "in_progress" and demo.view().contract.progress == 4
			and demo.view().fee_cr == 0 and demo.view().contract.quantity == 10, "Partial delivery locks original terms")
	demo.freight.advance(offer.deadline_min - 300)
	demo.assess()
	check.call(demo.view().contract.state == "expired" and demo.view().pending_cr == 0 and demo.view().fee_cr == 0
			and demo.book.account(Demo.SPONSOR).available_cr == 1000, "Unfinished work expires without paying twice")
	demo = Demo.new()
	demo.start()
	demo.accept(_offer(demo.book, Demo.DELIVERY).id)
	demo._send(PLAYER, FLEET, "wrong", "base:electronics", 10)
	demo.freight.advance(300)
	demo.assess()
	check.call(demo.view().contract.progress == 0 and demo.view().fee_cr == 0, "Wrong cargo never earns the fee")
	demo = Demo.new()
	demo.start()
	demo.accept(_offer(demo.book, Demo.DELIVERY).id)
	demo.dispatch()
	demo.freight.destroy_convoy("fuel_delivery", demo.freight.revision())
	demo.assess()
	check.call(demo.view().contract.state == "failed" and demo.book.account(Demo.SPONSOR).available_cr == 1000,
			"Carrier loss releases the fee without a phantom delivery")


static func _escort_guards(check: Callable) -> void:
	for lose_escort in [false, true]:
		var demo := Demo.new()
		demo.start()
		demo.accept(_offer(demo.book, Demo.ESCORT).id)
		demo.advance()
		var lost: String = demo.freight.fleet_view(PLAYER, FLEET).active_id if lose_escort else Demo.CONVOY
		check.call(demo.freight.destroy_convoy(lost, demo.freight.revision()).accepted, "Remove " + lost)
		demo.freight.advance(150)
		demo.assess()
		check.call(demo.view().contract.state == "failed" and demo.book.account(Demo.SHIPPER).available_cr == 1000
				and demo.view().fee_cr == 0 and demo.view().pending_cr == 0, "Both ships must arrive for escort payment")
	var cancelled := Demo.new()
	cancelled.start()
	cancelled.accept(_offer(cancelled.book, Demo.ESCORT).id)
	var receipt := cancelled.freight.submit(Demo.SHIPPER, {"type": Demo.Freight.CANCEL, "actor_id": Demo.SHIPPER,
			"id": "withdraw_shipment", "expected_revision": cancelled.freight.revision(),
			"payload": {"expected_min": 0, "fleet_id": "courier", "shipment_id": Demo.CONVOY}})
	cancelled.book.sync()
	check.call(receipt.accepted and cancelled.view().contract.reason == "convoy_cancelled"
			and cancelled.book.account(Demo.SHIPPER).available_cr == 1000, "Refund cancelled convoy immediately")
	cancelled.freight.advance(300)
	cancelled.assess()
	check.call(cancelled.view().fee_cr == 0 and cancelled.view().pending_cr == 0,
			"Docking after cancellation cannot restore an escort claim")
	var late := Demo.new()
	late.start()
	var offer := _offer(late.book, Demo.ESCORT)
	late.freight.advance(1)
	check.call(late.accept(offer.id) == "stale_time", "Reject a stale scheduler boundary")
	late.assess()
	check.call(late.accept(offer.id) == "convoy_unavailable" and late.view().fuel == 60,
			"No teleport to an already departed convoy")


static func _world_guards(check: Callable) -> void:
	var session := Battle.Session.new()
	var trial := Battle.cinder(session, true)
	var needs := Needs.new()
	needs.hunt(trial.world, "directorate", "test_patrol", true)
	var hunt := _open(trial.world, needs, "directorate")
	hunt.submit(PLAYER, _request(hunt, hunt.offers()[0].id))
	session.commit_battle(trial.result, "lost", 5)
	hunt.sync()
	check.call(hunt.commissions(PLAYER) == {"available_cr": 0, "pending_cr": 0}
			and hunt.account("directorate").available_cr == 2000, "Hunter loss refunds the bounty")
	var world: Battle.World = Salvage.Scenario.create().world
	var book := _wreck_book(world)
	var offer: Dictionary = book.offers()[0]
	book.submit(PLAYER, _request(book, offer.id, "aurora"))
	var wrong := Salvage.PARTS.duplicate(true)
	wrong.items = ["frames"]
	check.call(Salvage.Fleet._order(world, Salvage.S.STRIP, wrong), "Salvage a different lot")
	book.sync()
	check.call(book.contract(PLAYER, offer.id).state == "failed" and book.commissions(PLAYER).available_cr == 0
			and book.account("exchange").available_cr == 1000, "Wrong component refunds sponsor")
