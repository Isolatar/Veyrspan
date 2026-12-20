extends SceneTree
## Standalone review of a committed fixture. No user save slot is touched.

const Results := preload("res://tests/battle/test_battle_results.gd")


func _initialize() -> void:
	_open.call_deferred()


func _open() -> void:
	var session: Results.Session = root.get_node("App").session
	var sample := Results.cinder(session, OS.get_cmdline_user_args().has("--defeat"))
	if sample.is_empty() or session.commit_battle(sample.result, "commit", 5).error_code != "":
		quit(1)
		return
	change_scene_to_file("res://src/ui/campaign/command_map.tscn")
