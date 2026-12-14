class_name CampaignSession
extends RefCounted
## Trusted application boundary. An empty session owns no campaign.

const World := preload("res://src/core/world_state.gd")
const Generator := preload("res://src/sim/galaxy_generator.gd")
const Starter := preload("res://src/sim/starter_scenario.gd")
const Saves := preload("res://src/persistence/save_repository.gd")

var _world: World
var _campaign_id := ""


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
	_campaign_id = id
	_world = candidate
	return ""


## Explicit trusted test start. The title screen never calls this automatically.
func start_fixture(id: String) -> Dictionary:
	var result := Starter.load_fixture()
	if not result.error_code.is_empty():
		return result
	return {"error_code": activate(id, result.world)}


func start_generated(id: String, preset_id: Variant, campaign_seed: Variant) -> Dictionary:
	if not Saves.Codec.valid_campaign_id(id):
		return {"error_code": "invalid_campaign_id"}
	var result := Generator.generate(preset_id, campaign_seed)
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
	if result.campaign_id != expected_id:
		result.error_code = "unexpected_campaign"
		return result
	result.error_code = activate(expected_id, candidate)
	return result


## Only a trusted caller can supply the actor independently of the command.
func submit(actor_id: String, request: Variant, known_storms: Array = []) -> Dictionary:
	if _world == null:
		return World.Command.rejected(0, "no_campaign")
	return _world.submit(actor_id, request, known_storms)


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
