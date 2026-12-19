extends RefCounted

const Yard := preload("res://tests/ui/test_shipyard.gd")
const Screen := Yard.Screen
const PREFIX := "Roster/Service/"


static func run(tree: SceneTree, check: Callable) -> void:
	var embed := tree.root.gui_embed_subwindows
	tree.root.gui_embed_subwindows = true
	tree.change_scene_to_file("res://src/ui/shipyard/shipyard.tscn")
	await tree.scene_changed
	await tree.process_frame
	var screen := tree.current_scene as Screen
	screen.slot = "repair_ui_" + Crypto.new().generate_random_bytes(10).hex_encode()
	var path := Screen.Session.Saves.DIRECTORY.path_join("slot_" + screen.slot + ".json")
	Yard.Events._key(tree, KEY_R)
	check.call(screen.selected == "solace" and screen.view.ships.solace.service.maximum == 720,
			"R opens damaged Solace from yard stock")
	Yard._click(tree, PREFIX + "sentinel")
	check.call(screen.get_node(PREFIX + "Repair").disabled, "Block work on government property")
	Yard.Events._key(tree, KEY_DOWN)
	check.call(screen.selected == "wren" and screen.get_node(PREFIX + "Repair").disabled, "No work on intact Wren")
	Yard._click(tree, PREFIX + "solace")
	Yard._click(tree, PREFIX + "Repair")
	check.call(screen._dialog.dialog_text.contains("720 HP") and screen._dialog.dialog_text.contains("2 supplies")
			and screen._dialog.dialog_text.contains("60 min"), "Review HP, supplies and duration")
	screen._dialog.get_cancel_button().pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check.call(screen.view.revision == 0 and screen.view.service.job.is_empty(), "Cancel without booking")
	Yard._click(tree, PREFIX + "Repair")
	Yard._confirm(screen)
	check.call(screen.get_node(PREFIX + "Restore_structural_fatigue").disabled
			and screen.view.fleets.meridian.command.supplies == 18, "Reserve bay and debit supplies")
	Yard._click(tree, "Roster/Trade")
	check.call(screen.get_node("Inspector/To_aurora").disabled, "Ship cannot transfer during work")
	Yard._click(tree, "Roster/Repairs")
	Yard._click(tree, PREFIX + "Finish")
	Yard._confirm(screen)
	check.call(screen.get_node(PREFIX + "Repair").disabled and screen.view.ships.solace.service.current == 720,
			"Routine work stops at limit")
	Yard._click(tree, PREFIX + "Restore_structural_fatigue")
	check.call(screen._dialog.dialog_text.contains("12000 CR") and screen._dialog.dialog_text.contains("4 yard components")
			and screen._dialog.dialog_text.contains("360 min"), "Restoration preview discloses all costs")
	Yard._confirm(screen)
	Yard._click(tree, "Save")
	Yard._confirm(screen)
	var saved := screen.session.campaign_hash()
	check.call(FileAccess.file_exists(path) and screen.view.credits_cr == 88000, "Save active restoration")
	Yard._click(tree, PREFIX + "Finish")
	Yard._confirm(screen)
	check.call(screen.view.ships.solace.service.maximum == 900 and screen.view.ships.solace.service.current == 720
			and not screen.has_node(PREFIX + "Restore_structural_fatigue"), "Clear only the fault")
	Yard._click(tree, "Load")
	Yard._confirm(screen)
	check.call(screen.session.campaign_hash() == saved and screen.view.service.job.due_min == 420,
			"Resume paid work at prior minute")
	Yard._click(tree, PREFIX + "Finish")
	Yard._confirm(screen)
	Yard._click(tree, PREFIX + "Repair")
	Yard._confirm(screen)
	Yard._click(tree, PREFIX + "Finish")
	Yard._confirm(screen)
	check.call(screen.view.service.minute == 480 and screen.view.credits_cr == 88000
			and screen.view.ships.solace.service.current == 900 and screen.view.fleets.meridian.command.supplies == 16,
			"Complete restoration and top up hull without duplicate fees")
	DirAccess.remove_absolute(path)
	tree.unload_current_scene()
	await tree.process_frame
	tree.root.gui_embed_subwindows = embed
