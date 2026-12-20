extends Control
## Voyage modal. All orders use the revision and terms shown on the screen.

signal closed
signal practice_requested
signal preview_cinder

const Session := preload("res://src/app/campaign_session.gd")
const Insignia := preload("res://src/ui/character/insignia.gd")
const Ship := preload("res://src/ui/campaign/kestrel.gd")
const SKY := preload("res://src/ui/campaign/nebula.gdshader")
const NAVY := Color("081321")
const PANEL := Color("102135")
const EDGE := Color("2c475e")
const TEXT := Color("e8f5ff")
const DIM := Color("a3bdd1")
const MINT := Color("73ead4")
const GOLD := Color("ffce85")
const FIELDS := ["relations", "military_reliability", "trade_trust", "notoriety", "prestige"]
const SUBJECTS := {
	"warfare": "Fleet coordination and focused fire",
	"leadership": "Officer command and battle groups",
	"engineering": "Damage response and hull repair",
	"commerce": "Market analysis and trade oversight",
	"exploration": "Surveying systems and assessing salvage",
	"statecraft": "Negotiation and intelligence gathering",
}

var session: Session
var page: Control
var _tab := "Skills"
var _selected := ""
var _profile := {}
var _rescue := {}
var _confirming := false
var _message := ""
var _guided := false
var _completed := false


func _box(rect: Rect2, fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	if rect.has_area():
		var panel := Panel.new()
		panel.position = rect.position
		panel.size = rect.size
		panel.mouse_filter = MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", style)
		page.add_child(panel)
	return style


func _text(x: int, y: int, width: int, title: String, px := 16, colour := TEXT,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.position = Vector2(x, y)
	label.size = Vector2(width, px + 10)
	label.text = title
	label.horizontal_alignment = align
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", colour)
	page.add_child(label)
	return label


func _line(x: int, y: int, width: int, colour := EDGE, h := 1) -> void:
	var line := ColorRect.new()
	line.color = colour
	line.position = Vector2(x, y)
	line.size = Vector2(width, h)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	page.add_child(line)


func _button(id: String, rect: Rect2, title: String, action: Callable, accent := false) -> Button:
	var button := Button.new()
	button.name = id
	button.position = rect.position
	button.size = rect.size
	button.text = title
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 15)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var fill := MINT if accent else Color("172d43")
		var edge := MINT if accent else EDGE
		if state == "focus":
			fill = Color.TRANSPARENT
			edge = TEXT
		elif state in ["hover", "pressed"]:
			fill = fill.lightened(.12)
			edge = MINT
		elif state == "disabled":
			fill = PANEL
			edge = EDGE
		var style := _box(Rect2(), fill, edge)
		if state == "focus":
			style.set_border_width_all(2)
		button.add_theme_stylebox_override(state, style)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, NAVY if accent else TEXT)
	button.add_theme_color_override("font_disabled_color", DIM)
	button.pressed.connect(action)
	page.add_child(button)
	return button


func present(active: Session, tab: String, completed: bool) -> void:
	session = active
	_completed = completed
	size = Vector2(1280, 720)
	var sky := ColorRect.new()
	sky.size = size
	var shader := ShaderMaterial.new()
	shader.shader = SKY
	sky.material = shader
	sky.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(sky)
	_switch(tab)


func _switch(tab: String) -> void:
	_tab = tab
	_confirming = false
	_guided = false
	_message = ""
	_render()


func _render(focus := "") -> void:
	if page != null:
		remove_child(page)
		page.queue_free()
	page = Control.new()
	page.name = "Page"
	page.size = size
	add_child(page)
	_profile = session.player_progression()
	_rescue = session.player_recovery()
	_text(32, 17, 262, "Character", 30)
	for item in [["Skills", "Skills"], ["Standing", "Standing"], ["Guide", "First flight"]]:
		var i := ["Skills", "Standing", "Guide"].find(item[0])
		_button(item[0], Rect2(326 + i * 147, 19, 136, 40), item[1], _switch.bind(item[0]), _tab == item[0])
	_button("Back", Rect2(1090, 19, 160, 40), "Back to map   Esc", closed.emit)
	_line(30, 78, 1220)
	_identity()
	match _tab:
		"Skills": _skills()
		"Standing": _standing()
		"Guide": _guide()
	_line(30, 663, 1220)
	var hint := "Tab   Move focus       Enter   Select       F1   First flight       Esc   Back"
	_text(32, 676, 1000, hint if _message.is_empty() else _message, 15, DIM if _message.is_empty() else GOLD).name = "Hint"
	_text(1000, 676, 248, "VOYAGE CLOCK HELD", 13, MINT, HORIZONTAL_ALIGNMENT_RIGHT)
	if focus == "" or not page.has_node(focus):
		focus = "Inspect" if _tab == "Guide" else _tab
	page.get_node(focus).grab_focus()


func _identity() -> void:
	_box(Rect2(30, 100, 270, 542), Color("0c1c2ded"), EDGE)
	var badge := Insignia.new()
	badge.position = Vector2(165, 194)
	page.add_child(badge)
	_text(40, 278, 250, "LEVEL  %d" % _profile.level, 15, GOLD, HORIZONTAL_ALIGNMENT_CENTER)
	_text(34, 308, 262, _profile.background, 19, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_text(52, 359, 126, "Next level", 14, DIM)
	_text(151, 359, 126, "%d / %d XP" % [_profile.level_xp, _profile.required_xp], 14, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(52, 390, 226, EDGE, 6)
	_line(52, 390, roundi(226.0 * _profile.level_xp / _profile.required_xp), MINT, 6)
	_text(52, 406, 226, "%d total XP" % _profile.total_xp, 14, DIM)
	_text(52, 437, 226, "Skill points", 18)
	_text(210, 431, 67, str(_profile.points), 26, MINT, HORIZONTAL_ALIGNMENT_RIGHT).name = "Points"
	_line(52, 485, 226)
	var ship := Ship.new()
	ship.position = Vector2(49, 507)
	ship.mouse_filter = MOUSE_FILTER_IGNORE
	page.add_child(ship)
	_text(136, 506, 146, "Kestrel", 19)
	_text(136, 534, 146, "Patrol frigate", 14, DIM)
	_text(52, 583, 226, "Rescue pending" if _rescue.pending else _rescue.preset.capitalize() + " recovery",
			15, GOLD if _rescue.pending else DIM)


func _status(skill: Dictionary) -> String:
	match skill.error_code:
		"already_learned": return "Learned"
		"missing_prerequisite": return "Locked"
		"insufficient_points": return "Needs %d point" % skill.cost
	return "Available"


func _skills() -> void:
	_text(328, 104, 360, "Skill tree", 24)
	_text(489, 109, 400, "Select a skill to preview its requirements.", 15, DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(496, 164, 175, "ENTRY", 13, DIM)
	_text(710, 164, 184, "SPECIALIST", 13, DIM)
	var skills: Dictionary = _profile.skills
	var row := 0
	for branch in _profile.branch_bps:
		var y := 195 + row * 76
		var icon := Insignia.new(branch)
		icon.position = Vector2(350, y + 30)
		page.add_child(icon)
		_text(379, y + 17, 112, branch.capitalize(), 15, Insignia.COLOURS[branch])
		_line(679, y + 30, 26)
		for id in skills:
			var skill: Dictionary = skills[id]
			if skill.branch != branch:
				continue
			if _selected == "" and skill.learned:
				_selected = id
			var x := 495 if skill.requires == "" else 705
			var button := _button(id.get_slice(":", 1), Rect2(x, y, 186, 61), "", _select.bind(id))
			button.accessibility_name = skill.name + ", " + _status(skill)
			if _selected == id:
				button.add_theme_stylebox_override("normal", _box(Rect2(), Color("1b414b"), MINT))
			_text(x + 11, y + 6, 166, skill.name, 15)
			_text(x + 11, y + 31, 166, _status(skill), 13, MINT if skill.learned else (GOLD if skill.error_code == "" else DIM))
		row += 1
	if _selected.is_empty():
		_selected = skills.keys().front()
	_detail(skills[_selected])


func _select(id: String) -> void:
	_selected = id
	_confirming = false
	_message = ""
	_render(id.get_slice(":", 1))


func _detail(skill: Dictionary) -> void:
	_box(Rect2(914, 100, 336, 542), Color("102135f5"), EDGE)
	_text(936, 120, 286, skill.branch.to_upper(), 14, Insignia.COLOURS[skill.branch])
	_text(936, 151, 294, skill.name, 22)
	_text(936, 190, 294, SUBJECTS[skill.branch], 14, DIM)
	_line(936, 233, 292)
	_text(936, 249, 285, "Prerequisite", 14, DIM)
	var prerequisite := "None" if skill.requires == "" else str(_profile.skills[skill.requires].name)
	_text(936, 275, 290, prerequisite, 17)
	var unlock := "Branch complete"
	for next in _profile.skills.values():
		if next.requires == _selected:
			unlock = "Unlocks " + str(next.name)
	_text(936, 316, 290, unlock if skill.learned or skill.requires == "" else "Final skill in this branch", 15, MINT)
	_text(936, 345, 290, "Projected bonus   +%.1f%%" % (skill.bonus_bps / 100.0), 15)
	_text(936, 371, 290, "Bonuses are not active yet.", 14, DIM)
	var caption := _status(skill)
	if skill.error_code == "":
		caption = ("Confirm" if _confirming else "Learn") + "   /   %d point" % skill.cost
	var learn := _button("Learn", Rect2(936, 415, 292, 44), caption, _learn, skill.error_code == "")
	learn.disabled = skill.error_code != ""
	_line(936, 481, 292)
	if _guided:
		_text(936, 500, 290, "FIRST FLIGHT    /    PRACTICE", 13, GOLD)
		_text(936, 531, 290, "Training uses a separate Kestrel", 15)
		_text(936, 554, 290, "and wallet. Your voyage stays here.", 15)
		_button("Start", Rect2(936, 588, 292, 38), "Start trade run", practice_requested.emit, true)
	else:
		_text(936, 500, 290, "EARNING POINTS", 13, GOLD)
		_text(936, 529, 290, "Each level grants a skill point.", 15)
		_text(936, 552, 290, "Scan a signal or survey a new star", 15, DIM)
		_text(936, 575, 290, "to earn XP. See First flight for help.", 15, DIM)


func _learn() -> void:
	if not _confirming:
		_confirming = true
		_message = "Spend a point on %s? This choice is permanent. Esc cancels." % _profile.skills[_selected].name
		_render("Learn")
		return
	var receipt := session.learn_skill(_selected, _profile.revision)
	_confirming = false
	_message = ("Learned " + _profile.skills[_selected].name) if receipt.accepted else "Skills changed. Review your points and try again."
	_render(_selected.get_slice(":", 1))


func _standing() -> void:
	var factions: Dictionary = session.player_reputation().factions
	_text(330, 103, 540, "Faction standing", 24)
	_text(330, 146, 880, "Only factions affected by your voyage appear here. Other standings are neutral.", 16, DIM)
	_box(Rect2(329, 198, 920, 227), Color("0f2034ef"), EDGE)
	_text(351, 211, 176, "Faction", 15, DIM)
	var titles := ["Relations", "Military reliability", "Trade trust", "Notoriety", "Prestige"]
	for i in FIELDS.size():
		_text(544 + i * 139, 211, 134, titles[i], 14, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_line(350, 251, 875)
	if factions.is_empty():
		_text(350, 304, 875, "No changes to faction standing yet", 20, TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		_text(350, 344, 875, "Training trades and drills stay separate from this voyage.", 15, DIM, HORIZONTAL_ALIGNMENT_CENTER)
	var y := 262
	for id: String in factions:
		_text(351, y, 184, id.capitalize(), 16).name = "Faction_" + id
		for i in FIELDS.size():
			var score: int = factions[id][FIELDS[i]]
			_text(544 + i * 139, y, 134, "%+d" % score if score else "0", 16,
					TEXT if score == 0 else GOLD, HORIZONTAL_ALIGNMENT_CENTER)
		y += 39
	_text(331, 457, 560, "Flagship recovery", 23)
	var mode: String = _rescue.preset.capitalize() + ("   /   Ironman" if _rescue.ironman else "")
	_text(907, 460, 336, mode, 16, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(330, 501, 919)
	if not _rescue.pending:
		_text(331, 521, 860, "Rescues   %d          Outstanding debt   %d CR" % [_rescue.rescues, _rescue.debt_cr], 18)
		_text(331, 566, 870, "If your flagship is disabled, request rescue here. You keep your skills and XP.", 16, DIM)
		return
	var destination: String = "Repair in place" if _rescue.station_id == "" else "Tow to " + _rescue.station_id.capitalize()
	_text(331, 516, 585, "%s    /    %d hull after repair" % [destination, _rescue.hull_after], 18)
	_text(331, 552, 595, "Fee   %d CR     Pay now   %d CR     Debt after   %d CR" % [
			_rescue.fee_cr, _rescue.paid_cr, _rescue.debt_after_cr], 16, GOLD)
	_text(331, 591, 890, "Lost   %d fuel, %d supplies       After aid   %d fuel, %d supplies" % [
			_rescue.fuel_lost, _rescue.supplies_lost, _rescue.fuel_after, _rescue.supplies_after], 16, DIM)
	_button("Rescue", Rect2(972, 527, 274, 48), "Confirm rescue" if _confirming else "Request rescue", _recover, true)


func _recover() -> void:
	if not _confirming:
		_confirming = true
		_message = "Accept these costs and recover the Kestrel? Esc cancels."
		_render("Rescue")
		return
	var result := session.rescue_flagship(_rescue.result_id, _rescue.revision, _rescue.minute)
	_confirming = false
	_message = "Kestrel recovered. Return to the map to set a course." if result.accepted else "Rescue unavailable. Review the current offer."
	if result.get("checkpoint_error", "") != "":
		_message = "Kestrel recovered. Checkpoint failed. Save again before leaving."
	_render()


func _guide() -> void:
	_text(329, 104, 820, "First flight", 26)
	_text(329, 148, 880, "Learn the trade route with a separate ship and wallet. Your voyage stays on hold.", 16, DIM)
	var steps := [
		["Inspect your captain", "Review the Kestrel, skill requirements and points."],
		["Buy at Hearth", "Check the price and tariff on 10 electronics."],
		["Fly to Pale Orchard", "Review the safe 5 LY route and fuel burn."],
		["Sell the cargo", "Confirm the proceeds at the local market."],
		["Refuel", "Replace the fuel spent on your flight."],
	]
	_box(Rect2(328, 201, 529, 345), Color("0f2034f5"), EDGE)
	for i in steps.size():
		var y := 214 + i * 66
		_text(350, y + 11, 60, "Done" if _completed else "0%d" % (i + 1), 15, MINT)
		_text(410, y, 430, steps[i][0], 18)
		_text(410, y + 27, 430, steps[i][1], 14, DIM)
		if i < 4:
			_line(349, y + 57, 485)
	_button("Inspect", Rect2(328, 576, 321, 48), "Restart guide" if _completed else "Inspect skills", _inspect, true)
	_button("Skip", Rect2(664, 576, 193, 48), "Back to map" if _completed else "Skip guide", closed.emit)
	_text(900, 205, 340, "Earn your first point", 21)
	_text(900, 251, 345, "From Hearth, preview Cinder. Confirm", 15, DIM)
	_text(900, 276, 345, "the course and open System on arrival.", 15, DIM)
	_text(900, 301, 345, "Move about 6,000 km east of the entry", 15, DIM)
	_text(900, 326, 345, "point to detect the signal for 100 XP.", 15, DIM)
	_button("Cinder", Rect2(900, 374, 343, 43), "Preview Cinder on map", preview_cinder.emit).disabled = _rescue.pending
	_line(900, 451, 342)
	_text(900, 474, 340, "More practice", 20)
	_text(900, 513, 343, "Menu → Fleet drill", 16, MINT)
	_text(900, 538, 343, "Select a wing and right-click to move.", 15, DIM)
	_text(900, 579, 343, "Menu → Shipyard → Salvage", 16, MINT)
	_text(900, 604, 343, "Choose a wreck and review the parts.", 15, DIM)


func _inspect() -> void:
	_guided = true
	_tab = "Skills"
	_message = "Explore the skill tree, then choose Start trade run. Esc skips the guide."
	_render("Start")


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE:
			if _confirming:
				_confirming = false
				_message = "Cancelled. No changes made."
				_render("Learn" if _tab == "Skills" else "Rescue")
			else:
				closed.emit()
		KEY_F1: _switch("Guide")
		KEY_C: _switch("Skills")
		_: return
	get_viewport().set_input_as_handled()
