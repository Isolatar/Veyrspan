extends RefCounted
## Drive the voyage and training screens with viewport events, without player saves.

const Events := preload("res://tests/ui/test_command_map.gd")
const Exchange := preload("res://tests/ui/test_exchange.gd")
const Battle := preload("res://tests/battle/test_battle_results.gd")
const PAGE := "Captain/Page/"


static func _click(tree: SceneTree, path: String) -> void:
	Events._click(tree, tree.current_scene.get_node(path).get_global_rect().get_center())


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
	Events._key(tree, KEY_C)
	map._process(1.0)
	check.call(not map._data.paused and session.player_map().nav.now_min == 0,
			"Hold the running voyage clock while inspecting the captain")
	check.call(map.get_node(PAGE + "Skills").has_focus() and map.get_node(PAGE + "Points").text == "0",
			"Open Character from the voyage with the starter captain")
	Events._key(tree, KEY_TAB)
	check.call(map.get_node(PAGE + "Standing").has_focus(), "Tab stays inside Character")
	Events._key(tree, KEY_4)
	Events._key(tree, KEY_L)
	check.call(map._rate == 0 and not map.atlas.system, "Map shortcuts do not leak through Character")
	var skills: Dictionary = session.player_progression().skills
	for id: String in skills:
		check.call(map.has_node(PAGE + id.get_slice(":", 1)), "Show skill " + id)
	_click(tree, PAGE + "trade_administration")
	check.call(map.get_node(PAGE + "Learn").text == "Locked" and map.get_node(PAGE + "Learn").disabled,
			"Specialist needs its prerequisite")
	Events._key(tree, KEY_F1)
	_click(tree, PAGE + "Skip")
	await tree.process_frame
	Events._key(tree, KEY_SPACE)
	check.call(map._overlay == null and map.atlas.draft == draft and session.campaign_hash() == before,
			"Skip guide without disturbing the course preview")
	await _practice(tree, map, check)
	check.call(map._overlay == null and map.atlas.draft == draft and session.campaign_hash() == before,
			"Completion, restart and early exit preserve voyage, wallet, time and draft")
	_click(tree, "Guide")
	_click(tree, PAGE + "Cinder")
	await tree.process_frame
	check.call(map.atlas.selected == "vs_08" and map.atlas.draft == [Vector2i(7000, 13000)]
			and session.campaign_hash() == before, "Cinder help previews a course without submitting it")
	await _outcomes(tree, map, check)
	tree.unload_current_scene()
	await tree.process_frame
	tree.root.gui_embed_subwindows = embed


static func _practice(tree: SceneTree, map: Events.Screen, check: Callable) -> void:
	Events._key(tree, KEY_F1)
	Events._key(tree, KEY_ENTER)
	check.call(map.get_node(PAGE + "Start").has_focus(), "Inspect skills before trade training")
	Events._key(tree, KEY_ENTER)
	await tree.process_frame
	var flight := map._overlay as Events.Screen.Flight
	check.call(flight != null and flight._buttons.Review.has_focus() and not flight.quantity.editable,
			"Keyboard opens the guided purchase")
	if flight == null:
		return
	_click(tree, "FirstFlight/Route/Fly")
	check.call(not flight._dialog.visible, "Cannot skip the purchase")
	Events._key(tree, KEY_ENTER)
	await Exchange._close(tree, flight, false)
	check.call(flight.state.revision == 0 and flight.state.credits_cr == 8000, "Cancelled quote leaves lesson unchanged")
	for path in ["Ticket/Review", "Route/Fly", "Ticket/Review", "Route/Refuel"]:
		var revision: int = flight.state.revision
		_click(tree, "FirstFlight/" + path)
		check.call(flight._dialog.visible, "Review guided order " + path)
		await Exchange._close(tree, flight, true)
		check.call(flight.state.revision == revision + 1, "Advance once on settlement of " + path)
	check.call(flight.state.free == 15 and flight.state.fuel == 60 and flight.state.credits_cr == 9848
			and flight._buttons.Leave.has_focus(), "Guide settles the real trade, transit and refill")
	_click(tree, "FirstFlight/Leave")
	await tree.process_frame
	check.call(map.get_node(PAGE + "Inspect").text == "Restart guide", "Offer restart after completion")
	_click(tree, PAGE + "Inspect")
	_click(tree, PAGE + "Start")
	await tree.process_frame
	check.call(map._overlay.state.revision == 0, "Restart creates a fresh practice route")
	Events._key(tree, KEY_ESCAPE)
	await tree.process_frame


static func _outcomes(tree: SceneTree, map: Events.Screen, check: Callable) -> void:
	var session := map.session
	for defeat in [false, true]:
		var trial := Battle.cinder(session, defeat)
		session.commit_battle(trial.result, "commit", 5)
		await tree.process_frame
		Events._key(tree, KEY_ENTER)
		await tree.process_frame
		if defeat:
			break
		_click(tree, "Character")
		_click(tree, PAGE + "market_literacy")
		_click(tree, PAGE + "Learn")
		Events._key(tree, KEY_ESCAPE)
		check.call(session.player_progression().points == 2, "Escape cancels permanent spending")
		_click(tree, PAGE + "Learn")
		Events._key(tree, KEY_ENTER)
		_click(tree, PAGE + "trade_administration")
		check.call(map.get_node(PAGE + "Points").text == "1" and not map.get_node(PAGE + "Learn").disabled,
				"Confirmed skill costs one point and unlocks its specialist")
		_click(tree, PAGE + "Standing")
		check.call(map.has_node(PAGE + "Faction_raiders"), "Battle standing appears for the affected faction")
		Events._key(tree, KEY_ESCAPE)
		await tree.process_frame
	_click(tree, "Action")
	_click(tree, PAGE + "Rescue")
	Events._key(tree, KEY_ESCAPE)
	check.call(session.player_recovery().pending, "Cancel rescue without charging the captain")
	_click(tree, PAGE + "Rescue")
	Events._key(tree, KEY_ENTER)
	check.call(not session.player_recovery().pending and session.player_recovery().rescues == 1
			and not map.has_node(PAGE + "Rescue"), "Rescue once and retire the quote")
	_click(tree, PAGE + "Back")
	check.call(map._action != "review_rescue", "Recovered voyage leaves the rescue prompt")
