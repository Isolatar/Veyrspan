extends RefCounted

const Repairs := preload("res://tests/core/test_ship_repairs.gd")
const Fleet := Repairs.Fleet
const Yard := Repairs.Yard
const World := Yard.World
const Scenario := Yard.Scenario
const Codec := Yard.Codec
const S := World.Yard.Salvage
const GOLDEN := "res://tests/fixtures/saves/v13.json"
const PARTS := {"fleet_id": "aurora", "wreck_id": "haven_01", "items": ["frames", "reactor"]}
const TOW := {"fleet_id": "aurora", "wreck_id": "haven_02"}


static func run(check: Callable) -> void:
	_claims(check)
	_limits(check)
	_battles(check)
	_history(check)


static func _claims(check: Callable) -> void:
	var world: World = Scenario.create().world
	var opening := world.yard_view("player")
	var lots: Dictionary = opening.salvage.wrecks.haven_01.lots
	check.call(lots.is_read_only() and opening.salvage.wrecks.size() == 2 and not opening.ships.has("moth")
			and world.yard_view("exchange").is_empty(), "Surveyed releases are separate from trade and private")
	check.call(S.recommend(lots, 24, false) == ["reactor", "shield"]
			and S.recommend(lots, 24, true) == PARTS.items and S.recommend(lots, 5, true).is_empty(),
			"Automatic priorities respect limited space")
	var count := world.entity_count()
	var plan := world.preview_salvage("player", S.STRIP, PARTS)
	check.call(plan.is_read_only() and plan.cargo == 20 and plan.supplies == 2 and plan.capacity == 24
			and world.revision() == 0, "Preview has no side effects")
	var request := Fleet._request(world, S.STRIP, PARTS)
	check.call(world.submit("player", request).accepted, "Commit selected lots")
	request.payload.items.clear()
	var view := world.yard_view("player")
	check.call(view.service.components == 9 and view.salvage.equipment == {"base:reactor_standard": 1}
			and view.fleets.aurora.command.supplies == 28 and view.credits_cr == 100000
			and world.ship_fit("moth").is_empty() and view.salvage.claimed == 1, "Pay once and retire stripped hull")
	Yard._reject(world, check, request, "duplicate_command")
	world = Repairs._roundtrip(world, check)
	Yard._reject(world, check, Fleet._request(world, S.STRIP, PARTS), "wreck_unavailable")
	Yard._reject(world, check, Fleet._request(world, S.RECOVER, {"fleet_id": "meridian", "wreck_id": "haven_01"}),
			"wreck_unavailable")
	var fit := world.ship_fit("relay")
	check.call(Fleet._order(world, S.RECOVER, TOW), "Tow the remaining hull")
	view = world.yard_view("player")
	check.call(view.salvage.wrecks.is_empty() and view.salvage.claimed == 2 and view.service.components == 9
			and view.salvage.equipment.size() == 1 and view.fleets.aurora.command.supplies == 23
			and world.snapshot().yard.balances == {"player": 91000, "exchange": 59000}, "Conserve credits, no free loot")
	check.call(world.entity_count() == count and world.fleet_members("aurora").has("relay")
			and world.entity("relay").legal_owner_id == "player" and world.ship_fit("relay") == fit
			and view.ships.relay.personnel.count == 0 and view.ships.relay.service.current == 160
			and view.ships.relay.service.maximum == 640, "Transfer original fitted hull with fatigue and no free crew")
	Yard._reject(world, check, Fleet._request(world, S.RECOVER, TOW), "wreck_unavailable")
	check.call(Repairs._order(world, Repairs.R.RESTORE, "relay") and Repairs._order(world, Repairs.R.FINISH, "relay")
			and Repairs._order(world, Repairs.R.RESTORE) and world.yard_view("player").service.components == 1,
			"Recovered components fund a second specialist restoration")
	Repairs._roundtrip(world, check)


static func _limits(check: Callable) -> void:
	var world: World = Scenario.create().world
	for pair in [[[], "empty_selection"], [["drive", 1], "invalid_selection"], [["reactor", "reactor"], "invalid_selection"],
			[["fake"], "invalid_selection"], [["drive", "reactor"], "cargo_full"]]:
		var payload := PARTS.duplicate()
		payload.items = pair[0]
		Yard._reject(world, check, Fleet._request(world, S.STRIP, payload), pair[1])
	var request := Fleet._request(world, S.RECOVER, TOW)
	request.payload.price_cr = 1
	Yard._reject(world, check, request, "invalid_payload")
	request = Fleet._request(world, S.RECOVER, TOW)
	request.actor_id = "exchange"
	Yard._reject(world, check, request, "not_customer", "exchange")
	request = Fleet._request(world, S.RECOVER, TOW)
	request.payload.fleet_id = "stock"
	Yard._reject(world, check, request, "not_controller")
	var stale := Fleet._request(world, S.STRIP, PARTS)
	Yard._move(world, "solace", "aurora")
	Yard._reject(world, check, stale, "stale_revision")
	Yard._reject(world, check, Fleet._request(world, S.RECOVER, TOW), "fleet_full")
	check.call(world.yard_view("player").fleets.meridian.salvage_capacity == 0, "Empty fleet cannot haul parts")
	var sides := {"dawn": ["aurora"], "dusk": ["stock"]}
	check.call(world.reserve_encounter("pending", "reach", Vector2i.ZERO, sides, world.revision(), 0) == "",
			"Reserve the hauling fleet")
	Yard._reject(world, check, Fleet._request(world, S.STRIP, PARTS), "participant_reserved")
	world = Scenario.create().world
	world.advance_time(719)
	check.call(world.preview_salvage("player", S.STRIP, PARTS).error_code == "", "Last minute is available")
	world.advance_time(1)
	Yard._reject(world, check, Fleet._request(world, S.STRIP, PARTS), "wreck_expired")
	world.advance_time(720)
	Yard._reject(world, check, Fleet._request(world, S.RECOVER, TOW), "wreck_expired")
	check.call(world.yard_view("player").salvage.expired == 2, "Both unclaimed wrecks expire")
	Repairs._roundtrip(world, check)
	world = Scenario.create().world
	for i in 2:
		Repairs._engage(world, check, "meridian", "solace", 1)
		check.call(Repairs._order(world, Repairs.R.REPAIR) and Repairs._order(world, Repairs.R.FINISH), "Spend supplies")
	check.call(Fleet._order(world, S.STRIP, {"fleet_id": "meridian", "wreck_id": "haven_01", "items": ["drive"]}),
			"Take one manually selected lot")
	Yard._reject(world, check, Fleet._request(world, S.RECOVER, {"fleet_id": "meridian", "wreck_id": "haven_02"}),
			"insufficient_supplies")
	world = Scenario.create().world
	Yard._move(world, "lumen", "aurora")
	Yard._move(world, "argent", "meridian")
	check.call(Fleet._order(world, S.RECOVER, {"fleet_id": "meridian", "wreck_id": "haven_02"}),
			"Tow into last free berth")
	Repairs._engage(world, check, "aurora", "wren", 0)
	var own := {"fleet_id": "aurora", "wreck_id": world.battle_state("wren").wreck_id}
	Yard._reject(world, check, Fleet._request(world, S.RECOVER, own), "insufficient_funds")


static func _battles(check: Callable) -> void:
	var world: World = Scenario.create().world
	var fit := world.ship_fit("wren")
	world.advance_time(83)
	Repairs._engage(world, check, "aurora", "wren", 0)
	var key: String = world.battle_state("wren").wreck_id
	check.call(world.yard_view("player").salvage.wrecks[key].expires_min == world.now_min() + 1440,
			"Expiry begins at actual battle settlement")
	world = Repairs._roundtrip(world, check)
	check.call(Fleet._order(world, S.RECOVER, {"fleet_id": "aurora", "wreck_id": key}), "Recover personal casualty")
	var state := world.battle_state("wren")
	check.call(state.hull == 200 and state.status == "recovered" and state.xp == 1 and state.ammo.s1 == 1
			and state.armour == 8 and world.ship_fit("wren") == fit
			and world.snapshot().battles[0].result.ships.wren.wreck_id == key, "Preserve history, XP, armour and ammunition")
	world = Repairs._roundtrip(world, check)
	Repairs._engage(world, check, "aurora", "wren", 0)
	var next: String = world.battle_state("wren").wreck_id
	check.call(next != key and Fleet._order(world, S.STRIP, {"fleet_id": "meridian", "wreck_id": next,
			"items": ["reactor"]}) and not world.fleet_members("aurora").has("wren"), "New loss creates a distinct wreck")
	Repairs._roundtrip(world, check)
	world = Scenario.create(false).world
	Repairs._engage(world, check, "aurora", "sentinel", 0)
	check.call(world.yard_view("player").salvage.wrecks.is_empty(), "No government claims or retroactive intake")
	Repairs._roundtrip(world, check)


static func sample() -> World:
	var world: World = Scenario.create().world
	Fleet._order(world, S.STRIP, PARTS)
	Fleet._order(world, S.RECOVER, TOW)
	return world


static func _history(check: Callable) -> void:
	var previous := FileAccess.get_file_as_string(Repairs.GOLDEN).strip_edges()
	var old := Codec.decode(previous)
	check.call(old.error_code == "" and old.world.yard_view("player").salvage.wrecks.is_empty()
			and Codec.encode(old.world, Scenario.ID).text == previous, "Version 12 stays byte stable")
	var saved := Codec.encode(sample(), Scenario.ID)
	check.call(saved.text == FileAccess.get_file_as_string(GOLDEN).strip_edges(), "Stable schema 13 claims")
	for fault in ["digest", "duplicate", "extra", "opening", "legacy", "time", "future", "manifest", "lots"]:
		var data: Dictionary = JSON.parse_string(saved.text)
		var yard: Dictionary = data.history.yard
		data.schema_version = 13
		match fault:
			"digest": yard.salvage.digest = "bad"
			"duplicate": yard.moves[1].payload.wreck_id = "haven_01"
			"extra": yard.moves[1].payload.supplies = 0
			"opening": yard.salvage.opening = false
			"legacy": yard.salvage.legacy_battles = "1"
			"time": yard.salvage.settled_at.append("1")
			"future": yard.moves[1].minute = "1"
			"manifest": data.content_manifest.pop_back()
			"lots": yard.moves[0].payload.items = ["drive"]
		data.erase("checksum")
		data.checksum = JSON.stringify(data, "", true, true).sha256_text()
		var rejected := Codec.decode(JSON.stringify(data))
		check.call(rejected.error_code != "" and not rejected.has("world"), "Reject re-signed salvage " + fault)
