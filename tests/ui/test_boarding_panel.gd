extends RefCounted

const Events := preload("res://tests/ui/test_command_map.gd")
const PAGE := "BoardingDrill/Page/"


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
	Events._key(tree, KEY_B)
	var panel := map._overlay as Events.Screen.Boarding
	map._process(1.0)
	check.call(not map._data.paused and session.player_map().nav.now_min == 0, "Hold the running voyage during boarding")
	check.call(map.get_node(PAGE + "Review").has_focus() and panel._view.targets.size() == 2,
			"B opens two eligible targets with keyboard focus")
	Events._key(tree, KEY_ENTER)
	check.call(panel._view.available == 12 and map.get_node(PAGE + "Confirm").has_focus()
			and map.get_node(PAGE + "wisp").disabled, "Review fixes target before confirmation")
	Events._key(tree, KEY_ESCAPE)
	check.call(panel._confirm == "" and panel._view.supplies == 3, "Escape cancels without spending supplies")
	Events._button(tree, map, PAGE + "Team1")
	check.call("High" in map.get_node(PAGE + "Risk").text, "Display updated risk for a smaller party")
	for id in ["Review", "Confirm"]:
		Events._button(tree, map, PAGE + id)
	check.call("repelled" in map.get_node(PAGE + "Heading").text and panel._view.available == 8
			and not map.has_node(PAGE + "Review"), "Repelled attempt closes this target")
	Events._button(tree, map, PAGE + "Restart")
	Events._button(tree, map, PAGE + "Cancel")
	check.call(panel._view.available == 8, "Cancel restart preserves costs")
	Events._button(tree, map, PAGE + "Restart")
	Events._key(tree, KEY_ENTER)
	check.call(panel._view.available == 12 and panel._view.standing.is_empty(), "Reset only the drill")
	for step in 2:
		Events._key(tree, KEY_ENTER)
	check.call(panel._view.targets.keel.owner == "player" and panel._view.available == 4
			and map.get_node(PAGE + "Next").has_focus(), "Keyboard captures the original disabled freighter")
	Events._key(tree, KEY_ENTER)
	check.call(panel._selected == "wisp" and panel._view.targets.wisp.disputed
			and map.get_node(PAGE + "Team2").disabled, "Show disputed owner and limit party to remaining crew")
	for step in 2:
		Events._key(tree, KEY_ENTER)
	check.call(panel._view.standing.consortium.relations == -8 and panel._view.available == 0
			and map.get_node(PAGE + "Finish").has_focus(), "Show seizure consequences and end the drill")
	Events._key(tree, KEY_ENTER)
	await tree.process_frame
	Events._key(tree, KEY_SPACE)
	check.call(map._overlay == null and map.get_node("Boarding").has_focus(), "Focus returns to Boarding")
	Events._button(tree, map, "Boarding")
	for id in ["wisp", "Team3", "Review", "Confirm", "keel"]:
		Events._button(tree, map, PAGE + id)
	check.call(map.get_node(PAGE + "Review").disabled, "An oversized first commitment leaves no reserve")
	Events._button(tree, map, PAGE + "Back")
	await tree.process_frame
	check.call(map._overlay == null and map.atlas.draft == draft and session.campaign_hash() == before,
			"Early exit and completion preserve the voyage, clock and course")
	tree.unload_current_scene()
	await tree.process_frame
	tree.root.gui_embed_subwindows = embed
