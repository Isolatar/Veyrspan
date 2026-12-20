extends SceneTree
## Same departure, cargo and daily demand. Only the mid-flight event changes.

const Demo := preload("res://tests/sim/freight_fixture.gd")


func _initialize() -> void:
	print("12 LY | Depart minute 720 | Due minute 1440 | 15 fuel aboard | 10 fuel demanded")
	print("Outcome       Delivered   Available   Price CR   Wallet CR   Fuel   Supplies")
	for outcome in ["delivered", "cancelled", "destroyed"]:
		var demo := Demo.new()
		if not demo.simulate(outcome):
			printerr("Failed freight example: ", outcome)
			quit(1)
			return
		var offer := demo.offer(demo.receiver)
		var fleet := demo.carrier()
		print("%-12s %10d %11d %10d %11d %6d %10d" % [outcome,
				demo.receiver.reconcile().stock[Demo.FUEL].imports, offer.available, offer.price_cr,
				fleet.credits_cr, fleet.fuel, fleet.supplies])
		if outcome == "delivered":
			var result := demo.service.submit(Demo.OWNER, demo.stores(5, 1))
			if not result.accepted or not demo.receiver.reconcile().balanced:
				quit(1)
				return
			print("After delivery | bought 5 fuel and 1 supply for %d CR | tank %d | supplies %d" % [
					result.events[0].payload.total_cr, demo.carrier().fuel, demo.carrier().supplies])
	quit()
