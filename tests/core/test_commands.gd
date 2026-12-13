extends RefCounted

const World := preload("res://src/core/world_state.gd")


static func run(check: Callable) -> void:
	_test_setup(check)
	_test_contract(check)
	_test_batch(check)
	_test_replays(check)


static func _fixture() -> World:
	var world := World.new()
	world.create_character("captain")
	world.create_organisation("state")
	world.create_territory("state", "port")
	world.create_fleet("state", "captain", "delegated")
	world.create_fleet("state", "state", "reserve")
	world.create_ship("captain", "a")
	world.create_ship("captain", "b")
	world.create_ship("captain", "c")
	world.create_ship("state", "public_ship")
	world.assign_ship("c", "delegated")
	world.finish_setup()
	return world


static func _request(ids: Array, id: String = "batch", revision: int = 0) -> Dictionary:
	return {
		"id": id, "actor_id": "captain", "type": "assign_ships", "expected_revision": revision,
		"payload": {"fleet_id": "delegated", "ship_ids": ids},
	}


static func _snapshot(world: World) -> Array:
	return [
		world.revision(), world.entity("a"), world.entity("b"), world.entity("c"),
		world.entity("public_ship"), world.fleet_members("delegated"), world.fleet_members("reserve"),
	]


static func _reject(check: Callable, world: World, request: Variant, code: String,
		label: String, actor: String = "captain") -> void:
	var before := _snapshot(world)
	var result := world.submit(actor, request)
	var expected := {"accepted": false, "error_code": code, "revision": before[0], "events": []}
	check.call(result == expected and _snapshot(world) == before, label + " rejects without effects")


static func _test_setup(check: Callable) -> void:
	_reject(check, World.new(), _request(["a"]), "setup_incomplete", "Unfinished world")
	var world := _fixture()
	check.call(world.create_ship("captain").is_empty(), "Construction closes after setup")
	check.call(world.set_sovereign("port", "") == ERR_LOCKED
			and world.entity("port").sovereign_id == "state", "No direct sovereignty writes")
	check.call(world.assign_ship("a", "delegated") == ERR_LOCKED
			and world.entity("a").fleet_id == "", "No direct membership writes")


static func _test_contract(check: Callable) -> void:
	var world := _fixture()
	_reject(check, world, null, "invalid_command", "Null command")
	for field in _request(["a"]):
		var incomplete := _request(["a"])
		incomplete.erase(field)
		_reject(check, world, incomplete, "invalid_command", "Missing " + field)
	for pair in [["id", " "], ["actor_id", 1], ["type", null], ["extra", true],
			["expected_revision", -1], ["expected_revision", 0.0], ["expected_revision", false]]:
		var malformed := _request(["a"])
		malformed[pair[0]] = pair[1]
		_reject(check, world, malformed, "invalid_command", "Malformed " + pair[0])

	for payload in [null, {}, {"fleet_id": "delegated"}, {"ship_ids": ["a"]},
			{"fleet_id": 9, "ship_ids": ["a"]}, {"fleet_id": "delegated", "ship_ids": "a"},
			{"fleet_id": "delegated", "ship_ids": ["a"], "owner": "state"}]:
		var malformed := _request(["a"])
		malformed.payload = payload
		_reject(check, world, malformed, "invalid_payload", "Malformed payload %s" % [payload])

	var command := _request(["a"])
	command.type = "unrecognised"
	_reject(check, world, command, "unknown_command", "Unknown type")
	_reject(check, world, _request(["a"]), "invalid_actor", "Impersonation", "state")
	for actor in ["absent", "a"]:
		command = _request(["a"])
		command.actor_id = actor
		_reject(check, world, command, "invalid_actor", "Invalid actor " + actor, actor)
	for target in ["absent", "a"]:
		command = _request(["a"])
		command.payload.fleet_id = target
		_reject(check, world, command, "invalid_fleet", "Invalid fleet " + target)
	command = _request(["public_ship"])
	command.actor_id = "state"
	_reject(check, world, command, "not_controller", "Fleet owner without control", "state")
	_reject(check, world, _request(["a"], "future", 1), "stale_revision", "Future revision")


static func _test_batch(check: Callable) -> void:
	var world := _fixture()
	for ids in [[], ["a", null], ["a", " "], ["a", 2]]:
		_reject(check, world, _request(ids), "invalid_payload", "Invalid list %s" % [ids])
	for pair in [["a", "duplicate_ship"], ["missing", "invalid_ship"], ["reserve", "invalid_ship"],
			["public_ship", "not_owner"], ["c", "ship_unavailable"]]:
		_reject(check, world, _request(["a", pair[0]]), pair[1], "Second ship " + pair[0])

	var request := _request(["b", "a"])
	var result := world.submit("captain", request)
	check.call(result.accepted and result.error_code == "" and result.revision == 1
			and world.revision() == 1, "Corrected request commits once after rejection")
	check.call(world.entity("a").fleet_id == "delegated" and world.entity("b").fleet_id == "delegated"
			and world.fleet_members("delegated") == ["a", "b", "c"], "Commit both ships and index")
	check.call(world.entity("a").legal_owner_id == "captain"
			and world.entity("delegated").legal_owner_id == "state", "Preserve distinct owners")
	check.call(request.payload.ship_ids == ["b", "a"], "Validation preserves caller order")
	request.payload.ship_ids.clear()
	check.call(result.events == [{
		"id": "event_1", "tick": 0, "type": "ships_assigned",
		"entity_ids": ["delegated", "a", "b"],
		"payload": {"command_id": "batch", "actor_id": "captain"},
	}], "Emit one detached event with deterministic entity order")
	check.call(_fixture().submit("captain", _request(["a", "b"])) == result,
			"Equal batches in separate worlds return identical results")
	result.events[0].entity_ids.clear()
	check.call(world.fleet_members("delegated") == ["a", "b", "c"], "Event edits cannot edit state")


static func _test_replays(check: Callable) -> void:
	var world := _fixture()
	var first := _request(["a"])
	var accepted := world.submit("captain", first)
	world.finish_setup()
	_reject(check, world, first, "duplicate_command", "Exact replay after repeated setup close")
	_reject(check, world, _request(["b"], "batch", 1), "duplicate_command", "Reused ID, fresh payload")
	var other := _request(["public_ship"], "batch", 1)
	other.actor_id = "state"
	other.payload.fleet_id = "reserve"
	_reject(check, world, other, "duplicate_command", "Reused ID across actors", "state")
	_reject(check, world, _request(["b"], "next"), "stale_revision", "Stale writer")
	var second := world.submit("captain", _request(["b"], "next", 1))
	check.call(second.accepted and second.revision == 2 and world.revision() == 2
			and second.events.size() == 1 and second.events[0].id != accepted.events[0].id,
			"New command commits at the current revision with a unique event")
	_reject(check, world, first, "duplicate_command", "Replay across intervening commits")
	other.id = "state_batch"
	other.expected_revision = 2
	var third := world.submit("state", other)
	check.call(third.accepted and third.revision == 3 and world.fleet_members("reserve") == ["public_ship"],
			"Organisation may commit a distinct command on its own fleet")
