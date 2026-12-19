extends RefCounted

const Yard := preload("res://tests/ui/test_shipyard.gd")
const Screen := Yard.Screen
const PREFIX := "Roster/Recovery/"


static func run(tree: SceneTree, check: Callable) -> void:
	var embed := tree.root.gui_embed_subwindows
	tree.root.gui_embed_subwindows = true
	tree.change_scene_to_file("res://src/ui/shipyard/shipyard.tscn")
	await tree.scene_changed
	await tree.process_frame
	var screen := tree.current_scene as Screen
	screen.slot = "salvage_ui_" + Crypto.new().generate_random_bytes(10).hex_encode()
	var path := Screen.Session.Saves.DIRECTORY.path_join("slot_" + screen.slot + ".json")
	Yard.Events._key(tree, KEY_S)
	check.call(screen.get_node(PREFIX + "shield/Tick").text == "●", "S opens automatic value selection")
	Yard.Events._key(tree, KEY_DOWN)
	check.call(screen._wreck == "haven_02", "Navigate wrecks with keyboard")
	Yard._click(tree, PREFIX + "Previous")
	Yard._click(tree, PREFIX + "drive")
	check.call(screen.get_node(PREFIX + "Take").disabled, "Overloaded selection blocks review")
	Yard._click(tree, PREFIX + "Clear")
	check.call(screen.get_node(PREFIX + "Take").disabled, "Empty selection blocks review")
	Yard._click(tree, PREFIX + "frames")
	check.call(not screen.get_node(PREFIX + "Take").disabled, "Manual selection within capacity")
	Yard._click(tree, PREFIX + "Materials")
	Yard._click(tree, PREFIX + "Take")
	check.call(screen._dialog.dialog_text.contains("Ship components × 3") and screen._dialog.dialog_text.contains("reactor")
			and screen._dialog.dialog_text.contains("permanently lost"), "Confirm exact lots and loss")
	screen._dialog.get_cancel_button().pressed.emit()
	await tree.process_frame
	await tree.process_frame
	check.call(screen.view.revision == 0, "Cancel leaves wreck untouched")
	Yard._click(tree, PREFIX + "Take")
	Yard._confirm(screen)
	check.call(screen.view.service.components == 9 and screen.view.salvage.claimed == 1, "Unload into Haven")
	Yard._click(tree, "Save")
	Yard._confirm(screen)
	var saved := screen.session.campaign_hash()
	Yard._click(tree, PREFIX + "Meridian")
	Yard._click(tree, PREFIX + "Tow")
	check.call(screen._dialog.dialog_text.contains("9000 CR") and screen._dialog.dialog_text.contains("5 supplies")
			and screen._dialog.dialog_text.contains("160 HP"), "Disclose tow costs and condition")
	Yard._confirm(screen)
	check.call(screen.view.ships.relay.fleet_id == "meridian" and screen.view.credits_cr == 91000
			and screen.view.salvage.closed.size() == 2 and not screen.has_node(PREFIX + "Tow"), "Tow to chosen fleet and close empty ledger")
	Yard._click(tree, "Load")
	Yard._confirm(screen)
	check.call(screen.session.campaign_hash() == saved and screen._wreck == "haven_02"
			and screen.get_node(PREFIX + "Previous").disabled, "Reload with only the second wreck available")
	Yard._click(tree, PREFIX + "Tow")
	Yard._confirm(screen)
	Yard._click(tree, "Roster/Repairs")
	check.call(screen.selected == "relay" and screen.view.ships.relay.service.maximum == 640, "Inspect recovered ship")
	DirAccess.remove_absolute(path)
	tree.unload_current_scene()
	await tree.process_frame
	tree.root.gui_embed_subwindows = embed
