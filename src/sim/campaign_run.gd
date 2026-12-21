extends RefCounted
## Seeded operations harness. An instance owns a single uninterrupted run.
## Only detached, trusted diagnostics leave this simulation.

const Generator := preload("res://src/sim/galaxy_generator.gd")
const Patrol := preload("res://src/sim/campaign_patrol.gd")
const Route := preload("res://src/sim/campaign_route.gd")
const Factions := Route.Factions
const World := Route.World
const PRESET := "base:systems_30"
const YEARS := 10
const START := 2180
const DAY := Route.DAY
const WEEK := 7

var world: World
var route := Route.new()
var patrol := Patrol.new()
var day := 0
var _seed: int
var _logger: Callable
var _opening := {}
var _annual := []
var _raid_day := 0
var _blockaded := false
var _delayed := false
var _stood_down := 0
var _closures := 0
var _reopenings := 0
var _positions := {}
var _events := 0
var _digest := ""
var _error := ""


func _log(kind: String, data: Dictionary) -> void:
	_events += 1
	var row := {"seed": _seed, "sequence": _events, "minute": world.now_min(), "event": kind, "data": data}
	_digest = (_digest + JSON.stringify(row)).sha256_text()
	if not _logger.is_null():
		_logger.call(row.duplicate(true))


func _fail(issue: String) -> String:
	_error = issue
	_log("failure", {"error_code": issue, "days_completed": day})
	return issue


## Carry the generated map's territorial and station identities into a
## player-free scenario. Only the two active ports run production.
func start(campaign_seed: int, logger := Callable()) -> String:
	if world != null:
		return "already_started"
	_seed = campaign_seed
	_logger = logger
	world = World.new(_seed)
	var generated := Generator.generate(PRESET, _seed)
	if generated.error_code != "":
		return _fail(generated.error_code)
	var source: World = generated.world
	var galaxy := source.galaxy()
	for actor: String in Factions.MAJORS + [galaxy.hostile.id]:
		world.create_organisation(actor)
	for system in galaxy.systems:
		var id: String = system.id
		if world.create_territory(source.entity(id).sovereign_id, id) != id:
			return _fail("invalid_territory")
		if id in ["vs_01", "vs_04"]:
			var port := Route.HEARTH if id == "vs_01" else Route.EMBER
			_positions[port] = Vector2i(system.x_ly, system.y_ly) * World.Travel.MLY_PER_LY
	for station in galaxy.stations:
		var holding := source.entity(station.id)
		if world.create_holding(holding.territory_id, holding.legal_owner_id, holding.controller_id, station.id) == "":
			return _fail("invalid_station")
	for actor: String in Factions.MAJORS:
		var id: String = Factions.FLEETS[actor]
		if world.create_fleet(actor, actor, id) != id or world.assign_ship(world.create_ship(actor, "ship_" + id), id) != OK:
			return _fail("invalid_courier")
	var issue := patrol.prepare(world, Factions.MAJORS)
	if issue != "" or not world.finish_setup():
		return _fail(issue if issue != "" else "setup_failed")
	issue = route.open(world, _positions, patrol.relations)
	if issue != "":
		return _fail(issue)
	_opening = world.snapshot().entities
	_schedule_raid()
	var coordinates := {}
	for port in _positions:
		coordinates[port] = [_positions[port].x, _positions[port].y]
	_log("opening", {"preset": PRESET, "map_hash": source.campaign_hash(), "ports_mly": coordinates,
			"entities": world.entity_count(), "war": patrol.relations.view(Patrol.HOME, Patrol.ENEMY).war})
	return ""


func _schedule_raid() -> void:
	# One exposure window per calendar year, on a weekly planning boundary.
	_raid_day = day + (WEEK - day % WEEK) % WEEK + WEEK * (1 + world.draw_random("events") % 49)


func _security() -> String:
	var result := patrol.respond()
	if result.error_code != "":
		return result.error_code
	if not _blockaded:
		_closures += 1
	_blockaded = result.scout_hp > 0
	_delayed = true
	_log("intercept", result)
	return ""


func advance_day() -> String:
	if world == null or _error != "" or _annual.size() >= YEARS:
		return "inactive_run"
	var issue := route.reserve_day()
	if issue != "":
		return _fail(issue)
	var was_delayed := _delayed
	if (day == _raid_day or _blockaded) and not patrol.can_raid():
		_stood_down += 1
		_log("withdrawal" if _blockaded else "stand_down", patrol.snapshot())
		_blockaded = false
	if (day == _raid_day or _blockaded) and patrol.can_raid():
		issue = _security()
		if issue != "":
			return _fail(issue)
	elif day % WEEK == 0 or _delayed:
		var plan := route.plan()
		if plan.error_code != "":
			return _fail(plan.error_code)
		_log("dispatch", plan)
	var close := route.close_day((day + 1) * DAY)
	if close.error_code != "":
		return _fail(close.error_code)
	for arrival in close.arrivals:
		_log("delivery", arrival)
	if was_delayed and not _blockaded and not close.arrivals.is_empty():
		_delayed = false
		_reopenings += 1
		_log("reopened", {"deliveries": close.arrivals.size()})
	day += 1
	issue = audit()
	if issue != "":
		return _fail(issue)
	var date := world.calendar()
	if date.day == 1:
		var cash := {}
		for site in route.markets:
			cash[site] = route.markets[site].snapshot(false).cash_cr
		_log("month_close", {"year": date.year - int(date.month == 1), "month": (date.month + 10) % 12 + 1,
				"market_cr": cash, "units_with_sinks": route.balances().units, "deliveries": route.deliveries.duplicate(),
				"unmet": route.unmet, "security": patrol.snapshot()})
	if date.month == 1 and date.day == 1:
		issue = _year_end(date.year - 1)
		if issue != "":
			return _fail(issue)
		if _annual.size() < YEARS:
			_schedule_raid()
	return ""


## Validate both directions of the roster, including disabled participants
## and unassigned reserve hulls. This scenario never changes legal title.
func audit() -> String:
	if world.now_min() != day * DAY or world.entity_count() != _opening.size():
		return "campaign_boundary"
	var members := {}
	for id: String in _opening:
		var entity := world.entity(id)
		var original: Dictionary = _opening[id]
		if entity.get("kind") != original.kind or entity.get("legal_owner_id") != original.get("legal_owner_id"):
			return "ownership:" + id
		if entity.kind == World.Kind.FLEET:
			if entity.controller_id != original.controller_id or world.encounter_for(id) != "":
				return "control:" + id
			for ship in world.fleet_members(id):
				if members.has(ship) or world.entity(ship).get("legal_owner_id") != entity.controller_id:
					return "duplicate_or_foreign:" + ship
				members[ship] = id
		elif entity.kind != World.Kind.SHIP and entity != original:
			return "changed_entity:" + id
	for id in _opening:
		if _opening[id].kind == World.Kind.SHIP and world.entity(id).fleet_id != members.get(id, ""):
			return "orphan:" + id
	return patrol.audit()


func _year_end(year: int) -> String:
	var economy := route.summary()
	for site in economy.ports:
		if not economy.ports[site].balanced:
			return "ledger_mismatch:" + site
	var previous: Dictionary = _annual.back() if not _annual.is_empty() else {"cargo": 0, "contested": 0}
	if economy.cargo <= previous.cargo or economy.contested <= previous.contested:
		return "stalled_trade"
	if _blockaded or _delayed or _closures != _reopenings or _closures == 0:
		return "unresolved_raid"
	if year != START + _annual.size():
		return "calendar_mismatch"
	var record := {"year": year, "days": day, "battles": world.battle_count(), "reopenings": _reopenings,
			"cargo": economy.cargo, "contested": economy.contested, "unmet": economy.unmet,
			"carriers": economy.carriers, "security": patrol.snapshot(), "world_hash": world.campaign_hash(),
			"economy_hash": JSON.stringify(economy).sha256_text()}
	_annual.append(record)
	_log("year_end", record)
	return ""


func run(campaign_seed: int, logger := Callable()) -> Dictionary:
	var issue := start(campaign_seed, logger)
	while issue == "" and _annual.size() < YEARS:
		issue = advance_day()
	if issue != "":
		return {"seed": campaign_seed, "day": day, "error_code": issue}
	return {"error_code": "", "seed": _seed, "preset": PRESET, "days": day, "end": world.calendar(),
			"events": _events, "log_hash": _digest, "years": _annual, "battles": world.battle_count(),
			"reopenings": _reopenings, "stand_downs": _stood_down, "entities": world.entity_count(), "economy": route.summary()}
