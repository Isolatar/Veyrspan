class_name SaveCodec
extends RefCounted
## Canonical JSON envelope. Disk operations belong to SaveRepository.

const World := preload("res://src/core/world_state.gd")
const Records := preload("res://src/persistence/world_records.gd")
const Galaxy := preload("res://src/core/galaxy.gd")
const YardScenario := preload("res://src/sim/shipyard_scenario.gd")
const MANIFESTS := {1: [], 2: Galaxy.MANIFEST, 3: Galaxy.GENERATED_MANIFEST}
const TRAVEL_CONTENT := "base:navigation@1"
const LOGISTICS_CONTENT := "base:logistics@1"
const LOCAL_CONTENT := "base:local_navigation@1"
const SENSOR_CONTENT := "base:sensors@1"
const BATTLE_CONTENT := "base:battles@1"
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
	var manifest: Array = MANIFESTS[version].duplicate()
	if data.world.has("navigation"):
		version = 4
		manifest.append(TRAVEL_CONTENT)
	if data.world.has("supply_debt_min"):
		version = 5
		manifest.append(LOGISTICS_CONTENT)
	if data.world.has("local"):
		version = 6
		manifest.append(LOCAL_CONTENT)
	if data.world.has("observations"):
		version = 7
		manifest.append(SENSOR_CONTENT)
	if data.history.has("service"):
		version = 17
		manifest.append(Records.ServiceScenario.MANIFEST)
	elif data.history.has("yard"):
		version = 9
		manifest.append(YardScenario.MANIFEST)
		if data.history.yard.has("personnel_hash"):
			version = 10
			manifest.append(YardScenario.PERSONNEL)
		if data.history.yard.has("command_hash"):
			version = 11
			manifest.append(YardScenario.COMMAND)
		if data.history.yard.has("service"):
			version = 12
			manifest.append(YardScenario.SERVICE)
		if data.history.yard.has("salvage"):
			version = 13
			manifest.append(YardScenario.SALVAGE)
		if data.history.yard.has("loadouts"):
			version = 14
			manifest.append(YardScenario.REFIT)
	elif not data.history.is_empty():
		data.history.base_schema = str(version)
		version = 8
		manifest.append(BATTLE_CONTENT)
	if data.world.has("skills"):
		data.history = {"previous_schema": str(version), "previous": data.history, "choices": data.world.skills}
		data.world.erase("skills")
		version = 15
		manifest.append(World.Progression.MANIFEST)
	if data.world.has("recovery"):
		data.history = {"previous_schema": str(version), "previous": data.history, "recovery": data.world.recovery}
		data.world.erase("recovery")
		version = 16
		manifest.append(World.Recovery.MANIFEST)
	data.merge({
		"format": "veyrspan", "schema_version": version, "build_id": _build_id(),
		"campaign_id": campaign_id, "content_manifest": manifest,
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
	if not data.get("schema_version") is float or data.schema_version not in [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 17.0]:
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
	if data.schema_version == 17:
		if not data.content_manifest is Array or data.content_manifest != [Records.ServiceScenario.MANIFEST]:
			return {"error_code": "missing_content"}
		if not valid_campaign_id(data.campaign_id):
			return {"error_code": "invalid_campaign_id"}
		data.schema_version = 1
		return Records.unpack(data, false, false, [], {}, true)
	var recovery := {}
	if data.schema_version == 16:
		var record: Variant = data.history
		if (not record is Dictionary or record.size() != 3 or not record.get("previous") is Dictionary
				or record.get("previous_schema") not in ["2", "3", "4", "5", "6", "7", "8", "15"]
				or not record.get("recovery") is Dictionary or record.recovery.is_empty()):
			return {"error_code": "invalid_history"}
		recovery = record.recovery
		data.schema_version = record.previous_schema.to_int()
		data.history = record.previous
	# XP comes from prior validated observations and battle outcomes. Only the
	# first point purchase upgrades a voyage. Legacy records stay byte-stable.
	var skills: Array = []
	if data.schema_version == 15:
		var progress: Variant = data.history
		if (not progress is Dictionary or progress.size() != 3 or not progress.get("previous") is Dictionary
				or progress.get("previous_schema") not in ["7", "8"]
				or not progress.get("choices") is Array or progress.choices.is_empty()):
			return {"error_code": "invalid_history"}
		skills = progress.choices
		data.schema_version = progress.previous_schema.to_int()
		data.history = progress.previous
	# Refitting can upgrade any prior yard without adding intake damage or wrecks.
	var refits: bool = data.schema_version == 14
	if refits:
		if not data.content_manifest is Array or data.content_manifest.size() not in [2, 3, 4, 5, 6]:
			return {"error_code": "missing_content"}
		var prior_manifest_size: int = data.content_manifest.size() - 1
		data.schema_version = 8 + prior_manifest_size
	var salvage: bool = data.schema_version == 13
	var repairs: bool = salvage or data.schema_version == 12
	var plans: bool = repairs or data.schema_version == 11
	var personnel: bool = plans or data.schema_version == 10
	var yard: bool = personnel or data.schema_version == 9
	var battles: bool = data.schema_version == 8
	if yard:
		if (not data.history is Dictionary or data.history.size() != 2
				or not data.history.get("battles") is Array or not data.history.get("yard") is Dictionary):
			return {"error_code": "invalid_history"}
		data.schema_version = 1
	elif battles:
		var history: Variant = data.history
		if (not history is Dictionary or history.size() != 2 or not history.get("battles") is Array
				or history.get("base_schema") not in ["1", "2", "3", "4", "5", "6", "7"]):
			return {"error_code": "invalid_history"}
		data.schema_version = history.base_schema.to_int()
	var expected: Array
	if data.schema_version >= 4:
		if not data.world is Dictionary:
			return {"error_code": "invalid_world"}
		var generated: bool = data.world.get("galaxy") is Dictionary and data.world.galaxy.has("preset_id")
		expected = (Galaxy.GENERATED_MANIFEST if generated else Galaxy.MANIFEST).duplicate()
		if data.schema_version in [4, 6, 7] or data.world.has("navigation"):
			expected.append(TRAVEL_CONTENT)
		if data.schema_version >= 5:
			expected.append(LOGISTICS_CONTENT)
		if data.schema_version == 6 or (data.schema_version == 7 and data.world.has("local")):
			expected.append(LOCAL_CONTENT)
		if data.schema_version == 7:
			expected.append(SENSOR_CONTENT)
	else:
		expected = MANIFESTS[data.schema_version].duplicate()
	if yard:
		expected.append(YardScenario.MANIFEST)
		if personnel:
			expected.append(YardScenario.PERSONNEL)
		if plans:
			expected.append(YardScenario.COMMAND)
		if repairs:
			expected.append(YardScenario.SERVICE)
		if salvage:
			expected.append(YardScenario.SALVAGE)
		if refits:
			expected.append(YardScenario.REFIT)
	elif battles:
		expected.append(BATTLE_CONTENT)
	if not skills.is_empty():
		expected.append(World.Progression.MANIFEST)
	if not recovery.is_empty():
		expected.append(World.Recovery.MANIFEST)
	if not data.content_manifest is Array or data.content_manifest != expected:
		return {"error_code": "missing_content"}
	if not valid_campaign_id(data.campaign_id):
		return {"error_code": "invalid_campaign_id"}
	return Records.unpack(data, battles, yard, skills, recovery)
