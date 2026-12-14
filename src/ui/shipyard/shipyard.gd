extends Control
## A separate practice session. Never adopt this world into the live voyage.

const Session := preload("res://src/app/campaign_session.gd")
const Scenario := preload("res://src/sim/shipyard_scenario.gd")
const Yard := Session.World.Yard
const Portrait := preload("res://src/ui/shipyard/hull_portrait.gd")
const SKY := preload("res://src/ui/campaign/nebula.gdshader")
const MENU := "res://src/ui/main_menu/main_menu.tscn"

const NAVY := Color("081420")
const PANEL := Color("102337")
const TEXT := Color("edf7ff")
const DIM := Color("a4bfd3")
const TEAL := Color("6ce6d5")
const GOLD := Color("ffcf8c")
const BLUE := Color("9ccdf9")
const LINE := Color("2b465f")
const NAMES := {"stock": "Yard stock", "aurora": "Aurora", "meridian": "Meridian"}
const REASONS := {"not_owner": "Government property. You have command only.",
		"dealer_funds": "The yard cannot afford this ship.", "insufficient_funds": "Insufficient credits.",
		"fleet_full": "No free berths.", "ship_disabled": "Disabled ship.", "participant_reserved": "In an encounter."}

var slot := "yard_practice"
var session := Session.new()
var view := {}
var selected := "lumen"
var _rows := Control.new()
var _detail := Control.new()
var _dialog := ConfirmationDialog.new()
var _notice: Label
var _money: Label
var _pending := {}
var _order: Array = []


func _ready() -> void:
	var result := Scenario.create()
	if result.error_code != "" or session.activate(Scenario.ID, result.world) != "":
		push_error("Shipyard could not load the catalogue.")
		get_tree().change_scene_to_file.call_deferred(MENU)
		return
	_rect(self, Rect2(0, 0, 1280, 720), NAVY)
	_rect(self, Rect2(0, 0, 1280, 82), PANEL)
	var mark := TextureRect.new()
	mark.texture = load("res://src/ui/main_menu/mark.svg")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.position = Vector2(30, 23)
	mark.size = Vector2(38, 38)
	add_child(mark)
	_label(self, 85, 27, "V E Y R S P A N", 17, TEXT)
	_label(self, 258, 19, "Shipyard", 29, TEXT)
	_label(self, 414, 30, "HAVEN   /   PRACTICE", 14, TEAL)
	_money = _label(self, 687, 23, "", 22, GOLD)
	_button(self, "Save", Rect2(906, 21, 96, 40), "Save", _prompt.bind("save"))
	_button(self, "Load", Rect2(1013, 21, 96, 40), "Load", _prompt.bind("load"))
	_button(self, "Leave", Rect2(1120, 21, 126, 40), "Main menu", _prompt.bind("leave"))
	_label(self, 35, 101, "Fleet roster", 23, TEXT)
	_label(self, 451, 109, "Select a ship to review its options", 14, DIM)
	for group in [_rows, _detail]:
		group.name = "Roster" if group == _rows else "Inspector"
		add_child(group)
	_rect(self, Rect2(0, 655, 1280, 1), LINE)
	_notice = _label(self, 35, 673, "", 16, TEAL)
	_label(self, 932, 674, "Separate save   /   Voyage unchanged", 15, DIM)
	add_child(_dialog)
	_dialog.confirmed.connect(_confirm)
	_dialog.canceled.connect(func() -> void: _pending = {})
	_refresh("Select a stock ship to buy, or a fleet ship to sell or transfer.")


func _rect(parent: Control, area: Rect2, colour: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.position = area.position
	rect.size = area.size
	rect.color = colour
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect


func _label(parent: Control, x: int, y: int, value: String, px: int, colour: Color) -> Label:
	var label := Label.new()
	label.position = Vector2(x, y)
	label.text = value
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", colour)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	return style


func _button(parent: Control, id: String, area: Rect2, title: String, action: Callable, active: bool = false) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.position = area.position
	button.size = area.size
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", TEAL if active else TEXT)
	button.add_theme_stylebox_override("normal", _style(Color("124149") if active else PANEL, TEAL if active else LINE))
	button.add_theme_stylebox_override("hover", _style(Color("214965"), BLUE))
	button.add_theme_stylebox_override("pressed", _style(Color("20525b"), TEAL))
	button.add_theme_stylebox_override("disabled", _style(NAVY, LINE))
	button.pressed.connect(action)
	parent.add_child(button)
	return button


static func _credits(amount: int) -> String:
	var value := str(amount)
	for i in range(value.length() - 3, 0, -3):
		value = value.insert(i, ",")
	return value + " CR"


func _refresh(message: String) -> void:
	view = session.player_yard()
	_money.text = _credits(view.credits_cr)
	_notice.text = message
	_order.clear()
	for panel in [_rows, _detail]:
		for child in panel.get_children():
			panel.remove_child(child)
			child.queue_free()
	var y := 143
	for fleet in ["aurora", "meridian", "stock"]:
		var group: Dictionary = view.fleets[fleet]
		var count := "%d / %d berths" % [group.ships.size(), group.capacity]
		if fleet == "stock":
			count = "%d available" % group.ships.size()
		_label(_rows, 36, y, NAMES[fleet].to_upper(), 14, TEAL if fleet != "stock" else BLUE)
		_label(_rows, 592, y, count, 14, DIM)
		y += 29
		for id in group.ships:
			var row: Dictionary = view.ships[id]
			_order.append(id)
			var button := _button(_rows, id, Rect2(34, y, 663, 44), "", _select.bind(id), id == selected)
			var owner := "Personal" if row.owner_id == "player" else "Government"
			if fleet == "stock":
				owner = "For sale"
			_label(button, 16, 7, row.name, 17, TEXT)
			_label(button, 164, 9, row.model, 15, DIM)
			_label(button, 328, 9, owner, 15, GOLD if row.owner_id == "government" else BLUE)
			_label(button, 521, 9, _credits(row.price_cr), 15, TEXT)
			y += 49
		y += 10
	_inspect(view.ships[selected])


func _select(id: String) -> void:
	selected = id
	_refresh("Review the destination and total before confirming.")


func _inspect(row: Dictionary) -> void:
	_rect(_detail, Rect2(721, 106, 525, 526), PANEL)
	var stars := _rect(_detail, Rect2(721, 106, 525, 210), NAVY)
	var shader := ShaderMaterial.new()
	shader.shader = SKY
	stars.material = shader
	var portrait := Portrait.new()
	portrait.model = "scout" if row.hull_id == "base:frigate_scout" else row["class"]
	portrait.position = stars.position
	portrait.size = stars.size
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	_detail.add_child(portrait)
	_label(_detail, 741, 120, row["class"].to_upper(), 14, BLUE)
	_label(_detail, 743, 326, row.name + "   /   " + row.model, 25, TEXT)
	_label(_detail, 744, 366, row.role.capitalize() + "    •    Crew required  %d    •    Cargo  %d" % [row.crew, row.cargo], 15, DIM)
	_rect(_detail, Rect2(744, 405, 477, 1), LINE)
	var owner := {"government": "Government", "exchange": "Exchange", "player": "Personal"}
	for i in 3:
		var x := 744 + 161 * i
		_label(_detail, x, 421, ["OWNER", "CONTROL", "PRICE"][i], 13, DIM)
		var values := [owner[row.owner_id], "You" if row.controller_id == "player" else "Exchange", _credits(row.price_cr)]
		_label(_detail, x, 446, values[i], 16, GOLD if i == 2 else TEXT)
	var reasons := []
	var n := 0
	for dest in ["aurora", "meridian", "stock"]:
		if not row.actions.has(dest):
			continue
		var action: Dictionary = row.actions[dest]
		var title := "Sell to yard"
		if action.type != Yard.SELL:
			title = ("Buy for " if action.type == Yard.BUY else "Move to ") + NAMES[dest]
		var button := _button(_detail, "To_" + dest, Rect2(743 + n * 246, 514, 232, 47),
				title, _prompt.bind(dest), n == 0)
		n += 1
		if action.error_code != "":
			var reason: String = REASONS.get(action.error_code, action.error_code.capitalize())
			button.disabled = true
			button.tooltip_text = reason
			if reason not in reasons:
				reasons.append(reason)
	var hint := "Transfers between fleets are free."
	if row.fleet_id == "stock":
		hint = "Choose the fleet that will receive this ship."
	_label(_detail, 744, 582, hint if reasons.is_empty() else "  ".join(reasons),
			14, DIM if reasons.is_empty() else GOLD)


func _prompt(action: String) -> void:
	_pending = {"action": action, "revision": view.revision}
	_dialog.ok_button_text = "Confirm"
	match action:
		"save":
			_dialog.title = "Save the yard?"
			_dialog.dialog_text = "Replace the shipyard practice save. Your voyage stays separate."
		"load":
			_dialog.title = "Load the yard?"
			_dialog.dialog_text = "Replace this exercise with the saved yard. Unsaved changes will be lost."
		"leave":
			_dialog.title = "Return to the main menu?"
			_dialog.dialog_text = "Unsaved shipyard changes will be lost."
		_:
			var row: Dictionary = view.ships[selected]
			var option: Dictionary = row.actions[action]
			_pending.order = option
			var verb: String = {Yard.BUY: "Buy", Yard.SELL: "Sell", Yard.TRANSFER: "Move"}[option.type]
			var delta: int = 0 if option.type == Yard.TRANSFER else row.price_cr * (1 if option.type == Yard.SELL else -1)
			_dialog.title = "%s %s?" % [verb, row.name]
			_dialog.dialog_text = "%s   •   %s → %s\nBalance    %s → %s" % [row.model,
					NAMES[row.fleet_id], NAMES[action], _credits(view.credits_cr), _credits(view.credits_cr + delta)]
	_dialog.reset_size()
	_dialog.popup_centered()


func _confirm() -> void:
	var pending := _pending
	_pending = {}
	if pending.is_empty():
		return
	var result: Dictionary
	var message := ""
	match pending.action:
		"leave":
			get_tree().change_scene_to_file(MENU)
			return
		"save":
			result = session.save_slot(slot)
			message = "Shipyard saved."
		"load":
			result = session.load_slot(slot, Scenario.ID)
			message = "Shipyard restored."
			if result.get("source") == "backup":
				message = "Backup restored • Recent progress may be missing • " + result.primary_error.capitalize()
		_:
			var order: Dictionary = pending.order
			result = session.yard_order(order.type, order.payload, pending.revision)
			message = "%s moved to %s." % [selected.capitalize(), NAMES[pending.action]]
	if result.error_code != "":
		message = "No shipyard save found." if result.error_code == "not_found" else result.error_code.capitalize()
	_refresh(message)


func _input(event: InputEvent) -> void:
	if _dialog.visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE: _prompt("leave")
		KEY_UP, KEY_DOWN:
			var offset := 1 if event.keycode == KEY_DOWN else -1
			_select(_order[posmod(_order.find(selected) + offset, _order.size())])
		_: return
	get_viewport().set_input_as_handled()
