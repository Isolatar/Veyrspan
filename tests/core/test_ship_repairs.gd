extends RefCounted

const Yard := preload("res://tests/core/test_shipyard.gd")
const Staff := preload("res://tests/core/test_personnel.gd")
const Fleet := preload("res://tests/core/test_fleet_command.gd")
const World := Yard.World
const Scenario := Yard.Scenario
const Codec := Yard.Codec
const R := World.Yard.Repairs
const GOLDEN := "res://tests/fixtures/saves/v12.json"
const FATIGUE := "structural_fatigue"
const BRACING := "fractured_bracing"


static func run(check: Callable) -> void:
	_jobs(check)
	_guards(check)
	_battles(check)
	_shortage(check)
	_history(check)


static func _request(world: World, kind: String, id: String = "solace", fault: String = FATIGUE) -> Dictionary:
	var payload := {"station_id": "haven", "ship_id": id}
	if kind == R.RESTORE:
		payload.fault_id = fault
	return Fleet._request(world, kind, payload)


static func _order(world: World, kind: String, id: String = "solace", fault: String = FATIGUE) -> bool:
	return world.submit("player", _request(world, kind, id, fault)).accepted


static func _hp(world: World, id: String = "solace") -> Dictionary:
	return world.yard_view("player").ships[id].service


static func _roundtrip(world: World, check: Callable) -> World:
	var saved := Codec.encode(world, Scenario.ID)
	var loaded := Codec.decode(saved.text)
	check.call(loaded.error_code == "" and loaded.world.campaign_hash() == world.campaign_hash()
			and loaded.world.yard_view("player") == world.yard_view("player"), "Exact repair history and pending work on load")
	return loaded.get("world", world)


static func _jobs(check: Callable) -> void:
	var world: World = Scenario.create().world
	var opening := _hp(world)
	check.call(opening.current == 540 and opening.maximum == 720 and opening.base == 900
			and opening.faults[FATIGUE].severity == 20, "Separate missing hull from fatigue")
	check.call(opening.faults[FATIGUE].quote.is_read_only() and not world.yard_view("player").ships.kite.has("service")
			and world.yard_view("exchange").is_empty(), "Scoped immutable service offers")
	check.call(opening.repair.after == 720 and opening.repair.supplies == 2 and opening.repair.duration == 60,
			"Round 180 HP up to two supplies")
	var request := _request(world, R.REPAIR)
	check.call(world.submit("player", request).accepted, "Book routine work")
	var view := world.yard_view("player")
	check.call(view.service.job.due_min == 60 and view.fleets.meridian.command.supplies == 18
			and view.fleets.meridian.command.days == 18 and view.credits_cr == 100000
			and view.ships.solace.service.current == 540, "Spend real fleet stores, defer repair")
	Yard._reject(world, check, request, "duplicate_command")
	Yard._reject(world, check, _request(world, R.RESTORE), "bay_occupied")
	Yard._reject(world, check, Yard._request(world, "solace", "aurora"), "in_service")
	Yard._reject(world, check, _request(world, R.FINISH, "wren"), "no_job")
	var sides := {"dawn": ["meridian"], "dusk": ["stock"]}
	check.call(world.reserve_encounter("trial", "reach", Vector2i.ZERO, sides, world.revision(), 0) == "in_service",
			"Ship in the bay cannot enter battle")
	world.advance_time(17)
	world = _roundtrip(world, check)
	check.call(_order(world, R.FINISH) and world.now_min() == 60, "Wait only the remaining 43 minutes")
	var routine := _hp(world)
	check.call(routine.current == 720 and routine.maximum == 720 and routine.faults.has(FATIGUE)
			and routine.history[0].supplies == 2, "Routine work retains permanent damage")
	Yard._reject(world, check, _request(world, R.REPAIR), "at_limit")
	Yard._reject(world, check, _request(world, R.FINISH), "no_job")
	check.call(_order(world, R.RESTORE), "Book specialist restoration")
	view = world.yard_view("player")
	check.call(view.credits_cr == 88000 and world.snapshot().yard.balances.exchange == 62000
			and view.service.components == 2 and view.service.job.due_min == 420
			and _hp(world).maximum == 720, "Pay once, conserve credits and reserve specialist time")
	world = _roundtrip(world, check)
	world.advance_time(380)
	check.call(_order(world, R.FINISH) and world.now_min() == 440 and _hp(world).current == 720
			and _hp(world).maximum == 900 and _hp(world).faults.is_empty(), "Collect late without repeating time or free HP")
	Yard._reject(world, check, _request(world, R.RESTORE), "missing_fault")
	check.call(_order(world, R.REPAIR) and _order(world, R.FINISH) and _hp(world).current == 900
			and _hp(world).history.size() == 3 and world.yard_view("player").credits_cr == 88000,
			"Separate final hull work and record each job")
	_roundtrip(world, check)
	check.call(opening.current == 540 and Fleet._report(Scenario.create().world, "meridian").supplies == 20,
			"Earlier observations and other sessions are unchanged")


static func _guards(check: Callable) -> void:
	var world: World = Scenario.create().world
	var request := _request(world, R.REPAIR)
	request.actor_id = "exchange"
	Yard._reject(world, check, request, "not_customer", "exchange")
	for pair in [["sentinel", "not_owner"], ["lumen", "not_controller"], ["unknown", "ship_unavailable"]]:
		Yard._reject(world, check, _request(world, R.REPAIR, pair[0]), pair[1])
	request = _request(world, R.RESTORE)
	request.payload.price_cr = 0
	Yard._reject(world, check, request, "invalid_payload")
	request = _request(world, R.REPAIR)
	request.payload.station_id = "away"
	Yard._reject(world, check, request, "yard_unavailable")
	Yard._reject(world, check, _request(world, R.RESTORE, "solace", BRACING), "missing_fault")
	var stale := _request(world, R.RESTORE)
	stale.id = "old"
	Yard._move(world, "argent", "meridian")
	Yard._move(world, "lumen", "aurora")
	Yard._reject(world, check, stale, "stale_revision")
	Yard._reject(world, check, _request(world, R.RESTORE), "insufficient_funds")
	check.call(_order(world, R.REPAIR), "Supplies can fund routine work despite credit shortfall")
	world.set_paused(true)
	Yard._reject(world, check, _request(world, R.FINISH), "clock_busy")
	world.set_paused(false)
	world.schedule_event(15, 1, "checkpoint")
	Yard._reject(world, check, _request(world, R.FINISH), "clock_busy")
	check.call(world.advance_time(15).events.size() == 1 and _order(world, R.FINISH)
			and world.now_min() == 60, "Waiting preserves scheduled work")
	world = Scenario.create().world
	world.advance_time(World.Clock.MAX_MINUTE - 30)
	Yard._reject(world, check, _request(world, R.REPAIR), "time_overflow")
	world = Scenario.create().world
	check.call(Yard._move(world, "lumen", "aurora").accepted and Yard._move(world, "solace", "stock").accepted
			and Yard._move(world, "solace", "meridian").accepted and _hp(world).current == 540
			and _hp(world).faults.has(FATIGUE), "Sale and repurchase preserve faults and condition")


static func _engage(world: World, check: Callable, fleet: String, ship: String, final_hp: int) -> void:
	var id := "battle_%d" % world.revision()
	var sides := {"dawn": [fleet], "dusk": ["stock"]}
	check.call(world.reserve_encounter(id, "reach", Vector2i.ZERO, sides, world.revision(), world.now_min()) == "",
			"Reserve serviceable ships")
	var reason := "not_owner" if world.entity(ship).legal_owner_id != "player" else "participant_reserved"
	Yard._reject(world, check, _request(world, R.REPAIR, ship), reason)
	world.advance_encounter(id, id + "_deploy", world.revision(), "deployment")
	world.advance_encounter(id, id + "_start", world.revision(), "active")
	var encounter := world.encounter(id)
	var starts := {}
	var ends := {}
	for member in encounter.ships:
		var row: Dictionary = encounter.ships[member]
		var hp: int = _hp(world, member).current if row.side == "dawn" else 100
		var before: Dictionary = row.get("condition", {"hull": hp, "armour": 12, "ammo": {"s1": 2}})
		starts[member] = before
		ends[member] = {"hull": final_hp if member == ship else hp, "armour": 8, "ammo": {"s1": 1},
				"status": "retreated" if row.side == "dusk" else "survived"}
		if member == ship:
			if final_hp == 0:
				ends[member].status = "disabled"
			check.call(before.hull == hp and row.get("service_hull", hp) == hp, "Encounter sees current repaired hull")
	var result := World.Result.new(encounter, "tactical", 60, "dawn", starts, ends)
	check.call(world.commit_battle(result, id + "_commit", world.revision()).error_code == "",
			"Settle damage against the current hull")


static func _battles(check: Callable) -> void:
	var world: World = Scenario.create().world
	var fit := world.ship_fit("wren")
	var title := world.entity("wren")
	_engage(world, check, "aurora", "wren", 600)
	var hp := _hp(world, "wren")
	check.call(hp.maximum == 800 and hp.faults[FATIGUE].source == world.snapshot().battles[0].result.result_id,
			"Major damage creates a typed fault linked to a real result")
	check.call(_order(world, R.REPAIR, "wren") and _order(world, R.FINISH, "wren"), "Repair battle damage")
	var state := world.battle_state("wren")
	check.call(state.hull == 800 and state.ammo.s1 == 1 and state.armour == 8 and state.xp == 1
			and world.snapshot().battles[0].result.ships.wren.hull == 600,
			"Repair preserves immutable battle record, ammunition, armour and XP")
	world = _roundtrip(world, check)
	_engage(world, check, "aurora", "wren", 400)
	hp = _hp(world, "wren")
	check.call(hp.maximum == 720 and hp.faults.size() == 2, "Multiply two fault penalties")
	check.call(_order(world, R.RESTORE, "wren", BRACING) and _order(world, R.FINISH, "wren")
			and _hp(world, "wren").maximum == 800 and _hp(world, "wren").faults.has(FATIGUE),
			"Remove only the selected fault")
	check.call(_order(world, R.RESTORE, "wren") and _order(world, R.FINISH, "wren")
			and world.entity("wren") == title and world.ship_fit("wren") == fit, "Veteran identity and fitting preserved")
	Yard._reject(world, check, _request(world, R.RESTORE), "insufficient_components")
	world = _roundtrip(world, check)
	_engage(world, check, "aurora", "wren", 0)
	Yard._reject(world, check, _request(world, R.REPAIR, "wren"), "ship_disabled")
	Yard._reject(world, check, _request(world, R.RESTORE, "wren"), "ship_disabled")
	_roundtrip(world, check)
	world = Scenario.create().world
	_engage(world, check, "meridian", "solace", 500)
	check.call(_hp(world).faults.size() == 1, "Minor damage does not add another fault")
	_roundtrip(world, check)


static func _shortage(check: Callable) -> void:
	var world: World = Scenario.create().world
	for cycle in 3:
		_engage(world, check, "meridian", "solace", 1)
		if cycle < 2:
			check.call(_order(world, R.REPAIR) and _order(world, R.FINISH), "Spend seven supplies on surviving ship")
	check.call(Fleet._report(world, "meridian").supplies == 6 and _hp(world).repair.supplies == 7
			and _hp(world).faults.size() == 2, "Repeated damage cannot stack duplicate faults")
	Yard._reject(world, check, _request(world, R.REPAIR), "insufficient_supplies")
	_roundtrip(world, check)


static func sample() -> World:
	var world: World = Scenario.create(true, false).world
	_order(world, R.REPAIR)
	_order(world, R.FINISH)
	_order(world, R.RESTORE)
	return world


static func _history(check: Callable) -> void:
	for path in [Yard.GOLDEN, Staff.GOLDEN, Fleet.GOLDEN]:
		var loaded := Codec.decode(FileAccess.get_file_as_string(path))
		check.call(loaded.error_code == "" and _hp(loaded.world).current == 900 and _hp(loaded.world).faults.is_empty()
				and Codec.encode(loaded.world, Scenario.ID).text == FileAccess.get_file_as_string(path).strip_edges(),
				"Legacy yard has no new intake damage or rewrites " + path)
	var saved := Codec.encode(sample(), Scenario.ID)
	check.call(saved.text == FileAccess.get_file_as_string(GOLDEN).strip_edges(), "Stable schema 12 in-progress job")
	for fault in ["digest", "early", "future", "shape", "source", "amount", "opening", "recipe", "ship", "manifest", "legacy"]:
		var data: Dictionary = JSON.parse_string(saved.text)
		var yard: Dictionary = data.history.yard
		data.schema_version = 12
		match fault:
			"digest": yard.service.digest = "bad"
			"early": yard.moves[1].minute = "59"
			"future": yard.moves[2].minute = "61"
			"shape": yard.moves[1].minute = "060"
			"source": yard.moves[0].payload.station_id = "other"
			"amount": yard.balances.player = "100000"
			"opening": yard.service.opening = false
			"recipe": yard.moves[2].payload.fault_id = BRACING
			"ship": yard.moves[1].payload.ship_id = "wren"
			"manifest": data.content_manifest.pop_back()
			"legacy": yard.service.legacy_battles = "1"
		data.erase("checksum")
		data.checksum = JSON.stringify(data, "", true, true).sha256_text()
		var rejected := Codec.decode(JSON.stringify(data))
		check.call(rejected.error_code != "" and not rejected.has("world"), "Reject re-signed service " + fault)
