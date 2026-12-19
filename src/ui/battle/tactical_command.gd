extends Control
## Fleet command presentation. Never forwards steering or per-slot input.

const Console := preload("res://src/ui/battle/fighter_console.gd")
const Drill := preload("res://src/app/fleet_drill.gd")
const Field := preload("res://src/ui/battle/tactical_field.gd")
const Report := preload("res://src/ui/battle/after_action.gd")
const MENU := "res://src/ui/main_menu/main_menu.tscn"
const BG := Color("081420")
const PANEL := Color("0f2031")
const LINE := Color("28435a")
const LIGHT := Color("e6f0fa")
const DIM := Color("a2bed2")
const TEAL := Field.TEAL
const GOLD := Field.GOLD
const ORDERS := ["move", "hold", "engage", "focus_fire", "escort", "screen", "flank", "intercept", "clear", "withdraw"]
const HELP := ["Choose a destination", "Hold current position", "Engage by doctrine", "Choose a hostile contact",
		"Choose another friendly ship", "Guard another friendly ship", "Approach a contact's flank",
		"Lead a moving contact", "Release this layer of orders", "Leave through the marked exit"]

@export var carrier_drill := false
var _console: Console
var wing := ""
var field := Field.new()
var drill := Drill.new()
var view := {}
var selected := []
var layer := "Vanguard"
var armed := ""
var _buttons := {}
var _labels := {}
var _saved := {}
var _bars := {}
var _normal: StyleBoxFlat
var _chosen: StyleBoxFlat
var _resume := 1
var _dialog: ConfirmationDialog
var _pending := ""
var _finished := false
var _message := "Orders ready. Press Space to begin."


func _ready() -> void:
	var error := drill.start(carrier_drill)
	if not error.is_empty():
		push_error(error)
		get_tree().change_scene_to_file.call_deferred(MENU)
		return
	view = drill.observe()
	selected = drill.group(layer, view)
	_build()
	if carrier_drill:
		_choose_wing("Lance")
	else:
		_refresh()


func _box(rect: Rect2, color: Color) -> ColorRect:
	var block := ColorRect.new()
	block.position = rect.position
	block.size = rect.size
	block.color = color
	block.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(block)
	return block


func _label(id: String, x: int, y: int, w: int, value: String, px: int = 15, color: Color = DIM) -> void:
	var label := Label.new()
	label.name = id
	label.position = Vector2(x, y)
	label.size = Vector2(w, px + 9)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	label.text = value
	add_child(label)
	_labels[id] = label


func _style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	return style


func _button(id: String, rect: Rect2, value: String, action: Callable, hint: String) -> void:
	var button := Button.new()
	button.name = id
	button.text = value
	button.tooltip_text = hint
	button.position = rect.position
	button.size = rect.size
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", LIGHT)
	button.add_theme_stylebox_override("normal", _normal)
	button.add_theme_stylebox_override("disabled", _style(BG, LINE))
	button.add_theme_stylebox_override("hover", _style(Color("234562"), Color("73adcf")))
	button.add_theme_stylebox_override("pressed", _chosen)
	var focus := _style(Color.TRANSPARENT, LIGHT)
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(action)
	add_child(button)
	_buttons[id] = button


func _highlight(id: String, active: bool) -> void:
	var button: Button = _buttons[id]
	var style := _chosen if active else _normal
	if button.get_theme_stylebox("normal") != style:
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_color_override("font_color", TEAL if active else LIGHT)


func _build() -> void:
	_normal = _style(Color("152c41"), Color("314e66"))
	_chosen = _style(Color("133d43"), TEAL)
	_box(Rect2(0, 0, 1280, 720), BG)
	_box(Rect2(0, 68, 212, 592), PANEL)
	_box(Rect2(1044, 68, 236, 592), PANEL)
	_box(Rect2(0, 67, 1280, 1), LINE)
	_box(Rect2(0, 660, 1280, 1), LINE)
	var mark := TextureRect.new()
	mark.texture = load("res://src/ui/main_menu/mark.svg")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.position = Vector2(20, 17)
	mark.size = Vector2(34, 34)
	add_child(mark)
	_label("Brand", 67, 20, 150, "V E Y R S P A N", 17, LIGHT)
	_label("Title", 232, 17, 190, "Carrier drill" if carrier_drill else "Fleet drill", 23, LIGHT)
	_label("Clock", 449, 19, 160, "", 18, GOLD)
	_button("Pause", Rect2(608, 14, 116, 40), "Resume", _pause, "Space   Pause or resume")
	for i in 3:
		var rate := 1 << i
		_button("Rate%d" % rate, Rect2(736 + 61 * i, 14, 54, 40), "%d×" % rate,
				_rate.bind(rate), "Set speed   − / =")
	_button("Help", Rect2(1060, 14, 80, 40), "Help", _confirm.bind("help"), "F1   Controls")
	_button("Leave", Rect2(1148, 14, 116, 40), "End drill", _confirm.bind("leave"), "Esc   End this exercise")

	field.name = "Field"
	field.position = Vector2(212, 68)
	field.size = Vector2(832, 592)
	field.picked.connect(_select)
	field.wing_picked.connect(_choose_wing)
	field.destination.connect(_context)
	add_child(field)
	_label("Groups", 18, 84, 180, "BATTLE GROUPS", 14)
	_button("Fleet", Rect2(16, 120, 180, 44), "Entire fleet", _group.bind("fleet"), "A   Select all active ships")
	for i in (1 if carrier_drill else Drill.WINGS.size()):
		var wing: String = Drill.WINGS[i]
		var y := 178 + 67 * i
		_button(wing, Rect2(16, y, 180, 55), wing, _group.bind(wing), "Select the " + wing + " battle group")
		_box(Rect2(23, y + 48, 166, 2), LINE)
		_bars[wing] = _box(Rect2(23, y + 48, 166, 2), TEAL)
	if not carrier_drill:
		_label("Keys", 18, 461, 180, "CONTROL GROUPS", 14)
		for i in 9:
			var slot := i + 1
			_button("Slot%d" % slot, Rect2(16 + i % 3 * 62, 495 + floori(i / 3.0) * 41, 55, 34),
					str(slot), _recall.bind(slot), "Ctrl+%d   Save selection    /    %d   Recall" % [slot, slot])
		_label("SaveHint", 18, 620, 182, "Ctrl + number to save", 14)

	var first := get_child_count()
	_label("Selection", 1060, 84, 205, "SELECTION", 14)
	_label("Subject", 1060, 112, 208, "", 21, LIGHT)
	_label("Intent", 1060, 148, 205, "", 15, TEAL)
	for i in 3:
		var stat: String = ["Hull", "Armour", "Shield"][i]
		var y := 191 + i * 31
		_label(stat, 1060, y - 7, 122, stat, 14, LIGHT)
		_box(Rect2(1179, y + 2, 83, 7), BG)
		_bars[stat] = _box(Rect2(1179, y + 2, 83, 7), [TEAL, GOLD, Field.ICE][i])
	_label("Orders", 1060, 293, 203, "ORDERS", 14)
	for i in ORDERS.size():
		var kind: String = ORDERS[i]
		_button(kind, Rect2(1060 + i % 2 * 106, 329 + floori(i / 2.0) * 48, 98, 40),
				kind.capitalize(), _order.bind(kind), HELP[i])
	_label("OrdersHint", 1060, 575, 200, "Right-click for context", 15, LIGHT)
	_label("Override", 1060, 601, 204, "", 14)
	_label("State", 1060, 627, 204, "", 14)
	if carrier_drill:
		_console = Console.new()
		_console.build(self, get_children().slice(first))
	_label("Counts", 16, 680, 197, "", 15, TEAL)
	_label("Notice", 232, 680, 650, "", 16, LIGHT)
	_label("Contacts", 890, 680, 150, "", 15, Field.CORAL)
	_button("Focus", Rect2(1060, 674, 98, 34), "Focus", field.focus_selection, "F   Frame selection")
	_button("Reset", Rect2(1166, 674, 98, 34), "Reset", field.reset_camera, "Reset camera")
	_dialog = ConfirmationDialog.new()
	_dialog.confirmed.connect(_confirmed)
	add_child(_dialog)


func _group(name: String) -> void:
	wing = ""
	layer = name
	selected = view.ships.keys() if name == "fleet" else drill.group(name, view)
	armed = ""
	_message = "Selected %d ships. Right-click space, an ally or a contact." % selected.size()
	_refresh()


func _select(ids: Array, additive: bool) -> void:
	wing = ""
	if not additive:
		selected = []
	for id in ids:
		if id in selected:
			selected.erase(id)
		elif view.ships.has(id):
			selected.append(id)
	selected.sort()
	layer = "selection"
	armed = ""
	_message = "Select a ship or drag a box." if selected.is_empty() else "Individual orders override battle groups."
	_refresh()


func _recall(slot: int) -> void:
	if _saved.has(slot):
		_select(_saved[slot], false)
	elif slot <= (1 if carrier_drill else Drill.WINGS.size()):
		_group(Drill.WINGS[slot - 1])


func _order(kind: String) -> void:
	if selected.is_empty():
		return
	if kind in ["hold", "engage", "clear", "withdraw"]:
		_issue({"kind": kind})
	else:
		armed = "" if kind == armed else kind
		_message = "Order cancelled." if armed.is_empty() else HELP[ORDERS.find(kind)] + " • Esc to cancel"
		_refresh()


func _choose_wing(id: String) -> void:
	wing = id
	armed = ""
	selected = []
	layer = "squadron"
	_message = "%s selected. Right-click for orders. R recalls, D resumes doctrine." % id
	_refresh()


func _wing_order(kind: String) -> void:
	if kind in ["auto", "recall"]:
		_send_wing({"kind": kind})
		return
	armed = kind if armed != kind else ""
	_message = Console.HINTS[kind] if armed != "" else "Order cancelled."
	_refresh()


func _send_wing(order: Dictionary) -> void:
	var error := drill.order_wing(view, wing, order)
	if error == "":
		_message = "%s   /   %s accepted" % [wing, order.kind.capitalize()]
		armed = ""
	elif error == "invalid_target":
		_message = "Choose a friendly ship." if order.kind == "escort" else "Choose a hostile contact."
	else:
		_message = error.capitalize()
	_refresh()


func _context(point: Vector2, target: String) -> void:
	if wing != "":
		var command := armed
		if command == "":
			command = "patrol" if target == "" else ("escort" if view.ships.has(target) else "strike")
		if command == "patrol":
			_send_wing({"kind": command, "point_m": point})
		else:
			_send_wing({"kind": command, "target_id": target})
		return
	if selected.is_empty():
		return
	var kind := armed
	if kind.is_empty():
		kind = "move" if target.is_empty() else ("escort" if view.ships.has(target) else "focus_fire")
	if kind == "move":
		_issue({"kind": kind, "point_m": point})
	elif target.is_empty():
		_message = "Choose a ship for this order."
		_refresh()
	else:
		_issue({"kind": kind, "target_id": target})


func _issue(order: Dictionary, confirmed: bool = false) -> void:
	var error := drill.issue(view, selected, layer, order, confirmed)
	if error == "confirmation_required":
		_confirm("withdraw")
		return
	if error.is_empty():
		_message = "%s accepted  •  %d selected" % [order.kind.capitalize(), selected.size()]
		armed = ""
	elif error == "invalid_destination":
		_message = "Formation would leave the field. Choose a point farther inside."
	elif error == "invalid_target":
		_message = "Choose a valid target outside your selection."
	else:
		_message = error.capitalize()
	_refresh()


func _rate(rate: int) -> void:
	if rate > 0:
		_resume = rate
	drill.speed(rate)
	_message = "Paused. Orders can still be issued." if rate == 0 else "Simulation running at %d×." % rate
	_refresh()


func _pause() -> void:
	_rate(_resume if view.speed == 0 else 0)


func _confirm(action: String) -> void:
	_pending = action
	_rate(0)
	_dialog.get_cancel_button().visible = action != "help"
	_dialog.ok_button_text = "Close" if action == "help" else "Confirm"
	match action:
		"help":
			_dialog.title = "Fleet drill controls"
			_dialog.dialog_text = """Click or drag to select. Shift toggles ships. A selects the fleet.
Right-click empty space to move, an ally to escort or a contact to focus.
Pick an order and click its target. Clear releases the current layer.
Ship overrides take priority over group, fleet and doctrine orders.

Ctrl + 1–9 saves a selection. 1–9 recalls it. F frames the selection.
Middle-drag pans. The wheel zooms. Space pauses. − / = changes speed.
Rings show stopping positions. Gold lines show intended contact.
The drill uses an isolated campaign. Your voyage is unaffected."""
			if carrier_drill:
				_dialog.title = "Carrier drill controls"
				_dialog.dialog_text = """Q selects Kite, W selects Lance. D restores carrier doctrine.
R recalls the selected squadron until reassigned.
Right-click a contact to strike, a ship to escort or space to patrol.
Choose Intercept and click a contact to lead its movement.
Select the carrier or a ship to issue warship orders.
Space pauses. The wheel zooms. All resupply uses fleet supplies."""
		"withdraw":
			_dialog.title = "Withdraw the fleet?"
			_dialog.dialog_text = "Ships will head for the exit. Narrower orders keep priority.\nResume when ready to execute the order."
		"leave":
			_dialog.title = "End this drill?"
			_dialog.dialog_text = "This exercise will be discarded. Your voyage is unchanged."
	_dialog.reset_size()
	_dialog.popup_centered()


func _confirmed() -> void:
	match _pending:
		"leave": get_tree().change_scene_to_file(MENU)
		"withdraw": _issue({"kind": "withdraw"}, true)


func _input(event: InputEvent) -> void:
	if _finished or _dialog.visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.keycode
	if carrier_drill and key in [KEY_Q, KEY_W]:
		_choose_wing("Kite" if key == KEY_Q else "Lance")
	elif wing != "" and key in [KEY_R, KEY_D]:
		_wing_order("recall" if key == KEY_R else "auto")
	elif key >= KEY_1 and key <= KEY_9:
		var slot := key - KEY_0
		if event.ctrl_pressed and not selected.is_empty():
			_saved[slot] = selected.duplicate()
			_message = "Saved %d ships to group %d." % [selected.size(), slot]
			_refresh()
		elif not event.ctrl_pressed:
			_recall(slot)
	else:
		match key:
			KEY_SPACE: _pause()
			KEY_A: _group("fleet")
			KEY_F: field.focus_selection()
			KEY_F1: _confirm("help")
			KEY_MINUS: _rate(maxi(1, _resume >> 1))
			KEY_EQUAL: _rate(mini(4, _resume << 1))
			KEY_ESCAPE:
				if armed.is_empty():
					_confirm("leave")
				else:
					armed = ""
					_message = "Order cancelled."
					_refresh()
			_: return
	get_viewport().set_input_as_handled()


func _refresh() -> void:
	view = drill.observe()
	var had_selection := not selected.is_empty()
	selected = selected.filter(func(id: String) -> bool: return view.ships.has(id))
	if had_selection and selected.is_empty():
		armed = ""
		_message = "Selection left the field. Choose another group."
	field.wing = wing
	field.update_view(view, selected, armed)
	var seconds := floori(view.tick / 60.0)
	_labels.Clock.text = "%02d:%02d   %s" % [floori(seconds / 60.0), seconds % 60,
			"PAUSED" if view.speed == 0 else "%d×" % view.speed]
	_buttons.Pause.text = "Resume" if view.speed == 0 else "Pause"
	_highlight("Pause", view.speed == 0)
	for rate in [1, 2, 4]:
		_highlight("Rate%d" % rate, view.speed == rate)
	_labels.Counts.text = "DAWN    %d / %d active" % [view.active_count, view.cap]
	_labels.Contacts.text = "%d contacts" % view.contacts.size()
	_labels.Notice.text = _message
	_highlight("Fleet", layer == "fleet")
	for wing in Drill.WINGS:
		if not _buttons.has(wing):
			continue
		var members := drill.group(wing, view)
		_buttons[wing].text = "%s    %d / 5" % [wing, members.size()]
		_buttons[wing].disabled = members.is_empty()
		_highlight(wing, layer == wing)
		var hull := 0
		for id in members:
			hull += view.conditions[id].hull
		_bars[wing].size.x = 166.0 * hull / (5 * Drill.HULL)
	if carrier_drill:
		_console.refresh(self, wing)
		if wing != "":
			return
	for i in (0 if carrier_drill else 9):
		var slot := i + 1
		_buttons["Slot%d" % slot].disabled = slot > 4 and not _saved.has(slot)
		_highlight("Slot%d" % slot, _saved.has(slot))
	var subject := "Fleet" if layer == "fleet" else layer
	if layer == "selection":
		subject = selected[0].capitalize() if selected.size() == 1 else "Selection"
	_labels.Subject.text = "%s   /   %d" % [subject, selected.size()]
	var totals := {"Hull": 0, "Armour": 0, "Shield": 0}
	var intents := {}
	var reasons := {}
	var resumed := false
	var overrides := 0
	for id in selected:
		var condition: Dictionary = view.conditions[id]
		var row: Dictionary = view.ships[id]
		totals.Hull += condition.hull
		totals.Armour += condition.armour
		totals.Shield += condition.shield[0]
		intents[row.source.capitalize() + "  /  " + row.kind.capitalize()] = true
		if row.reason != "":
			reasons[row.state.capitalize() + " / " + row.reason.capitalize()] = true
		var release: int = row.last_interruption.get("resumed_tick", -1)
		if release >= 0 and view.tick - release < 60:
			resumed = true
		if row.source == "ship":
			overrides += 1
	for key in totals:
		var limit: int = {"Hull": Drill.HULL, "Armour": Drill.ARMOUR, "Shield": Drill.SHIELD}[key]
		var amount: float = float(totals[key]) / (limit * maxi(1, selected.size()))
		_bars[key].size.x = 83 * amount
		_labels[key].text = "%s   %d%%" % [key, roundi(amount * 100)]
	var status := "No selection" if intents.is_empty() else "Mixed orders"
	if intents.size() == 1:
		status = intents.keys()[0]
	_labels.Intent.text = status
	_labels.Override.text = "%d ship overrides" % overrides
	_labels.State.text = "Ready on resume" if view.speed == 0 else "Active"
	if selected.is_empty():
		_labels.State.text = ""
	elif not reasons.is_empty():
		_labels.State.text = reasons.keys()[0]
	elif resumed:
		_labels.State.text = "Safety override ended"
	_labels.State.add_theme_color_override("font_color", GOLD if not reasons.is_empty() else DIM)
	for kind in ORDERS:
		_buttons[kind].disabled = selected.is_empty()
		_highlight(kind, kind == armed)


func _physics_process(_delta: float) -> void:
	if _finished or view.is_empty() or view.speed == 0 or _dialog.visible:
		return
	var error := drill.advance()
	if not error.is_empty():
		_rate(0)
		_message = "Drill stopped • " + error.capitalize()
		_refresh()
		return
	_refresh()
	if not drill.report().is_empty():
		_finished = true
		var report := Report.new()
		report.name = "AfterAction"
		add_child(report)
		report.present(drill.report(), true)
		report.closed.connect(func() -> void: get_tree().change_scene_to_file(MENU))
