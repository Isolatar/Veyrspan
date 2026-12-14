extends RefCounted
## Pure fitting rules for validated prototype definitions. Drafts are arrays
## so duplicate slot assignments cannot be lost during JSON parsing.

const SIZES := ["S", "M", "L"]
const SYSTEMS := ["drive", "reactor", "shield"]
const LINE := ["slot_id", "definition_id"]


static func _failure(code: String, path: String, message: String) -> Dictionary:
	return {"error_code": code, "path": path, "message": message}


static func preview(definitions: Dictionary, hull_id: String, lines: Variant, complete: bool) -> Dictionary:
	var hull: Dictionary = definitions.get(hull_id, {})
	if hull.get("kind") != "hull":
		return _failure("invalid_hull", "", "Expected an existing hull definition.")
	if not lines is Array:
		return _failure("invalid_fit", "", "Expected an array of slot assignments.")
	var installed := {}
	var fit := 0
	var power := 0
	for i in lines.size():
		var path := "[%d]" % i
		var line: Variant = lines[i]
		if not line is Dictionary or line.size() != LINE.size() or not line.has_all(LINE):
			return _failure("invalid_assignment", path, "Expected only slot_id and definition_id.")
		var slot: Variant = line.slot_id
		if not slot is String or not hull.slots.has(slot):
			return _failure("unknown_slot", path + ".slot_id", "Unknown slot on %s." % hull_id)
		if installed.has(slot):
			return _failure("duplicate_slot", path + ".slot_id", "Slot %s is already occupied." % slot)
		var id: Variant = line.definition_id
		if not id is String or not definitions.has(id):
			return _failure("missing_reference", path + ".definition_id", "Unknown equipment for %s." % slot)
		var item: Dictionary = definitions[id]
		var required: String = hull.slots[slot]
		var weapon := required in SIZES
		if item.kind != ("weapon" if weapon else "system"):
			return _failure("wrong_kind", path + ".definition_id", "Wrong equipment kind for %s." % slot)
		if (item.size if weapon else item.slot) != required:
			return _failure("incompatible_slot", path + ".definition_id", "Slot %s requires %s." % [slot, required])
		installed[slot] = id
		fit += item.fit
		power += item.power
	for slot in hull.slots:
		if not installed.has(slot) and (complete or hull.slots[slot] in SYSTEMS):
			return _failure("missing_slot", "", "Missing assignment for %s." % slot)
	if fit > hull.fit_budget:
		return _failure("fit_exceeded", "", "Fitting requires %d of %d points." % [fit, hull.fit_budget])
	if power > hull.power_budget:
		return _failure("power_exceeded", "", "Power requires %d of %d points." % [power, hull.power_budget])
	installed.sort()
	return {"error_code": "", "hull_id": hull_id, "installed": installed,
			"fit": fit, "fit_budget": hull.fit_budget, "power": power, "power_budget": hull.power_budget}
