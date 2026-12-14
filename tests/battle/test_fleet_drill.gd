extends RefCounted

const Drill := preload("res://src/app/fleet_drill.gd")
const FlowTests := preload("res://tests/battle/test_battle_flow.gd")
const PAIR := ["Dawn_02", "Dawn_01"]
const HOLD := {"kind": "hold"}
const WITHDRAW := {"kind": "withdraw"}


static func run(check: Callable) -> void:
	_orders(check)
	_visibility(check)
	var normal := _finish(1, check)
	var fast := _finish(4, check)
	check.call(not normal.is_empty() and normal == fast, "Batching ticks preserves the complete player report")


static func _orders(check: Callable) -> void:
	var drill := Drill.new()
	check.call(drill.start() == "" and drill.start() == "already_started", "Start one private exercise")
	var view := drill.observe()
	check.call(view.ships.size() == 20 and view.contacts.size() == 20 and view.cap == 20, "Deploy 20 per side")
	check.call(view.speed == 0 and drill.advance() == "" and drill.observe().tick == 0, "Plan while paused")
	check.call(drill.speed(3) == "invalid_speed", "No unapproved speed")
	check.call(view.contacts.is_read_only() and view.contacts.Dusk_01.is_read_only()
			and view.contacts.Dusk_01.size() == 3 and not view.contacts.Dusk_01.friendly
			and view.contacts.Dusk_01.has_all(["position_m", "heading_rad"]), "No private contact fields")
	for invalid in [[], ["Dawn_01", "Dawn_01"], ["Dawn_01", 4], ["Dawn_01", "Dusk_02"], ["Dawn_01", "missing"]]:
		check.call(drill.issue(view, invalid, "selection", HOLD) != "", "Reject invalid selection " + str(invalid))
	check.call(drill.issue(view, PAIR, "selection", {"kind": "move", "point_m": Vector2(405, 0)})
			== "invalid_destination", "Reject formation if only one destination leaves the field")
	check.call(drill.issue(view, PAIR, "selection", {"kind": "escort", "target_id": "Dawn_02"})
			== "invalid_target", "No self escort within a batch")
	check.call(drill.observe() == view, "Failed batches leave all orders and revisions unchanged")
	check.call(drill.issue(view, PAIR, "selection", HOLD) == "", "Accept overrides together")
	check.call(drill.issue(view, PAIR, "selection", HOLD) == "duplicate_order", "Ignore replay")
	view = drill.observe()
	check.call(view.revision == 1 and view.ships.Dawn_01.order_id == view.ships.Dawn_02.order_id,
			"One revision and identity for the batch")
	check.call(drill.issue(view, [], "Vanguard", {"kind": "engage"}) == "", "Replace group order")
	view = drill.observe()
	check.call(view.ships.Dawn_01.kind == "hold" and view.ships.Dawn_03.source == "group", "Keep narrower order")
	check.call(drill.issue(view, PAIR, "selection", {"kind": "clear"}) == ""
			and drill.observe().ships.Dawn_02.source == "group", "Clear reveals latest group")
	view = drill.observe()
	check.call(drill.issue(view, view.ships.keys(), "selection", WITHDRAW) == "confirmation_required"
			and drill.observe() == view, "Free selection cannot bypass fleet confirmation")
	check.call(drill.issue(view, PAIR, "selection", WITHDRAW) == "", "Accept automatic exit for pair")
	view = drill.observe()
	check.call(view.region_m.has_point(view.ships.Dawn_01.goal_m) and view.region_m.has_point(view.ships.Dawn_02.goal_m),
			"Each exit destination is in the home region")
	drill.speed(1)
	drill.advance()
	check.call(drill.issue(view, PAIR, "selection", HOLD) == "stale_tick", "Reject old frame after unpausing")


static func _visibility(check: Callable) -> void:
	var f := FlowTests._fixture(1, false)
	f.fits.b.mounts["front"] = FlowTests.Fixtures._slot("test:spark")
	var flow: Drill.Flow = f.sim
	check.call(FlowTests._start(f) == "" and flow.observe("blue").contacts.is_empty(), "No initial contact leak")
	flow.set_contacts("red", 0, ["a"])
	flow.set_contacts("blue", 0, ["b"])
	FlowTests._send(flow, "red", "b", {"kind": "focus_fire", "target_id": "a"})
	flow.set_speed(1)
	flow.advance(0)
	var visible := flow.observe("blue")
	check.call(visible.pulses.size() == 1 and visible.pulses.is_read_only() and visible.pulses[0].is_read_only()
			and visible.pulses[0].size() == 2 and not visible.pulses[0].friendly, "Show only known pulse positions and side")
	flow.set_contacts("blue", 1, [])
	var lost := flow.observe("blue")
	check.call(lost.contacts.is_empty() and lost.pulses.is_empty() and flow.observe("red").pulses.size() == 1,
			"Losing a contact immediately hides its travelling effects")


static func _finish(rate: int, check: Callable) -> Dictionary:
	var drill := Drill.new()
	drill.start()
	drill.speed(rate)
	var error := ""
	for i in 1800:
		error = drill.advance()
		if not error.is_empty() or not drill.report().is_empty():
			break
	var report := drill.report()
	check.call(error == "" and not report.is_empty() and report.ticks == drill.observe().tick
			and report.ships.size() == 20 and report.outcome == drill.observe().outcome,
			"Commit, reload and compare hash at %dx" % rate)
	check.call(drill.advance() == "finished" and drill.report() == report, "No repeated settlement at %dx" % rate)
	return report
