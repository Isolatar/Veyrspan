extends RefCounted

const Yard := preload("res://tests/ui/test_shipyard.gd")
const Screen := Yard.Screen
const PANEL := "Roster/Exchange/"


static func _accept(tree: SceneTree, screen: Screen, path: String) -> void:
	Yard._click(tree, path)
	Yard._confirm(screen)


static func _cancel(tree: SceneTree, screen: Screen) -> void:
	await tree.process_frame
	screen._dialog.get_cancel_button().pressed.emit()
	await tree.process_frame
	await tree.process_frame


static func run(tree: SceneTree, check: Callable) -> void:
	var embed := tree.root.gui_embed_subwindows
	tree.root.gui_embed_subwindows = true
	tree.change_scene_to_file("res://src/ui/shipyard/shipyard.tscn")
	await tree.scene_changed
	await tree.process_frame
	var screen := tree.current_scene as Screen
	screen.slot = "gate_ui_" + Crypto.new().generate_random_bytes(10).hex_encode()
	var path := Screen.Session.Saves.DIRECTORY.path_join("slot_" + screen.slot + ".json")
	_accept(tree, screen, "Inspector/To_aurora")
	Yard.Events._key(tree, KEY_F)
	check.call(screen.selected == "lumen" and screen.get_node(PANEL + "Duel").disabled
			and screen.get_node(PANEL + "Install").disabled, "F opens the purchased ship with no draft")
	Yard._click(tree, PANEL + "s2")
	Yard._click(tree, PANEL + "autocannon_s")
	Yard._click(tree, PANEL + "Install")
	check.call(screen._dialog.visible and screen._dialog.dialog_text.contains("1000 CR")
			and screen._dialog.dialog_text.contains("Lumen (S2)"), "Review ship, hardpoint and price")
	await _cancel(tree, screen)
	check.call(screen.view.credits_cr == 65000 and screen.view.ships.lumen.installed.s2 == "base:pd_s",
			"Cancel exchange without changing money or mount")
	_accept(tree, screen, PANEL + "Install")
	check.call(screen.view.credits_cr == 64000 and screen.get_node(PANEL + "Install").disabled,
			"Charge once and clear draft")
	Yard.Events._key(tree, KEY_C)
	_accept(tree, screen, "Inspector/Recruit")
	_accept(tree, screen, "Inspector/Flagship")
	Yard._click(tree, "Roster/Refit")
	var ready := screen.session.campaign_hash()
	Yard._click(tree, PANEL + "Duel")
	check.call(screen._dialog.visible and screen._dialog.dialog_text.contains("Lumen vs Kite"), "Confirm opponent")
	await _cancel(tree, screen)
	check.call(screen.session.campaign_hash() == ready and not screen.has_node("DuelReport"), "Decline duel safely")
	_accept(tree, screen, PANEL + "Duel")
	await tree.process_frame
	Yard.Events._key(tree, KEY_R)
	check.call(screen.has_node("DuelReport") and screen.has_node(PANEL + "Duel")
			and screen.view.ships.lumen.hull_hp == 378 and screen.get_node("DuelReport/Losses").text.contains("10"),
			"Report shows crew losses and blocks yard shortcuts after damage")
	Yard._click(tree, "DuelReport/Continue")
	await tree.process_frame
	Yard.Events._key(tree, KEY_R)
	_accept(tree, screen, "Roster/Service/Repair")
	_accept(tree, screen, "Roster/Service/Finish")
	_accept(tree, screen, "Save")
	var saved := screen.session.campaign_hash()
	_accept(tree, screen, "Roster/Service/Restore_structural_fatigue")
	check.call(FileAccess.file_exists(path) and screen.session.campaign_hash() != saved, "Alter state after saving")
	_accept(tree, screen, "Load")
	Yard.Events._key(tree, KEY_F)
	var ship: Dictionary = screen.view.ships.lumen
	check.call(screen.session.campaign_hash() == saved and screen.view.fleets.aurora.flagship_id == "lumen"
			and ship.hull_hp == 520 and ship.hull_limit == 520 and ship.base_hp == 650
			and ship.installed.s2 == "base:autocannon_s" and ship.personnel.count == 15
			and ship.condition.xp == 1 and screen.view.fleets.aurora.command.supplies == 28,
			"Reload repaired flagship with the same identity, weapon, crew, experience, stores and fatigue")
	DirAccess.remove_absolute(path)
	tree.root.gui_embed_subwindows = embed
	tree.unload_current_scene()
	await tree.process_frame
