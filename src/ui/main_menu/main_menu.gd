extends Control


func _ready() -> void:
	%ExitButton.pressed.connect(get_tree().quit)
	%ExitButton.grab_focus()
	print_verbose("Veyrspan main menu ready")
