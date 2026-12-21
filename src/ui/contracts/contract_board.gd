extends "res://src/ui/campaign/voyage_overlay.gd"
## Two alternative opening jobs. Advance simulation time, never set progress.

signal closed

const Scenario := preload("res://src/sim/opening_run.gd")
const Scope := preload("res://src/ui/contracts/orchard_scope.gd")
const Chart := preload("res://src/ui/trade/route_chart.gdshader")
const Ship := preload("res://src/ui/campaign/kestrel.gd")
const INK := Color("0c1c2eee")

var _demo: Scenario
var _view := {}
var _selected := ""
var _declined := {}
var _confirm := false
var _message := ""


func _ready() -> void:
	_backdrop()
	_restart()


func _restart() -> void:
	_demo = Scenario.new()
	_confirm = false
	_declined.clear()
	_selected = ""
	_message = _demo.start()
	_render()


func _render(focus := "") -> void:
	if page != null:
		remove_child(page)
		page.queue_free()
	page = Control.new()
	page.name = "Page"
	page.size = size
	add_child(page)
	if _message == "":
		_view = _demo.view()
	var local := _message == "" and _view.has("stage")
	_text(32, 17, 290, "Pale Orchard" if local else "Contract board", 30)
	_text(325, 28, 400, "OUTER PATROL    /    PRACTICE" if local else "HEARTH    /    PRACTICE", 14, MINT)
	_button("Back", Rect2(1090, 19, 160, 40), "Back to map   Esc", closed.emit)
	_line(30, 78, 1220)
	_text(32, 676, 905, "Tab   Move focus       Enter   Select       Esc   Back" if _message == "" else _message, 15, DIM)
	_text(960, 676, 288, "VOYAGE CLOCK HELD", 13, MINT, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(30, 663, 1220)
	if _message != "":
		page.get_node("Back").grab_focus()
		return
	_text(672, 26, 380, "Wallet   %d CR       Fees earned   %d CR" % [_view.credits_cr, _view.fee_cr], 16)

	_text(950, 101, 294, "DAY 1     /     %02d:%02d" % [floori(_view.minute / 60.0), _view.minute % 60],
			15, MINT, HORIZONTAL_ALIGNMENT_RIGHT)
	if local:
		_orchard()
		return
	_text(34, 100, 880, "Choose a job. At Pale Orchard you can fight a raider and salvage its cargo.", 17, DIM)
	var terms: Dictionary = _view.contract
	if terms.is_empty():
		terms = _list()
		if focus == "":
			focus = "Accept" if not terms.is_empty() else "Restart"
	else:
		_status(terms)
		focus = "Action" if terms.state in Scenario.Service.ACTIVE else "Restart"
	_route(terms)
	page.get_node(focus).grab_focus()


func _list() -> Dictionary:
	var current := {}
	var index := 0
	for offer in _view.offers:
		if _declined.has(offer.id):
			continue
		if _selected == "":
			_selected = offer.id
		var delivery: bool = offer.template_id == Scenario.DELIVERY
		var y := 160 + index * 144
		var id := "Delivery" if delivery else "Escort"
		var name_text := "Deliver fuel" if delivery else "Escort the convoy"
		var button := _button(id, Rect2(32, y, 500, 126), "", _select.bind(offer.id, id))
		button.accessibility_name = name_text + ", %d CR" % offer.escrow_cr
		if _selected == offer.id:
			current = offer
			button.add_theme_stylebox_override("normal", _box(Rect2(), Color("153948"), MINT))
		_text(55, y + 14, 300, name_text, 23)
		_text(347, y + 16, 161, "%d CR" % offer.escrow_cr, 21, MINT, HORIZONTAL_ALIGNMENT_RIGHT)
		_text(55, y + 54, 435, "Free Systems Alliance" if delivery else "Meridian Consortium", 16, DIM)
		var units := "units of fuel" if delivery else "merchant ship"
		_text(55, y + 87, 438, "%d %s    /    %d hours" % [offer.quantity, units,
				floori(offer.deadline_min / 60.0)], 15, GOLD)
		index += 1
	_box(Rect2(32, 463, 500, 167), INK, EDGE)
	_ship()
	if current.is_empty():
		_text(34, 201, 460, "No offers left on this board", 20)
		_button("Restart", Rect2(34, 262, 270, 45), "Restart exercise", _restart, true)
	return current


func _ship() -> void:
	var ship := Ship.new()
	ship.position = Vector2(62, 498)
	ship.mouse_filter = MOUSE_FILTER_IGNORE
	page.add_child(ship)
	_text(145, 489, 333, "Kestrel    /    Patrol frigate", 18)
	_text(145, 521, 360, "%d fuel in tank     •     %d cargo fuel" % [_view.fuel, _view.cargo], 16, DIM)
	_line(55, 565, 454)
	_text(55, 582, 456, "5 LY    /    5 hours    /    15 fuel for passage", 16)


func _status(terms: Dictionary) -> void:
	var delivery: bool = terms.template_id == Scenario.DELIVERY
	_box(Rect2(32, 160, 500, 271), INK, EDGE)
	_text(55, 181, 440, "Deliver fuel" if delivery else "Escort the convoy", 25)
	var settled: bool = terms.state == "paid"
	var active: bool = terms.state in Scenario.Service.ACTIVE
	var status: String = "In transit" if active and _view.in_transit else terms.state.capitalize()
	_text(55, 230, 446, status, 19, MINT if active or settled else GOLD).name = "Status"
	_text(55, 276, 443, "%d / %d %s" % [terms.progress, terms.quantity,
			"fuel delivered" if delivery else "merchant escorted"], 17, DIM)
	_line(55, 324, 454)
	_text(55, 343, 440, "Fee paid" if settled else "Fee held in escrow", 15, DIM)
	_text(55, 370, 435, "%d CR" % (terms.paid_cr if settled else terms.escrow_cr), 24, MINT)
	_box(Rect2(32, 463, 500, 167), INK, EDGE)
	_ship()


func _route(terms: Dictionary) -> void:
	_box(Rect2(561, 160, 688, 470), INK, EDGE)
	var map := ColorRect.new()
	map.position = Vector2(586, 180)
	map.size = Vector2(638, 205)
	var shader := ShaderMaterial.new()
	shader.shader = Chart
	shader.set_shader_parameter("chart_aspect", map.size.x / map.size.y)
	map.material = shader
	page.add_child(map)
	var line := Line2D.new()
	line.default_color = MINT
	line.width = 2.0
	line.points = [Vector2(153, 74), Vector2(468, 122), Vector2(453, 111), Vector2(468, 122), Vector2(450, 130)]
	map.add_child(line)
	_text(631, 301, 150, "Hearth", 17)
	_text(1044, 338, 170, "Pale Orchard", 17)
	if terms.is_empty():
		_text(587, 399, 638, "Hearth to Pale Orchard", 22)
		_text(587, 441, 638, "Restart to see both offers again or return to the map.", 16, DIM)
		return
	var delivery: bool = terms.template_id == Scenario.DELIVERY
	var title: String
	var detail: String
	if terms.state == "open":
		title = "Pale Orchard needs %d fuel" % terms.quantity if delivery else "A merchant requests protection"
		detail = "Cargo costs %d CR. The market pays for goods separately." % _view.purchase_cr if delivery else "Depart on acceptance. Both ships must reach Pale Orchard."
		_button("Accept", Rect2(587, 546, 402, 52), "Accept delivery" if delivery else "Accept and depart", _accept, true)
		_button("Decline", Rect2(1002, 546, 221, 52), "Decline", _decline)
	elif terms.state in Scenario.Service.ACTIVE:
		title = "Abandon this contract?" if _confirm else ("En route to Pale Orchard" if _view.in_transit else "Ready to load")
		detail = "The sponsor gets the fee back. Esc cancels." if _confirm else (
				"Arrival must be verified before the fee is paid." if _view.in_transit else "Cargo costs %d CR from the practice wallet." % _view.purchase_cr)
		var action := "Confirm abandonment" if _confirm else ("Fly 2 h 30 min" if _view.in_transit else "Buy %d fuel and depart" % terms.quantity)
		_button("Action", Rect2(587, 546, 402, 52), action, _act, true)
		_button("Abandon", Rect2(1002, 546, 221, 52), "Keep job" if _confirm else "Abandon", _toggle)
	else:
		title = "Arrived at Pale Orchard" if terms.state == "paid" else terms.reason.capitalize()
		detail = "The fee is in your practice commission account." if terms.state == "paid" else "Unused escrow returned to the sponsor."
		_button("Restart", Rect2(587, 546, 402, 52), "New exercise", _restart, true)
	_text(587, 399, 638, title, 22)
	_text(587, 441, 638, detail, 16, DIM)
	_text(587, 483, 638, "Fee   %d CR     /     Due by hour %d" % [terms.fee_cr * terms.quantity,
			floori(terms.deadline_min / 60.0)], 16, GOLD)


func _select(id: String, focus: String) -> void:
	_selected = id
	_render(focus)


func _decline() -> void:
	_declined[_selected] = true
	_selected = ""
	_render()


func _accept() -> void:
	_message = _demo.accept(_selected)
	_render()


func _toggle() -> void:
	_confirm = not _confirm
	_render()


func _act() -> void:
	if _confirm:
		_message = _demo.abandon()
		_confirm = false
	elif _view.in_transit:
		_message = _demo.advance()
	else:
		_message = _demo.dispatch()
	_render()


func _input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		if _confirm and _view.has("stage"):
			_review_patrol()
		elif _confirm:
			_toggle()
		else:
			closed.emit()
		get_viewport().set_input_as_handled()


func _orchard() -> void:
	var stage: String = _view.stage
	var finished := stage == Scenario.END
	var fought := _view.has("hull")
	var scope := Scope.new()
	scope.position = Vector2(561, 160)
	scope.size = Vector2(688, 234)
	scope.disabled = _view.get("enemy") == "disabled"
	scope.cleared = finished or stage == Scenario.SELL
	page.add_child(scope)
	_text(32, 100, 825, "Hearth    /    Safe passage complete    /    Pale Orchard", 17, DIM)
	_text(577, 172, 300, "01    KESTREL", 14, MINT)
	_text(963, 352, 260, "PORT CLEARANCE" if scope.cleared else "02    THORN    /    RAIDER", 14, GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
	_box(Rect2(32, 160, 500, 470), INK, EDGE)
	_text(56, 180, 318, "Fuel delivery" if _view.contract.template_id == Scenario.DELIVERY else "Convoy escort", 24)
	_text(377, 185, 129, "Paid", 19, MINT, HORIZONTAL_ALIGNMENT_RIGHT).name = "Status"
	_line(56, 235, 450)
	_row(251, "Market earnings", "+%d CR" % _view.traded_cr)
	_row(290, "Salvage sold", "+%d CR" % _view.sale_cr)
	_row(329, "Commission account", "+%d CR" % _view.fee_cr)
	_line(56, 380, 450)
	_row(395, "Kestrel hull", "%d / %d HP" % [_view.hull, _view.max_hp] if fought else "Undamaged")
	_row(434, "Fuel   /   Supplies", "%d   /   %d" % [_view.fuel, _view.supplies])
	_row(473, "Electronics aboard", str(_view.recovered))
	_button("Restart", Rect2(56, 553, 450, 50), "New exercise", _restart).disabled = _confirm
	_box(Rect2(561, 405, 688, 225), INK, EDGE)
	var title := ""
	var detail := ""
	var action := ""
	match stage:
		Scenario.INTERCEPT:
			title = "Intercept Thorn?" if _confirm else "Raider beyond the safe lane"
			detail = "Delegate combat. Withdraw at 25% hull. Damage carries over." if _confirm else "Your fee is secure. Stay in port or engage the scout."
			action = "Confirm intercept" if _confirm else "Review intercept"
			_button("Action", Rect2(585, 553, 367, 50), action,
					_continue_run.bind(stage) if _confirm else _review_patrol, true)
			_button("Safe", Rect2(971, 553, 250, 50), "Cancel" if _confirm else "Stay in port",
					_review_patrol if _confirm else _continue_run.bind(Scenario.SAFE))
		Scenario.Field.SURVEY:
			title = "Thorn disabled    /    +%d ship XP" % _view.xp
			detail = "Scan the wreck before recovery. You have %d free cargo spaces." % _view.free
			action = "Survey wreck"
		Scenario.Field.TAKE:
			var lot: Dictionary = _view.contact.lots.cases
			title = "%d electronics found" % lot.quantity
			detail = "The sealed cases need %d of %d free spaces. One extraction only." % [lot.cargo, _view.free]
			action = "Recover cargo"
		Scenario.SELL:
			title = "Return to Pale Orchard"
			var quote: Dictionary = _view.quote
			if quote.error_code == "":
				detail = "Market bid   %d CR     /     Tariff   %d CR     /     Net   %d CR" % [
						quote.gross_cr, quote.tariff_cr, quote.total_cr]
				action = "Sell %d electronics for %d CR" % [_view.recovered, quote.total_cr]
			else:
				detail = quote.error_code.capitalize()
		Scenario.END:
			title = "Safe passage complete"
			if fought:
				title = "Patrol complete" if _view.has("sold") else "Kestrel " + _view.status
			detail = "Total earnings    +%d CR" % [_view.traded_cr + _view.fee_cr + _view.sale_cr]
			_button("Finish", Rect2(585, 553, 636, 50), "Return to voyage", closed.emit, true)
	_text(585, 423, 638, title, 24)
	_text(585, 470, 638, detail, 16, DIM)
	if _view.has("cost"):
		var units := "supply" if _view.cost.supplies == 1 else "supplies"
		action += "    /    %d min    /    %d %s" % [_view.cost.minutes, _view.cost.supplies, units]
	if stage != Scenario.INTERCEPT and not finished and action != "":
		_button("Action", Rect2(585, 553, 636, 50), action, _continue_run.bind(stage), true)
	page.get_node("Finish" if finished else ("Action" if action != "" else "Restart")).grab_focus()


func _row(y: int, label: String, value: String) -> void:
	_text(56, y, 278, label, 17, DIM)
	_text(330, y, 176, value, 17, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)


func _review_patrol() -> void:
	_confirm = not _confirm
	_render()


func _continue_run(action: String) -> void:
	_confirm = false
	_message = _demo.act(action, _view.revision, _view.get("quote", {}).get("revision", -1))
	_render()
