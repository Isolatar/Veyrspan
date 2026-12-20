extends SceneTree
## Three independent runs. Includes the rival hold for verification only.

const Tests := preload("res://tests/sim/test_expedition.gd")
var failed := false


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _initialize() -> void:
	var rows := Tests.examples(_check)
	if failed or rows.size() != 3:
		quit(1)
		return
	if "--json" in OS.get_cmdline_user_args():
		print(JSON.stringify(rows))
	else:
		print("Veyrspan M07.03   |   Drift recovery in three expeditions")
		print("Route                    Minute   Player report   Salvor   Cargo   Supplies   Tow HP")
		for row in rows:
			print("%-23s %7d   %-15s %-8s %5d %10d %8d" % [row.route, row.minute,
					row.drift_status, row.salvager, row.used, row.supplies, row.tow_hp])
		print("PASS: Private surveys, unique cargo and original hull identity verified.")
	quit()
