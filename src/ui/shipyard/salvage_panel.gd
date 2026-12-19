extends "res://src/ui/shipyard/yard_widgets.gd"
## Local draft only. Confirmation sends IDs back through the command boundary.

signal choose(wreck: String, fleet: String)
signal review(kind: String, payload: Dictionary, text: String)

const Salvage := preload("res://src/core/salvage.gd")
const Portrait := preload("res://src/ui/shipyard/hull_portrait.gd")
const REASONS := {"cargo_full": "Over capacity. Deselect cargo.", "fleet_full": "Fleet has no free berth.",
		"participant_reserved": "Fleet is in an encounter.", "empty_selection": "Choose at least one lot.",
		"insufficient_funds": "Insufficient credits.", "insufficient_supplies": "Insufficient fleet supplies."}

var _key: String
var _fleet: String
var _wreck: Dictionary
var _capacity: int
var _preview: Callable
var _picked: Array = []
var _buttons := {}
var _cargo: Label
var _bar: ColorRect
var _take: Button
var _hint: Label


func build(view: Dictionary, key: String, fleet: String, preview: Callable) -> void:
	_key = key
	_fleet = fleet
	_preview = preview
	var ledger: Dictionary = view.salvage
	var group: Dictionary = view.fleets[fleet]
	_capacity = group.salvage_capacity
	_label(self, 35, 158, "Surveyed wrecks", 21, TEXT)
	for other in ["aurora", "meridian"]:
		var x := 413 if other == "aurora" else 559
		_button(self, other.capitalize(), Rect2(x, 152, 138, 37), other.capitalize(),
				choose.emit.bind(key, other), other == fleet)
	_label(self, 35, 197, "%d available   •   %d claimed   •   %d expired" % [
			ledger.wrecks.size(), ledger.claimed, ledger.expired], 14, DIM)
	var free: int = group.capacity - group.ships.size()
	_label(self, 414, 197, "%d supplies    •    %d free %s" % [
			group.command.supplies, free, "berth" if free == 1 else "berths"], 14, BLUE)
	_stock(ledger.equipment, view.service.components)
	_rect(self, Rect2(721, 105, 525, 526), PANEL)
	if key == "":
		_summary(ledger.closed)
		return
	_wreck = ledger.wrecks[key]
	var keys: Array = ledger.wrecks.keys()
	var index := keys.find(key)
	_button(self, "Previous", Rect2(34, 232, 47, 40), "‹",
			choose.emit.bind(keys[posmod(index - 1, keys.size())], fleet)).disabled = keys.size() < 2
	_button(self, "Next", Rect2(650, 232, 47, 40), "›",
			choose.emit.bind(keys[(index + 1) % keys.size()], fleet)).disabled = keys.size() < 2
	_label(self, 99, 238, "%d / %d     %s   /   %s" % [
			index + 1, keys.size(), _wreck.ship_id.capitalize(), _wreck.model], 18, TEXT)
	_label(self, 477, 241, "%d min left" % (_wreck.expires_min - ledger.minute), 15, GOLD)
	_hull()
	_parts()


func _summary(closed: Array) -> void:
	_label(self, 35, 242, "No wrecks available", 21, TEXT)
	if closed.is_empty():
		_label(self, 35, 292, "Start a new exercise to inspect Haven’s two surveyed wrecks.", 16, DIM)
	var y := 289
	for entry in closed.slice(-4):
		var outcome := "Expired"
		if entry.claim == Salvage.RECOVER:
			outcome = "Hull recovered"
		elif entry.claim == Salvage.STRIP:
			outcome = "Dismantled"
		_rect(self, Rect2(34, y, 663, 43), PANEL)
		_label(self, 50, y + 10, entry.ship_id.capitalize(), 16, TEXT)
		_label(self, 219, y + 10, entry.model, 16, DIM)
		_label(self, 503, y + 10, outcome, 16, TEAL if entry.claim != "" else GOLD)
		y += 50
	_label(self, 745, 136, "After salvage", 23, TEXT)
	_label(self, 745, 200, "Repairs", 18, TEAL)
	_label(self, 745, 235, "Repair a towed hull up to its current limit.", 16, DIM)
	_label(self, 745, 265, "Use ship components to restore that limit.", 16, DIM)
	_label(self, 745, 338, "Crew & officers", 18, TEAL)
	_label(self, 745, 373, "Recruit a crew before putting a hull into service.", 16, DIM)
	_label(self, 745, 446, "Equipment at Haven", 18, TEAL)
	_label(self, 745, 481, "Recovered equipment stays in storage.", 16, DIM)
	_label(self, 745, 511, "This exercise has no outfitting service.", 16, DIM)


func _stock(equipment: Dictionary, components: int) -> void:
	_label(self, 35, 509, "HAVEN   /   YARD STOCK", 14, TEAL)
	_rect(self, Rect2(34, 540, 663, 91), PANEL)
	var labels := ["Components", "Drives", "Reactors", "Shields"]
	var counts := [components, equipment.get("base:drive_standard", 0),
			equipment.get("base:reactor_standard", 0), equipment.get("base:shield_directional", 0)]
	for i in labels.size():
		var x := 53 + i * 165
		_label(self, x, 554, labels[i], 15, DIM)
		_label(self, x, 583, str(counts[i]), 21, TEXT)


func _payload() -> Dictionary:
	return {"wreck_id": _key, "fleet_id": _fleet}


func _hull() -> void:
	var plan: Dictionary = _preview.call(Salvage.RECOVER, _payload())
	_rect(self, Rect2(34, 286, 663, 206), PANEL)
	var art := Portrait.new()
	art.model = _wreck.hull_class
	art.position = Vector2(34, 286)
	art.size = Vector2(302, 217)
	art.scale = Vector2(0.94, 0.94)
	art.modulate = Color("ffcc9b")
	art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(art)
	_label(self, 337, 302, "DISABLED   /   0 HP", 14, GOLD)
	_label(self, 337, 332, "Recover original hull", 20, TEXT)
	var error: String = plan.error_code
	if error == "":
		_label(self, 337, 369, "%d HP   •   Structural fatigue" % plan.hull, 15, DIM)
	else:
		_label(self, 337, 369, REASONS.get(error, error.capitalize()), 15, GOLD)
	if plan.has("price_cr"):
		_label(self, 337, 398, "%d CR   •   %d supplies" % [plan.price_cr, plan.supplies], 15, BLUE)
	_button(self, "Tow", Rect2(337, 436, 339, 40), "Tow to " + _fleet.capitalize(),
			_tow.bind(plan)).disabled = error != ""


func _tow(plan: Dictionary) -> void:
	var text := "Tow %s to %s with its installed equipment?\n" % [_wreck.ship_id.capitalize(), _fleet.capitalize()]
	text += "%d CR and %d supplies. Returns at %d HP with structural fatigue.\n" % [
			plan.price_cr, plan.supplies, plan.hull]
	text += "This consumes the wreck. No loose parts will be recovered."
	review.emit(Salvage.RECOVER, _payload(), text)


func _parts() -> void:
	_label(self, 745, 122, "Recover parts", 23, TEXT)
	_label(self, 745, 163, "Choose a priority or select individual lots.", 15, DIM)
	_button(self, "Value", Rect2(744, 200, 163, 37), "Auto · value", _auto.bind(false))
	_button(self, "Materials", Rect2(915, 200, 193, 37), "Auto · components", _auto.bind(true))
	_button(self, "Clear", Rect2(1116, 200, 106, 37), "Clear", _clear)
	var y := 252
	for slot in _wreck.lots:
		var lot: Dictionary = _wreck.lots[slot]
		var button := _button(self, slot, Rect2(744, y, 478, 40), "", _toggle.bind(slot))
		_buttons[slot] = button
		var tick := _label(button, 11, 8, "", 16, TEAL)
		tick.name = "Tick"
		_label(button, 40, 9, "%s × %d" % [lot.name, lot.quantity], 15, TEXT)
		_label(button, 258, 10, "%d cargo" % lot.cargo, 14, DIM)
		_label(button, 377, 10, "%d CR" % lot.value_cr, 14, GOLD)
		y += 47
	_cargo = _label(self, 745, 451, "", 16, TEXT)
	_rect(self, Rect2(745, 488, 476, 6), LINE)
	_bar = _rect(self, Rect2(745, 488, 0, 6), TEAL)
	_hint = _label(self, 745, 510, "", 15, DIM)
	_take = _button(self, "Take", Rect2(744, 561, 478, 47), "Review dismantling", _strip, true)
	_auto(false)


func _auto(materials: bool) -> void:
	_picked = Salvage.recommend(_wreck.lots, _capacity, materials)
	_update()


func _clear() -> void:
	_picked.clear()
	_update()


func _toggle(slot: String) -> void:
	if slot in _picked:
		_picked.erase(slot)
	else:
		_picked.append(slot)
	_update()


func _selection() -> Dictionary:
	var payload := _payload()
	payload.items = _picked.duplicate()
	return payload


func _update() -> void:
	var cargo := 0
	var value := 0
	for slot in _buttons:
		var button: Button = _buttons[slot]
		var selected: bool = slot in _picked
		button.get_node("Tick").text = "●" if selected else "○"
		button.add_theme_stylebox_override("normal", _style(Color("124149") if selected else NAVY, TEAL if selected else LINE))
		if selected:
			cargo += _wreck.lots[slot].cargo
			value += _wreck.lots[slot].value_cr
	_cargo.text = "Cargo   %d / %d      •      Estimated value   %d CR" % [cargo, _capacity, value]
	_bar.size.x = 476.0 * minf(1.0, float(cargo) / maxi(1, _capacity))
	_bar.color = GOLD if cargo > _capacity else TEAL
	var plan: Dictionary = _preview.call(Salvage.STRIP, _selection())
	var error: String = plan.error_code
	_take.disabled = error != ""
	_hint.text = REASONS.get(error, error.capitalize()) if error != "" else (
			"%d supplies. The hull and unselected lots will be lost." % plan.supplies)
	_hint.add_theme_color_override("font_color", GOLD if error != "" else DIM)


func _strip() -> void:
	var plan: Dictionary = _preview.call(Salvage.STRIP, _selection())
	if plan.error_code != "":
		_update()
		return
	var labels := PackedStringArray()
	for slot in plan.items:
		var lot: Dictionary = _wreck.lots[slot]
		labels.append("%s × %d" % [lot.name, lot.quantity])
	var text := "Dismantle %s using %d supplies from %s?\n" % [
			_wreck.ship_id.capitalize(), plan.supplies, _fleet.capitalize()]
	text += "\n".join(labels) + "\nThe hull and unselected lots will be permanently lost."
	review.emit(Salvage.STRIP, _selection(), text)
