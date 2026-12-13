extends SceneTree

const Registry := preload("res://src/content/content_registry.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Expected one catalogue path after --")
		quit(2)
		return
	var registry := Registry.new()
	var errors := registry.load_file(args[0])
	for issue in errors:
		printerr("%s %s [%s] %s" % [issue.source, issue.path, issue.code, issue.message])
	if not errors.is_empty():
		quit(1)
		return
	print("Validated %d definitions in %s" % [registry.ids().size(), args[0]])
	quit(0)
