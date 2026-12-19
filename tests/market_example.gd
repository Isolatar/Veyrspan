extends SceneTree
## Reproduce the M05.01 shortage and round trip without a campaign or a window.

const Fixture := preload("res://tests/core/market_fixture.gd")


func _initialize() -> void:
	var demo := Fixture.new()
	var error := demo.start()
	if error != "":
		printerr(error)
		quit(1)
		return
	print("Local market | 5% tariff | 2 reserved units per commodity")
	print("Commodity         Available    Price   Buy 1  Sell 1")
	for id in demo.registry.ids():
		var row := demo.offer(id)
		print("%-18s %8d %8d %7d %7d" % [row.name, row.available, row.price_cr, row.ask_cr, row.bid_cr])
	for kind in [Fixture.Market.BUY, Fixture.Market.SELL]:
		var receipt := demo.trade(kind, Fixture.FUEL, 15)
		if not receipt.accepted:
			printerr(receipt.error_code)
			quit(1)
			return
		var line: Dictionary = receipt.events[0].payload
		print("%s 15 fuel | gross %d CR | tariff %d CR | wallet %d CR | available %d | price %d CR" % [
				kind, line.gross_cr, line.tariff_cr, demo.account.credits_cr, line.available_after, line.price_after_cr])
	var state := demo.market.snapshot()
	print("Closing balances | trader %d CR | market %d CR | tariffs %d CR" % [
			demo.account.credits_cr, state.cash_cr, state.tariffs_cr])
	quit(0)
