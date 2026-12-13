class_name SaveCodec
extends RefCounted
## Canonical JSON envelope. Disk operations belong to SaveRepository.

const World := preload("res://src/core/world_state.gd")
const Records := preload("res://src/persistence/world_records.gd")
const Galaxy := preload("res://src/core/galaxy.gd")
const MANIFESTS := {1: [], 2: Galaxy.MANIFEST, 3: Galaxy.GENERATED_MANIFEST}
const MAX_BYTES := 16 * 1024 * 1024
const FIELDS := ["format", "schema_version", "build_id", "content_manifest",
		"campaign_id", "world", "rng", "scheduler", "history", "checksum"]


static func _build_id() -> String:
	var info := Engine.get_version_info()
	return "%d.%d.%d.%s.%s.%s" % [info.major, info.minor, info.patch, info.status,
			info.build, info.hash.left(9)]


static func valid_campaign_id(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.strip_edges() == value


static func encode(world: World, campaign_id: String) -> Dictionary:
	if world == null or not world.can_save():
		return {"error_code": "not_at_boundary"}
	if not valid_campaign_id(campaign_id):
		return {"error_code": "invalid_campaign_id"}
	var data := Records.pack(world)
	var version := 1
	if data.world.has("galaxy"):
		version = 3 if data.world.galaxy.has("preset_id") else 2
	data.merge({
		"format": "veyrspan", "schema_version": version, "build_id": _build_id(),
		"campaign_id": campaign_id, "content_manifest": MANIFESTS[version],
	})
	data.checksum = JSON.stringify(data, "", true, true).sha256_text()
	var text := JSON.stringify(data, "\t", true, true)
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return {"error_code": "too_large"}
	return {"error_code": "", "text": text}


static func decode(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return {"error_code": "too_large"}
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {"error_code": "invalid_json"}
	var data: Dictionary = json.data
	if not data.get("format") is String or data.format != "veyrspan":
		return {"error_code": "invalid_format"}
	if not data.get("schema_version") is float or data.schema_version not in [1.0, 2.0, 3.0]:
		return {"error_code": "unsupported_schema"}
	if data.size() != FIELDS.size() or not data.has_all(FIELDS) or not data.checksum is String:
		return {"error_code": "invalid_envelope"}

	# Godot reads JSON numbers as doubles. The small schema tag is the only numeric field.
	data.schema_version = int(data.schema_version)
	var checksum: String = data.checksum
	data.erase("checksum")
	if JSON.stringify(data, "", true, true).sha256_text() != checksum:
		return {"error_code": "checksum_mismatch"}
	if not data.build_id is String or data.build_id != _build_id():
		return {"error_code": "incompatible_build"}
	var expected: Array = MANIFESTS[data.schema_version]
	if not data.content_manifest is Array or data.content_manifest != expected:
		return {"error_code": "missing_content"}
	if not valid_campaign_id(data.campaign_id):
		return {"error_code": "invalid_campaign_id"}
	return Records.unpack(data)
