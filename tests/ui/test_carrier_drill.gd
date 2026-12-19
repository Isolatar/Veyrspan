extends RefCounted

const Tactical := preload("res://tests/ui/test_tactical_command.gd")
const Events := Tactical.Events
const Screen := Tactical.Screen


static func run(tree: SceneTree, check: Callable) -> void:
	var session: Events.Session = tree.root.get_node("App").session
	session.start_fixture(Events.Session.VOYAGE)
	var before := session.campaign_hash()
	tree.change_scene_to_file(Screen.MENU)
	await tree.scene_changed
	await tree.process_frame
	Tactical._press(tree, "%CarrierButton")
	await tree.scene_changed
	var sim := tree.current_scene as Screen
	check.call(sim != null and sim.wing == "Lance" and sim.view.speed == 0, "Open paused carrier exercise")
	if sim == null:
		return
	sim.set_physics_process(false)
	var field := sim.field
	var corner := field.global_position
	var friendly := corner + field.screen(sim.view.ships.Dawn_04.position_m)
	var target := corner + field.screen(sim.view.contacts.Dusk_04.position_m)
	check.call(sim.get_node("Wing_strike").visible and not sim.get_node("withdraw").visible
			and sim.get_node("AirCount").text.contains("0 / 8"), "Separate fighter counts and orders")
	Tactical._press(tree, "Wing_strike")
	Events._click(tree, friendly)
	check.call(sim.armed == "strike" and sim.view.revision == 0, "Reject friendly strike")
	Events._click(tree, target)
	check.call(sim.view.fighters.wings.Lance.kind == "strike" and sim.armed == "", "Click enemy to strike")
	Events._key(tree, KEY_Q)
	Tactical._press(tree, "Wing_escort")
	Events._click(tree, friendly)
	check.call(sim.view.fighters.wings.Kite.kind == "escort" and sim.wing == "Kite", "Q and click to escort")
	Tactical._press(tree, "Wing_patrol")
	Events._key(tree, KEY_ESCAPE)
	check.call(sim.armed == "" and not sim._dialog.visible, "Cancel armed patrol")
	var point := corner + field.screen(Vector2(-120, 180))
	Tactical._mouse(tree, MOUSE_BUTTON_RIGHT, point, point)
	check.call(sim.view.fighters.wings.Kite.kind == "patrol", "Context patrol on empty space")
	Tactical._press(tree, "Lance")
	Tactical._press(tree, "Wing_intercept")
	Events._click(tree, target)
	check.call(sim.view.fighters.wings.Lance.kind == "intercept", "Select second squadron and intercept")
	Events._key(tree, KEY_R)
	Events._key(tree, KEY_SPACE)
	for i in 50:
		sim._physics_process(1.0 / 60)
	Tactical._press(tree, "Pause")
	check.call(sim.view.fighters.airborne == 4 and sim.view.fighters.wings.Lance.phase == "ready",
			"Recall prevents relaunch while other wing flies")
	Events._key(tree, KEY_D)
	check.call(sim.view.fighters.wings.Lance.kind == "auto", "Resume automatic doctrine")
	Tactical._press(tree, "Carrier")
	check.call(sim.selected == ["Dawn_03"] and sim.get_node("withdraw").visible
			and not sim.get_node("Wing_strike").visible, "Carrier selection restores ship commands")
	Events._click(tree, corner + field.screen(sim.view.fighters.wings.Kite.position_m))
	check.call(sim.wing == "Kite" and sim.selected.is_empty(), "Select formation directly")
	Events._key(tree, KEY_F)
	check.call(field.zoom > 1.0, "Frame selected squadron")
	Tactical._press(tree, "Reset")
	Tactical._press(tree, "Wing_recall")
	Events._key(tree, KEY_W)
	check.call(sim.wing == "Lance" and sim.view.fighters.wings.Kite.kind == "recall",
			"Changing selection preserves recall")
	Tactical._press(tree, "Rate4")
	for i in 450:
		sim._physics_process(1.0 / 60)
		if sim.has_node("AfterAction"):
			break
	check.call(sim.has_node("AfterAction/Losses") and sim.get_node("AfterAction/Losses").text.contains("Supplies spent")
			and sim.drill.report().fighters.losses > 0, "Report recorded losses and supply costs")
	if sim.has_node("AfterAction"):
		Tactical._press(tree, "AfterAction/Continue")
		await tree.scene_changed
	check.call(tree.current_scene.has_node("%CarrierButton") and session.campaign_hash() == before
			and session.take_report().is_empty(), "Return to unmodified voyage")
	tree.unload_current_scene()
	await tree.process_frame
	await _shortage_and_exit(tree, check)


static func _shortage_and_exit(tree: SceneTree, check: Callable) -> void:
	for withdraw in [false, true]:
		tree.change_scene_to_file("res://src/ui/battle/carrier_drill.tscn")
		await tree.scene_changed
		var sim := tree.current_scene as Screen
		sim.set_physics_process(false)
		Tactical._press(tree, "Rate4")
		for i in 20:
			sim._physics_process(1.0 / 60)
		if withdraw:
			Tactical._press(tree, "Fleet")
			Tactical._press(tree, "withdraw")
			check.call(sim._dialog.visible and sim.view.speed == 0, "Confirm carrier group withdrawal")
			sim._dialog.hide()
			sim._dialog.confirmed.emit()
			Events._key(tree, KEY_W)
			check.call(sim.get_node("Wing_strike").disabled, "Withdrawal prevents new fighter orders")
			Tactical._press(tree, "Rate4")
			sim._physics_process(1.0 / 60)
			check.call(sim.view.fighters.wings.Lance.phase == "returning", "Recall distant squadron before exiting")
		var grounded := false
		for i in 400:
			sim._physics_process(1.0 / 60)
			if sim.view.fighters.wings.Lance.phase == "grounded":
				grounded = sim.get_node("Wing_auto").disabled and sim.get_node("DeckCost").text == "Insufficient supplies"
			if sim.has_node("AfterAction"):
				break
		if withdraw:
			check.call(sim.view.fighters.wings.Lance.phase == "retreated" and sim.view.fighters.airborne == 0
					and sim.view.active_count == 0, "Squadrons depart with carrier")
		else:
			check.call(grounded and sim.view.fighters.supplies == 1, "Explain why the last supply cannot pay for two")
			check.call(sim.has_node("AfterAction") and sim.drill.report().fighters.spent == 4,
					"Only completed deck work reaches report")
		tree.unload_current_scene()
		await tree.process_frame
