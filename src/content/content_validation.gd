extends RefCounted
## One staging area per load. Index the whole catalogue before resolving references.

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


func _valid_id(value: Variant) -> bool:
	return value is String and _id_pattern.search(value) != null


func _validate_record(row: Dictionary, path: String) -> void:
	var version: Variant = row.get("schema")
	if not version is float or version != 1.0:
		_error(path + ".schema", "unsupported_schema", "Expected schema version 1.")
		return
	row.schema = 1
	var kind: Variant = row.get("kind")
	if kind not in ["commodity", "cargo_manifest"]:
		_error(path + ".kind", "unknown_kind", "Expected commodity or cargo_manifest.")
		return
	for key in row:
		if key not in FIELDS and not (kind == "cargo_manifest" and key == "items"):
			_error(path + "." + key, "unknown_field", "Unexpected field for %s." % kind)
	for field in ["name_key", "description_key"]:
		var value: Variant = row.get(field)
		if not value is String or _key_pattern.search(value) == null:
			_error(path + "." + field, "invalid_key", "Expected a dotted localisation key.")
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
