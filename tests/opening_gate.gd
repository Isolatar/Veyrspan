extends SceneTree

const Tests := preload("res://tests/sim/test_opening_run.gd")
var checks := 0
var failed := false


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed = true
		push_error(label)


func _initialize() -> void:
	var report := Tests.run(_check)
	if failed or report.size() != 3:
		quit(1)
		return
	if "--json" in OS.get_cmdline_user_args():
		print(JSON.stringify(report))
	else:
		print("Veyrspan M07   |   Hearth to Pale Orchard")
		print("Route      Next action        Minute  Wallet  Fee  Fuel  Supplies    HP  Electronics")
		for route in report:
			for row in report[route]:
				print("%-10s %-17s %6d %7d %4d %5d %9d %5d %12d" % [route, row.stage, row.minute,
						row.wallet_cr, row.fee_cr, row.fuel, row.supplies, row.hp, row.electronics])
		print("PASS: M07 opening gate (%d checks)" % checks)
	quit()
