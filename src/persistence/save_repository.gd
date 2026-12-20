class_name SaveRepository
extends RefCounted
## Synchronous, single-writer slots. Staging files are never load candidates.

const Codec := preload("res://src/persistence/save_codec.gd")
const World := preload("res://src/core/world_state.gd")
const DIRECTORY := "user://saves"
const INCOMPATIBLE := ["unsupported_schema", "unsupported_preset", "incompatible_build", "missing_content", "too_large"]


static func ironman_slot(campaign_id: String) -> String:
	return "ironman_" + campaign_id.sha256_text()


static func _allowed(slot: String, world: World, campaign_id: String) -> bool:
	if world != null and world.is_ironman():
		return slot == ironman_slot(campaign_id)
	return true


static func _path(slot: String) -> String:
	return DIRECTORY.path_join("slot_" + slot + ".json")


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error_code": "not_found"}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error_code": "read_failed"}
	var size := file.get_length()
	if size > Codec.MAX_BYTES:
		return {"error_code": "too_large"}
	var bytes := file.get_buffer(size)
	file.close()
	if bytes.size() != size:
		return {"error_code": "read_failed"}
	var text := bytes.get_string_from_utf8()
	if text.to_utf8_buffer() != bytes:
		return {"error_code": "invalid_encoding"}
	var result := Codec.decode(text)
	if result.error_code.is_empty():
		result.text = text
	return result


## Recovery is read-only. Report which generation loaded and why the primary failed.
static func load_slot(slot: String) -> Dictionary:
	if not slot.is_valid_ascii_identifier():
		return {"error_code": "invalid_slot"}
	var path := _path(slot)
	var main := _read(path)
	if main.error_code.is_empty():
		if not _allowed(slot, main.world, main.campaign_id):
			return {"error_code": "ironman_slot"}
		main.erase("text")
		main.source = "primary"
		return main
	if main.error_code in INCOMPATIBLE:
		return main
	var backup := _read(path + ".bak")
	if not backup.error_code.is_empty():
		main.backup_error = backup.error_code
		return main
	if not _allowed(slot, backup.world, backup.campaign_id):
		return {"error_code": "ironman_slot"}
	backup.erase("text")
	backup.source = "backup"
	backup.primary_error = main.error_code
	return backup


static func _stage(path: String, text: String) -> String:
	if DirAccess.dir_exists_absolute(path):
		return "stage_failed"
	# Unlink stale staging files instead of truncating a possible link to live data.
	if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK:
		return "stage_failed"
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "stage_failed"
	var written := file.store_string(text)
	file.flush()
	var error := file.get_error()
	file.close()
	if not written or error != OK:
		return "write_failed"
	var verified := _read(path)
	if not verified.error_code.is_empty() or verified.text != text:
		return "verification_failed"
	return ""


static func _replace(path: String) -> bool:
	return not DirAccess.dir_exists_absolute(path) and DirAccess.rename_absolute(path + ".tmp", path) == OK


## Prepare the new generation first. Keep the previous primary in place until
## a verified copy of it has been installed as the backup.
static func save_slot(slot: String, world: World, campaign_id: String) -> Dictionary:
	if not slot.is_valid_ascii_identifier():
		return {"error_code": "invalid_slot"}
	if not _allowed(slot, world, campaign_id):
		return {"error_code": "ironman_slot"}
	var encoded := Codec.encode(world, campaign_id)
	if not encoded.error_code.is_empty():
		return encoded
	if DirAccess.make_dir_recursive_absolute(DIRECTORY) != OK:
		return {"error_code": "directory_failed"}
	var path := _path(slot)
	var previous := _read(path)
	if previous.error_code not in ["", "not_found"]:
		return {"error_code": "existing_save_invalid", "primary_error": previous.error_code}
	var prior := previous
	if previous.error_code == "not_found" and FileAccess.file_exists(path + ".bak"):
		prior = _read(path + ".bak")
	if prior.error_code == "" and (world.is_ironman() or prior.world.is_ironman()):
		if prior.campaign_id != campaign_id or not world.continues_ironman(prior.world):
			return {"error_code": "ironman_rollback"}
	var error := _stage(path + ".tmp", encoded.text)
	if not error.is_empty():
		return {"error_code": error}
	if previous.error_code.is_empty():
		var backup := path + ".bak"
		if not _stage(backup + ".tmp", previous.text).is_empty() or not _replace(backup):
			return {"error_code": "backup_failed"}
	if not _replace(path):
		return {"error_code": "replacement_failed"}
	return {"error_code": ""}
