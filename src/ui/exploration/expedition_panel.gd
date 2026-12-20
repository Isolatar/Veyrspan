extends "res://src/ui/campaign/voyage_overlay.gd"

signal closed

const Demo := preload("res://src/sim/expedition.gd")
const Field := Demo.Field
const Scope := preload("res://src/ui/exploration/scope.gd")
const INK := Color("0c1c2ef5")
const RESET := "reset"
const LABELS := {"unknown": "Unsurveyed", "surveyed": "Surveyed", "recovered": "Recovered",
		"depleted": "Depleted", "expired": "Expired"}

var _demo: Demo
var _view := {}
var _selected := ""
var _contact := {}
var _team := {}
var _items := []
var _confirm := ""
var _message := ""


func _ready() -> void:
	_backdrop()
	_start()


func _start() -> void:
	_demo = Demo.new()
	_message = _demo.start()
	_confirm = ""
	_items.clear()
	if _message == "":
		_view = _demo.view()
		_selected = _view.contacts.keys().front()
	_draw_page()


func _draw_page(focus := "") -> void:
	if page != null:
		remove_child(page)
		page.queue_free()
	page = Control.new()
	page.name = "Page"
	page.size = size
	add_child(page)
	_text(32, 17, 350, "Expedition", 30)
	_text(239, 28, 350, "FIELD PRACTICE   /   LOCAL TEAMS", 14, MINT)
	_button("Back", Rect2(1090, 19, 160, 40), "Back to map   Esc", _back)
	_line(30, 78, 1220)
	_line(30, 663, 1220)
	_text(32, 676, 920, _message if _message != "" else "Tab   Move focus       Enter   Select       Esc   Back", 15, DIM)
	_text(960, 676, 288, "VOYAGE CLOCK HELD", 13, MINT, HORIZONTAL_ALIGNMENT_RIGHT)
	if _message != "":
		page.get_node("Back").grab_focus()
		return
	_contact = _view.contacts[_selected]
	_team = _view.teams[_contact.fleet_id]
	_text(648, 26, 252, "Elapsed   %d min" % _view.minute, 17, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_button("Restart", Rect2(924, 19, 154, 40), "Restart", _review.bind(RESET)).disabled = _confirm != ""
	_contacts()
	_box(Rect2(413, 106, 835, 535), INK, EDGE)
	_report()
	_line(440, 312, 780)
	var stores := "%s    /    %d supplies      •      %d cargo aboard      •      %d of %d slots free"
	_text(441, 323, 780, stores % [_team.name, _team.supplies, _team.used, _team.free, _team.capacity], 16, MINT)
	var anchor := _actions()
	page.get_node(focus if focus != "" else anchor).grab_focus()


func _contacts() -> void:
	_text(32, 102, 350, "Sensor contacts", 20)
	var y := 146
	for id: String in _view.contacts:
		var c: Dictionary = _view.contacts[id]
		var name_text: String = c.get("name", c.signal)
		var system: String = _view.teams[c.fleet_id].system
		var button := _button(id, Rect2(32, y, 358, 96), "", _select.bind(id))
		button.accessibility_name = "%s, %s, %s" % [system, name_text, LABELS[c.status]]
		button.disabled = _confirm != ""
		if id == _selected:
			button.add_theme_stylebox_override("normal", _box(Rect2(), Color("153948"), MINT))
		_text(52, y + 10, 310, name_text, 19)
		_text(52, y + 52, 325, system + "    /    " + LABELS[c.status], 15, MINT if id == _selected else DIM)
		y += 108
	_box(Rect2(32, 482, 358, 159), INK, EDGE)
	_text(52, 498, 325, "Drift   /   Rival activity", 17, GOLD)
	var early: bool = _view.minute < Demo.RIVAL_MIN
	_text(52, 537, 320, "A second crew gets a turn after" if early else "The second crew has acted.", 15)
	_text(52, 562, 320, "your first action ending at or" if early else "Survey contacts to check", 15)
	_text(52, 587, 320, "after minute %d." % Demo.RIVAL_MIN if early else "what remains.", 15)


func _report() -> void:
	var scope := Scope.new()
	scope.observed = _contact.get("definition_id", "")
	scope.position = Vector2(440, 124)
	scope.size = Vector2(206, 172)
	scope.mouse_filter = MOUSE_FILTER_IGNORE
	page.add_child(scope)
	_text(672, 128, 540, _team.system.to_upper() + "    /    " + LABELS[_contact.status].to_upper(), 14, MINT)
	_text(672, 160, 548, _contact.get("name", _contact.signal), 25).name = "Title"
	var finding: String = _contact.get("finding", "No survey on file. Contents unknown.")
	if _contact.has("coordinates_ly"):
		finding += "    %s LY" % _contact.coordinates_ly
	_text(672, 205, 548, finding, 17)
	var note: String = _contact.hazard
	if _contact.has("seen_min"):
		note += "    /    Seen at %d min" % _contact.seen_min
		if _contact.status == "surveyed":
			note += "    /    Expires %d min" % _contact.expires_min
	_text(672, 252, 560, note, 14, GOLD)


func _actions() -> String:
	if _confirm == RESET:
		_text(441, 389, 770, "Restart this expedition?", 22)
		_text(441, 435, 770, "Both teams lose their findings and cargo. Your voyage stays unchanged.", 16, DIM)
		return _confirmation()
	if _contact.status == "unknown":
		_text(441, 376, 770, "Survey the signal", 22)
		_text(441, 418, 770, "The local team has a sensor suite. Surveying records its findings here.", 16, DIM)
		_text(441, 451, 770, "Only confirmed orders advance time and spend supplies.", 16, DIM)
		return _order(Field.SURVEY)
	if _contact.status == "surveyed":
		_lots()
		return _order(Field.TOW if _confirm == Field.TOW else Field.TAKE)
	var title := "Recovery complete"
	if _contact.status == "depleted":
		title = "Another crew exhausted this site"
	elif _contact.status == "expired":
		title = "The recovery window has closed"
	_text(441, 372, 765, title, 22)
	var y := 416
	for lot in _team.hold.values():
		_text(441, y, 740, "%s   × %d     /     %d cargo" % [lot.name, lot.quantity, lot.cargo], 16, DIM)
		y += 29
	if _team.tow_id != "":
		_text(441, y, 720, "Wayfarer secured at %d HP. Original equipment retained." % _team.tow_hp, 16, DIM)
	_button("Next", Rect2(441, 565, 360, 49), "Next contact", _next, true)
	return "Next"


func _lots() -> void:
	var y := 360
	for key: String in _contact.lots:
		var lot: Dictionary = _contact.lots[key]
		var label := "%s    %s   × %d      /      %d cargo" % ["[x]" if key in _items and _confirm != Field.TOW else "[  ]",
				lot.name, lot.quantity, lot.cargo]
		var choice := _button(key, Rect2(441, y, 526, 41), label, _toggle.bind(key))
		choice.disabled = _confirm != ""
		y += 47
	_button("Auto", Rect2(981, 360, 238, 41), "Auto   /   Value", _auto).disabled = _confirm != ""
	if _contact.has("tow"):
		var tow := _button("Tow", Rect2(981, 407, 238, 41), "Tow hull   /   %d HP" % _contact.tow.hull_hp,
				_review.bind(Field.TOW))
		tow.disabled = _confirm != "" or _quote(Field.TOW).error_code != ""
	elif _contact.exclusive:
		_text(986, 412, 232, "Choose one lot only.", 15, GOLD)


func _quote(kind: String) -> Dictionary:
	return _demo.preview(kind, Demo.payload(_contact, _view.minute, kind, _items))


func _order(kind: String) -> String:
	var plan := _quote(kind)
	var label := "Survey contact" if kind == Field.SURVEY else "Recover selection"
	var info := ""
	if plan.error_code == "":
		info = "%d min    /    %d %s" % [plan.minutes, plan.supplies, "supply" if plan.supplies == 1 else "supplies"]
		if kind == Field.TOW:
			info += "    /    Cargo is lost. Keep the original hull."
		elif kind == Field.TAKE:
			info += "    /    %d cargo" % plan.cargo
			if _contact.has("tow"):
				info += "    /    Lose hull and unselected cargo."
			elif _contact.exclusive:
				info += "    /    The other lot will be lost."
	elif plan.error_code == "cargo_full":
		info = "Need %d cargo space. Only %d free." % [plan.cargo, plan.free]
	elif plan.error_code == "empty_selection":
		info = "Choose a lot or use Auto to fill the available space."
	else:
		info = plan.error_code.capitalize()
	_text(441, 516, 775, info, 16, GOLD).name = "Quote"
	if _confirm != "":
		return _confirmation()
	var button := _button("Review", Rect2(441, 565, 360, 49), label, _review.bind(kind), true)
	button.disabled = plan.error_code != ""
	return ("Auto" if kind == Field.TAKE else "Back") if button.disabled else "Review"


func _confirmation() -> String:
	var labels := {Field.SURVEY: "Confirm survey", Field.TAKE: "Confirm recovery",
			Field.TOW: "Confirm tow", RESET: "Confirm restart"}
	_button("Confirm", Rect2(441, 565, 360, 49), labels[_confirm], _commit, true)
	_button("Cancel", Rect2(818, 565, 190, 49), "Cancel", _back)
	return "Confirm"


func _select(id: String) -> void:
	_selected = id
	_items.clear()
	_draw_page()


func _next() -> void:
	var ids: Array = _view.contacts.keys()
	_select(ids[(ids.find(_selected) + 1) % ids.size()])


func _toggle(key: String) -> void:
	if key in _items:
		_items.erase(key)
	else:
		if _contact.exclusive:
			_items.clear()
		_items.append(key)
	_draw_page(key)


func _auto() -> void:
	_items = Demo.recommended(_contact, _team.free)
	_draw_page()


func _review(kind: String) -> void:
	_confirm = kind
	_draw_page()


func _commit() -> void:
	if _confirm == RESET:
		_start()
		return
	var order := Demo.payload(_contact, _view.minute, _confirm, _items)
	_message = _demo.act(_confirm, order, _view.revision)
	_view = _demo.view()
	_confirm = ""
	_items.clear()
	_draw_page()


func _back() -> void:
	if _confirm != "":
		_confirm = ""
		_draw_page()
	else:
		closed.emit()


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()
