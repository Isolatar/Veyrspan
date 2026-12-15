extends RefCounted

const Screen := preload("res://src/ui/shipyard/shipyard.gd")
const Events := preload("res://tests/ui/test_command_map.gd")


static func _click(tree: SceneTree, path: String) -> void:
	Events._click(tree, tree.current_scene.get_node(path).get_global_rect().get_center())


static func _confirm(screen: Screen) -> void:
	screen._dialog.get_ok_button().pressed.emit()


static func run(tree: SceneTree, check: Callable) -> void:
	var voyage: Screen.Session = tree.root.get_node("App").session
	var embed := tree.root.gui_embed_subwindows
	tree.root.gui_embed_subwindows = true
	voyage.start_fixture(Screen.Session.VOYAGE)
	var before := voyage.campaign_hash()
	tree.change_scene_to_file(Screen.MENU)
	await tree.scene_changed
	await tree.process_frame
	_click(tree, "%YardButton")
	await tree.process_frame
	await tree.process_frame
	var screen := tree.current_scene as Screen
	check.call(screen != null and screen.view.credits_cr == 100000, "Open practice yard while a voyage exists")
	if screen == null:
		tree.root.gui_embed_subwindows = embed
		return
	screen.slot = "yard_ui_" + Crypto.new().generate_random_bytes(10).hex_encode()
	var path := Screen.Session.Saves.DIRECTORY.path_join("slot_" + screen.slot + ".json")
	_click(tree, "Roster/sentinel")
	check.call(screen.selected == "sentinel" and screen.get_node("Inspector/To_stock").disabled
			and screen.get_node("Inspector/To_meridian").disabled, "Government ship cannot be sold or moved")
	Events._key(tree, KEY_DOWN)
	check.call(screen.selected == "wren", "Keyboard navigates the roster")
	_click(tree, "Roster/atlas")
	check.call(screen.get_node("Inspector/To_aurora").disabled, "Insufficient funds block purchase")
	_click(tree, "Roster/lumen")
	_click(tree, "Inspector/To_aurora")
	check.call(screen._dialog.visible and screen._dialog.dialog_text.contains("65,000 CR")
			and screen.view.revision == 0, "Show proposed balance before purchase")
	await tree.process_frame
	screen._dialog.get_cancel_button().pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check.call(not screen._dialog.visible and screen.session.player_yard().revision == 0, "Cancel has no cost")
	_click(tree, "Inspector/To_aurora")
	_confirm(screen)
	check.call(screen.view.ships.lumen.fleet_id == "aurora" and screen.view.credits_cr == 65000,
			"Purchase refreshes roster and wallet")
	_click(tree, "Save")
	_confirm(screen)
	check.call(FileAccess.file_exists(path), "Save practice in dedicated slot")
	_click(tree, "Inspector/To_meridian")
	_confirm(screen)
	check.call(screen.view.ships.lumen.fleet_id == "meridian" and screen.view.credits_cr == 65000,
			"Confirm transfer between fleets")
	_click(tree, "Inspector/To_stock")
	_confirm(screen)
	check.call(screen.view.ships.lumen.fleet_id == "stock" and screen.view.credits_cr == 100000, "Confirm sale")
	_click(tree, "Load")
	_confirm(screen)
	check.call(screen.view.ships.lumen.fleet_id == "aurora" and screen.view.credits_cr == 65000,
			"Load restores previous title and cash")
	await _staff(tree, screen, check)
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	Events._key(tree, KEY_ESCAPE)
	check.call(screen._dialog.visible and screen._dialog.title.contains("main menu"), "Escape prompts before discard")
	_confirm(screen)
	await tree.process_frame
	await tree.process_frame
	check.call(tree.current_scene.has_node("%YardButton") and voyage.campaign_hash() == before,
			"Return to unchanged voyage")
	tree.root.gui_embed_subwindows = embed
	tree.unload_current_scene()
	await tree.process_frame


static func _staff(tree: SceneTree, screen: Screen, check: Callable) -> void:
	_click(tree, "Roster/wren")
	Events._key(tree, KEY_C)
	check.call(screen.get_node("Inspector/Recruit").text == "Recruit 8"
			and screen.get_node("Inspector/Flagship").disabled, "Open Wren staffing by keyboard")
	_click(tree, "Inspector/Recruit")
	check.call(screen._dialog.visible and screen._dialog.dialog_text.contains("8 crew"), "Preview reserve draw")
	screen._dialog.get_cancel_button().pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check.call(screen.view.reserve.count == 60, "Cancel staffing without consuming crew")
	_click(tree, "Inspector/Captain_off_a")
	_confirm(screen)
	check.call(screen.get_node("Inspector/Captain_off_b").disabled and screen.view.fleets.aurora.command_bonus == 6,
			"Appoint captain and disable occupied post")
	_click(tree, "Inspector/Commander_off_b")
	_confirm(screen)
	check.call(screen.get_node("Inspector/Commander_off_c").disabled
			and screen.view.fleets.aurora.command_bonus == 9, "Appoint commander and show combined bonus")
	_click(tree, "Save")
	_confirm(screen)
	var saved := screen.session.campaign_hash()
	_click(tree, "Inspector/Recruit")
	_confirm(screen)
	check.call(screen.get_node("Inspector/Recruit").disabled and screen.view.reserve.count == 52,
			"Reinforce from the reserve")
	_click(tree, "Inspector/Release_off_a")
	_confirm(screen)
	check.call(not screen.get_node("Inspector/Captain_off_a").disabled and screen.view.fleets.aurora.command_bonus == 5,
			"Release makes the officer and post available")
	Events._key(tree, KEY_UP)
	check.call(screen.selected == "sentinel", "Navigate controlled ships in staffing mode")
	_click(tree, "Inspector/Flagship")
	check.call(screen._dialog.dialog_text.contains("replaces Wren"), "Preview replacement flagship")
	_confirm(screen)
	check.call(screen.view.fleets.aurora.flagship_id == "sentinel", "Designate a government ship without changing title")
	_click(tree, "Load")
	_confirm(screen)
	check.call(screen.session.campaign_hash() == saved and screen.view.fleets.aurora.command_bonus == 9
			and screen.view.reserve.count == 60, "Restore exact personnel from practice slot")
	_click(tree, "Roster/Trade")
	_click(tree, "Roster/wren")
	_click(tree, "Inspector/To_meridian")
	check.call(screen._dialog.dialog_text.contains("lose its flagship"), "Warn before transferring a flagship")
	_confirm(screen)
	_click(tree, "Roster/Crew")
	check.call(screen.view.fleets.aurora.command_bonus == 0 and screen.view.officers.off_a.target_id == "wren"
			and screen.view.ships.wren.fleet_id == "meridian", "Flagship departure with captain still aboard")
