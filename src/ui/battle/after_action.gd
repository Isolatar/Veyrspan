extends Control
## Display one committed, player-scoped summary. No campaign mutations.

signal closed

const Ship := preload("res://src/ui/campaign/kestrel.gd")
const PALE := Color("edf5ff")
const MUTED := Color("a7c1d8")
const MINT := Color("75efd7")
const AMBER := Color("ffcb87")
const LINE := Color("30485f")


func _box(parent: Control, rect: Rect2, colour: Color) -> void:
	var block := ColorRect.new()
	block.color = colour
	block.position = rect.position
	block.size = rect.size
	block.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(block)


func _text(parent: Control, pos: Vector2, value: String, width: int, pixels: int,
		colour: Color = PALE) -> Label:
	var label := Label.new()
	label.text = value
	label.tooltip_text = value
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.position = pos
	label.size = Vector2(width, pixels + 10)
	label.add_theme_font_size_override("font_size", pixels)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


func _row(list: VBoxContainer, id: String, ship: Dictionary) -> void:
	var row := Control.new()
	row.custom_minimum_size = Vector2(920, 52)
	list.add_child(row)
	var title := "Kestrel" if id == "starter_ship" else id.capitalize()
	_text(row, Vector2(12, 10), title, 235, 18)
	var status: String = ship.status.capitalize()
	_text(row, Vector2(262, 10), status, 140, 18, MINT if ship.status == "survived" else AMBER)
	_text(row, Vector2(426, 10), "%d  →  %d" % [ship.initial_hull, ship.hull], 158, 18)
	_text(row, Vector2(602, 10), "%d  →  %d" % [ship.initial_armour, ship.armour], 168, 18)
	_text(row, Vector2(802, 10), "+%d" % ship.xp, 86, 18)
	_box(row, Rect2(0, 51, 918, 1), LINE)


func present(report: Dictionary, drill: bool = false, yard: bool = false) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_box(self, Rect2(0, 0, 1280, 720), Color("040b15dd"))
	_box(self, Rect2(130, 56, 1020, 608), LINE)
	_box(self, Rect2(131, 57, 1018, 606), Color("0b1928"))
	var accent := MINT if report.outcome == "victory" else AMBER
	_box(self, Rect2(130, 56, 1020, 4), accent)
	_text(self, Vector2(174, 86), "VEYRSPAN    /    AFTER-ACTION REPORT", 490, 16, MUTED)
	_text(self, Vector2(174, 116), report.outcome.capitalize(), 500, 46, accent).name = "Outcome"
	var mode := "Tactical" if report.mode == "tactical" else "Delegated"
	var duration := "%s battle     •     %.1f s elapsed     •     +%d campaign min" % [
			mode, report.ticks / 60.0, report.minutes]
	if drill:
		duration = "Fleet drill     •     %.1f s elapsed     •     Practice XP only" % (report.ticks / 60.0)
	if report.has("fighters"):
		duration = "Carrier drill     •     %.1f s elapsed     •     Practice XP only" % (report.ticks / 60.0)
	_text(self, Vector2(176, 181), duration, 720, 18)
	var icon := Ship.new()
	icon.position = Vector2(941, 99)
	icon.scale = Vector2(1.85, 1.85)
	add_child(icon)
	_box(self, Rect2(174, 234, 932, 70), Color("122a3c"))
	var summary := "%d deployed         %d disabled         %d retreated         +%d ship XP"
	var deployed := 0
	var retreated := 0
	for ship in report.ships.values():
		deployed += int(ship.status != "reserve")
		retreated += int(ship.status == "retreated")
	_text(self, Vector2(196, 252), summary % [deployed, report.disabled, retreated, report.xp], 888, 22)
	for column in [[12, "YOUR SHIPS"], [262, "STATUS"], [426, "HULL"], [602, "ARMOUR"], [802, "SHIP XP"]]:
		_text(self, Vector2(174 + column[0], 325), column[1], 145, 15, MUTED)
	_box(self, Rect2(174, 357, 932, 1), LINE)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(174, 360)
	scroll.size = Vector2(940, 160)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var list := VBoxContainer.new()
	scroll.add_child(list)
	for id in report.ships:
		_row(list, id, report.ships[id])
	_box(self, Rect2(174, 528, 932, 1), LINE)
	var detail := "Crew losses unassessed     •     No recovery awards"
	if yard:
		detail = "Crew lost   %d     •     Inspect hull damage in Repairs" % report.crew_lost
	if report.has("fighters"):
		var air: Dictionary = report.fighters
		var replaced := 0
		for wing in air.wings.values():
			replaced += wing.replaced
		detail = "Fighters lost   %d     /     Replaced   %d     /     Supplies spent   %d" % [
				air.losses, replaced, air.spent]
	_text(self, Vector2(175, 555), detail, 650, 17, MUTED).name = "Losses"
	var status := "Drill complete     •     Voyage unchanged" if drill else "Result recorded     •     Campaign paused"
	if yard:
		status = "Shipyard exercise     •     Voyage unchanged"
	_text(self, Vector2(175, 591), status, 616, 17, MINT)
	var button := Button.new()
	button.name = "Continue"
	button.text = "End drill" if drill else "Return to map"
	if yard:
		button.text = "Return to yard"
	button.position = Vector2(872, 559)
	button.size = Vector2(234, 58)
	button.add_theme_font_size_override("font_size", 19)
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("20483f") if state != "hover" else Color("28685c")
		if state == "focus":
			style.draw_center = false
			style.set_border_width_all(2)
			style.border_color = MINT
		button.add_theme_stylebox_override(state, style)
	add_child(button)
	button.focus_next = NodePath(".")
	button.focus_previous = NodePath(".")
	button.pressed.connect(closed.emit)
	button.grab_focus()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
