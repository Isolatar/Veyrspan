extends SceneTree
## Reproduce the M05 acceptance run, optionally emitting machine-readable evidence.

const Month := preload("res://tests/sim/economy_month.gd")


func _initialize() -> void:
	var demo := Month.new()
	var issue := demo.run_month()
	if issue != "":
		printerr("Economy gate failed on ", issue)
		quit(1)
		return
	if "--json" in OS.get_cmdline_user_args():
		print(JSON.stringify({"opening": demo.opening, "days": demo.days, "events": demo.service.journal(),
				"source": demo.source.ledger(), "receiver": demo.receiver.ledger(), "fleets": demo.fleets()}))
	else:
		_summary(demo)
	quit()


func _summary(demo: Month) -> void:
	var final: Dictionary = demo.days.back()
	print("M05 | %d days | %d market postings | %d courier events" % [
			demo.days.size(), final.markets[0].entries + final.markets[1].entries, demo.service.journal().size()])
	print("Day  Delivered  In flight  Free fuel  Price CR  Unmet fuel   Total CR")
	for day in demo.days:
		print("%3d %10d %10d %10d %9d %12d %9d" % [day.day, day.freight.delivered, day.freight.in_transit,
				day.receiver_available, day.receiver_price_cr, day.goods[Month.FUEL].unmet, day.money.total])
	print("Delivery and unmet demand counts are cumulative. Free fuel and price refer to the receiving port.")
	print("Commodity            Open   Made  Inputs  Demand met  Upkeep  Lost   Ports   Cargo  Stores  Close")
	for key in final.goods:
		var row: Dictionary = final.goods[key]
		print("%-18s %6d %6d %7d %11d %7d %5d %7d %7d %7d %6d" % [key, row.opening, row.produced,
				row.inputs, row.consumed, row.upkeep, row.lost, row.ports, row.cargo, row.stores, row.total])
	var money: Dictionary = final.money
	print("CR | tills %d | tariffs %d | operations %d | couriers %d | merchant %d | total %d" % [
			money.tills, money.tariffs, money.operations, money.couriers, money.merchant, money.total])
	print("Freight | delivered %d | cancelled %d | destroyed %d | in transit %d" % [
			final.freight.delivered, final.freight.cancelled, final.freight.destroyed, final.freight.in_transit])
	print("PASS: %d daily closes reconciled" % demo.days.size())
