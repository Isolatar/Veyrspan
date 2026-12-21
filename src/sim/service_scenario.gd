extends RefCounted
## Dedicated service exercise. The same opening roster is used on replay.

const World := preload("res://src/core/world_state.gd")
const Service := World.Service
const MANIFEST := "base:faction_service@1"
const OFFICER := "player"
const PERSONAL := "independent"
const FLEETS := {"alliance": "watch", "directorate": "pike", "consortium": "swift"}
const SHIPS := {"watch": "warden", "pike": "needle", "swift": "lantern", PERSONAL: "wren"}
const FUNDS := {"alliance": 4000, "directorate": 2400, "consortium": 600}


static func populate(world: World) -> bool:
	world.create_character(OFFICER)
	for faction in FLEETS:
		world.create_organisation(faction)
		world.create_fleet(faction, faction, FLEETS[faction])
	world.create_territory("alliance", "vs_01")
	world.create_fleet(OFFICER, OFFICER, PERSONAL)
	for fleet in SHIPS:
		var owner: String = world.entity(fleet).legal_owner_id
		if world.assign_ship(world.create_ship(owner, SHIPS[fleet]), fleet) != OK:
			return false
	return world.configure_service(OFFICER, PERSONAL, FLEETS, FUNDS)


static func create() -> World:
	var world := World.new(42)
	return world if populate(world) and world.finish_setup() else null


static func order(world: World, kind: String, fields: Dictionary = {}, actor := OFFICER) -> String:
	var payload := {"minute": world.now_min()}
	payload.merge(fields)
	var request := {"id": "service_%d" % world.revision(), "actor_id": actor, "type": kind,
			"expected_revision": world.revision(), "payload": payload}
	return world.submit(actor, request).error_code
