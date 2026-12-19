extends RefCounted

const Yard := preload("res://tests/core/test_shipyard.gd")
const Staff := preload("res://tests/core/test_personnel.gd")
const Tactical := preload("res://tests/battle/test_fleet_orders.gd")
const World := Yard.World
const Scenario := Yard.Scenario
const Codec := Yard.Codec
const Fleet := World.Yard.Fleet
const GOLDEN := "res://tests/fixtures/saves/v11.json"
const BOTH := ["sentinel", "wren"]
const ALPHA := {"fleet_id": "aurora", "slot": "alpha"}
const EDIT := {"fleet_id": "aurora", "group_id": "aurora_line", "name": "Vanguard", "stance": "engage"}


static func run(check: Callable) -> void:
	_metrics(check)
	_access(check)
	_templates(check)
	_encounter(check)
	_scale(check)
	_history(check)


static func _report(world: World, fleet: String = "aurora") -> Dictionary:
	return world.yard_view("player").fleets[fleet].command


static func _batch(ids: Array, group: String = "aurora_line") -> Dictionary:
	return {"fleet_id": "aurora", "group_id": group, "ship_ids": ids.duplicate()}


static func _request(world: World, kind: String, payload: Dictionary) -> Dictionary:
	return {"id": "plan_%d" % world.revision(), "type": kind, "actor_id": "player",
			"expected_revision": world.revision(), "payload": payload.duplicate(true)}


static func _order(world: World, kind: String, payload: Dictionary) -> bool:
	return world.submit("player", _request(world, kind, payload)).accepted


static func _metrics(check: Callable) -> void:
	var world: World = Scenario.create().world
	var before := world.campaign_hash()
	var r := _report(world)
	check.call(r.load == 7 and r.capacity == 7 and r.overload == 0 and r.period == 6,
			"At capacity, empty groups cost nothing")
	check.call(r.fuel_per_ly == 8 and r.supplies_per_day == 3 and r.range_ly == 15 and r.days == 10,
			"Use catalogue rates for both controlled ships")
	check.call(not world.yard_view("player").fleets.stock.has("command")
			and r.groups.aurora_line.is_read_only(), "No dealer plans or mutable views")
	var preview := world.preview_fleet("player", Fleet.ASSIGN, _batch(BOTH))
	check.call(preview.report.load == 8 and preview.report.is_read_only() and world.campaign_hash() == before,
			"Immutable preview does not spend a revision")
	var req := _request(world, Fleet.ASSIGN, _batch(BOTH))
	check.call(world.submit("player", req).accepted, "Batch includes a government ship under operational control")
	req.payload.ship_ids.clear()
	check.call(_report(world) == preview.report and world.snapshot().yard.moves[0].payload.ship_ids == BOTH,
			"Order journal and report independent of caller arrays")
	r = _report(world)
	check.call(r.delay == 1 and is_equal_approx(r.overload, 1.0 / 7) and r.range_ly == 15,
			"Overload slows coordination without changing range")
	check.call(_order(world, Fleet.ASSIGN, _batch(["wren"], "aurora_wing"))
			and _report(world).group_cost == 2 and _report(world).delay == 2, "Charge each nonempty group once")
	check.call(Staff._order(world, Staff.P.ASSIGN, "wren", "off_a")
			and Staff._order(world, Staff.P.ASSIGN, "aurora", "off_b")
			and _report(world).capacity == 14 and _report(world).delay == 0, "Officer bonuses counted once")
	check.call(Staff._order(world, Staff.P.DESIGNATE, "sentinel") and _report(world).capacity == 10,
			"Old captain bonus removed on flagship replacement")
	check.call(Yard._move(world, "lumen", "aurora").accepted and _report(world).range_ly == 12
			and _report(world).days == 7.5, "Buying a ship changes both endurance forecasts")
	check.call(Yard._move(world, "solace", "stock").accepted and _report(world, "meridian").days == 0
			and _report(world, "meridian").range_ly == 0, "No divide by zero for empty fleet")


static func _access(check: Callable) -> void:
	var world: World = Scenario.create().world
	for ids in [["wren", "solace"], ["sentinel", "atlas"], ["bad"], [null]]:
		Yard._reject(world, check, _request(world, Fleet.ASSIGN, _batch(ids)), "ship_unavailable")
	Yard._reject(world, check, _request(world, Fleet.ASSIGN, _batch([])), "invalid_payload")
	Yard._reject(world, check, _request(world, Fleet.ASSIGN, _batch(["wren", "wren"])), "duplicate_ship")
	Yard._reject(world, check, _request(world, Fleet.ASSIGN, _batch(BOTH, "meridian_line")), "invalid_group")
	var edit := EDIT.duplicate()
	edit.name = "wing"
	Yard._reject(world, check, _request(world, Fleet.EDIT, edit), "duplicate_name")
	edit.name = "Bad\nname"
	Yard._reject(world, check, _request(world, Fleet.EDIT, edit), "invalid_name")
	edit.stance = "other"
	Yard._reject(world, check, _request(world, Fleet.EDIT, edit), "invalid_group")
	var req := _request(world, Fleet.STORE, ALPHA)
	req.actor_id = "exchange"
	Yard._reject(world, check, req, "not_customer", "exchange")
	check.call(world.preview_fleet("exchange", Fleet.STORE, ALPHA) == {"error_code": "not_customer"},
			"Foreign preview reveals no data")
	for kind in [Fleet.STORE, Fleet.APPLY]:
		Yard._reject(world, check, _request(world, kind, {"fleet_id": "stock", "slot": "alpha"}), "invalid_fleet")
		Yard._reject(world, check, _request(world, kind, {"fleet_id": "aurora", "slot": "other"}), "invalid_slot")
	Yard._reject(world, check, _request(world, Fleet.APPLY, ALPHA), "empty_template")
	var stale := _request(world, Fleet.ASSIGN, _batch(BOTH))
	stale.id = "old"
	req = _request(world, Fleet.EDIT, EDIT)
	check.call(world.submit("player", req).accepted, "Edit doctrine and group name")
	Yard._reject(world, check, req, "duplicate_command")
	Yard._reject(world, check, stale, "stale_revision")


static func sample() -> World:
	# Keep the pre-repair opening for the historical byte fixture.
	var world: World = Scenario.create(false).world
	_order(world, Fleet.EDIT, EDIT)
	_order(world, Fleet.ASSIGN, _batch(BOTH))
	_order(world, Fleet.STORE, ALPHA)
	_order(world, Fleet.ASSIGN, _batch(["wren"], ""))
	_order(world, Fleet.APPLY, ALPHA)
	return world


static func _templates(check: Callable) -> void:
	var world := sample()
	check.call(_report(world).assignments.size() == 2 and _report(world).templates.alpha == "",
			"Template restores previous membership")
	var edit := EDIT.duplicate()
	edit.name = "Rear"
	edit.stance = "hold"
	_order(world, Fleet.EDIT, edit)
	_order(world, Fleet.ASSIGN, _batch(BOTH, ""))
	check.call(_report(world).group_cost == 0 and _report(world).assignments.is_empty(), "Ungroup selected ships")
	check.call(_order(world, Fleet.APPLY, ALPHA) and _report(world).groups.aurora_line.name == "Vanguard"
			and _report(world).groups.aurora_line.stance == "engage", "Template owns its copy of names and doctrine")
	check.call(Yard._move(world, "wren", "meridian").accepted and not _report(world).assignments.has("wren")
			and _report(world).capacity == 5 and _report(world, "meridian").assignments.is_empty(),
			"Remove departing flagship and group membership")
	Yard._reject(world, check, _request(world, Fleet.APPLY, ALPHA), "roster_changed")
	Yard._move(world, "lumen", "aurora")
	Yard._reject(world, check, _request(world, Fleet.APPLY, ALPHA), "incompatible_fit")
	check.call(_report(world).templates.alpha == "incompatible_fit", "Same-size incompatible roster explains rejection")
	check.call(Yard._move(world, "lumen", "stock").accepted and Yard._move(world, "wren", "aurora").accepted
			and _order(world, Fleet.APPLY, ALPHA) and world.entity("sentinel").legal_owner_id == "government"
			and world.yard_view("player").credits_cr == 100000, "Reapply only after compatible return, preserving title and cash")


static func _encounter(check: Callable) -> void:
	var world := sample()
	var sides := {"dawn": ["aurora"], "dusk": ["stock"]}
	check.call(world.reserve_encounter("trial", "reach", Vector2i.ZERO, sides, world.revision(), 0) == "",
			"Reserve current groups")
	for pair in [[Fleet.EDIT, EDIT], [Fleet.ASSIGN, _batch(BOTH)], [Fleet.STORE, ALPHA], [Fleet.APPLY, ALPHA]]:
		Yard._reject(world, check, _request(world, pair[0], pair[1]), "participant_reserved")
	world.advance_encounter("trial", "deploy", world.revision(), "deployment")
	world.advance_encounter("trial", "begin", world.revision(), "active")
	var encounter := world.encounter("trial")
	var spawns := {}
	var starts := {}
	var ends := {}
	for id in encounter.ships:
		spawns[id] = Tactical._ship(-300, spawns.size() * 60)
		starts[id] = {"hull": 100, "armour": 0, "ammo": {}}
		var live: bool = id == "sentinel"
		ends[id] = {"hull": 100 if live else 0, "armour": 0, "ammo": {},
				"status": "survived" if live else "disabled"}
	var orders := Tactical.Orders.new()
	check.call(orders.start(encounter, spawns, Tactical.ARENA, {"override": BOTH}) == "invalid_group",
			"Cannot override reserved group")
	check.call(orders.start(encounter, spawns, Tactical.ARENA) == "", "Use frozen plan after rejected start")
	var row: Dictionary = orders.observe("player").ships.wren
	check.call(row.group_id == "aurora_line" and row.kind == "engage" and row.planning_ticks == 7
			and orders.observe("exchange").ships.atlas.planning_ticks == 6, "Apply doctrine and scoped delay")
	check.call(orders.submit("player", Tactical._request("hold", "group", "aurora_line", Tactical.HOLD, 0)) == ""
			and orders.step(0) == "" and orders.observe("player").ships.sentinel.kind == "hold",
			"Saved group accepts tactical orders")
	var result := World.Result.new(encounter, "tactical", 60, "dawn", starts, ends)
	check.call(world.commit_battle(result, "finish", world.revision()).error_code == ""
			and _report(world).assignments == {"sentinel": "aurora_line"}
			and _report(world).load == 5 and _report(world).capacity == 5 and _report(world).range_ly == 24,
			"Disabled ship loses membership, command bonus and upkeep")
	Yard._reject(world, check, _request(world, Fleet.ASSIGN, _batch(BOTH)), "ship_unavailable")
	Yard._reject(world, check, _request(world, Fleet.APPLY, ALPHA), "roster_changed")
	_order(world, Fleet.ASSIGN, _batch(["sentinel"], "aurora_wing"))
	var loaded := Codec.decode(Codec.encode(world, Scenario.ID).text)
	check.call(loaded.error_code == "" and loaded.world.yard_view("player") == world.yard_view("player"),
			"Replay group changes before and after a battle")


static func _scale(check: Callable) -> void:
	var ids := []
	var hulls := {}
	var fits := {}
	var entities := {"aurora": {"controller_id": "player"}}
	for i in 100:
		var id := "unit_%03d" % i
		ids.append(id)
		hulls[id] = {"hull_class": "frigate", "id": "base:frigate_patrol", "fuel_per_ly": 3, "supplies_per_day": 1}
		fits[id] = {"s1": "base:laser_s"}
		entities[id] = {"fleet_id": "aurora"}
	var service := Fleet.new(Scenario.CONFIG.command, hulls, fits)
	var prepared := service.prepare(Fleet.ASSIGN, _batch(ids), "player", entities, {}, {})
	var report := service.view("aurora", ids, {"command_bonus": 0}, prepared.plan)
	check.call(report.assignments.size() == 100 and report.load == 301 and report.period == 9,
			"100-ship batch has capped penalty and no ownership cap")
	service.commit("aurora", prepared.plan)
	var stored := service.prepare(Fleet.STORE, ALPHA, "player", entities, {}, {})
	service.commit("aurora", stored.plan)
	check.call(service.prepare(Fleet.APPLY, ALPHA, "player", entities, {}, {}).plan.assignments.size() == 100,
			"Restore a hundred compatible hulls")
	fits.unit_010.s1 = "base:pd_s"
	check.call(service.prepare(Fleet.APPLY, ALPHA, "player", entities, {}, {}).error_code == "incompatible_fit",
			"Refuse equipment mismatch without silently changing fits")


static func _history(check: Callable) -> void:
	var world := sample()
	var saved := Codec.encode(world, Scenario.ID)
	check.call(saved.text == FileAccess.get_file_as_string(GOLDEN).strip_edges(), "Stable schema 11 bytes")
	var restored := Codec.decode(saved.text)
	check.call(restored.error_code == "" and restored.world.campaign_hash() == world.campaign_hash()
			and _report(restored.world) == _report(world), "Exact fleet save replay")
	for path in [Yard.GOLDEN, Staff.GOLDEN]:
		var old := Codec.decode(FileAccess.get_file_as_string(path))
		check.call(old.error_code == "" and _order(old.world, Fleet.STORE, ALPHA)
				and Codec.decode(Codec.encode(old.world, Scenario.ID).text).error_code == "", "Upgrade " + path)
	for fault in ["digest", "roster", "duplicate", "slot", "stance", "group", "downgrade", "manifest"]:
		var data: Dictionary = JSON.parse_string(saved.text)
		var yard: Dictionary = data.history.yard
		data.schema_version = 11
		match fault:
			"digest": yard.command_hash = "invalid"
			"roster": yard.moves[1].payload.ship_ids = ["solace"]
			"duplicate": yard.moves[1].payload.ship_ids = ["sentinel", "sentinel"]
			"slot": yard.moves[2].payload.slot = "beta"
			"stance": yard.moves[0].payload.stance = "hold"
			"group": yard.moves[1].payload.group_id = "meridian_line"
			"downgrade":
				data.schema_version = 10
				yard.erase("command_hash")
				data.content_manifest.pop_back()
			"manifest": data.content_manifest.pop_back()
		data.erase("checksum")
		data.checksum = JSON.stringify(data, "", true, true).sha256_text()
		var rejected := Codec.decode(JSON.stringify(data))
		check.call(rejected.error_code != "" and not rejected.has("world"), "Reject re-signed plan " + fault)
