extends SceneTree

const WorldStateTests := preload("res://tests/core/test_world_state.gd")
const CommandTests := preload("res://tests/core/test_commands.gd")
const CampaignTimeTests := preload("res://tests/core/test_campaign_time.gd")
const ContentTests := preload("res://tests/content/test_content_registry.gd")
const SaveTests := preload("res://tests/persistence/test_saves.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	# Wait until the root can accept children and grant keyboard focus.
	_run.call_deferred()


func _run() -> void:
	WorldStateTests.run(_check)
	CommandTests.run(_check)
	CampaignTimeTests.run(_check)
	ContentTests.run(_check)
	SaveTests.run(_check)
	if not OS.get_cmdline_user_args().has("--core-only"):
		await _check_project()

	if failures > 0:
		printerr("FAILED: %d of %d checks" % [failures, checks])
		quit(1)
		return
	print("PASS: %d checks" % checks)
	quit(0)


func _check_project() -> void:
	_check(ProjectSettings.get_setting("application/config/name") == "Veyrspan", "Project name")
	var path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	var scene := load(path) as PackedScene
	_check(scene != null, "Configured main scene loads")
	if scene != null:
		var menu := scene.instantiate()
		_check(menu is Control, "Main menu is a Control")
		if menu != null:
			root.add_child(menu)
			await process_frame
			_check_menu(menu)
			menu.free()


func _check_menu(menu: Node) -> void:
	var title := menu.get_node_or_null("%Title") as Label
	var exit_button := menu.get_node_or_null("%ExitButton") as Button
	_check(title != null and title.is_visible_in_tree() and title.text == "Veyrspan",
			"Visible Veyrspan title")
	_check(exit_button != null and exit_button.is_visible_in_tree()
			and exit_button.text == "Exit" and not exit_button.disabled and exit_button.has_focus(),
			"Exit is available and has keyboard focus")
	_check(exit_button != null and exit_button.pressed.is_connected(quit),
			"Exit closes the application")


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
