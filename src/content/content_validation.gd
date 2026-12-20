extends RefCounted
## One staging area per load. Index the whole catalogue before resolving references.

const Fitting := preload("res://src/content/ship_fitting.gd")
const BRANCHES := ["warfare", "leadership", "engineering", "commerce", "exploration", "statecraft"]
const PROGRESSION_FIELDS := {
	"progression_rules": ["display_name", "level_step_xp", "points_per_level", "branch_cap_bps", "awards"],
	"background": ["display_name", "hull_id", "playable", "advantage", "starting_skill"],
	"skill": ["display_name", "branch", "requires", "cost", "bonus_bps"],
}
const CONTRACT_FIELDS := ["display_name", "objective", "fee_cr", "duration_min"]
const CONTRACT_OBJECTIVES := {
	"base:deliver_shortage": "goods_received", "base:escort_convoy": "convoy_arrived",
	"base:hunt_raider": "threat_removed", "base:survey_site": "survey_submitted",
	"base:recover_wreck": "component_received",
}
const RECIPE_FIELDS := ["source", "inputs", "output_id", "output_units", "workers", "cost_cr"]
const COMMODITY_FIELDS := ["display_name", "base_price_cr", "half_spread_bps"]
const SHIP_COMMON := ["display_name", "assets", "prerequisites"]
const SHIP_FIELDS := {
	"hull": ["hull_class", "role", "hull_hp", "crew", "cargo", "fuel_per_ly", "supplies_per_day",
			"price_cr", "fit_budget", "power_budget", "slots", "default_fit"],
	"weapon": ["size", "family", "damage", "cycle_ms", "range_m", "fit", "power"],
	"system": ["slot", "fit", "power"],
}
const FIELDS := ["schema", "id", "kind", "name_key", "description_key", "stage", "status"]
const ITEM_FIELDS := ["commodity_id", "quantity"]
const MAX_SAFE_INTEGER := 9007199254740991

var definitions: Dictionary[String, Dictionary] = {}
var errors: Array[Dictionary] = []
var _source: String
var _id_pattern := RegEx.create_from_string(r"^[a-z][a-z0-9_]*:[a-z][a-z0-9_]*\z")
var _key_pattern := RegEx.create_from_string(r"^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+\z")


static func issue(source: String, path: String, code: String, message: String) -> Dictionary:
	return {"source": source, "path": path, "code": code, "message": message}


func _error(path: String, code: String, message: String) -> void:
	errors.append(issue(_source, path, code, message))


func parse(text: String, source: String) -> void:
	_source = source
	var json := JSON.new()
	if json.parse(text) != OK:
		_error("$", "invalid_json", "Line %d: %s" % [
			json.get_error_line() + 1, json.get_error_message()])
		return
	var records: Variant = json.data
	if not records is Array or records.is_empty():
		_error("$", "invalid_catalogue", "Expected a nonempty array of definitions.")
		return

	for i in records.size():
		var path := "$[%d]" % i
		var row: Variant = records[i]
		if not row is Dictionary:
			_error(path, "invalid_record", "Expected a definition object.")
			continue
		var id: Variant = row.get("id")
		if not _valid_id(id):
			_error(path + ".id", "invalid_id", "Use a lowercase namespace and ID, e.g. base:ore.")
		elif definitions.has(id):
			_error(path + ".id", "duplicate_id", "Already defined: %s." % id)
		else:
			definitions[id] = row

	for i in records.size():
		if records[i] is Dictionary:
			_validate_record(records[i], "$[%d]" % i)

	# Resolve only after every equipment record is typed. A malformed
	# reference must never be used in arithmetic or published to the registry.
	if errors.is_empty():
		for i in records.size():
			var row: Dictionary = records[i]
			if PROGRESSION_FIELDS.has(row.kind):
				_validate_links(row, "$[%d]" % i)
			if row.kind == "hull":
				var fit := Fitting.preview(definitions, row.id, row.default_fit, true)
				if not fit.error_code.is_empty():
					_error("$[%d].default_fit" % i + fit.path, fit.error_code, fit.message)


func _valid_id(value: Variant) -> bool:
	return value is String and _id_pattern.search(value) != null


func _validate_record(row: Dictionary, path: String) -> void:
	var version: Variant = row.get("schema")
	if not version is float or version != 1.0:
		_error(path + ".schema", "unsupported_schema", "Expected schema version 1.")
		return
	row.schema = 1
	var kind: Variant = row.get("kind")
	if not kind is String or (kind not in ["commodity", "cargo_manifest", "production_recipe", "contract_template"]
			and not SHIP_FIELDS.has(kind) and not PROGRESSION_FIELDS.has(kind)):
		_error(path + ".kind", "unknown_kind", "Unsupported definition kind.")
		return
	var priced: bool = kind == "commodity" and row.get("stage") is String and row.stage == "prototype"
	var fields := FIELDS.duplicate()
	if kind == "cargo_manifest":
		fields.append("items")
	elif kind == "contract_template":
		fields.append_array(CONTRACT_FIELDS)
	elif kind == "production_recipe":
		fields.append_array(RECIPE_FIELDS)
	elif PROGRESSION_FIELDS.has(kind):
		fields.append_array(PROGRESSION_FIELDS[kind])
	elif priced:
		fields.append_array(COMMODITY_FIELDS)
	elif SHIP_FIELDS.has(kind):
		fields.append_array(SHIP_COMMON)
		fields.append_array(SHIP_FIELDS[kind])
		if kind == "system" and row.get("slot") is String and row.slot == "shield":
			fields.append("arc_deg")
	for key in row:
		if key not in fields:
			_error(path + "." + key, "unknown_field", "Unexpected field for %s." % kind)
	for field in ["name_key", "description_key"]:
		var value: Variant = row.get(field)
		if not value is String or _key_pattern.search(value) == null:
			_error(path + "." + field, "invalid_key", "Expected a dotted localisation key.")
	if priced or kind in ["production_recipe", "contract_template"] or SHIP_FIELDS.has(kind) or PROGRESSION_FIELDS.has(kind):
		_validate_prototype(row, path)
		return
	if not row.get("stage") is String or row.stage != "fixture":
		_error(path + ".stage", "invalid_stage", "Only fixture-stage data is supported.")
	if not row.get("status") is String or row.status != "placeholder":
		_error(path + ".status", "invalid_status", "Only placeholder data is supported.")
	if kind == "cargo_manifest":
		_validate_items(row.get("items"), path + ".items")


func _validate_items(items: Variant, path: String) -> void:
	if not items is Array or items.is_empty():
		_error(path, "invalid_items", "Expected a nonempty array of cargo lines.")
		return
	var seen: Dictionary[String, bool] = {}
	for i in items.size():
		var line: Variant = items[i]
		var location := "%s[%d]" % [path, i]
		if not line is Dictionary or line.size() != ITEM_FIELDS.size() or not line.has_all(ITEM_FIELDS):
			_error(location, "invalid_line", "Expected exactly commodity_id and quantity.")
			continue
		var id: Variant = line.commodity_id
		var ref_path := location + ".commodity_id"
		if not _valid_id(id):
			_error(ref_path, "invalid_id", "Expected a namespaced commodity ID.")
		elif not definitions.has(id):
			_error(ref_path, "missing_reference", "Unknown commodity: %s." % id)
		elif not definitions[id].get("kind") is String or definitions[id].kind != "commodity":
			_error(ref_path, "wrong_kind", "Expected a commodity, found %s." % id)
		elif seen.has(id):
			_error(ref_path, "duplicate_item", "Repeated commodity: %s." % id)
		else:
			seen[id] = true

		# Godot JSON parses all numbers as doubles. Check before converting to integer units.
		var amount: Variant = line.quantity
		if (not amount is float or not is_finite(amount) or amount < 0
				or amount > MAX_SAFE_INTEGER or amount != floorf(amount)):
			_error(location + ".quantity", "invalid_quantity",
					"Expected whole units between 0 and %d." % MAX_SAFE_INTEGER)
		else:
			line.quantity = int(amount)


## Bound individual values and slot counts so sums stay exact even for
## oversized inputs. Zero is reserved for included drive/reactor systems.
func _points(row: Dictionary, path: String, field: String, minimum: int = 1, maximum: int = 1000000000) -> void:
	var n: Variant = row.get(field)
	if not n is float or not is_finite(n) or n < minimum or n > maximum or n != floorf(n):
		_error(path + "." + field, "invalid_points", "Expected an integer in %d..%d." % [minimum, maximum])
	else:
		row[field] = int(n)


func _validate_prototype(row: Dictionary, path: String) -> void:
	if not row.get("stage") is String or row.stage != "prototype":
		_error(path + ".stage", "invalid_stage", "Expected prototype stage.")
	if not row.get("status") is String or row.status != "provisional":
		_error(path + ".status", "invalid_status", "Expected provisional data.")
	if row.kind == "production_recipe":
		_validate_recipe(row, path)
		return
	if (not row.get("display_name") is String or row.display_name.is_empty()
			or row.display_name.strip_edges() != row.display_name):
		_error(path + ".display_name", "invalid_name", "Expected a nonempty display name.")
	if row.kind == "contract_template":
		if (not _valid_id(row.get("id")) or not CONTRACT_OBJECTIVES.has(row.id)
				or row.get("objective") != CONTRACT_OBJECTIVES[row.id]):
			_error(path + ".objective", "invalid_objective", "Expected the supported objective for this template.")
		_points(row, path, "fee_cr", 1, 1000000)
		_points(row, path, "duration_min", 1, 525600)
		return
	if PROGRESSION_FIELDS.has(row.kind):
		_validate_progression(row, path)
		return
	if row.kind == "commodity":
		_points(row, path, "base_price_cr", 10, 1000000)
		_points(row, path, "half_spread_bps", 1, 2500)
		return
	for field in ["assets", "prerequisites"]:
		if not row.get(field) is Array or not row[field].is_empty():
			_error(path + "." + field, "unsupported_dependency", "Prototype dependencies must be empty.")
	match row.kind:
		"hull":
			_validate_hull(row, path)
		"weapon":
			if row.get("size") not in Fitting.SIZES:
				_error(path + ".size", "invalid_size", "Expected S, M or L.")
			if row.get("family") not in ["ballistic", "energy", "point_defence", "missile"]:
				_error(path + ".family", "invalid_family", "Unknown prototype family.")
			for field in ["damage", "cycle_ms", "range_m", "fit", "power"]:
				_points(row, path, field)
		"system":
			if row.get("slot") not in Fitting.SYSTEMS:
				_error(path + ".slot", "invalid_system", "Unknown system type.")
			elif row.slot == "shield":
				_points(row, path, "arc_deg", 1, 360)
				_points(row, path, "fit")
				_points(row, path, "power")
			else:
				_points(row, path, "fit", 0, 0)
				_points(row, path, "power", 0, 0)


func _validate_hull(row: Dictionary, path: String) -> void:
	for field in ["hull_class", "role"]:
		if not row.get(field) is String or not row[field].is_valid_ascii_identifier():
			_error(path + "." + field, "invalid_text", "Expected an identifier.")
	for field in ["hull_hp", "crew", "cargo", "fuel_per_ly", "supplies_per_day", "price_cr", "fit_budget", "power_budget"]:
		_points(row, path, field)
	if not row.has("default_fit"):
		_error(path + ".default_fit", "invalid_fit", "Default assignments required.")
	var slots: Variant = row.get("slots")
	if not slots is Dictionary or slots.size() > 256 or not slots.has_all(["drive", "reactor"]):
		_error(path + ".slots", "invalid_slots", "Expected drive and reactor within 256 slots.")
		return
	var hardpoints := 0
	for slot in slots:
		var value: Variant = slots[slot]
		if slot in Fitting.SYSTEMS:
			if not value is String or value != slot:
				_error(path + ".slots." + slot, "invalid_system", "System slot must match its type.")
		elif slot.is_valid_ascii_identifier() and value in Fitting.SIZES:
			hardpoints += 1
		else:
			_error(path + ".slots." + slot, "invalid_slot", "Expected a named S, M or L hardpoint.")
	if hardpoints == 0:
		_error(path + ".slots", "invalid_slots", "Expected at least one hardpoint.")
	if row.get("hull_class") in ["frigate", "destroyer", "cruiser"] and not slots.has("shield"):
		_error(path + ".slots.shield", "missing_slot", "Prototype military hull requires a shield.")


## IDs are bound to the market's local assortment at setup.
func _validate_recipe(row: Dictionary, path: String) -> void:
	for field in ["output_units", "workers", "cost_cr"]:
		_points(row, path, field, 1, 1000000)
	if not _valid_id(row.get("output_id")):
		_error(path + ".output_id", "invalid_id", "Expected a commodity ID.")
		return
	if not row.get("source") is String or row.source not in ["deposit", "renewable", "process"]:
		_error(path + ".source", "invalid_source", "Expected deposit, renewable or process.")
		return
	if not row.get("inputs") is Dictionary or row.inputs.is_empty() == (row.source == "process"):
		_error(path + ".inputs", "invalid_inputs", "Only processing recipes require input goods.")
		return
	for key in row.inputs:
		if not _valid_id(key) or key == row.output_id:
			_error(path + ".inputs." + key, "invalid_input", "Expected a distinct commodity ID.")
		_points(row.inputs, path + ".inputs", key, 1, 1000000)
	row.inputs.sort()


func _validate_progression(row: Dictionary, path: String) -> void:
	match row.kind:
		"progression_rules":
			_points(row, path, "level_step_xp", 1, 100000)
			_points(row, path, "points_per_level", 1, 100)
			_points(row, path, "branch_cap_bps", 1, 1000)
			var outcomes := ["frontier", "signal", "battle"]
			if (not row.get("awards") is Dictionary or row.awards.size() != outcomes.size()
					or not row.awards.has_all(outcomes)):
				_error(path + ".awards", "invalid_awards", "Expected one value for each supported outcome.")
				return
			for outcome in outcomes:
				_points(row.awards, path + ".awards", outcome, 1, 100000)
		"background":
			if (not _valid_id(row.get("hull_id")) or not row.get("playable") is bool
					or not row.get("advantage") is String or row.advantage.strip_edges().is_empty()
					or not row.get("starting_skill") is String):
				_error(path, "invalid_background", "Expected hull, availability, advantage and starting skill.")
		"skill":
			if row.get("branch") not in BRANCHES or not row.get("requires") is String:
				_error(path, "invalid_skill", "Expected a supported branch and prerequisite ID.")
			_points(row, path, "cost", 1, 100)
			_points(row, path, "bonus_bps", 1, 1000)


func _validate_links(row: Dictionary, path: String) -> void:
	if row.kind == "progression_rules":
		return
	var field := "requires" if row.kind == "skill" else "starting_skill"
	var key: String = row[field]
	if key.is_empty():
		return
	var parent: Dictionary = definitions.get(key, {})
	if parent.get("kind") != "skill" or parent.requires != "" or (row.kind == "skill" and parent.branch != row.branch):
		_error(path + "." + field, "invalid_prerequisite", "Expected an entry skill in the same branch.")
