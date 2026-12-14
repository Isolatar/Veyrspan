extends RefCounted

const Screen := preload("res://src/ui/battle/tactical_command.gd")
const Events := preload("res://tests/ui/test_command_map.gd")


static func _press(tree: SceneTree, id: String) -> void:
	Events._click(tree, tree.current_scene.get_node(id).get_global_rect().get_center())


static func _mouse(tree: SceneTree, button: MouseButton, start: Vector2, end: Vector2) -> void:
	for down in [true, false]:
		if not down and start != end:
			var motion := InputEventMouseMotion.new()
			motion.position = end
			motion.relative = end - start
			tree.root.push_input(motion, true)
		var event := InputEventMouseButton.new()
		event.position = start if down else end
		event.button_index = button
		event.pressed = down
		tree.root.push_input(event, true)


static func run(tree: SceneTree, check: Callable) -> void:
	var session: Events.Session = tree.root.get_node("App").session
	session.start_fixture(Events.Session.VOYAGE)
	var before := session.campaign_hash()
	tree.change_scene_to_file(Screen.MENU)
	await tree.scene_changed
	await tree.process_frame
	_press(tree, "%DrillButton")
	await tree.process_frame
	await tree.process_frame
	var sim := tree.current_scene as Screen
	check.call(sim != null and sim.selected.size() == 5 and sim.view.speed == 0, "Open drill paused from menu")
	if sim == null:
		return
	sim.set_physics_process(false)
	var field := sim.field
	var corner := field.global_position
	var a := corner + field.screen(sim.view.ships.Dawn_01.position_m)
	var b := corner + field.screen(sim.view.ships.Dawn_02.position_m)
	var rival := corner + field.screen(sim.view.contacts.Dusk_01.position_m)
	Events._click(tree, a)
	check.call(sim.selected == ["Dawn_01"] and sim.layer == "selection", "Pick one friendly ship")
	Events._click(tree, b, true)
	check.call(sim.selected == ["Dawn_01", "Dawn_02"], "Shift adds a ship")
	Events._click(tree, b, true)
	check.call(sim.selected == ["Dawn_01"], "Shift also removes a ship")
	_mouse(tree, MOUSE_BUTTON_LEFT, b + Vector2(7, 7), a - Vector2(7, 7))
	check.call(sim.selected == ["Dawn_01", "Dawn_02"], "Reverse box selects two ships")
	for down in [true, false]:
		var save := InputEventKey.new()
		save.keycode = KEY_9
		save.ctrl_pressed = true
		save.pressed = down
		tree.root.push_input(save, true)
	Events._key(tree, KEY_A)
	check.call(sim.layer == "fleet" and sim.selected.size() == 20, "Select all with A")
	Events._key(tree, KEY_9)
	check.call(sim.selected == ["Dawn_01", "Dawn_02"], "Recall saved control group")
	_mouse(tree, MOUSE_BUTTON_RIGHT, rival, rival)
	check.call(sim.view.ships.Dawn_01.kind == "focus_fire" and sim.view.ships.Dawn_02.target_id == "Dusk_01"
			and sim.view.tick == 0, "Right-click hostile contact while paused")
	_press(tree, "Vanguard")
	_press(tree, "hold")
	check.call(sim.view.ships.Dawn_01.kind == "focus_fire" and sim.view.ships.Dawn_03.kind == "hold"
			and sim.get_node("Override").text == "2 ship overrides", "Show overrides on fixed group")
	_press(tree, "Slot9")
	_press(tree, "clear")
	check.call(sim.view.ships.Dawn_01.kind == "hold", "Release only individual instructions")
	_press(tree, "intercept")
	Events._key(tree, KEY_ESCAPE)
	check.call(sim.armed == "" and not sim._dialog.visible, "Cancel armed command before leaving")
	_press(tree, "screen")
	Events._click(tree, rival)
	check.call(sim.armed == "screen" and sim.get_node("Notice").text.contains("valid target"), "Explain invalid target")
	var ally := corner + field.screen(sim.view.ships.Dawn_12.position_m)
	Events._click(tree, ally)
	check.call(sim.armed == "" and sim.view.ships.Dawn_01.kind == "screen", "Click an ally with armed order")
	_mouse(tree, MOUSE_BUTTON_RIGHT, ally, ally)
	check.call(sim.view.ships.Dawn_01.kind == "escort", "Right-click ally to escort")
	var centre := field.get_global_rect().get_center()
	_mouse(tree, MOUSE_BUTTON_RIGHT, centre, centre)
	check.call(sim.view.ships.Dawn_02.kind == "move", "Right-click space to move")
	_mouse(tree, MOUSE_BUTTON_WHEEL_UP, centre, centre)
	_mouse(tree, MOUSE_BUTTON_MIDDLE, centre, centre + Vector2(28, 0))
	check.call(field.zoom > 1 and field.centre.x < 0, "Wheel zoom and middle drag")
	Events._key(tree, KEY_F)
	check.call(field.zoom > 2 and field.centre.x < -100, "Frame current selection")
	_press(tree, "Reset")
	check.call(field.zoom == 1 and field.centre == Vector2.ZERO, "Reset camera")
	Events._key(tree, KEY_SPACE)
	Events._key(tree, KEY_EQUAL)
	sim._physics_process(1.0 / 60)
	_press(tree, "Pause")
	sim._physics_process(1.0 / 60)
	check.call(sim.view.tick == 2 and sim.view.speed == 0, "Keyboard speed and mouse pause")
	_press(tree, "clear")
	_press(tree, "Vanguard")
	_press(tree, "clear")
	_press(tree, "Fleet")
	_press(tree, "withdraw")
	check.call(sim._dialog.visible and sim.view.ships.Dawn_01.kind != "withdraw", "Fleet exit awaits confirmation")
	sim._dialog.hide()
	sim._dialog.confirmed.emit()
	check.call(sim.view.ships.Dawn_01.kind == "withdraw" and sim.view.speed == 0, "Confirmation keeps time paused")
	_press(tree, "Rate4")
	for i in 450:
		sim._physics_process(1.0 / 60)
		if sim.has_node("AfterAction"):
			break
	check.call(sim.has_node("AfterAction") and sim.view.active_count == 0 and sim.selected.is_empty(),
			"Exiting ships leave selection and result appears")
	if sim.has_node("AfterAction"):
		Events._key(tree, KEY_ENTER)
		await tree.process_frame
		await tree.process_frame
	check.call(tree.current_scene.has_node("%DrillButton") and session.campaign_hash() == before
			and session.take_report().is_empty(), "Return to unchanged voyage with no pending result")
	tree.unload_current_scene()
	await tree.process_frame
