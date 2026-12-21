extends RefCounted
## An isolated convoy-route incident. The scenario owns the true positions,
## catalogue and authority. The planner receives only private observations.

const Galaxy := preload("res://src/core/galaxy.gd")
const World := Galaxy.World
const Front := World.Front
const Treaty := Front.Diplomacy
const AI := preload("res://src/core/military_planner.gd")
const Loadout := preload("res://src/battle/delegated_loadout.gd")
const HOME := "alliance"
const RIVAL := "directorate"
const ALLY := "consortium"
const SYSTEM := "vs_07"
const WATCH := "watch"
const SCOUT := "pike"
const FLEETS := {
	WATCH: {"actor": HOME, "ship": "warden", "x": 0},
	SCOUT: {"actor": RIVAL, "ship": "needle", "x": 80},
	"swift": {"actor": ALLY, "ship": "cargo", "x": 3200},
	"reserve": {"actor": RIVAL, "ship": "veil", "x": 8000},
}
const ROSTER := {
	"warden": {"name": "Warden", "hull_id": Galaxy.HULL, "surrender_percent": 0},
	"needle": {"name": "Needle", "hull_id": "base:frigate_scout", "surrender_percent": 0},
	"cargo": {"name": "Cargo", "hull_id": "base:freighter_light", "surrender_percent": 0},
	"veil": {"name": "Veil", "hull_id": Galaxy.HULL, "surrender_percent": 0},
}
const BUDGETS := {HOME: 1200, RIVAL: 1000, ALLY: 1500, "raiders": 5000}
const STANDING := {HOME: {RIVAL: -30, ALLY: 20}, ALLY: {RIVAL: 10}}

var world := World.new(42)
var book := Treaty.new(BUDGETS, STANDING)
var front := Front.new(book)
var policy := {"doctrine": "base:alliance", "supplies": 12, "reserve": 5, "strength": 1,
		"budget_cr": 500, "floor_cr": 100, "sortie_cr": 100}
var _ships := Galaxy.Registry.new()
var _paths := {}


func start() -> String:
	if not _paths.is_empty() or not _ships.load_file(Galaxy.SHIPS).is_empty():
		return "invalid_setup"
	for actor: String in BUDGETS:
		world.create_organisation(actor)
	world.create_territory("", SYSTEM)
	for id: String in FLEETS:
		var spec: Dictionary = FLEETS[id]
		world.create_fleet(spec.actor, spec.actor, id)
		if world.assign_ship(world.create_ship(spec.actor, spec.ship), id) != OK:
			return "invalid_fleet"
		_paths[id] = World.Local.new(Vector2i(spec.x, 0))
	if (not world.configure_boarding("warden", 0, 0, ROSTER, _ships)
			or not world.configure_front(front) or not world.finish_setup()):
		return "invalid_world"
	scan()
	return ""


func scan() -> void:
	var rows := {}
	for fleet: String in _paths:
		var count := 0
		for member in world.fleet_members(fleet):
			if world.battle_state(member).get("hull", 1) > 0:
				count += 1
		if count > 0:
			rows[fleet] = {"actor": world.entity(fleet).controller_id, "system": SYSTEM,
					"point": _paths[fleet].position_at(world.now_min()), "size_estimate": count}
	front.sample(rows, world.now_min())


## Scripted motion of one scout along a local course. No coordinates are
## supplied to the defending planner outside actual sensor coverage.
func move_scout(x_km: int) -> String:
	if world.is_paused() or world.encounter_for(SCOUT) != "" or world.battle_state("needle").get("hull", 1) == 0:
		return "unavailable"
	var path: World.Local = _paths[SCOUT]
	var issue := path.plan(Vector2i(x_km, 0), "", world.now_min(), false)
	if issue != "":
		return issue
	for step in path.eta - world.now_min():
		world.advance_time(1)
		scan()
	path.reset(path.position_at(world.now_min()))
	return ""


func order(actor: String, other: String, kind: String, fields: Dictionary) -> String:
	var state := book.view(actor, other)
	if state.is_empty():
		return "invalid_party"
	var payload := {"other": other, "minute": world.now_min()}
	payload.merge(fields)
	var id := "treaty_%s_%s_%d" % [actor, other, state.revision]
	var request := {"type": kind, "actor_id": actor, "id": id,
			"expected_revision": state.revision, "payload": payload}
	return book.submit(actor, request, world.now_min())


func agree(actor: String, other: String, term: String, amount_cr := 0) -> String:
	var issue := order(actor, other, Treaty.OFFER, {"term": term, "amount_cr": amount_cr})
	if issue != "":
		return issue
	return order(other, actor, Treaty.ACCEPT, {"offer_id": book.view(other, actor).offer.id})


func reply(other: String) -> String:
	var pair := book.view(HOME, other)
	if pair.get("offer", {}).get("proposer") != other:
		return "no_offer"
	var reply_kind := AI.reply(pair, observe(), policy)
	return order(HOME, other, reply_kind, {"offer_id": pair.offer.id})


func answer() -> String:
	var calls := book.defence_calls(HOME)
	var standing := {}
	for call in calls:
		standing[call.ally] = book.view(HOME, call.ally).relation
	var choice := AI.answer_call(calls, standing, policy)
	if choice.is_empty():
		return "no_commitment"
	return order(HOME, choice.aggressor, Treaty.DEFEND, {"ally": choice.ally, "war_id": choice.war_id})


func observe() -> Dictionary:
	return front.view(HOME, WATCH, world.now_min())


func objective() -> Dictionary:
	return AI.objective(observe(), policy)


## Replan at execution. A caller cannot pass a fleet ID or fabricate a reading.
func intercept() -> String:
	var plan := objective()
	if plan.kind != AI.INTERCEPT:
		return "no_intercept"
	var sides := {"attack": [WATCH], "defend": [plan.id]}
	var id := "patrol_%d" % world.revision()
	var issue := world.reserve_encounter(id, SYSTEM, observe().point, sides, world.revision(), world.now_min())
	if issue != "":
		return issue
	for phase in [World.Encounter.DEPLOYMENT, World.Encounter.ACTIVE]:
		issue = world.advance_encounter(id, id + "_" + phase, world.revision(), phase)
		if issue != "":
			return issue
	var doctrine := {"distance_m": 200, "retreat_percent": 0}
	var fight := Loadout.resolve(world.encounter(id), _ships, ROSTER, {WATCH: doctrine, plan.id: doctrine})
	var receipt := world.commit_battle(fight, id + "_result", world.revision())
	if receipt.error_code != "":
		return receipt.error_code
	policy.budget_cr -= plan.spend_cr
	policy.supplies -= 1
	scan()
	return ""
