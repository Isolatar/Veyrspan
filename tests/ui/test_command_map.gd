extends RefCounted
## Use viewport events with controlled campaign deltas. No real save slots.

const Session := preload("res://src/app/campaign_session.gd")
const Screen := preload("res://src/ui/campaign/command_map.gd")


static func _key(tree: SceneTree, code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		tree.root.push_input(event, true)


static func _click(tree: SceneTree, point: Vector2, shift: bool = false) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.shift_pressed = shift
		event.pressed = down
		tree.root.push_input(event, true)


static func _button(tree: SceneTree, screen: Screen, id: String) -> void:
	_click(tree, screen.get_node(id).get_global_rect().get_center())


static func run(tree: SceneTree, check: Callable) -> void:
	var session: Session = tree.root.get_node("App").session
	tree.change_scene_to_file("res://src/ui/main_menu/main_menu.tscn")
	await tree.scene_changed
	_key(tree, KEY_ENTER)
	await tree.process_frame
	await tree.process_frame
	var screen := tree.current_scene as Screen
	check.call(screen != null and session.campaign_id() == Session.VOYAGE, "Enter launches a new voyage")
	if screen == null:
		return
	screen.set_process(false)
	var before := session.campaign_hash()
	check.call(session.player_map().paused and screen.get_node("Target").text == "Pale Orchard",
			"Start paused with an uncommitted route")
	var atlas := screen.atlas
	var corner := atlas.global_position
	_click(tree, corner + atlas.screen(Vector2i(-6000, -3000)))
	check.call(screen.get_node("Target").text == "Rivet" and screen.get_node("Warning").text.contains("Storm"),
			"Mouse selection displays a storm estimate")
	_click(tree, corner + atlas.screen(Vector2i(3000, 4000)), true)
	check.call(atlas.draft.size() == 2 and before == session.campaign_hash(), "Shift-click queues a free preview")
	_key(tree, KEY_ESCAPE)
	check.call(atlas.draft.is_empty() and session.campaign_hash() == before, "Escape clears preview only")
	_click(tree, corner + atlas.screen(Vector2i(3000, 4000)))
	_button(tree, screen, "Action")
	check.call(not session.player_map().paused and session.player_map().nav.arrival_min == 300,
			"Set course confirms and resumes")
	_key(tree, KEY_4)
	screen._process(1)
	check.call(session.player_map().nav.now_min == 48, "Eightfold speed advances 48 minutes")
	_key(tree, KEY_SPACE)
	screen._process(1)
	check.call(session.player_map().paused and session.player_map().nav.now_min == 48,
			"Space pauses without extra advancement")
	var spent: int = session.player_map().nav.fuel_micro
	_button(tree, screen, "Cancel")
	check.call(session.player_map().route.is_empty() and session.player_map().nav.fuel_micro == spent,
			"Cancel button keeps spent fuel")
	_click(tree, corner + atlas.screen(Vector2i(3000, 4000)))
	_button(tree, screen, "Action")
	for i in 6:
		screen._process(1)
	check.call(session.player_map().paused and session.player_map().local.system_id == "vs_06",
			"Stop on arrival without overshoot")
	_key(tree, KEY_L)
	check.call(atlas.system and screen.get_node("Action").text == "Approach station", "Open local chart")
	_button(tree, screen, "Action")
	screen._process(1)
	check.call(session.player_map().paused and screen.get_node("Action").text == "Dock", "Stop at berth")
	_button(tree, screen, "Action")
	check.call(session.player_map().local.station_id == "orchard_port"
			and screen.get_node("Action").text == "Undock", "Dock from the local map")
	_button(tree, screen, "Action")
	check.call(session.player_map().local.station_id == "", "Undock from the local map")
	_key(tree, KEY_G)
	_button(tree, screen, "Fleet")
	check.call(not atlas.system and atlas.screen(Vector2i(3000, 4000)) == atlas.size * .5, "Focus fleet")
	_button(tree, screen, "Menu")
	await tree.process_frame
	await tree.process_frame
	var resume := tree.current_scene.get_node_or_null("%ResumeButton") as Button
	check.call(resume != null and resume.visible and resume.has_focus(), "Return to menu with active session")
	var prior := session.campaign_hash()
	_key(tree, KEY_ENTER)
	await tree.process_frame
	await tree.process_frame
	check.call(tree.current_scene is Screen and session.campaign_hash() == prior, "Resume without resetting")
	tree.unload_current_scene()
	await tree.process_frame
