extends "res://src/ui/trade/exchange.gd"
## A guided instance of the real practice exchange. Only settled orders
## advance the lesson. The parent keeps the voyage and its map draft intact.

signal finished(completed: bool)

const STEPS := [
	"Buy the 10 electronics. Review the tariff and confirm the purchase.",
	"Fly to Pale Orchard. Check the fuel cost before confirming.",
	"Sell the 10 electronics. Review the proceeds and confirm the sale.",
	"Refill the fuel tank. This replaces the fuel used on the flight.",
	"Training complete. Your practice profit stays here. Return to your voyage.",
]
const TARGETS := ["Review", "Fly", "Review", "Refuel", "Leave"]


func _ready() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = BASE
	backdrop.size = Vector2(1280, 720)
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(backdrop)
	super()
	if state.is_empty():
		return
	_labels.Title.text = "First flight"
	_labels.Status.position.y = 645
	_text(self, "Step", "", 26, 677, 1220, 16, GOOD)
	quantity.editable = false
	quantity.focus_mode = FOCUS_NONE
	_guide()


func _guide() -> void:
	var step: int = state.revision
	var target: String = TARGETS[step]
	for id in _buttons:
		var button: Button = _buttons[id]
		button.disabled = id != target and id != "Leave"
		if id == target:
			button.add_theme_stylebox_override("normal", _style(Color("196055"), GOOD, 2))
		elif id in TARGETS:
			button.add_theme_stylebox_override("normal", _style(RAISED, EDGE))
	_buttons.Leave.text = "Finish" if step == 4 else "Skip guide"
	_labels.Step.text = ("STEP %d / 4     " % (step + 1) if step < 4 else "DONE     ") + STEPS[step]
	_buttons[target].grab_focus.call_deferred()


func _commit() -> void:
	super()
	_guide()


func _leave() -> void:
	finished.emit(state.get("revision", 0) == 4)
