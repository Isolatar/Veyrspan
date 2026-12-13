class_name SaveCodec
extends RefCounted
## Canonical JSON envelope. Disk operations belong to SaveRepository.

const World := preload("res://src/core/world_state.gd")
const V1 := preload("res://src/persistence/state_v1.gd")
const VERSION := 1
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
	var data := V1.pack(world)
	data.merge({
		"format": "veyrspan", "schema_version": VERSION, "build_id": _build_id(),
		"campaign_id": campaign_id, "content_manifest": [],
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
	if not data.get("schema_version") is float or data.schema_version != float(VERSION):
		return {"error_code": "unsupported_schema"}
	if data.size() != FIELDS.size() or not data.has_all(FIELDS) or not data.checksum is String:
		return {"error_code": "invalid_envelope"}

	# Godot reads JSON numbers as doubles. The small schema tag is the only numeric field.
	data.schema_version = VERSION
	var checksum: String = data.checksum
	data.erase("checksum")
	if JSON.stringify(data, "", true, true).sha256_text() != checksum:
		return {"error_code": "checksum_mismatch"}
	if not data.build_id is String or data.build_id != _build_id():
		return {"error_code": "incompatible_build"}
	if not data.content_manifest is Array or not data.content_manifest.is_empty():
		return {"error_code": "missing_content"}
	if not valid_campaign_id(data.campaign_id):
		return {"error_code": "invalid_campaign_id"}
	return V1.unpack(data)
