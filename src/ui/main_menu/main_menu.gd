extends Control

const Session := preload("res://src/app/campaign_session.gd")
const MAP := "res://src/ui/campaign/command_map.tscn"

var _session: Session
var _confirm: ConfirmationDialog
var _pending: Callable


func _ready() -> void:
	_session = get_node("/root/App").session
	var live := _session.campaign_id() == Session.VOYAGE
	%ResumeButton.visible = live
	%ResumeButton.pressed.connect(_open_map)
	%NewButton.pressed.connect(_request.bind(_new_voyage))
	%LoadButton.pressed.connect(_request.bind(_load_voyage))
	%DrillButton.tooltip_text = "Practise fleet command with 20 ships per side. Your voyage stays in memory."
	%DrillButton.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://src/ui/battle/tactical_command.tscn"))
	%CarrierButton.tooltip_text = "Command two fighter squadrons in a five-on-five practice battle."
	%CarrierButton.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://src/ui/battle/carrier_drill.tscn"))
	%YardButton.tooltip_text = "Practise ownership and transfers with a separate budget and save."
	%YardButton.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://src/ui/shipyard/shipyard.tscn"))
	%TradeButton.tooltip_text = "Try a safe trade run with a separate Kestrel and wallet. Leaving resets the run."
	%TradeButton.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://src/ui/trade/exchange.tscn"))
	%LoadButton.disabled = not _session.has_quicksave()
	%LoadButton.tooltip_text = "No navigation quicksave yet" if %LoadButton.disabled else "Load the navigation quicksave"
	if live:
		%ExitButton.pressed.connect(_request.bind(get_tree().quit))
	else:
		%ExitButton.pressed.connect(get_tree().quit)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Leave this voyage?"
	_confirm.dialog_text = "Unsaved progress will be lost."
	_confirm.confirmed.connect(func() -> void: _pending.call())
	add_child(_confirm)
	if live:
		%ResumeButton.grab_focus()
	else:
		%NewButton.grab_focus()
	print_verbose("Veyrspan main menu ready")


func _request(action: Callable) -> void:
	if _session.campaign_id() == Session.VOYAGE:
		_pending = action
		_confirm.popup_centered()
	else:
		action.call()


func _new_voyage() -> void:
	var result := _session.start_fixture(Session.VOYAGE)
	if result.error_code.is_empty():
		_session.pause_campaign(true)
		_open_map()
	else:
		%Message.text = result.error_code.capitalize()


func _load_voyage() -> void:
	var result := _session.load_slot(Session.QUICK_SLOT, Session.VOYAGE)
	if result.error_code.is_empty():
		_open_map()
	else:
		%Message.text = "Load failed • " + result.error_code.capitalize()


func _open_map() -> void:
	get_tree().change_scene_to_file(MAP)
