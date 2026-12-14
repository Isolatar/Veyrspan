class_name ContentRegistry
extends RefCounted
## Immutable authored data, separate from any campaign's mutable records.

const Validation := preload("res://src/content/content_validation.gd")
const ROOTS := ["res://content/base", "res://tests/fixtures/content"]
const MAX_BYTES := 1024 * 1024

var _definitions: Dictionary[String, Dictionary] = {}


## Load one complete catalogue. Every failure preserves the previous catalogue.
func load_file(path: String) -> Array[Dictionary]:
	if (path.get_base_dir() not in ROOTS or path != path.simplify_path()
			or path.get_extension() != "json"
			or not path.get_file().get_basename().is_valid_ascii_identifier()):
		return [Validation.issue(path, "$", "invalid_path",
				"Use a .json file directly under res://content/base or res://tests/fixtures/content.")]
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return [Validation.issue(path, "$", "read_error", error_string(FileAccess.get_open_error()))]
	if file.get_length() > MAX_BYTES:
		return [Validation.issue(path, "$", "too_large", "Catalogue exceeds 1 MiB.")]
	return load_json(file.get_as_text(), path)


func load_json(text: String, source: String = "<memory>") -> Array[Dictionary]:
	var validation := Validation.new()
	validation.parse(text, source)
	if validation.errors.is_empty():
		_definitions = validation.definitions
	return validation.errors


func ids() -> Array[String]:
	var result: Array[String] = []
	result.assign(_definitions.keys())
	result.sort()
	return result


## Return a detached copy, including nested lines. Unknown IDs return an empty dictionary.
func definition(id: String) -> Dictionary:
	return _definitions.get(id, {}).duplicate(true)


## Detached previews. A draft may leave weapon slots empty. Authored defaults
## must fill every slot, including the core systems.
func preview_fit(hull_id: String, lines: Variant) -> Dictionary:
	return Validation.Fitting.preview(_definitions, hull_id, lines, false)


func default_fit(hull_id: String) -> Dictionary:
	var hull: Dictionary = _definitions.get(hull_id, {})
	return Validation.Fitting.preview(_definitions, hull_id, hull.get("default_fit"), true)
