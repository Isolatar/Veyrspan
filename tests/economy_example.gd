extends SceneTree
## A reproducible local accounting example. The trader and station are fixtures.

const Fixture := preload("res://tests/core/production_fixture.gd")


func _initialize() -> void:
	var demo := Fixture.new()
	var issue := demo.simulate(30)
	if issue != "":
		printerr(issue)
		quit(1)
		return
	var report := demo.market.reconcile()
	print("Local economy | 30 days | %d ledger entries" % report.entries)
	print("Commodity           Open  Made  In  Inputs  Used  Out  Close  Unmet")
	for id in report.stock:
		var row: Dictionary = report.stock[id]
		print("%-18s %5d %5d %3d %7d %5d %4d %6d %6d" % [demo.offer(id).name, row.opening, row.produced,
				row.imports, row.inputs, row.consumed, row.exports, row.closing, row.unmet])
	for id in report.deposits:
		var row: Dictionary = report.deposits[id]
		print("%s deposit | opening %d | extracted %d | closing %d" % [
				demo.offer(id).name, row.opening, row.extracted, row.closing])
	print("Credits | market %d | trader %d | operations %d | tariffs %d" % [
			report.cash_cr, demo.account.credits_cr, report.paid_cr, report.tariffs_cr])
	print("Balanced every day | %s" % report.balanced)
	quit(0)
