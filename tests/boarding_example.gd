extends SceneTree
## Independent failed attempt followed by a fresh two-capture drill.

const Tests := preload("res://tests/sim/test_boarding.gd")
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
		print("Veyrspan M07.04   |   Cinder boarding drill")
		print("Ship    Status         Party   Resistance   Outcome    Final owner    Fleet      HP")
		for row in rows:
			print("%-7s %-13s %6d %12d   %-10s %-14s %-9s %3d" % [row.ship.capitalize(),
					row.status, row.party, row.resistance, "Captured" if row.captured else "Repelled",
					row.owner, row.fleet, row.hp])
		print("PASS: One repelled attempt, then a fresh drill with two unique captures.")
	quit()
