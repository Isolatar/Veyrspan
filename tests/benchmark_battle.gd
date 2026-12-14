extends SceneTree
## Measure one 60 Hz tactical step per displayed frame, independent of
## automatic catch-up. The clock is instrumentation only.

const Screen := preload("res://src/ui/battle/tactical_command.gd")
const LIMIT := 3600


func _initialize() -> void:
	_run.call_deferred()


func _stats(times: Array[int]) -> Dictionary:
	if times.is_empty():
		return {}
	times.sort()
	var total := 0
	for usec in times:
		total += usec
	return {"frames": times.size(), "mean_ms": snappedf(total / (1000.0 * times.size()), 0.001),
			"median_ms": times[ceili(times.size() * 0.5) - 1] / 1000.0,
			"p95_ms": times[ceili(times.size() * 0.95) - 1] / 1000.0, "max_ms": times.back() / 1000.0}


func _run() -> void:
	if change_scene_to_file("res://src/ui/battle/tactical_command.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var screen := current_scene as Screen
	screen.set_physics_process(false)
	for i in 5:
		await process_frame
	screen._rate(1)
	var frames: Array[int] = []
	var full: Array[int] = []
	var steps: Array[int] = []
	var targets := {}
	var switches := 0
	var reasons := {}
	var first_pulse := -1
	var started := Time.get_ticks_usec()
	for tick in LIMIT:
		var at_cap: bool = screen.view.ships.size() == 20 and screen.view.contacts.size() == 20
		var step := Time.get_ticks_usec()
		screen._physics_process(1.0 / 60.0)
		steps.append(Time.get_ticks_usec() - step)
		var view := screen.view
		if view.tick != tick + 1:
			printerr("Drill stopped advancing at tick ", view.tick)
			quit(1)
			return
		if first_pulse == -1 and not view.pulses.is_empty():
			first_pulse = view.tick
		for id in view.ships:
			var row: Dictionary = view.ships[id]
			if not row.target_id.is_empty():
				if targets.has(id) and targets[id] != row.target_id:
					switches += 1
				targets[id] = row.target_id
			if not row.reason.is_empty():
				reasons[row.reason] = reasons.get(row.reason, 0) + 1
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append(now - started)
		started = now
		if at_cap:
			full.append(frames.back())
		if not screen.drill.report().is_empty():
			print(JSON.stringify({"display": DisplayServer.get_name(), "tick": view.tick, "outcome": view.outcome,
					"active": view.active_count, "contacts": view.contacts.size(), "first_pulse": first_pulse,
					"retargets": switches, "reason_ship_ticks": reasons, "all": _stats(frames),
					"full_strength": _stats(full), "step": _stats(steps)}))
			quit(0)
			return
	printerr("Drill did not commit within ", LIMIT, " ticks")
	quit(1)
