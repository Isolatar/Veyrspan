extends "res://src/ui/campaign/voyage_overlay.gd"

signal closed

const Demo := preload("res://src/sim/boarding_exercise.gd")
const Hull := preload("res://src/ui/battle/boarding_hull.gd")
const INK := Color("0b1c2ff5")
const OWNERS := {"raiders": "Raiders", "consortium": "Meridian Consortium", "player": "You"}
const PARTY := Demo.World.Boarding.PARTY
const RESET := "reset"
const COMMIT := "commit"

var _demo: Demo
var _view := {}
var _selected := ""
var _teams := 2
var _confirm := ""
var _error := ""


func _ready() -> void:
	_backdrop()
	_restart()


func _restart() -> void:
	_demo = Demo.new()
	_error = _demo.start()
	_confirm = ""
	if _error == "":
		_view = _demo.view()
		_selected = _view.targets.keys().front()
		_teams = 2
	_render()


func _render(focus := "") -> void:
	if page != null:
		remove_child(page)
		page.queue_free()
	page = Control.new()
	page.name = "Page"
	page.size = size
	add_child(page)
	_text(32, 17, 260, "Boarding drill", 30)
	_text(286, 28, 465, "CINDER    /    AFTER ACTION", 14, MINT)
	_button("Restart", Rect2(910, 19, 160, 40), "Restart drill", _review.bind(RESET)).disabled = _confirm != ""
	_button("Back", Rect2(1090, 19, 160, 40), "Back to map   Esc", _back)
	_line(30, 78, 1220)
	_line(30, 663, 1220)
	_text(32, 676, 918, "Tab   Move focus       Enter   Select       Esc   Back", 15, DIM)
	_text(954, 676, 294, "VOYAGE CLOCK HELD", 13, MINT, HORIZONTAL_ALIGNMENT_RIGHT)
	if _error != "":
		_text(32, 122, 850, _error.capitalize(), 22, GOLD)
		page.get_node("Back").grab_focus()
		return
	_text(32, 103, 1190, "You won at Cinder. Both ships flew for the raiders. Each can be boarded once.", 17, DIM)
	_cards()
	_box(Rect2(485, 155, 763, 482), INK, EDGE)
	var target: Dictionary = _view.targets[_selected]
	var anchor := ""
	if _confirm == RESET:
		_text(516, 197, 676, "Restart the boarding drill?", 25)
		_text(516, 257, 676, "This resets both targets, your teams and practice standing.", 17, DIM)
		anchor = _confirm_buttons("Restart")
	elif not target.decision.is_empty():
		anchor = _outcome(target)
	else:
		anchor = _plan(target)
	page.get_node(focus if focus != "" else anchor).grab_focus()


func _cards() -> void:
	var y := 155
	for id: String in _view.targets:
		var target: Dictionary = _view.targets[id]
		var status: String = target.status.capitalize()
		if not target.decision.is_empty():
			status = "Captured" if target.decision.captured else "Repelled"
		var card := _button(id, Rect2(32, y, 430, 146), "", _pick.bind(id))
		card.disabled = _confirm != ""
		card.accessibility_name = "%s, %s, %s" % [target.name, target.model, status]
		if id == _selected:
			card.add_theme_stylebox_override("normal", _box(Rect2(), Color("163948"), MINT))
		var hull := Hull.new()
		hull.size = Vector2(160, 128)
		hull.position = Vector2(38, y + 9)
		hull.mouse_filter = MOUSE_FILTER_IGNORE
		hull.scout = target.status == "surrendered"
		page.add_child(hull)
		_text(207, y + 18, 246, target.name + "   /   " + target.model, 20)
		_text(207, y + 58, 235, status, 17, MINT if status == "Captured" else GOLD)
		_text(207, y + 98, 228, "%d / %d hull" % [target.hull, target.initial_hull], 15, DIM)
		y += 162
	_box(Rect2(32, 479, 430, 158), INK, EDGE)
	_text(54, 493, 380, _view.source + "    /    Boarding capacity", 17)
	for i in Demo.CAPACITY:
		var x := 55 + 32 * i + 5 * floori(i / float(PARTY))
		_line(x, 544, 25, MINT if i < _view.available else EDGE, 13)
	_text(54, 579, 392, "%d boarders ready     /     Supplies   %d" % [_view.available, _view.supplies], 17, MINT)


func _plan(target: Dictionary) -> String:
	var plan := _demo.preview(_view, _selected, _teams)
	var active: bool = plan.error_code == ""
	var confirming := _confirm == COMMIT
	var owner: String = OWNERS[target.prior_owner]
	_text(516, 177, 682, ("Confirm boarding of " if confirming else "Board ") + target.name, 26).name = "Heading"
	_text(516, 225, 690, "Legal owner    /    " + owner, 17)
	_text(516, 260, 705, "Disputed title. The raiders surrendered a ship they do not own." if target.disputed else
			"The raiders own and operate this ship.", 16, GOLD if target.disputed else DIM)
	_line(516, 305, 696)
	_text(516, 324, 696, "Selected boarding party" if confirming else "Choose a boarding party", 18)
	for count in range(1, 4):
		var people := count * PARTY
		var button := _button("Team%d" % count, Rect2(516 + (count - 1) * 235, 365, 222, 46),
				"%d boarders" % people, _choose.bind(count))
		button.disabled = confirming or people > _view.available or count > _view.supplies
		if _teams == count:
			var state := "disabled" if confirming else "normal"
			button.add_theme_stylebox_override(state, _box(Rect2(), Color("185057"), MINT))
	var estimate := "No boarding teams available."
	if active:
		estimate = "%s risk    /    %d boarders    /    %d %s" % [plan.risk, plan.boarders,
				plan.supplies, "supply" if plan.supplies == 1 else "supplies"]
	_text(516, 429, 695, estimate, 17, GOLD).name = "Risk"
	_text(516, 468, 705, "Committed teams and supplies are unavailable for the rest of the drill.", 16, DIM)
	_text(516, 504, 705, "On capture    /    %s relations %d    •    Notoriety +%d" % [owner,
			target.cost.relations, target.cost.notoriety], 16)
	if confirming:
		return _confirm_buttons("Send boarding party")
	_button("Review", Rect2(516, 558, 362, 51), "Review boarding", _review.bind(COMMIT), true).disabled = not active
	return "Review" if active else "Restart"


func _confirm_buttons(title: String) -> String:
	_button("Confirm", Rect2(516, 558, 362, 51), title, _commit, true)
	_button("Cancel", Rect2(896, 558, 190, 51), "Cancel", _back)
	return "Confirm"


func _outcome(target: Dictionary) -> String:
	var result: Dictionary = target.decision
	var success: bool = result.captured
	_text(516, 180, 700, target.name + (" captured" if success else " repelled your party"), 26,
			MINT if success else GOLD).name = "Heading"
	_text(516, 231, 700, "%d boarders    /    Resistance %d    /    Supplies spent %d" % [result.boarders,
			result.resistance, result.supplies], 17)
	_line(516, 291, 690)
	var owner: String = OWNERS[target.prior_owner]
	_text(516, 316, 693, "Legal owner    /    " + OWNERS[target.owner], 18)
	if success:
		var scores: Dictionary = _view.standing[target.prior_owner]
		_text(516, 362, 695, "Patrol fleet   •   %d HP   •   %s" % [target.hull,
				"Repairs and crew required" if target.hull == 0 else "Crew required"], 17, DIM)
		_text(516, 409, 695, "Equipment stays on the ship. No blueprints gained.", 17, DIM)
		_text(516, 470, 695, "%s relations %d    /    Notoriety +%d" % [owner, scores.relations, scores.notoriety], 17, GOLD)
	else:
		_text(516, 362, 695, "The ship remains with its original fleet. Standing is unchanged.", 17, DIM)
		_text(516, 409, 695, "This attempt used the only boarding window for " + target.name + ".", 17, DIM)
	for id in _view.targets:
		if _view.targets[id].decision.is_empty() and _view.available >= PARTY:
			_button("Next", Rect2(516, 558, 362, 51), "Inspect " + _view.targets[id].name, _pick.bind(id), true)
			return "Next"
	_button("Finish", Rect2(516, 558, 362, 51), "Return to map", closed.emit, true)
	return "Finish"


func _pick(id: String) -> void:
	_selected = id
	_teams = 1 if _view.targets[id].status == "surrendered" or _view.available < 8 else 2
	_render()


func _choose(count: int) -> void:
	_teams = count
	_render("Team%d" % count)


func _review(kind: String) -> void:
	_confirm = kind
	_render()


func _commit() -> void:
	if _confirm == RESET:
		_restart()
		return
	_error = _demo.board(_view, _selected, _teams)
	_view = _demo.view()
	_confirm = ""
	_render()


func _back() -> void:
	if _confirm == "":
		closed.emit()
	else:
		_confirm = ""
		_render()


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()
