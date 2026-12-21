extends RefCounted

const Run := preload("res://src/sim/opening_run.gd")
const Field := Run.Field


static func _start(check: Callable, escort: bool) -> Run:
	var demo := Run.new()
	check.call(demo.start() == "", "Start the Hearth opening")
	var opening := demo.view()
	check.call(opening.site_id == Run.FROM and opening.credits_cr == 8000 and opening.fuel == 60
			and opening.supplies == 25 and demo.world.fleet_members(Run.FLEET) == [Run.SHIP],
			"One starter ship and opening balances")
	check.call(opening.offers.size() == 2 and opening.offers[1].template_id == Run.ESCORT
			and opening.offers[1].escrow_cr == 600, "Convoy fee in escrow at minute zero")
	check.call(demo.act(Run.INTERCEPT, 0) == "unavailable", "Cannot start a patrol at Hearth")
	var job: Dictionary = opening.offers[1 if escort else 0]
	check.call(demo.accept(job.id) == "", "Accept " + job.template_id)
	if not escort:
		check.call(demo.dispatch() == "" and demo.view().credits_cr == 7860 and demo.view().cargo == 10,
				"Pay Hearth for real cargo")
	check.call(demo.advance() == "" and demo.view().minute == 150 and demo.view().fee_cr == 0,
			"Travel before payment")
	check.call(demo.freight.release_courier(Run.ACTOR, Run.FLEET, Run.TO).is_empty(),
			"No handoff before docking")
	check.call(demo.advance() == "", "Arrive")
	var paid := demo.view()
	check.call(paid.contract.state == "paid" and paid.fee_cr == job.escrow_cr and paid.pending_cr == 0
			and paid.minute == 300 and demo.world.now_min() == paid.minute
			and paid.fuel == 45 and paid.cargo == 0 and paid.site_id == Run.TO,
			"Pay the docked captain once")
	check.call(paid.credits_cr == (8000 if escort else 8207) and paid.stage == Run.INTERCEPT,
			"Safe port pays for trade even without combat")
	check.call(demo.freight.release_courier(Run.SHIPPER, Run.FLEET, Run.TO).is_empty(),
			"Merchant cannot take the captain's account")
	return demo


static func _record(state: Dictionary) -> Dictionary:
	return {"stage": state.stage, "minute": state.minute, "wallet_cr": state.credits_cr,
			"fee_cr": state.fee_cr, "fuel": state.fuel, "supplies": state.supplies,
			"hp": state.get("hull", 1000), "electronics": state.recovered, "sale_cr": state.sale_cr}


static func _patrol(check: Callable, escort: bool) -> Array:
	var demo := _start(check, escort)
	var arrival := demo.view()
	var rows := [_record(arrival)]
	check.call(demo.act(Field.TAKE, 0) == "unavailable" and demo.view() == arrival,
			"No loot without a battle")
	check.call(demo.act(Run.INTERCEPT, 0) == "" and demo.world.battle_count() == 1,
			"Commit one delegated result")
	var battle := demo.view()
	rows.append(_record(battle))
	var result := demo.world.committed_battle(0)
	check.call(result.system_id == "vs_06" and result.ships[Run.SHIP].fleet_id == Run.FLEET
			and result.ships[Run.SCOUT].wreck_id == battle.contact.id and battle.enemy == "disabled"
			and battle.enemy_hp == 0, "Only the real enemy wreck is available")
	check.call(battle.hull == 624 and battle.minute == 301 and battle.xp == 1
			and battle.fuel == arrival.fuel and battle.supplies == arrival.supplies,
			"Carry the single Kestrel through combat")
	check.call(demo.freight.fleet_view(Run.ACTOR, Run.FLEET).is_empty()
			and demo.freight.release_courier(Run.ACTOR, Run.FLEET, Run.TO).is_empty(),
			"Account left the freight scheduler exactly once")
	check.call(battle.contact.status == "unknown" and not battle.contact.has("lots")
			and demo.act(Field.TAKE, battle.revision) == "unavailable", "No inventory before survey")
	check.call(demo.act(Run.INTERCEPT, 0) == "stale_revision" and demo.view() == battle,
			"Stale confirmation cannot reroll combat")
	demo.world.set_paused(true)
	check.call(demo.act(Field.SURVEY, battle.revision) == "clock_busy" and demo.view() == battle,
			"A paused clock cannot spend survey supplies")
	demo.world.set_paused(false)
	check.call(demo.act(Field.SURVEY, battle.revision) == "", "Survey Thorn")
	var scan := demo.view()
	rows.append(_record(scan))
	check.call(scan.contact.lots.cases.quantity == 8 and scan.free == 16 and scan.minute == 321
			and scan.supplies == 24 and scan.recovered == 0, "Observation alone loads nothing")
	scan.contact.lots.cases.quantity = 9000
	check.call(demo.act(Field.TAKE, scan.revision) == "", "Recover the observed cases")
	var cargo := demo.view()
	rows.append(_record(cargo))
	check.call(cargo.recovered == 8 and cargo.supplies == 22 and cargo.credits_cr == arrival.credits_cr
			and cargo.minute == 351 and cargo.hull == 624, "The simulation prices only the actual haul")
	check.call(demo.act(Field.TAKE, cargo.revision) == "unavailable" and demo.view() == cargo,
			"Cannot loot the same wreck twice")
	var stock := demo.destination.snapshot()
	check.call(cargo.quote.total_cr == 256 and cargo.quote.tariff_cr == 16,
			"Quote the same market after the convoy delivered")
	check.call(demo.act(Run.SELL, cargo.revision, cargo.quote.revision - 1) == "stale_revision"
			and demo.destination.snapshot() == stock and demo.view() == cargo, "Reject expired sale ticket")
	check.call(demo.act(Run.SELL, cargo.revision, cargo.quote.revision) == "", "Sell to Pale Orchard")
	var final := demo.view()
	rows.append(_record(final))
	check.call(final.stage == Run.END and final.recovered == 0 and final.sold == 8
			and final.credits_cr == arrival.credits_cr + 256 and final.fee_cr == arrival.fee_cr,
			"Sale credits the same wallet without another commission")
	var after := demo.destination.snapshot()
	check.call(after.stock[Run.GOODS].on_hand == stock.stock[Run.GOODS].on_hand + 8
			and after.cash_cr == stock.cash_cr - cargo.quote.gross_cr
			and after.tariffs_cr == stock.tariffs_cr + cargo.quote.tariff_cr
			and demo.destination.reconcile().balanced and demo.source.reconcile().balanced,
			"Market stock, till and tariffs reconcile")
	check.call(demo.act(Run.SELL, final.revision, after.revision) == "unavailable"
			and demo.advance() == "passage_finished" and demo.view() == final
			and demo.destination.snapshot() == after, "No repeat sale or second arrival")
	return rows


static func run(check: Callable) -> Dictionary:
	var safe := _start(check, false)
	check.call(safe.act(Run.SAFE, 0) == "" and safe.world.battle_count() == 0,
			"Decline combat at the safe market")
	var end := safe.view()
	check.call(end.stage == Run.END and end.minute == 300 and end.credits_cr == 8207 and end.fee_cr == 250
			and safe.act(Run.INTERCEPT, end.revision) == "unavailable", "Keep earnings without a fight")
	var cancelled := Run.new()
	cancelled.start()
	cancelled.accept(cancelled.view().offers[1].id)
	cancelled.abandon()
	cancelled.advance()
	cancelled.advance()
	check.call(cancelled.view().contract.state == "cancelled"
			and cancelled.act(Run.INTERCEPT, 0) == "unavailable", "An abandoned escort earns no patrol")
	return {"safe": [_record(end)], "delivery": _patrol(check, false), "escort": _patrol(check, true)}
