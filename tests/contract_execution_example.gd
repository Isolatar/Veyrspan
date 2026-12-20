extends SceneTree
## Reuse the five deterministic scenarios exercised by the core suite.

const Execution := preload("res://tests/sim/test_contract_execution.gd")

var failed := false


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _initialize() -> void:
	var rows := Execution.examples(_check)
	if failed or rows.size() != 5:
		quit(1)
		return
	if "--json" in OS.get_cmdline_user_args():
		print(JSON.stringify(rows))
	else:
		print("Veyrspan M07.02   |   Independent contract scenarios")
		print("Objective                   Minute   Units   Paid CR   Escrow CR   Sponsor CR")
		for row in rows:
			print("%-26s %7d %7d %9d %11d %12d" % [row.template, row.minute, row.progress,
					row.fee_cr, row.escrow_cr, row.available_cr])
		print("PASS: Five verified payments with no outstanding escrow on the completed jobs.")
	quit()
