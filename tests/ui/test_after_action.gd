extends RefCounted

const Results := preload("res://tests/battle/test_battle_results.gd")
const Map := preload("res://tests/ui/test_command_map.gd")


static func run(tree: SceneTree, check: Callable) -> void:
	var session: Results.Session = tree.root.get_node("App").session
	for key in [KEY_ENTER, KEY_ESCAPE, KEY_NONE]:
		var sample := Results.cinder(session)
		if key == KEY_ENTER:
			session.commit_battle(sample.result, "commit", 5)
		tree.change_scene_to_file("res://src/ui/campaign/command_map.tscn")
		await tree.scene_changed
		var map := tree.current_scene
		if key != KEY_ENTER:
			session.commit_battle(sample.result, "commit", 5)
		await tree.process_frame
		var panel := map.get_node_or_null("AfterAction")
		check.call(panel != null and panel.get_node("Outcome").text == "Victory"
				and panel.get_node("Continue").has_focus(), "Show committed report with focus")
		if panel == null:
			return
		var before := session.campaign_hash()
		Map._key(tree, KEY_4)
		check.call(session.campaign_hash() == before and session.player_map().paused,
				"Modal blocks campaign shortcuts")
		if key == KEY_NONE:
			Map._click(tree, panel.get_node("Continue").get_global_rect().get_center())
		else:
			Map._key(tree, key)
		await tree.process_frame
		await tree.process_frame
		check.call(tree.current_scene == map and not map.has_node("AfterAction") and session.campaign_hash() == before,
				"Dismiss without changing scene, time or rewards " + str(key))
		session.commit_battle(sample.result, "retry", 6)
		check.call(not map.has_node("AfterAction") and session.take_report().is_empty(), "No repeat modal")
		tree.unload_current_scene()
		await tree.process_frame
