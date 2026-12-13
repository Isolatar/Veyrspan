extends RefCounted

const Registry := preload("res://src/content/content_registry.gd")
const VALID := "res://tests/fixtures/content/valid.json"
const INVALID := "res://tests/fixtures/content/invalid.json"
const MANIFEST := "fixture:sample_cargo"


static func run(check: Callable) -> void:
	_test_load(check)
	_test_failures(check)
	_test_schema(check)
	_test_lines(check)


static func _records() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(VALID))


static func _test_load(check: Callable) -> void:
	var registry := Registry.new()
	check.call(registry.load_file(VALID).is_empty(), "Load catalogue with forward references")
	check.call(registry.ids() == ["fixture:metals", "fixture:ore", MANIFEST], "Stable ID order")
	check.call(registry.definition("missing").is_empty(), "Missing definition has no fallback")
	var cargo := registry.definition(MANIFEST)
	check.call(cargo.schema is int and cargo.items[0].quantity is int
			and cargo.items[1].quantity == 0, "Normalise integer fields and allow zero units")
	cargo.items[0].quantity = 999
	cargo.id = "changed"
	registry.ids().clear()
	var fresh := registry.definition(MANIFEST)
	check.call(fresh.id == MANIFEST and fresh.items[0].quantity == 3 and registry.ids().size() == 3,
			"Nested reads and ID lists cannot edit the catalogue")

	var reversed := _records()
	reversed.reverse()
	check.call(registry.load_json(JSON.stringify(reversed)).is_empty()
			and registry.definition(MANIFEST) == fresh, "Record order does not affect resolution")
	var replacement := JSON.stringify([reversed[0]])
	check.call(registry.load_json(replacement).is_empty() and registry.ids() == ["fixture:metals"],
			"Successful replacement removes all previous definitions")


static func _test_failures(check: Callable) -> void:
	var registry := Registry.new()
	registry.load_file(VALID)
	var before := registry.ids()
	var cargo := registry.definition(MANIFEST)
	var errors := registry.load_file(INVALID)
	var issues := {}
	for error in errors:
		issues[error.path] = error.code
	check.call(issues == {
		"$[1].id": "invalid_id",
		"$[0].items[0].commodity_id": "missing_reference",
		"$[0].items[0].quantity": "invalid_quantity",
		"$[0].items[1].commodity_id": "wrong_kind",
	}, "Collect independent failures with precise paths")
	check.call(errors[0].source == INVALID and errors[1].message.contains("fixture:unknown"),
			"Include source and unresolved ID")
	check.call(registry.load_file(INVALID) == errors, "Diagnostics have stable order")

	var stale := registry.load_json(JSON.stringify([_records()[0]]))
	check.call(stale.size() == 2 and stale[0].code == "missing_reference",
			"Staging cannot resolve against the previous registry")
	var malformed := registry.load_json("{broken", "broken.json")
	check.call(malformed[0].code == "invalid_json" and malformed[0].source == "broken.json"
			and malformed[0].message.begins_with("Line 1:"), "Parser identifies source and line")
	for path in ["user://data.json", "res://tests/fixtures/content/../content/valid.json",
			"res://src/core/world_state.gd", "res://content/base/unsafe.gd"]:
		check.call(registry.load_file(path)[0].code == "invalid_path", "Reject path " + path)
	check.call(registry.load_file("res://tests/fixtures/content/missing.json")[0].code == "read_error",
			"Missing file reports a read error")
	check.call(registry.ids() == before and registry.definition(MANIFEST) == cargo
			and registry.definition("fixture:bad_cargo").is_empty(), "Failed loads are atomic")


static func _reject(check: Callable, text: String, code: String, path: String) -> void:
	var registry := Registry.new()
	var errors := registry.load_json(text)
	var found := false
	for error in errors:
		if error.code == code and error.path == path:
			found = true
	check.call(found and registry.ids().is_empty(), "Reject %s at %s" % [code, path])


static func _test_schema(check: Callable) -> void:
	for text in ["null", "{}", "[]"]:
		_reject(check, text, "invalid_catalogue", "$")
	_reject(check, "[false]", "invalid_record", "$[0]")
	var rows := _records()
	rows[1].id = MANIFEST
	_reject(check, JSON.stringify(rows), "duplicate_id", "$[1].id")
	for id in ["ore", "base:", ":ore", "Base:ore", "base:ore:extra", "base:ore\n", 42]:
		rows = _records()
		rows[1].id = id
		_reject(check, JSON.stringify(rows), "invalid_id", "$[1].id")
	for case in [
		["schema", 2, "unsupported_schema"], ["schema", true, "unsupported_schema"],
		["kind", "unknown", "unknown_kind"], ["kind", {}, "unknown_kind"],
		["name_key", "Literal Name", "invalid_key"], ["description_key", null, "invalid_key"],
		["stage", false, "invalid_stage"], ["status", [], "invalid_status"],
		["script", "res://example.gd", "unknown_field"],
	]:
		rows = _records()
		rows[1][case[0]] = case[1]
		_reject(check, JSON.stringify(rows), case[2], "$[1]." + case[0])


static func _test_lines(check: Callable) -> void:
	var rows := _records()
	for items in [[], null, "items"]:
		rows[0].items = items
		_reject(check, JSON.stringify(rows), "invalid_items", "$[0].items")
	for line in [null, {"commodity_id": "fixture:ore"}, {"quantity": 1},
			{"commodity_id": "fixture:ore", "quantity": 1, "extra": true}]:
		rows[0].items = [line]
		_reject(check, JSON.stringify(rows), "invalid_line", "$[0].items[0]")
	rows = _records()
	rows[0].items[1].commodity_id = "fixture:ore"
	_reject(check, JSON.stringify(rows), "duplicate_item", "$[0].items[1].commodity_id")
	rows[0].items[1].commodity_id = "ore"
	_reject(check, JSON.stringify(rows), "invalid_id", "$[0].items[1].commodity_id")
	for amount in ["-1", "0.5", "true", "null", '"3"', "9007199254740992", "1e309"]:
		var text := FileAccess.get_file_as_string(VALID).replace('"quantity": 3', '"quantity": ' + amount)
		_reject(check, text, "invalid_quantity", "$[0].items[0].quantity")
