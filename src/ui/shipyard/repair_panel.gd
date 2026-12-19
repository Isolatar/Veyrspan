extends "res://src/ui/shipyard/yard_widgets.gd"
## Prices and limits are supplied by the simulation. This panel only chooses
## an existing ship and, for specialist work, a specific diagnosed fault.

signal inspect_ship(id: String)
signal proposed(kind: String, payload: Dictionary, description: String)

const Repairs := preload("res://src/core/ship_repairs.gd")
const Portrait := preload("res://src/ui/shipyard/hull_portrait.gd")
const REASONS := {
	"not_owner": "Government property.",
	"ship_disabled": "Disabled hulls cannot enter service.",
	"participant_reserved": "Fleet committed to an encounter.",
	"insufficient_funds": "Insufficient credits.",
	"insufficient_supplies": "Insufficient fleet supplies.",
	"insufficient_components": "Insufficient yard components.",
	"bay_occupied": "Service bay occupied.",
	"at_limit": "At effective maximum.",
}

var _ship: Dictionary
var _service: Dictionary
var _id: String
var _yard: Dictionary


func build(view: Dictionary, selected: String) -> void:
	_id = selected
	_ship = view.ships[selected]
	_service = _ship.service
	_yard = view.service
	_label(self, 35, 151, "SHIP   /   FLEET", 14, DIM)
	_label(self, 319, 151, "HULL   /   LIMIT", 14, DIM)
	_label(self, 506, 151, "CONDITION", 14, DIM)
	var y := 180
	for fleet in ["aurora", "meridian"]:
		for id in view.fleets[fleet].ships:
			var row: Dictionary = view.ships[id]
			var hp: Dictionary = row.service
			var button := _button(self, id, Rect2(34, y, 663, 40), "", inspect_ship.emit.bind(id), id == selected)
			_label(button, 16, 7, row.name, 16, TEXT)
			_label(button, 136, 8, fleet.capitalize(), 15, DIM)
			_label(button, 285, 8, "%d / %d" % [hp.current, hp.maximum], 15, TEXT)
			var status := "Ready"
			if _yard.job.get("ship_id") == id:
				status = "In service"
			elif hp.current == 0:
				status = "Disabled"
			elif not hp.faults.is_empty():
				status = "Structural fault"
			elif hp.current < hp.maximum:
				status = "Hull damage"
			elif row.owner_id == "government":
				status = "Government"
			_label(button, 472, 8, status, 15, TEAL if status == "Ready" else GOLD)
			y += 44
	_bay()
	_inspect(view.fleets[_ship.fleet_id].command.supplies)


func _bay() -> void:
	_rect(self, Rect2(34, 457, 663, 174), PANEL)
	var art := Portrait.new()
	art.model = "scout" if _ship.hull_id == "base:frigate_scout" else _ship["class"]
	art.position = Vector2(34, 457)
	art.size = Vector2(300, 217)
	art.scale = Vector2(0.8, 0.8)
	art.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(art)
	_label(self, 296, 475, "HAVEN   /   SERVICE BAY", 14, TEAL)
	var job: Dictionary = _yard.job
	if job.is_empty():
		_label(self, 296, 504, "Bay available", 23, TEXT)
		_label(self, 296, 549, "%d components   •   Yard time  %d min" % [
				_yard.components, _yard.minute], 15, DIM)
		var history: Array = _service.history
		var recent: String = "No completed work on " + _ship.name
		if not history.is_empty():
			var last: Dictionary = history.back()
			recent = "Last work   •   %s at %d min" % [
					"Restoration" if last.type == Repairs.RESTORE else "Hull repair", last.finished_min]
		_label(self, 296, 583, recent, 14, BLUE)
		return
	var work := "Restoration" if job.type == Repairs.RESTORE else "Hull repair"
	var remaining := maxi(0, job.due_min - _yard.minute)
	_label(self, 296, 502, "%s   /   %s" % [job.ship_id.capitalize(), work], 20, TEXT)
	_label(self, 296, 537, "%d min remaining   •   Inputs reserved" % remaining, 15, DIM)
	var text := "Collect %s and release the bay?" % job.ship_id.capitalize()
	if remaining:
		text = "Advance yard time by %d min and collect %s?" % [remaining, job.ship_id.capitalize()]
	var payload := {"station_id": _yard.station_id, "ship_id": job.ship_id}
	_button(self, "Finish", Rect2(296, 573, 373, 40), "Wait and collect" if remaining else "Collect ship",
			proposed.emit.bind(Repairs.FINISH, payload, text), true)


func _inspect(supplies: int) -> void:
	var hp := _service
	_rect(self, Rect2(721, 106, 525, 526), PANEL)
	_label(self, 744, 122, _ship.name + "   /   " + _ship.model, 24, TEXT)
	_label(self, 744, 169, "Current  %d      Limit  %d      Base  %d HP" % [hp.current, hp.maximum, hp.base], 17, TEXT)
	_rect(self, Rect2(744, 207, 478, 12), GOLD)
	_rect(self, Rect2(744, 207, 478.0 * hp.maximum / hp.base, 12), LINE)
	_rect(self, Rect2(744, 207, 478.0 * hp.current / hp.base, 12), TEAL)
	_label(self, 744, 230, "%d HP repairable" % (hp.maximum - hp.current), 15, BLUE)
	_label(self, 967, 230, "%d HP lost to faults" % (hp.base - hp.maximum), 15, GOLD)
	_rect(self, Rect2(744, 272, 478, 1), LINE)
	_label(self, 744, 289, "Routine hull repair", 19, TEXT)
	var repair: Dictionary = hp.repair
	var line := _reason(repair)
	if repair.error_code == "":
		line = "%d supplies   •   %d min   •   +%d HP" % [
				repair.supplies, repair.duration, repair.after - repair.before]
	_label(self, 744, 324, line, 15, DIM)
	_label(self, 744, 354, "%s has %d supplies. Faults remain." % [_ship.fleet_id.capitalize(), supplies], 14, BLUE)
	_button(self, "Repair", Rect2(1082, 296, 140, 43), "Repair hull",
			_review.bind(repair), repair.error_code == "").disabled = repair.error_code != ""
	_rect(self, Rect2(744, 391, 478, 1), LINE)
	_label(self, 744, 406, "Specialist restoration", 19, TEXT)
	_label(self, 744, 438, "Restores the limit only. Repair missing HP separately.", 14, DIM)
	var y := 474
	if hp.faults.is_empty():
		_label(self, 744, y, "No structural faults", 16, TEAL)
	for key in hp.faults:
		var fault: Dictionary = hp.faults[key]
		var plan: Dictionary = fault.quote
		_label(self, 744, y, "%s   −%d%%" % [key.capitalize(), fault.severity], 16, GOLD)
		var cost := _reason(plan)
		if plan.error_code == "":
			cost = "%d CR   •   %d components   •   %d min" % [plan.price_cr, plan.components, plan.duration]
		_label(self, 744, y + 29, cost, 14, DIM)
		var button := _button(self, "Restore_" + key, Rect2(1082, y + 4, 140, 43), "Restore", _review.bind(plan))
		button.disabled = plan.error_code != ""
		button.tooltip_text = "Source   " + fault.source
		y += 73


func _reason(plan: Dictionary) -> String:
	return REASONS.get(plan.error_code, plan.error_code.capitalize())


func _review(plan: Dictionary) -> void:
	var payload := {"station_id": _yard.station_id, "ship_id": _id}
	var text := "Repair %s from %d to %d HP? Structural faults remain." % [_ship.name, plan.before, plan.after]
	if plan.type == Repairs.RESTORE:
		payload.fault_id = plan.fault_id
		text = "Remove %s from %s?\nLimit   %d → %d HP. Current hull stays at %d HP." % [
				plan.fault_id.capitalize(), _ship.name, _service.maximum, plan.maximum, plan.before]
		text += "\n%d CR   •   %d yard components" % [plan.price_cr, plan.components]
	else:
		text += "\n%d supplies from %s" % [plan.supplies, _ship.fleet_id.capitalize()]
	text += "   •   %d min\nBooking spends these resources and reserves the bay." % plan.duration
	proposed.emit(plan.type, payload, text)
