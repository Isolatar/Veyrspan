extends Control
## Practice screen. The ticket is a draft until the player confirms it.

const Route := preload("res://src/sim/trade_route.gd")
const Market := Route.Market
const Icon := preload("res://src/ui/trade/commodity_icon.gd")
const Chart := preload("res://src/ui/trade/route_chart.gdshader")
const MENU := "res://src/ui/main_menu/main_menu.tscn"
const ACTOR := "player"
const TEXT := Color("e2edf6")
const MUTED := Color("a2b8cc")
const GOOD := Color("71e3c5")
const ALERT := Color("ffc482")
const BLUE := Color("90cafa")
const BASE := Color("0b1521")
const RAISED := Color("162637")
const EDGE := Color("30465b")
const ACTIVE := Color("204257")
const ERRORS := {
	"invalid_quantity": "Enter a positive whole quantity.", "insufficient_stock": "Not enough unreserved stock.",
	"insufficient_cargo": "Not enough of this item aboard.", "cargo_full": "Not enough free cargo space.",
	"insufficient_funds": "Not enough credits.", "restricted": "Trade restricted at this port.",
	"insufficient_fuel": "Refill the tank before departure.", "insufficient_supplies": "Not enough ship supplies.",
	"market_funds": "The market cannot afford this order.", "tank_full": "Fuel tank full",
	"stale_market": "Market changed. Review the new quote.", "stale_revision": "Order expired. Review the new quote.",
}

var route := Route.new()
var state: Dictionary
var selected := "base:electronics"
var side := Market.BUY
var quantity: LineEdit
var _chart: ShaderMaterial
var _rows := {}
var _labels := {}
var _buttons := {}
var _dialog := ConfirmationDialog.new()
var _pending := {}
var _quote := {}
var _serial := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(1280, 720)
	grow_horizontal = GROW_DIRECTION_BOTH
	grow_vertical = GROW_DIRECTION_BOTH
	var error := route.start()
	_button(self, "Leave", "Menu   Esc", Rect2(1132, 16, 124, 40), _leave)
	_dialog.confirmed.connect(_commit)
	_dialog.canceled.connect(func() -> void: _pending.clear())
	add_child(_dialog)
	if error != "":
		_text(self, "Error", "Cannot open the market. " + error.capitalize(), 70, 80, 900, 20, ALERT)
		return
	state = route.view(ACTOR)
	_header()
	_navigation(_panel("Route", 24, 272))
	_market(_panel("Local", 310, 588))
	_ticket(_panel("Ticket", 912, 344))
	_text(self, "Status", "Practice run   /   Buy 10 electronics at Hearth, fly to Pale Orchard and sell your cargo.",
			26, 664, 1000, 16, BLUE)
	_text(self, "Mode", "NO COMBAT", 1100, 664, 152, 13, GOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	_refresh()
	_rows[selected].grab_focus()


func _style(fill: Color, border: Color, width := 1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(5)
	return box


func _panel(id: String, x: int, width: int) -> Panel:
	var panel := Panel.new()
	panel.name = id
	panel.position = Vector2(x, 80)
	panel.custom_minimum_size = Vector2(width, 568)
	panel.add_theme_stylebox_override("panel", _style(Color("122131"), EDGE))
	add_child(panel)
	return panel


func _text(parent: Node, id: String, value: String, x: int, y: int, width: int, px := 15,
		color := TEXT, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.name = id
	label.text = value
	label.position = Vector2(x, y)
	label.size = Vector2(width, 28)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = alignment
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	_labels[id] = label
	return label


func _button(parent: Node, id: String, caption: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = caption
	button.position = rect.position
	button.size = rect.size
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("normal", _style(RAISED, EDGE))
	button.add_theme_stylebox_override("hover", _style(ACTIVE, BLUE))
	button.add_theme_stylebox_override("pressed", _style(Color("25576a"), GOOD))
	button.add_theme_stylebox_override("disabled", _style(BASE, EDGE))
	button.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, BLUE, 2))
	button.pressed.connect(action)
	parent.add_child(button)
	_buttons[id] = button
	return button


func _line(parent: Control, y: int) -> void:
	var line := ColorRect.new()
	line.position = Vector2(18, y)
	line.size = Vector2(parent.custom_minimum_size.x - 36, 1)
	line.color = EDGE
	parent.add_child(line)


func _header() -> void:
	var logo := TextureRect.new()
	logo.texture = preload("res://src/ui/main_menu/mark.svg")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.position = Vector2(24, 15)
	logo.size = Vector2(42, 42)
	add_child(logo)
	_text(self, "Title", "Trade route", 82, 20, 220, 26)
	_text(self, "Time", "", 310, 21, 300, 17, MUTED)
	_text(self, "Cargo", "", 618, 21, 242, 17)
	_text(self, "Wallet", "", 872, 21, 226, 20, GOOD, HORIZONTAL_ALIGNMENT_RIGHT)


func _navigation(panel: Panel) -> void:
	_text(panel, "NavTitle", "SAFE PASSAGE", 18, 12, 214, 14, BLUE)
	var map := ColorRect.new()
	map.position = Vector2(16, 54)
	map.size = Vector2(240, 156)
	_chart = ShaderMaterial.new()
	_chart.shader = Chart
	map.material = _chart
	panel.add_child(map)
	var trail := Line2D.new()
	trail.default_color = GOOD
	trail.width = 1.6
	trail.points = PackedVector2Array([Vector2(79, 63), Vector2(168, 91), Vector2(158, 81),
			Vector2(168, 91), Vector2(154, 94)])
	map.add_child(trail)
	_text(map, "From", "", 4, 83, 126, 14)
	_text(map, "To", "", 111, 119, 123, 14, TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(panel, "Duration", "", 18, 222, 238, 16)
	_text(panel, "Burn", "", 18, 250, 238, 15, MUTED)
	_button(panel, "Fly", "", Rect2(16, 295, 240, 46), _review.bind(Route.FLY))
	_line(panel, 363)
	_text(panel, "Fleet", "KESTREL   /   STORES", 18, 380, 236, 14, BLUE)
	_text(panel, "Tank", "", 18, 414, 238, 16)
	_text(panel, "Supplies", "", 18, 445, 238, 16)
	_button(panel, "Refuel", "", Rect2(16, 506, 240, 42), _review.bind(Route.REFUEL))


func _market(panel: Panel) -> void:
	_text(panel, "Port", "", 18, 14, 306, 22)
	_text(panel, "Live", "", 318, 14, 250, 14, GOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(panel, "Goods", "Commodity", 22, 61, 173, 14, MUTED)
	var columns := ["Free", "Held", "Buy", "Sell", "Aboard"]
	for i in columns.size():
		_text(panel, "Header" + columns[i], columns[i], 208 + i*74, 61, 65, 14, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	for key: String in Route.STOCK:
		var id := key.get_slice(":", 1)
		var row := _button(panel, id, "", Rect2(10, 99 + 50*_rows.size(), 568, 46), _select.bind(key))
		_rows[key] = row
		var icon := Icon.new(key)
		icon.position = Vector2(12, 11)
		row.add_child(icon)
		_text(row, id + "Name", state.market.offers[key].name, 46, 9, 158, 15)
		for i in columns.size():
			_text(row, id + columns[i], "", 198 + i*74, 9, 65, 15, [TEXT,MUTED,BLUE,GOOD,TEXT][i],
					HORIZONTAL_ALIGNMENT_RIGHT)
	_text(panel, "Legend", "Free stock excludes held reserves. Prices in CR for the next unit.", 18, 502, 556, 14, MUTED)
	_text(panel, "Terms", "", 18, 528, 556, 14, MUTED)


func _ticket(panel: Panel) -> void:
	_text(panel, "Item", "", 18, 14, 308, 22)
	_button(panel, "Buy", "Buy", Rect2(18, 61, 150, 38), _side.bind(Market.BUY))
	_button(panel, "Sell", "Sell", Rect2(176, 61, 150, 38), _side.bind(Market.SELL))
	_text(panel, "Qty", "Quantity", 18, 121, 100, 16)
	_button(panel, "Less", "−", Rect2(133, 116, 40, 38), _step.bind(-1))
	_button(panel, "More", "+", Rect2(286, 116, 40, 38), _step.bind(1))
	quantity = LineEdit.new()
	quantity.name = "Quantity"
	quantity.position = Vector2(180, 116)
	quantity.size = Vector2(99, 38)
	quantity.text = "10"
	quantity.select_all_on_focus = true
	quantity.alignment = HORIZONTAL_ALIGNMENT_CENTER
	quantity.text_changed.connect(func(_value: String) -> void: _preview())
	quantity.text_submitted.connect(func(_value: String) -> void: _review(side))
	panel.add_child(quantity)
	for pair in [["Subtotal", 175], ["Tariff", 203], ["Total", 240], ["Balance after", 284],
			["Aboard after", 312], ["Stock after", 340]]:
		var id: String = pair[0].replace(" ", "")
		var big: bool = id == "Total"
		_text(panel, id + "Label", pair[0], 18, pair[1], 142, 18 if big else 15, TEXT if big else MUTED)
		_text(panel, id, "", 162, pair[1], 164, 21 if big else 16, GOOD if big else TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(panel, 237)
	_line(panel, 382)
	_text(panel, "Report", "", 18, 392, 310, 14, BLUE)
	_text(panel, "Estimate", "", 18, 421, 310, 15)
	var margin := _text(panel, "Margin", "", 18, 450, 310, 16, GOOD)
	margin.mouse_filter = MOUSE_FILTER_PASS
	margin.tooltip_text = "Last reported resale value less this purchase, replacement fuel and fractional supply upkeep.\nThe sale price can change before docking."
	var review := _button(panel, "Review", "", Rect2(18, 500, 308, 48), func() -> void: _review(side))
	review.add_theme_stylebox_override("normal", _style(Color("186055"), Color("3d9988")))


@warning_ignore("integer_division")
func _clock(minute: int) -> String:
	return "D%d  %02d:%02d" % [1 + minute / 1440, minute / 60 % 24, minute % 60]


func _cr(value: int) -> String:
	return "%d CR" % value


func _error(code: String) -> String:
	return ERRORS.get(code, code.capitalize())


func _toggle(button: Button, active: bool) -> void:
	button.add_theme_stylebox_override("normal", _style(ACTIVE, GOOD) if active else _style(RAISED, EDGE))


func _refresh() -> void:
	state = route.view(ACTOR)
	_labels.Time.text = "01 JAN 2180     /     " + _clock(state.minute) if state.minute < 1440 else _clock(state.minute)
	_labels.Cargo.text = "Cargo   %d / %d free" % [state.free, state.capacity]
	_labels.Wallet.text = "Wallet    " + _cr(state.credits_cr)
	if state.revision > 0:
		_labels.Mode.text = "Cash   %+d CR" % state.change_cr
		_labels.Mode.add_theme_color_override("font_color", GOOD if state.change_cr >= 0 else ALERT)
	_labels.Port.text = state.port + " market"
	_labels.Live.text = "LOCAL   /   " + _clock(state.minute)
	_labels.From.text = state.port
	_labels.To.text = state.destination
	_chart.set_shader_parameter("outbound", state.site_id == "hearth_port")
	_labels.Duration.text = "%d LY    /    %d min    /    Safe" % [state.distance_ly, state.minutes]
	_labels.Burn.text = "%d fuel   /   %d supplies due" % [state.fuel_cost, state.supply_cost]
	_buttons.Fly.text = "Fly to " + state.destination
	_buttons.Fly.disabled = state.fly_error != ""
	_buttons.Fly.tooltip_text = _error(state.fly_error)
	if _buttons.Fly.disabled:
		_labels.Burn.text = _error(state.fly_error)
	_labels.Tank.text = "Fuel tank       %d / %d" % [state.fuel, Route.Logistics.FUEL_CAPACITY]
	_labels.Supplies.text = "Supplies       %d in hold" % state.supplies
	_buttons.Refuel.disabled = state.refill_error != ""
	_buttons.Refuel.text = _error(state.refill_error) if _buttons.Refuel.disabled else "Refill %d fuel   /   %s" % [
			state.refill_units, _cr(state.refill_cr)]
	_labels.Terms.text = "Legal trade   /   %d%% tariff included   /   Purchases go to cargo." % [
			state.market.tariff_bps / 100.0]
	for key: String in _rows:
		var id := key.get_slice(":", 1)
		var row: Dictionary = state.market.offers[key]
		_labels[id + "Free"].text = str(row.available)
		_labels[id + "Held"].text = str(row.reserved)
		_labels[id + "Buy"].text = str(row.get("ask_cr", "—"))
		_labels[id + "Sell"].text = str(row.get("bid_cr", "—"))
		_labels[id + "Aboard"].text = str(state.cargo.get(key, 0))
		_rows[key].tooltip_text = "%s  /  %s" % [row.name, "Legal" if row.legal else "Restricted"]
	_preview()


func _select(key: String) -> void:
	selected = key
	_side(Market.SELL if state.cargo.get(key, 0) > 0 else Market.BUY)


func _side(value: String) -> void:
	side = value
	quantity.text = str(state.cargo.get(selected, 0)) if side == Market.SELL else "1"
	_preview()


func _units() -> int:
	var raw := quantity.text
	if raw.length() > 5 or not raw.is_valid_int() or raw.begins_with("+"):
		return 0
	return raw.to_int()


func _step(delta: int) -> void:
	quantity.text = str(maxi(1, _units() + delta))
	_preview()


func _preview() -> void:
	var buying := side == Market.BUY
	for key in _rows:
		_toggle(_rows[key], key == selected)
	_toggle(_buttons.Buy, buying)
	_toggle(_buttons.Sell, not buying)
	_labels.Item.text = state.market.offers[selected].name
	_buttons.Review.text = "Review purchase" if buying else "Review sale"
	_quote = route.preview(ACTOR, side, selected, _units())
	_buttons.Review.disabled = _quote.error_code != ""
	_labels.Report.text = ""
	_labels.Estimate.text = ""
	_labels.Margin.text = ""
	if _buttons.Review.disabled:
		for id in ["Subtotal", "Tariff", "Total", "Balanceafter", "Aboardafter", "Stockafter"]:
			_labels[id].text = "—"
		_labels.Estimate.text = _error(_quote.error_code)
		_labels.Estimate.modulate = ALERT
		return
	_labels.Estimate.modulate = Color.WHITE
	_labels.Subtotal.text = _cr(_quote.gross_cr)
	_labels.Tariff.text = _cr(_quote.tariff_cr)
	_labels.Total.text = ("− " if buying else "+ ") + _cr(_quote.total_cr)
	_labels.Balanceafter.text = _cr(_quote.credits_after_cr)
	var free: int = state.free + (-1 if buying else 1) * _quote.quantity
	_labels.Aboardafter.text = "%d   /   %d free" % [_quote.cargo_after, free]
	_labels.Stockafter.text = "%d available" % _quote.available_after
	if buying:
		_labels.Report.text = "%s   /   %s  %s" % [state.destination, state.source, _clock(state.report_min)]
		if not _quote.has("margin_cr"):
			_labels.Estimate.text = "Travel cost unavailable from report."
			return
		_labels.Estimate.text = "Est. sale %d  −  travel %d CR" % [_quote.sale_cr, _quote.travel_cr]
		_labels.Margin.text = "Estimated margin    %+d CR" % _quote.margin_cr
		_labels.Margin.add_theme_color_override("font_color", GOOD if _quote.margin_cr >= 0 else ALERT)
	else:
		_labels.Report.text = "LOCAL SALE   /   " + _clock(state.minute)
		_labels.Estimate.text = "Proceeds include the tariff deduction."


func _leave() -> void:
	if state.is_empty():
		get_tree().change_scene_to_file(MENU)
		return
	_review("leave")


func _review(kind: String) -> void:
	if _dialog.visible:
		return
	var payload := {"market_revision": state.market.revision}
	var title: String
	var message: String
	match kind:
		"leave":
			title = "End practice"
			message = "Return to the menu? This run will reset. Your voyage stays unchanged."
		Route.FLY:
			if state.fly_error != "":
				return
			payload.destination_id = state.destination_id
			title = "Fly to " + state.destination
			message = "Safe passage takes %d minutes. Fuel used: %d. Whole supplies due: %d.\n" % [
					state.minutes, state.fuel_cost, state.supply_cost]
			message += "Supply upkeep carries over between flights. Cargo stays aboard until sold."
		Route.REFUEL:
			if state.refill_error != "":
				return
			title = "Refill tank"
			message = "Buy %d fuel for %s? Balance after refill: %s." % [state.refill_units,
					_cr(state.refill_cr), _cr(state.credits_cr - state.refill_cr)]
		_:
			# A LineEdit can submit before its deferred change signal. Re-read the draft.
			_preview()
			if _quote.error_code != "":
				return
			payload.merge({"market_id": state.market.market_id, "commodity_id": selected, "quantity": _quote.quantity})
			title = "Buy" if side == Market.BUY else "Sell"
			message = "%s %d × %s at %s for %s?\nTariff included: %s. Balance after trade: %s." % [
					title, _quote.quantity, _labels.Item.text, state.port, _cr(_quote.total_cr),
					_cr(_quote.tariff_cr), _cr(_quote.credits_after_cr)]
	_serial += 1
	_pending = {"type": kind, "expected_revision": state.revision, "actor_id": ACTOR,
			"id": "practice_%d" % _serial, "payload": payload}
	_dialog.title = title
	_dialog.dialog_text = message
	_dialog.ok_button_text = title
	_dialog.popup_centered()


func _commit() -> void:
	if _pending.is_empty():
		return
	var request := _pending
	_pending = {}
	if request.type == "leave":
		get_tree().change_scene_to_file(MENU)
		return
	var receipt := route.submit(ACTOR, request)
	_refresh()
	if not receipt.accepted:
		_labels.Status.text = _error(receipt.error_code)
		return
	var result: Dictionary = receipt.events[0].payload
	match request.type:
		Route.FLY:
			_select(selected)
			_labels.Status.text = "Docked at %s. Select cargo to review a sale." % state.port
		Route.REFUEL:
			_labels.Status.text = "Refilled %d fuel for %s." % [result.fuel, _cr(result.total_cr)]
		_:
			var verb := "Bought" if request.type == Market.BUY else "Sold"
			_labels.Status.text = "%s %d × %s for %s at %s." % [verb, result.quantity, _labels.Item.text,
					_cr(result.total_cr), state.port]
			if request.type == Market.BUY:
				_labels.Status.text += " Fly to %s to sell." % state.destination
			_side(Market.BUY)


func _unhandled_key_input(event: InputEvent) -> void:
	if _dialog.visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel"):
		_leave()
		get_viewport().set_input_as_handled()
