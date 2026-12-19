extends RefCounted

const Yard := preload("res://tests/ui/test_shipyard.gd")
const Screen := Yard.Screen
const PanelView := Screen.PanelView
const PREFIX := "Roster/Command/"


static func run(tree: SceneTree, check: Callable) -> void:
	var embed := tree.root.gui_embed_subwindows
	tree.root.gui_embed_subwindows = true
	tree.change_scene_to_file("res://src/ui/shipyard/shipyard.tscn")
	await tree.scene_changed
	await tree.process_frame
	var screen := tree.current_scene as Screen
	screen.slot = "fleet_ui_" + Crypto.new().generate_random_bytes(10).hex_encode()
	var path := Screen.Session.Saves.DIRECTORY.path_join("slot_" + screen.slot + ".json")
	Yard.Events._key(tree, KEY_G)
	await tree.process_frame
	var panel := screen.get_node("Roster/Command") as PanelView
	check.call(panel != null and panel._choices.size() == 2 and panel._report.capacity == 7,
			"Open Aurora command by keyboard")
	check.call(panel.get_node("Assign_aurora_line").disabled and panel.get_node("Apply_alpha").disabled,
			"Block empty batch and missing template")
	Yard.Events._click(tree, panel._choices.wren.get_global_rect().get_center())
	check.call(panel._marked.keys() == ["wren"], "Click one row in command roster")
	Yard._click(tree, PREFIX + "All")
	Yard._click(tree, PREFIX + "Assign_aurora_line")
	check.call(screen._dialog.visible and screen._dialog.dialog_text.contains("8 / 7")
			and screen._dialog.dialog_text.contains("Overload"), "Preview batch load and planning penalty")
	screen._dialog.get_cancel_button().pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check.call(screen.view.revision == 0 and panel._marked.size() == 2, "Cancellation preserves pending selection")
	Yard._click(tree, PREFIX + "Assign_aurora_line")
	Yard._confirm(screen)
	check.call(screen.view.fleets.aurora.command.assignments.size() == 2, "Assign both selected ships")
	Yard._click(tree, PREFIX + "Edit_aurora_line")
	await tree.process_frame
	panel = screen.get_node("Roster/Command")
	check.call(panel._editor.visible and panel._title.has_focus(), "Open name and doctrine editor")
	panel._title.text = "Vanguard"
	panel._stance.select(1)
	panel._editor.get_ok_button().pressed.emit()
	await tree.process_frame
	check.call(screen._dialog.visible and screen._dialog.dialog_text.contains("Vanguard"), "Review group edit")
	Yard._confirm(screen)
	check.call(screen.view.fleets.aurora.command.groups.aurora_line.stance == "engage", "Commit new doctrine")
	Yard._click(tree, PREFIX + "Store_alpha")
	Yard._confirm(screen)
	check.call(not screen.get_node(PREFIX + "Apply_alpha").disabled, "Enable compatible template")
	Yard._click(tree, "Save")
	Yard._confirm(screen)
	var saved := screen.session.campaign_hash()
	panel = screen.get_node("Roster/Command")
	for index in panel._filter.item_count:
		if panel._filter.get_item_text(index) == "Class / Frigate":
			panel._filter.select(index)
			panel._filter.item_selected.emit(index)
	Yard._click(tree, PREFIX + "All")
	check.call(panel._marked.keys() == ["wren"] and not panel._choices.sentinel.visible, "Select only filtered hulls")
	Yard._click(tree, PREFIX + "Remove")
	Yard._confirm(screen)
	check.call(screen.view.fleets.aurora.command.assignments == {"sentinel": "aurora_line"},
			"Ungroup only visible selected hulls")
	Yard._click(tree, PREFIX + "Apply_alpha")
	check.call(screen._dialog.dialog_text.contains("Sentinel, Wren")
			and screen._dialog.dialog_text.contains("Vanguard"), "Preview destination groups before applying template")
	Yard._confirm(screen)
	check.call(screen.view.fleets.aurora.command.assignments.size() == 2, "Apply saved group layout")
	Yard._click(tree, PREFIX + "Meridian")
	panel = screen.get_node("Roster/Command")
	check.call(panel._choices.keys() == ["solace"] and panel.get_node("Apply_alpha").disabled,
			"Switch fleet without leaking selection or templates")
	Yard._click(tree, "Roster/Trade")
	Yard._click(tree, "Roster/wren")
	Yard._click(tree, "Inspector/To_meridian")
	Yard._confirm(screen)
	Yard._click(tree, "Roster/Fleet")
	Yard._click(tree, PREFIX + "Aurora")
	check.call(screen.get_node(PREFIX + "Apply_alpha").disabled, "Disable incompatible template after transfer")
	Yard._click(tree, "Load")
	Yard._confirm(screen)
	check.call(screen.session.campaign_hash() == saved and not screen.get_node(PREFIX + "Apply_alpha").disabled,
			"Reload exact saved plan in the active editor")
	DirAccess.remove_absolute(path)
	tree.unload_current_scene()
	await tree.process_frame
	await _scale(tree, check)
	tree.root.gui_embed_subwindows = embed


static func _scale(tree: SceneTree, check: Callable) -> void:
	var world: Screen.Session.World = Screen.Scenario.create().world
	var view := world.yard_view("player").duplicate(true)
	var fleet: Dictionary = view.fleets.aurora
	fleet.ships.clear()
	for i in 100:
		var id := "hull_%03d" % i
		view.ships[id] = view.ships.wren.duplicate(true)
		view.ships[id].name = id
		view.ships[id]["class"] = "destroyer" if i % 2 else "frigate"
		fleet.ships.append(id)
		fleet.command.weights[id] = 3
	var panel := PanelView.new()
	tree.root.add_child(panel)
	panel.build(view, "aurora")
	await tree.process_frame
	panel._select_visible()
	check.call(panel._marked.size() == 100, "Select all 100 eligible ships including offscreen rows")
	for index in panel._filter.item_count:
		if panel._filter.get_item_text(index) == "Class / Frigate":
			panel._filter_rows(index)
	panel._select_visible()
	check.call(panel._marked.size() == 50, "Filter 100 hulls to a 50-ship batch")
	panel.queue_free()
	await tree.process_frame
