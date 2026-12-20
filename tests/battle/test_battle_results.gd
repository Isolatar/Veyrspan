extends RefCounted

const Session := preload("res://src/app/campaign_session.gd")
const World := Session.World
const Codec := Session.Saves.Codec
const Result := World.Result
const Auto := preload("res://src/battle/auto_resolver.gd")
const Harness := preload("res://tests/battle/test_battle_flow.gd")
const Fixtures := Harness.Fixtures
const Encounters := preload("res://tests/battle/test_encounters.gd")
const GOLDEN := "res://tests/fixtures/saves/v8.json"


## Save and reload the registered patrol before detection. The playable
## voyage still contains only the signal until production opponents exist.
static func cinder(session: Session, defeat: bool = false, preset: String = World.Recovery.STANDARD,
		ironman: bool = false, campaign_id: String = "contact") -> Dictionary:
	var world := World.new(42)
	var data: Dictionary = Session.Starter.read_template().data
	Session.Starter._populate(world, data)
	Encounters._fleet(world, "test_patrol", data.hostile.id, 3)
	world.finish_setup(data, Session.Starter.Galaxy.starting_catalogue().registry, preset, ironman)
	session.activate(campaign_id, world)
	session.player_order("set_course", {"waypoints_mly": [Vector2i(7000, 13000)]}, 0, 0)
	session.advance_time(886)
	session.player_order("move_local", {"target_km": Vector2i(6000, 0)}, 1, 886)
	session.advance_time(3)
	session.pause_campaign(true)
	var save := Codec.encode(world, campaign_id)
	var loaded := Codec.decode(save.text)
	if loaded.error_code != "" or loaded.world.campaign_hash() != world.campaign_hash():
		return {}
	world = loaded.world
	session.activate(campaign_id, world)
	var position: Vector2i = session.player_map().local.position_km
	var sides := {"blue": ["player_fleet"], "red": ["test_patrol"]}
	world.reserve_encounter("contact_1", data.hostile.system_id, position, sides, 2, 889, 1)
	world.advance_encounter("contact_1", "deploy", 3, "deployment")
	world.advance_encounter("contact_1", "start", 4, "active")
	var encounter := world.encounter("contact_1")
	var fits := {}
	for id in encounter.ships:
		var fit := Fixtures._fit()
		fit.hull = 100 if id == data.player.ship_id else 10
		fit.armour = 20 if id == data.player.ship_id else 0
		fit.mounts["front"] = Fixtures._slot()
		if defeat and id == data.player.ship_id:
			fit.hull = 10
			fit.armour = 0
			fit.mounts.clear()
		fits[id] = fit
	var result := Auto.resolve(encounter, Fixtures._catalogue(), fits)
	return {"world": world, "result": result}


static func _duel(mode: String, mutual: bool = false) -> Dictionary:
	var f := Harness._fixture(1, false)
	f.fits.a.mounts["front"] = Fixtures._slot()
	f.fits.b.hull = 10
	if mutual:
		f.fits.b.mounts["front"] = Fixtures._slot()
		f.fits.a.hull = 10
	if mode == "delegated":
		f.result = Auto.resolve(f.encounter, Fixtures._catalogue(), f.fits)
	else:
		Harness._start(f)
		_focus(f.sim, "blue", "a", "b")
		if mutual:
			_focus(f.sim, "red", "b", "a")
		f.sim.set_speed(1)
		f.sim.advance(0)
		f.result = f.sim.result()
	return f


static func run(check: Callable) -> void:
	_contract(check)
	_delegation(check)
	_conservation(check)
	_clock(check)
	_ownership(check)
	_round_trip(check)
	_continuation(check)


static func _contract(check: Callable) -> void:
	var trial := Harness._fixture()
	Harness._start(trial)
	check.call(trial.sim.result() == null and trial.world.commit_battle(null, "done", 3).error_code
			== "unfinished_battle", "Cannot settle an ongoing battle")
	for mutual in [false, true]:
		var tactical := _duel("tactical", mutual)
		var delegated := _duel("delegated", mutual)
		check.call(tactical.result.record().ships == delegated.result.record().ships
				and tactical.result.record().winner == delegated.result.record().winner,
				"Controlled tactical and delegated outcomes agree per ship")
		for f in [tactical, delegated]:
			var world: World = f.world
			var result: Result = f.result
			var record := result.record()
			var before := world.campaign_hash()
			check.call(record.is_read_only() and record.ships.a.ammo.is_read_only(),
					"Immutable resolution data")
			check.call(world.commit_battle(result, "done", 2).error_code == "stale_revision"
					and world.commit_battle(result, "begin", 3).error_code == "duplicate_command"
					and world.campaign_hash() == before, "Commit guards precede changes")
			var other := _duel("tactical", mutual)
			check.call(world.commit_battle(other.result, "done", 3).error_code == "invalid_result"
					and world.campaign_hash() == before, "Reject a result from another world with matching IDs")
			check.call(world.commit_battle(result, "done", 3).error_code.is_empty() and world.can_save()
					and world.revision() == 4 and world.encounter("trial").is_empty()
					and world.encounter_for("a").is_empty() and world.encounter_for("red_fleet").is_empty(),
					"One commit releases all locks")
			var a := world.battle_state("a")
			var b := world.battle_state("b")
			check.call(a.xp == 1 and a.ammo.front == 2 and b.hull == 0 and b.status == "disabled"
					and b.wreck_id.begins_with("wreck_") and b.wreck_id != a.wreck_id, "Apply losses, XP and unique wrecks")
			check.call(a.status == ("disabled" if mutual else "survived") and world.now_min() == 1,
					"Resolve simultaneous or one-sided losses")
			var after := world.campaign_hash()
			a.xp = 200
			check.call(world.commit_battle(result, "again", 4).error_code == "duplicate_result"
					and world.commit_battle(result, "done", 3).error_code == "duplicate_result"
					and world.campaign_hash() == after, "Repeated result never grants duplicate effects")
			var loaded := Codec.decode(Codec.encode(world, "test").text)
			check.call(loaded.error_code == "" and loaded.world.campaign_hash() == after
					and loaded.world.commit_battle(result, "late", 4).error_code == "duplicate_result"
					and loaded.world.campaign_hash() == after, "Replay guard and world survive restoration")
			check.call(world.reserve_encounter("next", "orbit", Vector2i.ZERO, f.encounter.sides, 4, 1)
					== "empty_fleet" and world.campaign_hash() == after, "Disabled ships cannot deploy again")


static func _delegation(check: Callable) -> void:
	var f := Harness._fixture()
	var catalogue := Fixtures._catalogue()
	f.fits.b.mounts["front"] = Fixtures._slot()
	f.fits.a.hull = 10
	f.fits.c.hull = 10
	var before: String = f.world.campaign_hash()
	var result := Auto.resolve(f.encounter, catalogue, f.fits)
	var replay := Auto.resolve(f.encounter, catalogue, f.fits)
	check.call(result.record() == replay.record() and f.world.campaign_hash() == before,
			"Seeded replay consumes no campaign draws")
	check.call(result.record().ships.a.status == "disabled" and result.record().ships.c.status == "disabled"
			and result.record().ships.b.ammo.front == 1, "Delegated reserve uses freed slot in the next phase")
	f.fits.a.mounts["front"] = Fixtures._slot()
	f.fits.b.hull = 10
	result = Auto.resolve(f.encounter, catalogue, f.fits)
	check.call(result.record().winner == "one" and result.record().ships.c.status == "survived",
			"Reserve survives mutual loss of initial deployment")
	f.fits.b.mounts.clear()
	result = Auto.resolve(f.encounter, catalogue, f.fits)
	check.call(result.record().ships.c.status == "reserve" and result.record().ships.c.xp == 0,
			"Unneeded reserve never earns participation XP")
	var policies := {"blue_fleet": {"distance_m": 500, "retreat_percent": 20}}
	result = Auto.resolve(f.encounter, catalogue, f.fits, policies)
	check.call(result.record().winner == "" and result.record().ticks == Auto.MAX_PHASES * Auto.PHASE_TICKS
			and result.record().ships.a.ammo.front == 3, "Out-of-range stalemate terminates without spending")
	for invalid in [null, {}, {"distance_m": 1, "retreat_percent": 101}]:
		check.call(Auto.resolve(f.encounter, catalogue, f.fits, {"blue_fleet": invalid}) == null,
				"Reject malformed delegation policies")
	f.fits.b.hull = 100
	policies = {"red_fleet": {"distance_m": 80, "retreat_percent": 90}}
	check.call(Auto.resolve(f.encounter, catalogue, f.fits, policies).record().ships.b.status == "retreated",
			"Delegated withdrawal threshold preserves a live hull")
	f.fits.a.hull = 0
	check.call(Auto.resolve(f.encounter, catalogue, f.fits) == null and f.world.campaign_hash() == before,
			"Reject invalid fits before simulation")


static func _conservation(check: Callable) -> void:
	var f := Harness._fixture(1, false)
	f.bodies.a.position_m = Harness.EXIT.point_m
	f.fits.b.mounts["front"] = Fixtures._slot()
	f.bodies.b.position_m = Vector2(-90, 0)
	Harness._start(f)
	_focus(f.sim, "red", "b", "a")
	Harness._send(f.sim, "blue", "a", Harness.EXIT)
	f.sim.set_speed(1)
	f.sim.advance(0)
	var world: World = f.world
	var result: Result = f.sim.result()
	check.call(result.record().ships.a.status == "retreated" and result.record().ships.a.hull == 90,
			"Tactical retreat retains damage")
	world.commit_battle(result, "done", 3)
	world.reserve_encounter("again", "orbit", Vector2i.ZERO, f.encounter.sides, 4, 1)
	world.advance_encounter("again", "plan2", 5, "deployment")
	world.advance_encounter("again", "start2", 6, "active")
	f.encounter = world.encounter("again")
	f.sim = Harness.Flow.new()
	check.call(Harness._start(f) == "condition_mismatch"
			and Auto.resolve(f.encounter, Fixtures._catalogue(), f.fits) == null,
			"Neither resolver can reset damage or ammunition")
	f.fits.a.hull = 90
	f.fits.b.mounts.front.ammo = 2
	check.call(Harness._start(f) == "", "Prior ship state accepted")
	var second := Auto.resolve(f.encounter, Fixtures._catalogue(), f.fits)
	check.call(world.commit_battle(second, "commit2", 7).error_code == "" and world.battle_state("a").xp == 2
			and world.battle_state("a").hull == 70 and world.battle_state("b").ammo.front == 0,
			"New encounter accumulates XP and wear without creating ammo")
	var loaded := Codec.decode(Codec.encode(world, "test").text)
	check.call(loaded.error_code == "" and loaded.world.campaign_hash() == world.campaign_hash()
			and loaded.world.battle_state("a").xp == 2,
			"Rebuild derived state from multiple commitments")


static func _clock(check: Callable) -> void:
	check.call(Result.duration(1) == 1 and Result.duration(3600) == 1 and Result.duration(3601) == 2
			and Result.duration(99999999) == Result.MAX_MINUTES, "Ceil to minutes and enforce duration bound")
	var f := _duel("tactical")
	var world: World = f.world
	world.schedule_event(1, 2, "second")
	world.schedule_event(1, 1, "first")
	world.schedule_event(2, 0, "later")
	world.set_paused(true)
	var committed := world.commit_battle(f.result, "settle", 3)
	check.call(world.now_min() == 1 and world.is_paused() and committed.events.size() == 2
			and committed.events[0].type == "first" and committed.events[1].type == "second",
			"Paused campaign applies exact duration and ordered events")
	world.set_paused(false)
	check.call(world.advance_time(1).events[0].type == "later", "Later event remains pending")
	world = Encounters._fixture(1)
	var other := {"blue": ["relief"], "red": ["patrol"]}
	var saved := []
	for id in ["first", "other"]:
		Encounters._reserve(world, id, other if id == "other" else Encounters.SIDES)
		world.advance_encounter(id, "plan_" + id, world.revision(), "deployment")
		world.advance_encounter(id, "start_" + id, world.revision(), "active")
		var encounter := world.encounter(id)
		var fits := {}
		for ship in encounter.ships:
			fits[ship] = Fixtures._fit()
		saved.append(Auto.resolve(encounter, Fixtures._catalogue(), fits))
	world.commit_battle(saved[0], "commit_first", 6)
	check.call(world.is_paused() and world.now_min() == 0 and not world.can_save(),
			"Another active encounter keeps time frozen")
	world.commit_battle(saved[1], "commit_other", 7)
	check.call(world.now_min() == 2 and world.can_save(), "Last commitment applies each duration once")


static func _ownership(check: Callable) -> void:
	for tactical in [true, false]:
		var world := Encounters._fixture(1)
		Encounters._reserve(world, "first", Encounters.SIDES, 1)
		world.advance_encounter("first", "plan", 1, "deployment", {"blue": ["wing_000"]})
		world.advance_encounter("first", "begin", 2, "active")
		var encounter := world.encounter("first")
		var fits := {}
		var bodies := {}
		for id in encounter.ships:
			fits[id] = Fixtures._fit()
			bodies[id] = Fixtures._body(-170)
		bodies.opposition_000 = Fixtures._body(170)
		var result: Result
		if tactical:
			var sim := Harness.Flow.new()
			var regions := {"blue": Harness.REGIONS.one, "red": Harness.REGIONS.two}
			sim.start(encounter, bodies, Harness.ARENA, regions, Fixtures._catalogue(), fits)
			Harness._send(sim, "rival", "opposition_000", {"kind": "withdraw", "point_m": Vector2(170, 0)})
			sim.set_speed(1)
			sim.advance(0)
			result = sim.result()
		else:
			result = Auto.resolve(encounter, Fixtures._catalogue(), fits)
		check.call(world.commit_battle(result, "done", 3).error_code == ""
				and world.entity("wing_000").legal_owner_id == "captain"
				and world.battle_state("wing_000").controller_id == "ally"
				and world.entity("wing_000").fleet_id == "wing", "Preserve ownership, control and membership")
		check.call(Result.report(result.record(), "ally").ships.keys() == ["wing_000", "wing_001"]
				and not Result.report(result.record(), "captain").ships.has("wing_000")
				and Result.report(result.record(), "outsider").is_empty(), "Reports follow command authority")


static func _round_trip(check: Callable) -> void:
	var session := Session.new()
	var sample := cinder(session)
	check.call(not sample.is_empty(), "Reload the registered patrol before detection")
	if sample.is_empty():
		return
	var world: World = sample.world
	check.call(session.commit_battle(sample.result, "commit", 4).error_code == "stale_revision"
			and session.take_report().is_empty(), "Rejected commit has no report")
	check.call(session.commit_battle(sample.result, "commit", 5).error_code == "" and world.now_min() == 890,
			"Cinder commitment advances one minute")
	var report := session.take_report()
	check.call(report.outcome == "victory" and report.ships.starter_ship.hull == 90
			and report.ships.starter_ship.armour == 0 and not JSON.stringify(report).contains("test_patrol")
			and report.is_read_only(), "Projection hides opposing IDs and reflects losses")
	check.call(session.commit_battle(sample.result, "retry", 6).error_code == "duplicate_result"
			and session.take_report().is_empty(), "Session delivers each report only once")
	var encoded := Codec.encode(world, "contact")
	check.call(encoded.text == FileAccess.get_file_as_string(GOLDEN).trim_suffix("\n"), "Schema 8 reference bytes")
	var loaded := Codec.decode(encoded.text)
	check.call(loaded.error_code == "" and loaded.world.campaign_hash() == world.campaign_hash()
			and loaded.world.battle_state("starter_ship").ammo.front == 0, "Restore galaxy plus battle state")
	for change in [["xp", "9"], ["hull", "101"], ["initial_armour", "-1"], ["status", "disabled"],
			["controller_id", "other"], ["legal_owner_id", "other"], ["wreck_id", "invented"],
			["ammo", {"front": "4"}], ["initial_hull", "01"]]:
		var data: Dictionary = JSON.parse_string(encoded.text)
		data.history.battles[0].result.ships.starter_ship[change[0]] = change[1]
		_reject(check, data, "Reject invalid ship " + change[0])
	for change in [["result_id", "forged"], ["minutes", "90"], ["ticks", "-1"], ["winner", "red"],
			["mode", "fake"], ["system_id", "starter_ship"]]:
		var data: Dictionary = JSON.parse_string(encoded.text)
		data.history.battles[0].result[change[0]] = change[1]
		_reject(check, data, "Reject invalid result " + change[0])
	var repeated: Dictionary = JSON.parse_string(encoded.text)
	repeated.history.battles.append(repeated.history.battles[0].duplicate(true))
	_reject(check, repeated, "Reject duplicate history")


static func _reject(check: Callable, data: Dictionary, description: String) -> void:
	var signed := preload("res://tests/persistence/test_saves.gd")._signed(data)
	check.call(not Codec.decode(signed).has("world"), description)


static func _focus(sim: Harness.Flow, actor: String, ship: String, target: String) -> void:
	sim.set_contacts(actor, 0, [target])
	Harness._send(sim, actor, ship, {"kind": "focus_fire", "target_id": target})


static func _continuation(check: Callable) -> void:
	for version in range(1, 8):
		var original := FileAccess.get_file_as_string("res://tests/fixtures/saves/v%d.json" % version).trim_suffix("\n")
		var restored := Codec.decode(original)
		check.call(restored.error_code == "" and Codec.encode(restored.world, restored.campaign_id).text == original,
				"Schema %d stays byte-compatible" % version)
	var session := Session.new()
	var sample := cinder(session, true)
	check.call(session.commit_battle(sample.result, "commit", 5).error_code == ""
			and session.take_report().outcome == "defeat", "Defeat can be committed")
	var chart := session.player_map()
	check.call(chart.error_code == "" and chart.paused and chart.nav.now_min == 890,
			"Keep the map and player after defeat")
	check.call(session.player_order("move_local", {"target_km": Vector2i.ZERO}, 6, 890).error_code == "ship_disabled",
			"A disabled hull cannot resume travel")
	var saved := Codec.encode(sample.world, "contact")
	var loaded := Codec.decode(saved.text)
	check.call(loaded.error_code == "" and loaded.world.entity("player").kind == World.Kind.CHARACTER
			and loaded.world.battle_state("starter_ship").hull == 0, "Preserve player and disabled hull across reload")
	var world := Encounters._fixture(1)
	world.advance_time(World.Clock.MAX_MINUTE)
	Encounters._reserve(world)
	world.advance_encounter("first", "plan", 1, "deployment")
	world.advance_encounter("first", "start", 2, "active")
	var snapshot := world.encounter("first")
	var fits := {}
	for id in snapshot.ships:
		fits[id] = Fixtures._fit()
	var result := Auto.resolve(snapshot, Fixtures._catalogue(), fits)
	var before := world.campaign_hash()
	check.call(world.commit_battle(result, "commit", 3).error_code == "time_overflow"
			and world.campaign_hash() == before and not world.can_save(), "Reject clock overflow before any mutation")
