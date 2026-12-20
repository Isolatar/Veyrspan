extends SceneTree
## Compare two otherwise identical days, then send real replacement freight.

const Scenario := preload("res://tests/sim/test_contracts.gd")

var _failed := false


func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL: " + label)
		_failed = true


func _initialize() -> void:
	var run := Scenario.convoy(_check)
	if run.is_empty() or _failed:
		printerr("Contract example failed")
		quit(1)
		return
	if "--json" in OS.get_cmdline_user_args():
		print(JSON.stringify(run))
	else:
		print("Receiver | target 20 fuel | demand 10 | incoming shipment 15")
		for stage in ["intact", "lost", "restored"]:
			var stock: Dictionary = run[stage]
			print("%-10s %2d available | %3d CR reference price" % [stage.capitalize(), stock.available, stock.price_cr])
		var terms: Dictionary = run.offer
		print("Offer %s | %s | %d fuel at %d CR fee per unit | deadline %d" % [
				terms.id, terms.sponsor_id, terms.quantity, terms.fee_cr, terms.deadline_min])
		for event in run.journal:
			print("Minute %d | %s | escrow change %+d CR | sponsor available %d CR" % [
					event.minute, event.reason, event.escrow_delta_cr, event.available_cr])
		print("PASS: Independent freight resolved the shortage and released the unused fee")
	quit()
