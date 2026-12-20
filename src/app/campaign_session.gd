class_name CampaignSession
extends RefCounted
## Trusted application boundary. An empty session owns no campaign.

signal report_ready

const World := preload("res://src/core/world_state.gd")
const Duel := preload("res://src/app/haven_duel.gd")
const YardScenario := preload("res://src/sim/shipyard_scenario.gd")
const Generator := preload("res://src/sim/galaxy_generator.gd")
const Starter := preload("res://src/sim/starter_scenario.gd")
const Saves := preload("res://src/persistence/save_repository.gd")
const QUICK_SLOT := "navigation"
const VOYAGE := "hearth_voyage"
# Public navigation bulletin in the playable ten-system opening.
const CHARTED_STORMS := [Vector2i(-3, -2)]

var _reports: Array[Dictionary] = []
var _world: World
var _campaign_id := ""
var _recovery_error := ""


func campaign_id() -> String:
	return _campaign_id


## For headless replay and diagnostics. Views must not receive the underlying state.
func campaign_hash() -> String:
	return _world.campaign_hash() if _world != null else ""


## Trusted setup transfers ownership only at a committed boundary.
func activate(id: String, candidate: World) -> String:
	if not Saves.Codec.valid_campaign_id(id):
		return "invalid_campaign_id"
	if candidate == null or not candidate.can_save() or (_world != null and not _world.can_save()):
		return "not_at_boundary"
	if (_world != null and _world.is_ironman() and _campaign_id == id
			and not candidate.continues_ironman(_world)):
		return "ironman_rollback"
	_campaign_id = id
	_recovery_error = ""
	_reports.clear()
	_world = candidate
	return ""


## Explicit scenario start. The title screen never calls this automatically.
func start_fixture(id: String, defeat: String = World.Recovery.STANDARD, ironman: bool = false) -> Dictionary:
	if not World.Recovery.PRESETS.has(defeat):
		return {"error_code": "invalid_defeat_preset"}
	if ironman and Saves.load_slot(Saves.ironman_slot(id)).error_code != "not_found":
		return {"error_code": "ironman_exists"}
	var result := Starter.load_fixture(defeat, ironman)
	if not result.error_code.is_empty():
		return result
	return {"error_code": activate(id, result.world)}


func start_generated(id: String, preset_id: Variant, campaign_seed: Variant,
		defeat: String = World.Recovery.STANDARD, ironman: bool = false) -> Dictionary:
	if not World.Recovery.PRESETS.has(defeat):
		return {"error_code": "invalid_defeat_preset"}
	if not Saves.Codec.valid_campaign_id(id):
		return {"error_code": "invalid_campaign_id"}
	if ironman and Saves.load_slot(Saves.ironman_slot(id)).error_code != "not_found":
		return {"error_code": "ironman_exists"}
	var result := Generator.generate(preset_id, campaign_seed, defeat, ironman)
	if not result.error_code.is_empty():
		return result
	return {"error_code": activate(id, result.world)}


func save_slot(slot: String) -> Dictionary:
	if _world == null:
		return {"error_code": "no_campaign"}
	return Saves.save_slot(slot, _world, _campaign_id)


## A backup can belong to another campaign. Require the selected identity even on recovery.
func load_slot(slot: String, expected_id: String) -> Dictionary:
	var result := Saves.load_slot(slot)
	if not result.error_code.is_empty():
		return result
	var candidate: World = result.world
	result.erase("world")
	if (result.campaign_id != expected_id
			or (expected_id == YardScenario.ID and candidate.yard_view("player").is_empty())):
		result.error_code = "unexpected_campaign"
		return result
	result.error_code = activate(expected_id, candidate)
	if result.error_code.is_empty() and result.source == "backup":
		_recovery_error = result.primary_error
	return result


func take_recovery_error() -> String:
	var issue := _recovery_error
	_recovery_error = ""
	return issue


## Only a trusted caller can supply the actor independently of the command.
func submit(actor_id: String, request: Variant, known_storms: Array = []) -> Dictionary:
	if _world == null:
		return World.Command.rejected(0, "no_campaign")
	var receipt := _world.submit(actor_id, request, known_storms)
	if receipt.accepted and request.type == World.Recovery.RESCUE and _world.is_ironman():
		receipt.checkpoint_error = save_slot(Saves.ironman_slot(_campaign_id)).error_code
	return receipt


## Service-only transfer. Views cannot supply the inventory.
func resupply(actor_id: String, request: Variant, stock: Dictionary) -> Dictionary:
	if _world == null:
		return World.Command.rejected(0, "no_campaign")
	return _world.resupply(actor_id, request, stock)


func preview_route(actor_id: String, fleet_id: String, points: Variant, known_storms: Array = []) -> Dictionary:
	if _world == null:
		return {"error_code": "no_campaign"}
	return _world.preview_route(actor_id, fleet_id, points, known_storms)


func navigation(actor_id: String, fleet_id: String) -> Dictionary:
	if _world == null:
		return {"error_code": "no_campaign"}
	return _world.navigation(actor_id, fleet_id)


## Simulation-only policy input. Never derive this from a player command.
func set_docking_hostility(controller_id: String, hostile: bool) -> Dictionary:
	if _world == null:
		return {"error_code": "no_campaign"}
	return _world.set_docking_hostility(controller_id, hostile)


func local_status(actor_id: String, fleet_id: String) -> Dictionary:
	if _world == null:
		return {"error_code": "no_campaign"}
	return _world.local_status(actor_id, fleet_id)


func station_access(actor_id: String, fleet_id: String, station_id: String) -> Dictionary:
	if _world == null:
		return {"error_code": "no_campaign"}
	return _world.station_access(actor_id, fleet_id, station_id)


func advance_time(minutes: int) -> Dictionary:
	if _world == null:
		return {"error": ERR_UNCONFIGURED, "events": [], "backlog": false}
	return _world.advance_time(minutes)


## The current single-player opening has one trusted identity. Never accept
## the observer, a stock ledger or hidden chart data from the map.
func _bulletin() -> Array:
	return CHARTED_STORMS if _campaign_id == VOYAGE else []


func player_recovery() -> Dictionary:
	return _world.player_recovery("player") if _world != null else {}


func rescue_flagship(result_id: String, revision: int, minute: int) -> Dictionary:
	return submit("player", {"id": "rescue_%d" % revision, "type": World.Recovery.RESCUE,
			"actor_id": "player", "expected_revision": revision,
			"payload": {"result_id": result_id, "expected_min": minute}})


func player_reputation() -> Dictionary:
	return _world.player_reputation("player") if _world != null else {}


func player_progression() -> Dictionary:
	return _world.player_progression("player") if _world != null else {}


func learn_skill(skill_id: String, revision: int) -> Dictionary:
	return submit("player", {"id": "skill_%d" % revision, "type": World.Progression.LEARN,
			"actor_id": "player", "expected_revision": revision, "payload": {"skill_id": skill_id}})


func player_yard() -> Dictionary:
	return _world.yard_view("player") if _world != null else {}


func preview_refit(payload: Dictionary) -> Dictionary:
	if _world == null:
		return {"error_code": "yard_unavailable"}
	return _world.preview_refit("player", payload)


func fight_at_haven(ship: String, revision: int) -> Dictionary:
	if _world == null or _campaign_id != YardScenario.ID:
		return {"error_code": "yard_unavailable"}
	var result := Duel.run(_world, ship, revision)
	if result.error_code != "":
		return result
	_world = result.world
	_reports.append(result.report)
	report_ready.emit()
	return {"error_code": ""}


func preview_salvage(kind: String, payload: Dictionary) -> Dictionary:
	if _world == null:
		return {"error_code": "yard_unavailable"}
	return _world.preview_salvage("player", kind, payload)


func preview_fleet(kind: String, payload: Dictionary) -> Dictionary:
	if _world == null:
		return {"error_code": "yard_unavailable"}
	return _world.preview_fleet("player", kind, payload)


func yard_order(kind: String, payload: Dictionary, revision: int) -> Dictionary:
	if kind not in World.Yard.ACTIONS:
		return World.Command.rejected(revision, "unknown_command")
	return submit("player", {"id": "yard_%d" % revision, "actor_id": "player",
			"type": kind, "expected_revision": revision, "payload": payload})


func player_map() -> Dictionary:
	return _world.chart("player", _bulletin()) if _world != null else {"error_code": "no_campaign"}


func player_preview(points: Array) -> Dictionary:
	return preview_route("player", "player_fleet", points, _bulletin())


func player_order(kind: String, fields: Dictionary, revision: int, minute: int) -> Dictionary:
	var payload := {"fleet_id": "player_fleet", "expected_min": minute}
	payload.merge(fields)
	return submit("player", {"id": "helm_%d" % revision, "actor_id": "player",
			"type": kind, "expected_revision": revision, "payload": payload}, _bulletin())


func pause_campaign(value: bool) -> void:
	if _world != null:
		_world.set_paused(value)


func has_quicksave() -> bool:
	var path := Saves.DIRECTORY.path_join("slot_" + QUICK_SLOT + ".json")
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


## The session owns the player identity. A view receives only committed,
## controller-scoped reports. Loading a save does not replay notifications.
func commit_battle(result: World.Result, command_id: String, expected_revision: int) -> Dictionary:
	if _world == null:
		return {"error_code": "no_campaign"}
	var receipt := _world.commit_battle(result, command_id, expected_revision)
	if receipt.error_code.is_empty():
		var view := World.Result.report(result.record(), "player")
		if not view.is_empty():
			_world.set_paused(true)
			if _world.is_ironman():
				receipt.checkpoint_error = save_slot(Saves.ironman_slot(_campaign_id)).error_code
			_reports.append(view)
			report_ready.emit()
	return receipt


func take_report() -> Dictionary:
	return {} if _reports.is_empty() else _reports.pop_front()
