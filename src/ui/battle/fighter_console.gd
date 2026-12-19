extends RefCounted
## Two banks of controls share the tactical screen's button styling.
## The screen owns input and all command submission.

const KINDS := ["auto", "recall", "intercept", "strike", "escort", "patrol"]
const HINTS := {
		"auto": "D   Resume the carrier's doctrine", "recall": "R   Return to the carrier and stay aboard",
		"intercept": "Choose a hostile contact to intercept", "strike": "Choose a hostile contact to attack",
		"escort": "Choose a friendly ship to protect", "patrol": "Choose a patrol centre on the field"}
const LABELS := {"auto": "Auto", "recall": "Recall", "intercept": "Intercept", "strike": "Strike",
		"escort": "Escort", "patrol": "Patrol"}
const CALLSIGNS := ["Kite", "Lance"]
var _flight_controls := []
var _ship_controls := []


func build(screen: Control, ship_controls: Array) -> void:
	_ship_controls = ship_controls
	var carrier: String = screen.view.fighters.carrier
	screen._button("Carrier", Rect2(16, 246, 180, 42), "Carrier   /   " + carrier.capitalize(),
			screen._select.bind([carrier], false), "Select the test carrier")
	screen._label("WingTitle", 18, 311, 182, "SQUADRONS", 14)
	for i in CALLSIGNS.size():
		var id: String = CALLSIGNS[i]
		var y := 344 + i * 83
		screen._button(id, Rect2(16, y, 180, 43), "", screen._choose_wing.bind(id), "Select " + id)
		screen._label(id + "Status", 22, y + 46, 174, "", 14)
	screen._box(Rect2(16, 518, 180, 1), screen.LINE)
	screen._label("AirCount", 18, 535, 184, "", 15, screen.TEAL)
	screen._label("Stores", 18, 567, 184, "", 15, screen.GOLD)
	screen._label("Losses", 18, 599, 184, "", 15, screen.LIGHT)
	var first := screen.get_child_count()
	screen._label("WingHeader", 1060, 84, 200, "FIGHTER SQUADRON", 14)
	screen._label("Callsign", 1060, 110, 200, "", 24, screen.LIGHT)
	screen._label("Mission", 1060, 151, 206, "", 16, screen.TEAL)
	screen._label("Readiness", 1060, 195, 200, "", 16, screen.LIGHT)
	screen._label("Volleys", 1060, 229, 200, "", 16, screen.LIGHT)
	screen._label("FlightState", 1060, 262, 204, "", 15, screen.GOLD)
	screen._label("FlightTitle", 1060, 313, 204, "SQUADRON ORDERS", 14)
	for i in KINDS.size():
		var kind: String = KINDS[i]
		screen._button("Wing_" + kind, Rect2(1060 + i % 2 * 106, 347 + floori(i / 2.0) * 49, 98, 41),
				LABELS[kind], screen._wing_order.bind(kind), HINTS[kind])
	screen._box(Rect2(1060, 511, 202, 1), screen.LINE)
	screen._label("Deck", 1060, 530, 202, "DECK SERVICE", 14)
	screen._label("Restock", 1060, 560, 205, "1 supply per replacement", 14, screen.LIGHT)
	screen._label("Rearm", 1060, 584, 205, "1 supply to rearm", 14, screen.LIGHT)
	screen._label("DeckCost", 1060, 616, 205, "", 14, screen.GOLD)
	_flight_controls = screen.get_children().slice(first)


func refresh(screen: Control, selected: String) -> void:
	var view: Dictionary = screen.view
	var air: Dictionary = view.fighters
	var labels: Dictionary = screen._labels
	var buttons: Dictionary = screen._buttons
	for item in _ship_controls:
		item.visible = selected == ""
	for item in _flight_controls:
		item.visible = selected != ""
	buttons.Carrier.disabled = not view.ships.has(air.carrier)
	screen._highlight("Carrier", screen.selected == [air.carrier])
	for i in CALLSIGNS.size():
		var id: String = CALLSIGNS[i]
		var row: Dictionary = air.wings[id]
		buttons[id].text = "%s     %s     %d / 4" % ["Q" if i == 0 else "W", id, row.strength]
		labels[id + "Status"].text = "%s  ·  %s" % [row.kind.capitalize(), row.phase.capitalize()]
		screen._highlight(id, id == selected)
	labels.AirCount.text = "Airborne     %d / %d" % [air.airborne, air.budget]
	labels.Stores.text = "Supplies     %d" % air.supplies
	labels.Losses.text = "Fighters lost     %d" % air.losses
	if selected == "":
		return
	var wing: Dictionary = air.wings[selected]
	labels.Callsign.text = selected
	labels.Mission.text = "Auto   /   " + wing.doctrine.capitalize() if wing.kind == "auto" else "Manual   /   " + wing.kind.capitalize()
	labels.Readiness.text = "Aircraft     %d / 4" % wing.strength
	labels.Volleys.text = "Volleys     %d / 3" % wing.ammo
	labels.FlightState.text = wing.phase.capitalize()
	if wing.reason != "" and wing.phase != "grounded":
		labels.FlightState.text += "  ·  " + wing.reason.capitalize()
	labels.DeckCost.text = "Next service    %d %s" % [wing.cost, "supply" if wing.cost == 1 else "supplies"]
	if wing.phase == "grounded":
		labels.DeckCost.text = "Insufficient supplies"
	var locked: bool = buttons.Carrier.disabled or view.ships[air.carrier].kind == "withdraw" or wing.phase == "grounded"
	for kind in KINDS:
		buttons["Wing_" + kind].disabled = locked
		screen._highlight("Wing_" + kind, screen.armed == kind or (screen.armed == "" and wing.kind == kind))
