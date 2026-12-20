extends RefCounted

const Events := preload("res://tests/ui/test_command_map.gd")
const PAGE := "Expedition/Page/"


static func run(tree: SceneTree, check: Callable) -> void:
	var session: Events.Session = tree.root.get_node("App").session
	var embed := tree.root.gui_embed_subwindows
	tree.root.gui_embed_subwindows = true
	session.start_fixture(Events.Session.VOYAGE)
	session.pause_campaign(true)
	tree.change_scene_to_file("res://src/ui/campaign/command_map.tscn")
	await tree.scene_changed
	await tree.process_frame
	var map := tree.current_scene as Events.Screen
	map.set_process(false)
	var before := session.campaign_hash()
	var draft := map.atlas.draft.duplicate()
	Events._key(tree, KEY_SPACE)
	Events._key(tree, KEY_E)
	var panel := map._overlay as Events.Screen.Expedition
	map._process(1.0)
	check.call(not map._data.paused and session.player_map().nav.now_min == 0, "Hold running voyage during expedition")
	check.call(map.get_node(PAGE + "Review").has_focus() and map.get_node(PAGE + "Title").text == "Periodic pulse"
			and not map.has_node(PAGE + "record"), "E opens with no hidden contents")
	Events._key(tree, KEY_ENTER)
	check.call(map.get_node(PAGE + "Confirm").has_focus() and panel._view.minute == 0, "Review before charging time")
	Events._key(tree, KEY_ESCAPE)
	check.call(panel._view.minute == 0 and panel._confirm == "", "Escape cancels the pending scan")
	for step in 2:
		Events._key(tree, KEY_ENTER)
	check.call(panel._view.minute == 20 and map.get_node(PAGE + "Title").text == "Silent relay"
			and map.has_node(PAGE + "record"), "Keyboard survey identifies the relay")
	for step in 3:
		Events._key(tree, KEY_ENTER)
	check.call(panel._team.used == 2 and panel._view.minute == 50, "Auto drafts and confirms guidance record")
	Events._key(tree, KEY_ENTER)
	for id in ["Review", "Confirm", "device", "logs"]:
		Events._button(tree, map, PAGE + id)
	check.call(panel._items == ["logs"], "Switching salvage on the Hollow vessel replaces the previous choice")
	for id in ["Review", "Confirm", "Next", "Review", "Confirm"]:
		Events._button(tree, map, PAGE + id)
	check.call(panel._contact.status == "depleted" and not map.has_node(PAGE + "Tow"),
			"Rival depletion removes the hull and all material")
	Events._button(tree, map, PAGE + "Restart")
	Events._key(tree, KEY_ESCAPE)
	check.call(panel._contact.status == "depleted", "Cancelling restart preserves observations")
	for id in ["Restart", "Confirm", "contact_03", "Review", "Confirm", "circuits", "metals"]:
		Events._button(tree, map, PAGE + id)
	check.call(map.get_node(PAGE + "Review").disabled and "18" in map.get_node(PAGE + "Quote").text,
			"Explain the overfilled hold and prevent confirmation")
	Events._button(tree, map, PAGE + "Auto")
	check.call(panel._items == ["circuits", "frames"] and not map.get_node(PAGE + "Review").disabled,
			"Auto selects a legal load")
	Events._button(tree, map, PAGE + "Tow")
	Events._button(tree, map, PAGE + "Cancel")
	check.call(panel._view.minute == 20 and panel._items.size() == 2, "Cancel tow retains the draft")
	Events._button(tree, map, PAGE + "Tow")
	Events._button(tree, map, PAGE + "Confirm")
	check.call(panel._team.tow_hp == 160 and panel._team.hold.is_empty() and panel._view.minute == 65,
			"Mouse confirms a tow instead of taking the draft")
	Events._key(tree, KEY_ESCAPE)
	await tree.process_frame
	Events._key(tree, KEY_SPACE)
	check.call(map._overlay == null and map.get_node("Explore").has_focus(), "Return focus to Explore")
	Events._button(tree, map, "Explore")
	Events._button(tree, map, PAGE + "Back")
	await tree.process_frame
	check.call(map._overlay == null and map.atlas.draft == draft and session.campaign_hash() == before,
			"Preserve voyage time, resources and draft route")
	tree.unload_current_scene()
	await tree.process_frame
	tree.root.gui_embed_subwindows = embed
