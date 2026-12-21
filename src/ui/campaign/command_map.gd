extends Control
## Campaign shell. The scene owns selection, camera and playback rate only.

const Boarding := preload("res://src/ui/battle/boarding_panel.gd")
const Expedition := preload("res://src/ui/exploration/expedition_panel.gd")
const Contracts := preload("res://src/ui/contracts/contract_board.gd")
const Character := preload("res://src/ui/character/character.gd")
const Flight := preload("res://src/ui/character/first_flight.gd")
const Report := preload("res://src/ui/battle/after_action.gd")
const Session := preload("res://src/app/campaign_session.gd")
const Atlas := preload("res://src/ui/campaign/atlas.gd")
const Ship := preload("res://src/ui/campaign/kestrel.gd")
const MENU := "res://src/ui/main_menu/main_menu.tscn"
const DARK := Color("091421")
const PANEL := Color("101e2e")
const LINE := Color("2a4258")
const LIGHT := Color("e2edf7")
const BLUE := Color("a5bed5")
const TEAL := Color("6eebd4")
const GOLD := Color("ffca85")
const SPEEDS := [1, 2, 4, 8]

var _overlay: Control
var _completed := false
var _dismissed := false
var _report: Report
var session: Session
var atlas := Atlas.new()
var _data := {}
var _buttons := {}
var _labels := {}
var _rate := 0
var _elapsed := 0.0
var _action := ""
var _fields := {}
var _confirm: ConfirmationDialog
var _notice := ""
var _route := []
var _destination := ""
var _last_system := ""


func _ready() -> void:
	session = get_node("/root/App").session
	_data = session.player_map()
	if not _data.error_code.is_empty():
		get_tree().change_scene_to_file.call_deferred(MENU)
		return
	_build()
	_refresh()
	if _data.route.is_empty() and _data.nav.now_min == 0:
		for star in _data.stars:
			if star.id == "vs_06":
				_pick(star.position_mly, star.id, false)
	if _data.local.get("arrival_min", -1) >= 0:
		_switch(true)
	session.report_ready.connect(_show_report)
	_show_report()
	var issue := session.take_recovery_error()
	if not issue.is_empty():
		_notice = "Loaded backup • %s • Recent progress may be missing" % issue.capitalize()
		_refresh()


func _place(node: Control, x: int, y: int, w: int, h: int) -> void:
	node.position = Vector2(x, y)
	node.size = Vector2(w, h)
	add_child(node)


func _panel(x: int, y: int, w: int, h: int, fill: Color) -> void:
	var box := ColorRect.new()
	box.color = fill
	box.mouse_filter = MOUSE_FILTER_IGNORE
	_place(box, x, y, w, h)


func _label(id: String, title: String, x: int, y: int, w: int, px: int = 15,
		tint: Color = LIGHT, right: bool = false) -> void:
	var line := Label.new()
	line.name = id
	line.text = title
	line.add_theme_font_size_override("font_size", px)
	line.add_theme_color_override("font_color", tint)
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if right:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(line, x, y, w, px + 10)
	_labels[id] = line


func _style(fill: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	return box


func _button(id: String, title: String, x: int, y: int, w: int, callback: Callable,
		hint: String = "", h: int = 34) -> Button:
	var b := Button.new()
	b.name = id
	b.text = title
	b.tooltip_text = hint
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_disabled_color", Color("8195aa"))
	b.add_theme_stylebox_override("hover", _style(Color("294358"), TEAL))
	b.add_theme_stylebox_override("pressed", _style(LINE, TEAL))
	b.add_theme_stylebox_override("disabled", _style(Color("132131"), LINE))
	var focus := _style(Color.TRANSPARENT, LIGHT)
	focus.draw_center = false
	focus.set_border_width_all(2)
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(callback)
	_place(b, x, y, w, h)
	_buttons[id] = b
	_highlight(id, false)
	return b


func _highlight(id: String, selected: bool) -> void:
	var b: Button = _buttons[id]
	b.add_theme_stylebox_override("normal", _style(Color("193b43") if selected else Color("15283a"),
			TEAL if selected else LINE))
	b.add_theme_color_override("font_color", TEAL if selected else LIGHT)


func _build() -> void:
	_panel(0, 0, 1280, 720, DARK)
	_place(atlas, 0, 66, 966, 608)
	atlas.chosen.connect(_pick)
	atlas.scale_changed.connect(_scale_text)
	_panel(0, 65, 1280, 1, LINE)
	_panel(966, 66, 314, 608, PANEL)
	_panel(966, 66, 1, 608, LINE)
	_panel(0, 674, 1280, 1, LINE)
	var mark := TextureRect.new()
	mark.texture = load("res://src/ui/main_menu/mark.svg")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_place(mark, 20, 15, 35, 35)
	_label("Brand", "V E Y R S P A N", 67, 18, 162, 18)
	_panel(227, 13, 1, 39, LINE)
	for i in 3:
		var key: String = ["Credits", "Fuel", "Supplies"][i]
		_label(key + "Title", key.to_upper(), 252 + i * 128, 8, 120, 11, BLUE)
		_label(key, "", 252 + i * 128, 26, 126, 17)
	_panel(625, 13, 1, 39, LINE)
	_label("Date", "", 650, 8, 176, 15, LIGHT)
	_label("Clock", "", 650, 30, 176, 14, TEAL)
	_button("Pause", "Resume", 821, 15, 98, _toggle_pause, "Space   Pause or resume")
	for i in 4:
		_button("Rate%d" % i, "%d×" % SPEEDS[i], 927 + 48 * i, 15, 43, _speed.bind(i),
				"Key %d   Select speed and resume" % (i + 1))
	_button("Save", "Save", 1130, 15, 64, _save, "F5   Write the navigation quicksave")
	_button("Menu", "Menu", 1200, 15, 64, _menu, "Esc   Return to title and keep this session")
	_button("Galaxy", "Galaxy", 18, 83, 80, _switch.bind(false), "G   Hyperspace chart")
	_button("System", "System", 105, 83, 80, _switch.bind(true), "L   Local map at a system")
	_button("Character", "Character   C", 192, 83, 118, _open_character.bind("Skills"), "Skills, reputation and recovery")
	_button("Guide", "First flight   F1", 317, 83, 122, _open_character.bind("Guide"), "Optional guided trade and resupply")
	_button("Contracts", "Contracts   K", 446, 83, 119, _open_contracts, "Deliver or escort, then choose whether to fight and salvage at Pale Orchard")
	_button("Explore", "Explore   E", 572, 83, 106, _open_expedition, "Survey signals with separate practice teams")
	_button("Boarding", "Boarding   B", 685, 83, 119, _open_boarding, "Practise post-battle capture at Cinder")
	_button("Minus", "−", 812, 83, 36, atlas.zoom.bind(.8), "Zoom out")
	_button("Plus", "+", 853, 83, 36, atlas.zoom.bind(1.25), "Zoom in")
	_button("Focus", "Find", 894, 83, 54, atlas.focus_fleet, "F   Centre on fleet")
	_label("Scale", "", 20, 632, 230, 13, BLUE)
	_label("Legend", "", 322, 632, 619, 13, BLUE, true)
	_label("Outliner", "F L E E T    /    0 1", 989, 84, 220, 13, BLUE)
	_button("Fleet", "", 988, 120, 270, atlas.focus_fleet, "Centre on the Kestrel", 73)
	var ship := Ship.new()
	ship.mouse_filter = MOUSE_FILTER_IGNORE
	_place(ship, 993, 129, 72, 54)
	_label("Hull", "Kestrel", 1080, 128, 158, 19)
	_label("State", "", 1080, 155, 171, 13, TEAL)
	_label("Location", "", 989, 203, 269, 15)
	_label("Activity", "", 989, 230, 269, 14, BLUE)
	_panel(988, 269, 270, 1, LINE)
	_label("Category", "", 989, 286, 269, 12, GOLD)
	_label("Target", "", 988, 312, 270, 24)
	_label("Subtitle", "", 989, 350, 270, 14, BLUE)
	for i in 5:
		_label("Key%d" % i, "", 989, 390 + 30 * i, 130, 14, BLUE)
		_label("Value%d" % i, "", 1111, 390 + 30 * i, 147, 14, LIGHT, true)
	_label("Warning", "", 989, 542, 269, 13, GOLD)
	var action := _button("Action", "", 988, 578, 270, _commit, "Confirm the displayed order", 42)
	action.add_theme_stylebox_override("normal", _style(TEAL, TEAL))
	action.add_theme_stylebox_override("hover", _style(TEAL.lightened(.22), LIGHT))
	action.add_theme_color_override("font_color", DARK)
	action.add_theme_color_override("font_hover_color", DARK)
	action.add_theme_color_override("font_focus_color", DARK)
	_button("Clear", "Clear", 988, 629, 130, _clear, "Discard the preview only")
	_button("Cancel", "Cancel order", 1126, 629, 132, _cancel, "Stop at the current position")
	_label("Notice", "", 19, 685, 835, 14)
	_label("Keys", "SPACE   Pause     •     1–4   Speed     •     F5   Save", 854, 686, 405, 13, BLUE, true)
	_confirm = ConfirmationDialog.new()
	_confirm.title = "Load quicksave"
	_confirm.dialog_text = "Replace the current voyage with the last quicksave?"
	_confirm.confirmed.connect(_load_save)
	add_child(_confirm)


func _scale_text() -> void:
	var unit := "km" if atlas.system else "LY"
	var span := 100.0 / atlas._scale() / (1.0 if atlas.system else 1000.0)
	_labels.Scale.text = "100 px   /   %.1f %s" % [span, unit]


func _switch(system: bool) -> void:
	if system and not _data.local.error_code.is_empty():
		return
	if not atlas.system:
		_route = atlas.draft.duplicate()
		_destination = atlas.selected
	atlas.system = system
	atlas.selected = "" if system else _destination
	atlas.draft = [] if system else _route.duplicate()
	if system and _data.local.arrival_min >= 0:
		atlas.selected = _data.local.approach_id
	elif system and not _data.ports.is_empty():
		atlas.selected = _data.ports[0].station_id
	_notice = ""
	_refresh()


func _pick(point: Vector2i, id: String, append: bool) -> void:
	_notice = ""
	if atlas.system or not append:
		atlas.draft.clear()
	if atlas.draft.size() < 32:
		atlas.draft.append(point)
		atlas.selected = id
	_refresh()


func _clear() -> void:
	atlas.draft.clear()
	atlas.selected = ""
	_notice = ""
	_refresh()


func _row(index: int, key: String, value: String) -> void:
	_labels["Key%d" % index].text = key
	_labels["Value%d" % index].text = value


func _duration(minutes: int) -> String:
	return "%dh %02dm" % [floori(minutes / 60.0), minutes % 60] if minutes >= 60 else "%d min" % minutes


func _set_action(title: String, kind: String = "", fields: Dictionary = {}) -> void:
	_action = kind
	_fields = fields
	_buttons.Action.text = title
	_buttons.Action.disabled = kind.is_empty()


func _star_name(point: Vector2i) -> String:
	for star in _data.stars:
		if star.position_mly == point:
			return star.name
	return "Open space"


func _galaxy_panel() -> void:
	var nav: Dictionary = _data.nav
	_labels.Legend.text = "Ring  •  Clear range       Amber  •  Preview       Stripes  •  Storm"
	_labels.Category.text = "R O U T E    P R E V I E W"
	if atlas.draft.is_empty():
		_labels.Category.text = "N A V I G A T I O N"
		_labels.Target.text = "Select destination"
		_labels.Subtitle.text = "Select a star or any point in space."
		if not _data.route.is_empty():
			_labels.Target.text = _star_name(_data.route.back())
			_labels.Subtitle.text = "Course active"
			_row(0, "Arrival in", _duration(nav.arrival_min - nav.now_min))
			_row(1, "Legs left", str(_data.route.size()))
		_row(2, "Clear range", "%.2f LY" % (nav.range_mly / 1000.0))
		_row(3, "Charted", "%d systems" % _data.stars.size())
		_row(4, "Reports", str(_data.contacts.size()))
		if not _data.contacts.is_empty():
			var contact: Dictionary = _data.contacts.front()
			_labels.Warning.text = "Signal • " + ("Live" if contact.live else "Last seen %dm ago" % contact.age_min)
		_set_action("Select destination")
		return
	var dest: Vector2i = atlas.draft.back()
	_labels.Target.text = _star_name(dest)
	_labels.Subtitle.text = "%.2f, %.2f LY     /     %d leg%s" % [dest.x / 1000.0, dest.y / 1000.0,
			atlas.draft.size(), "" if atlas.draft.size() == 1 else "s"]
	var plan := session.player_preview(atlas.draft)
	if not plan.has("arrival_min"):
		_set_action("No course available")
		_labels.Warning.text = "Already here" if plan.error_code == "invalid_waypoints" else plan.error_code.capitalize()
		return
	_row(0, "Distance", "%.3f LY" % (plan.distance_uly / 1e6))
	_row(1, "Travel time", _duration(plan.supply_cost_min))
	_row(2, "Fuel required", "%.2f" % (plan.fuel_micro / 1e6))
	_row(3, "Fuel on arrival", "%.2f" % (plan.reserve_micro / 1e6))
	_row(4, "Supply use", "%.3f days" % (plan.supply_cost_min / 1440.0))
	_labels.Warning.text = "No charted storms on route"
	if plan.exposure_uly > 0:
		_labels.Warning.text = "Storm exposure   %.2f LY" % (plan.exposure_uly / 1e6)
	if not plan.error_code.is_empty():
		_labels.Warning.text = "Short by %.3f fuel" % (-plan.reserve_micro / 1e6)
		_set_action("Insufficient fuel")
	else:
		if plan.projected.stranded:
			_labels.Warning.text = "Arrival leaves no usable range"
		elif not plan.projected.warnings.is_empty():
			_labels.Warning.text = ", ".join(plan.projected.warnings).capitalize()
		_set_action("Set course" if _data.route.is_empty() else "Replace course", "set_course",
				{"waypoints_mly": atlas.draft.duplicate()})


func _system_panel() -> void:
	var local: Dictionary = _data.local
	_labels.Legend.text = "Teal ring  •  Fleet sensors       Cross  •  Station"
	_labels.Category.text = "S Y S T E M    /    L O C A L"
	var port := {}
	for item in _data.ports:
		if item.station_id == atlas.selected:
			port = item
	var target: Vector2i = local.position_km
	if not port.is_empty():
		target = port.position_km
	elif not atlas.draft.is_empty():
		target = atlas.draft.back()
	elif local.arrival_min >= 0:
		target = local.target_km
	var distance := target.distance_to(local.position_km)
	_labels.Target.text = "Local space" if port.is_empty() else port.station_id.capitalize()
	_labels.Subtitle.text = "%d, %d km" % [target.x, target.y]
	_row(0, "Distance", "%.0f km" % distance)
	_row(1, "Travel time", _duration(ceili(distance / Session.World.Local.SPEED_KM_MIN)))
	_row(2, "Sensor range", "%d km" % _data.sensor_km)
	if not port.is_empty():
		_row(3, "Owner", port.owner)
		_row(4, "Access", "Hostile" if port.hostile else ("Docked" if port.docked else "Permitted"))
		if not port.services.is_empty():
			_labels.Warning.text = "Resupply access • no market yet"
	for contact in _data.contacts:
		if contact.system_id == local.system_id:
			_row(3, "Signal", "Live" if contact.live else "Last known")
			_row(4, "Age / confidence", "%dm • %.0f%%" % [contact.age_min, contact.confidence * 100])
			_labels.Warning.text = "Fleet sensors • size unknown"
	if local.arrival_min >= 0:
		_set_action("Approach in progress" if local.approach_id != "" else "Moving")
	elif local.station_id != "":
		_set_action("Undock", "undock")
	elif not port.is_empty():
		if port.hostile:
			_set_action("Docking denied")
		elif port.can_dock:
			_set_action("Dock", "dock", {"station_id": port.station_id})
		else:
			_set_action("Approach station", "approach_station", {"station_id": port.station_id})
	elif distance > 0:
		_set_action("Move here", "move_local", {"target_km": target})
	else:
		_set_action("Select destination")


func _refresh() -> void:
	_data = session.player_map()
	var nav: Dictionary = _data.nav
	var local: Dictionary = _data.local
	var calendar: Dictionary = _data.clock
	var here: String = local.get("system_id", "")
	if here != _last_system:
		_last_system = here
		atlas.centres[1] = Vector2(3200, 0)
	if here.is_empty() and atlas.system:
		atlas.system = false
		atlas.selected = ""
		atlas.draft.clear()
	var local_moving: bool = local.get("arrival_min", -1) >= 0
	_buttons.System.disabled = here.is_empty()
	_buttons.Clear.disabled = atlas.draft.is_empty() and atlas.selected.is_empty()
	_buttons.Cancel.disabled = nav.arrival_min < 0 and not local_moving
	_buttons.Pause.text = "Resume" if _data.paused else "Pause"
	_highlight("Pause", _data.paused)
	_highlight("Galaxy", not atlas.system)
	_highlight("System", atlas.system)
	for i in 4:
		_highlight("Rate%d" % i, i == _rate)
	_labels.Credits.text = "%d CR" % _data.credits
	_labels.Fuel.text = "%.2f" % (nav.fuel_micro / 1e6)
	_labels.Supplies.text = "%.2f d" % (nav.supply_min / 1440.0)
	_labels.Date.text = "%02d %s %d" % [calendar.day,
			["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][calendar.month - 1],
			calendar.year]
	_labels.Clock.text = "%02d:%02d   •   %s" % [calendar.hour, calendar.minute, "Paused" if _data.paused else "Running"]
	_labels.Hull.text = _data.ships[0]
	var state := "In orbit" if here != "" else "Stopped"
	if local.get("station_id", "") != "":
		state = "Docked"
	if nav.arrival_min >= 0:
		state = "Hyperspace"
	elif local_moving:
		state = "Local transit"
	elif nav.stranded:
		state = "Stranded"
	_labels.State.text = state
	_labels.Location.text = _star_name(nav.position_mly)
	if nav.arrival_min >= 0:
		_labels.Location.text = "To " + _star_name(_data.route.back())
	elif local.get("station_id", "") != "":
		_labels.Location.text += "  /  " + str(local.station_id).capitalize()
	var eta := maxi(nav.arrival_min, local.get("arrival_min", -1))
	_labels.Activity.text = "Arrival in " + _duration(eta - nav.now_min) if eta >= 0 else "Clear range   %.2f LY" % (nav.range_mly / 1000.0)
	_labels.Warning.text = ""
	for i in 5:
		_row(i, "", "")
	if atlas.system:
		_system_panel()
	else:
		_galaxy_panel()
	_scale_text()
	var hint := "Select to preview    •    Shift-click adds a waypoint    •    Wheel zooms    •    Middle drag pans"
	if atlas.system:
		hint = "Select a station or position    •    Wheel zooms    •    Middle drag pans"
	if not atlas.system and not _data.contacts.is_empty() and atlas.selected == _data.contacts[0].system_id:
		var report: Dictionary = _data.contacts[0]
		hint = "Unresolved signal   •   %s   •   %.0f%% confidence   •   Composition unknown" % [
				"Live" if report.live else "Last seen %dm ago" % report.age_min, 100 * report.confidence]
	if not nav.warnings.is_empty():
		hint = ", ".join(nav.warnings).capitalize()
	elif nav.now_min == 0 and not _dismissed and atlas.selected == "vs_06":
		hint = "New captain? Choose First flight to practise trading and refuelling, or set your own course."
	var recovery := session.player_recovery()
	if recovery.pending:
		_labels.State.text = "Disabled"
		_labels.Warning.text = "Rescue available"
		_set_action("Review rescue", "review_rescue")
		hint = "Your flagship is disabled. Review rescue to resume travel."
	_labels.Notice.text = hint if _notice.is_empty() else _notice
	atlas.view = _data
	atlas.queue_redraw()


func _order(kind: String, fields: Dictionary) -> void:
	var result := session.player_order(kind, fields, _data.nav.revision, _data.nav.now_min)
	if result.accepted:
		_notice = result.events[0].type.capitalize()
		if kind in ["set_course", "move_local", "approach_station"]:
			session.pause_campaign(false)
			_elapsed = 0.0
			_notice = ""
		if kind == "set_course":
			_route.clear()
			_destination = ""
		if kind in ["set_course", "move_local", "cancel_course", "cancel_local"]:
			atlas.draft.clear()
			atlas.selected = ""
		if kind in ["cancel_course", "cancel_local"]:
			session.pause_campaign(true)
	else:
		_notice = "Order rejected • " + result.error_code.capitalize()
	_refresh()


func _commit() -> void:
	if _action == "review_rescue":
		_open_character("Standing")
	elif not _action.is_empty():
		_order(_action, _fields)


func _cancel() -> void:
	if not _buttons.Cancel.disabled:
		_order("cancel_course" if _data.nav.arrival_min >= 0 else "cancel_local", {})


func _toggle_pause() -> void:
	session.pause_campaign(not _data.paused)
	_refresh()


func _speed(index: int) -> void:
	_rate = index
	session.pause_campaign(false)
	_refresh()


func _process(delta: float) -> void:
	if _overlay != null or _report != null or _data.get("paused", true) or _confirm.visible:
		return
	_elapsed += delta * SPEEDS[_rate] * (1 if _data.local.get("arrival_min", -1) >= 0 else 6)
	if _elapsed < 1.0:
		return
	for i in mini(60, floori(_elapsed)):
		var advance := session.advance_time(1)
		_elapsed -= 1.0
		if advance.error != OK or not advance.events.is_empty():
			session.pause_campaign(true)
			_elapsed = 0
			_notice = "Clock stopped"
			if advance.error == OK:
				match advance.events[0].type:
					"hyperspace_arrived": _notice = "Course complete • Open System to inspect local space."
					"local_arrived": _notice = "Local arrival • Fleet stopped."
					"local_encounter": _notice = "Contact detected • Fleet stopped at the encounter boundary."
			break
	_refresh()


func _save() -> void:
	var result := session.save_slot(Session.QUICK_SLOT)
	_notice = "Voyage saved • F9 to reload" if result.error_code == "" else "Save failed • " + result.error_code.capitalize()
	_refresh()


func _load_save() -> void:
	var result := session.load_slot(Session.QUICK_SLOT, Session.VOYAGE)
	if result.error_code == "":
		get_tree().reload_current_scene()
	else:
		_notice = "Load failed • " + result.error_code.capitalize()
		_refresh()


func _menu() -> void:
	get_tree().change_scene_to_file(MENU)


func _input(event: InputEvent) -> void:
	if _overlay != null or _report != null or not event is InputEventKey or not event.pressed or event.echo or _confirm.visible:
		return
	match event.keycode:
		KEY_B: _open_boarding()
		KEY_E: _open_expedition()
		KEY_K: _open_contracts()
		KEY_C: _open_character("Skills")
		KEY_F1: _open_character("Guide")
		KEY_SPACE: _toggle_pause()
		KEY_1, KEY_2, KEY_3, KEY_4: _speed(event.keycode - KEY_1)
		KEY_G: _switch(false)
		KEY_L: _switch(true)
		KEY_F: atlas.focus_fleet()
		KEY_F5: _save()
		KEY_F9: _confirm.popup_centered()
		KEY_ESCAPE:
			if not atlas.draft.is_empty():
				_clear()
			else:
				_menu()
		_: return
	get_viewport().set_input_as_handled()


func _replace_overlay(next: Control) -> void:
	if _overlay != null:
		_overlay.hide()
		_overlay.queue_free()
	_overlay = next
	for button in _buttons.values():
		button.focus_mode = FOCUS_NONE if next != null else FOCUS_ALL
	if next != null:
		add_child(next)
	else:
		_refresh()
		_buttons.Character.grab_focus()


func _open_boarding() -> void:
	var panel := Boarding.new()
	panel.name = "BoardingDrill"
	panel.closed.connect(func() -> void:
		_replace_overlay(null)
		_buttons.Boarding.grab_focus())
	_replace_overlay(panel)


func _open_expedition() -> void:
	var panel := Expedition.new()
	panel.name = "Expedition"
	panel.closed.connect(func() -> void:
		_replace_overlay(null)
		_buttons.Explore.grab_focus())
	_replace_overlay(panel)


func _open_contracts() -> void:
	var board := Contracts.new()
	board.name = "ContractsBoard"
	board.closed.connect(func() -> void:
		_replace_overlay(null)
		_buttons.Contracts.grab_focus())
	_replace_overlay(board)


func _open_character(tab: String) -> void:
	_dismissed = true
	var character := Character.new()
	character.name = "Captain"
	character.closed.connect(_replace_overlay.bind(null))
	character.practice_requested.connect(_practice)
	character.preview_cinder.connect(_cinder)
	_replace_overlay(character)
	character.present(session, tab, _completed)


func _practice() -> void:
	var flight := Flight.new()
	flight.name = "FirstFlight"
	flight.finished.connect(_finish_practice)
	_replace_overlay(flight)


func _finish_practice(completed: bool) -> void:
	_completed = completed
	if completed:
		_open_character("Guide")
	else:
		_replace_overlay(null)


func _cinder() -> void:
	_replace_overlay(null)
	for star in _data.stars:
		if star.id == "vs_08":
			_switch(false)
			_pick(star.position_mly, star.id, false)
			_buttons.Action.grab_focus()
			return


func _show_report() -> void:
	if _report != null:
		return
	var data := session.take_report()
	if data.is_empty():
		return
	if _overlay != null:
		_replace_overlay(null)
	_elapsed = 0
	_refresh()
	_report = Report.new()
	_report.name = "AfterAction"
	add_child(_report)
	_report.present(data)
	_report.closed.connect(_close_report, CONNECT_ONE_SHOT)


func _close_report() -> void:
	_report.hide()
	_report.queue_free()
	_report = null
	_buttons.Pause.grab_focus()
	_show_report()
