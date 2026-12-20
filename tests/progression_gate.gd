extends SceneTree
## Use the same verification path as the test suite. Emit evidence only on success.

const Gate := preload("res://tests/core/test_progression_gate.gd")

var checks := 0
var failures := 0


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _initialize() -> void:
	var runs := Gate.run(_check)
	if failures > 0 or runs.size() != Gate.EXPECTED.size():
		printerr("M06 gate failed. %d failed checks, %d completed runs." % [failures, runs.size()])
		quit(1)
		return
	if "--json" in OS.get_cmdline_user_args():
		print(JSON.stringify({"gate": "M06", "checks": checks, "runs": runs}))
	else:
		print("M06 | Cinder defeat, skill choices, rescue and onward flight")
		for row in runs:
			print("\n", row.preset.capitalize())
			print("Checkpoint   Schema   XP   Level   Points   Rescue pending")
			for stage in row.checkpoints:
				print("%-10s %8d %4d %7d %8d   %s" % [stage.stage, stage.schema, stage.xp,
						stage.level, stage.points, "yes" if stage.rescue_pending else "no"])
			print("Hearth | paid %d CR | cash %d CR | debt %d CR | hull %d/10 | fuel %d | supplies %d" % [
					row.paid_cr, row.cash_cr, row.debt_cr, row.hull, row.fuel, row.supplies])
			print("Pale Orchard | minute %d | matches uninterrupted campaign" % row.arrival_min)
		print("\nPASS: M06 progression gate (%d checks)" % checks)
	quit()
