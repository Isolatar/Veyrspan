extends "res://src/ui/shipyard/yard_widgets.gd"
## Temporary selection state only. The session previews and commits orders.

signal switch_fleet(fleet: String)
signal proposed(kind: String, payload: Dictionary, description: String)

const Fleet := preload("res://src/core/fleet_command.gd")

var _fleet: String
var _report: Dictionary
var _locked: bool
var _ships := {}
var _choices := {}
var _marked := {}
var _apply_buttons: Array[Button] = []
var _filter := OptionButton.new()
var _editor := ConfirmationDialog.new()
var _title := LineEdit.new()
var _stance := OptionButton.new()
var _editing: String


func build(view: Dictionary, fleet: String) -> void:
	_fleet = fleet
	var group: Dictionary = view.fleets[fleet]
	_report = group.command
	_locked = group.reserved
	_ships = view.ships
	_button(self, "Aurora", Rect2(34, 154, 133, 36), "Aurora", switch_fleet.emit.bind("aurora"), fleet == "aurora")
	_button(self, "Meridian", Rect2(174, 154, 133, 36), "Meridian", switch_fleet.emit.bind("meridian"), fleet == "meridian")
	_roster(group)
	_label(self, 35, 371, "BATTLE GROUPS", 14, TEAL)
	_assign_button("Remove", Rect2(526, 361, 171, 34), "Ungroup", "")
	var y := 403
	for id in _report.groups:
		var data: Dictionary = _report.groups[id]
		_rect(self, Rect2(34, y, 663, 47), PANEL)
		var label := _label(self, 50, y + 10, data.name, 17, TEXT)
		label.clip_text = true
		label.size.x = 180
		_label(self, 244, y + 12, data.stance.capitalize(), 15, BLUE)
		var count: int = _report.assignments.values().count(id)
		_label(self, 350, y + 12, "1 ship" if count == 1 else "%d ships" % count, 15, DIM)
		_button(self, "Edit_" + id, Rect2(440, y + 5, 77, 37), "Edit", _edit.bind(id)).disabled = _locked
		_assign_button("Assign_" + id, Rect2(526, y + 5, 162, 37), "Assign here", id)
		y += 54
	_editor_setup()
	_templates()
	_metrics(group)
	_update_buttons()


func _roster(group: Dictionary) -> void:
	_filter.name = "Filter"
	_filter.position = Vector2(322, 154)
	_filter.size = Vector2(207, 36)
	_filter.fit_to_longest_item = false
	_filter.add_item("All ships")
	_filter.set_item_metadata(0, group.ships)
	var filters := {}
	for id in group.ships:
		var key: String = _report.assignments.get(id, "")
		var tag: String = "Ungrouped" if key == "" else "Group / " + _report.groups[key].name
		filters.get_or_add(tag, []).append(id)
		filters.get_or_add("Class / " + _ships[id]["class"].capitalize(), []).append(id)
	for key in filters:
		_filter.add_item(key)
		_filter.set_item_metadata(_filter.item_count - 1, filters[key])
	_filter.item_selected.connect(_filter_rows)
	add_child(_filter)
	_button(self, "All", Rect2(539, 154, 158, 36), "Select visible", _select_visible).disabled = _locked
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(34, 201)
	scroll.size = Vector2(663, 150)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var rows := VBoxContainer.new()
	scroll.add_child(rows)
	for id in group.ships:
		var ship: Dictionary = _ships[id]
		var key: String = _report.assignments.get(id, "")
		var available: bool = _report.weights.has(id)
		var row := _button(rows, id, Rect2(), "", _toggle.bind(id))
		row.custom_minimum_size = Vector2(643, 45)
		row.disabled = _locked or not available
		_choices[id] = row
		var tick := _label(row, 13, 9, "○", 17, TEAL)
		tick.name = "Tick"
		_label(row, 43, 9, ship.name, 17, TEXT)
		_label(row, 159, 11, "Government" if ship.owner_id == "government" else "Personal",
				15, GOLD if ship.owner_id == "government" else DIM)
		_label(row, 295, 11, "%d load" % _report.weights.get(id, 0) if available else "Disabled", 15, DIM)
		var tag := _label(row, 396, 11, "Ungrouped" if key == "" else _report.groups[key].name, 15, BLUE)
		tag.clip_text = true
		tag.size.x = 230
	if group.ships.is_empty():
		_label(self, 35, 246, "Use Trade to add ships to this fleet.", 16, DIM)


func _filter_rows(index: int) -> void:
	var ids: Array = _filter.get_item_metadata(index)
	for id in _choices:
		_choices[id].visible = id in ids
		_mark(id, false)
	_update_buttons()


func _select_visible() -> void:
	for id in _choices:
		if _choices[id].visible and not _choices[id].disabled:
			_mark(id, true)
	_update_buttons()


func _toggle(id: String) -> void:
	_mark(id, not _marked.has(id))
	_update_buttons()


func _mark(id: String, enabled: bool) -> void:
	if enabled:
		_marked[id] = true
	else:
		_marked.erase(id)
	var row: Button = _choices[id]
	row.get_node("Tick").text = "●" if enabled else "○"
	row.add_theme_stylebox_override("normal", _style(Color("124149") if enabled else PANEL, TEAL if enabled else LINE))


func _assign_button(id: String, area: Rect2, title: String, group: String) -> void:
	_apply_buttons.append(_button(self, id, area, title, _assign.bind(group), group != ""))


func _update_buttons() -> void:
	var empty := _marked.is_empty()
	for button in _apply_buttons:
		button.disabled = _locked or empty


func _assign(group: String) -> void:
	var ids := _marked.keys()
	ids.sort()
	var names := PackedStringArray()
	for id in ids.slice(0, 4):
		names.append(_ships[id].name)
	var source := ", ".join(names) if ids.size() <= 4 else "%d selected ships" % ids.size()
	var text := "Ungroup %s?" % source if group == "" else "Assign %s to %s?" % [source, _report.groups[group].name]
	proposed.emit(Fleet.ASSIGN, {"fleet_id": _fleet, "group_id": group, "ship_ids": ids}, text)


func _editor_setup() -> void:
	_editor.title = "Edit battle group"
	_editor.ok_button_text = "Review"
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 320
	_title.placeholder_text = "Group name"
	_title.max_length = 14
	_stance.add_item("Hold position")
	_stance.add_item("Engage")
	box.add_child(_title)
	box.add_child(_stance)
	_editor.add_child(box)
	add_child(_editor)
	_editor.confirmed.connect(_review_edit)


func _edit(id: String) -> void:
	_editing = id
	_title.text = _report.groups[id].name
	_stance.select(0 if _report.groups[id].stance == "hold" else 1)
	_editor.popup_centered()
	_title.grab_focus()
	_title.select_all()


func _review_edit() -> void:
	var stance := "hold" if _stance.selected == 0 else "engage"
	var payload := {"fleet_id": _fleet, "group_id": _editing, "name": _title.text.strip_edges(), "stance": stance}
	proposed.emit(Fleet.EDIT, payload, "Update %s to %s   /   %s?" % [
			_report.groups[_editing].name, payload.name, stance.capitalize()])


func _templates() -> void:
	_label(self, 35, 521, "FLEET TEMPLATES", 14, TEAL)
	_label(self, 295, 521, "Groups and doctrine for matching hulls and fits", 14, DIM)
	var x := 34
	for slot in Fleet.SLOTS:
		var reason: String = _report.templates.get(slot, "empty_template")
		var hint := "Empty" if reason == "empty_template" else ("Ready" if reason == "" else "Mismatch")
		_rect(self, Rect2(x, 552, 326, 77), PANEL)
		_label(self, x + 14, 562, slot.capitalize(), 16, TEXT)
		_label(self, x + 14, 589, hint, 14, TEAL if reason == "" else DIM)
		_button(self, "Store_" + slot, Rect2(x + 109, 571, 94, 39), "Store",
				_template.bind(Fleet.STORE, slot)).disabled = _locked or _report.weights.is_empty()
		var apply := _button(self, "Apply_" + slot, Rect2(x + 213, 571, 99, 39), "Apply",
				_template.bind(Fleet.APPLY, slot))
		apply.disabled = _locked or reason != ""
		apply.tooltip_text = reason.capitalize()
		x += 337


func _template(kind: String, slot: String) -> void:
	var action := "Replace" if _report.templates.has(slot) else "Store"
	var text := "%s template %s with current groups and doctrine?" % [action, slot.capitalize()]
	if kind == Fleet.APPLY:
		text = "Apply %s to all live ships? This replaces groups and doctrine." % slot.capitalize()
	proposed.emit(kind, {"fleet_id": _fleet, "slot": slot}, text)


func _metrics(group: Dictionary) -> void:
	var r := _report
	var colour := GOLD if r.delay else TEAL
	_rect(self, Rect2(721, 106, 525, 526), PANEL)
	_label(self, 745, 125, _fleet.capitalize() + "   /   Command", 24, TEXT)
	_label(self, 745, 174, "%d / %d" % [r.load, r.capacity], 32, colour)
	_label(self, 880, 189, "LOAD   /   CAPACITY", 14, DIM)
	_rect(self, Rect2(745, 230, 476, 6), LINE)
	_rect(self, Rect2(745, 230, 476 * minf(1, float(r.load) / r.capacity), 6), colour)
	_label(self, 745, 251, "Hull weight  %d      +      Group cost  %d" % [r.hull_load, r.group_cost], 16, TEXT)
	_label(self, 745, 282, "Base %d   +   Flagship %d   +   Captain %d   +   Commander %d" % [
			r.base, group.flagship_bonus, group.captain_bonus, group.commander_bonus], 15, DIM)
	_rect(self, Rect2(744, 326, 479, 94), NAVY)
	var status := "Within capacity" if not r.delay else "%.1f%% overload" % (100 * r.overload)
	_label(self, 758, 339, "%s    •    Planning interval  %d ticks" % [status, r.period], 17, colour)
	var hint := "Deployment limits stay separate from command load."
	if r.delay:
		hint = "Normal interval is %d ticks. Appoint officers or regroup." % Fleet.BASE_PERIOD
		if group.flagship_id == "":
			hint = "Designate a flagship to restore command bonuses."
	_label(self, 758, 377, hint, 15, DIM)
	_label(self, 745, 445, "Endurance", 21, TEXT)
	_label(self, 745, 490, "FUEL   /   CLEAR SPACE", 14, BLUE)
	_label(self, 995, 490, "SUPPLIES", 14, BLUE)
	_label(self, 745, 518, "%.2f LY" % r.range_ly if r.fuel_per_ly else "—", 25, TEXT)
	_label(self, 995, 518, "%.2f days" % r.days if r.supplies_per_day else "—", 25, TEXT)
	_label(self, 745, 567, "%d fuel   •   %d / LY" % [r.fuel, r.fuel_per_ly], 15, DIM)
	_label(self, 995, 567, "%d supplies   •   %d / day" % [r.supplies, r.supplies_per_day], 15, DIM)
