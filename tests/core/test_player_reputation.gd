extends RefCounted

const Battle := preload("res://tests/battle/test_battle_results.gd")
const Trade := preload("res://tests/sim/test_trade_route.gd")
const Staff := preload("res://tests/core/test_personnel.gd")
const Gate := preload("res://tests/core/test_yard_gate.gd")
const Yard := Staff.YardTests
const World := Battle.World
const Standing := World.Reputation
const Codec := Battle.Codec
const PLAYER := "player"


static func run(check: Callable) -> void:
	_voyage(check)
	_controllers(check)
	_shipyard(check)
	_service(check)
	_trade(check)
	_history(check)


static func _voyage(check: Callable) -> void:
	var session := Battle.Session.new()
	check.call(session.player_reputation().is_empty(), "No standing without an active world")
	var trial := Battle.cinder(session)
	var world: World = trial.world
	var initial := session.player_reputation()
	check.call(initial.factions.is_empty() and initial.personal_trust.is_empty(), "No reputation for mere detection or deployment")
	check.call(world.player_reputation("raiders").is_empty(), "Opponent cannot inspect player standing")
	check.call(session.commit_battle(trial.result, "stale", 4).error_code == "stale_revision"
			and session.player_reputation() == initial, "Stale battle earns nothing")
	check.call(session.commit_battle(trial.result, "commit", 5).error_code == "", "Settle Cinder")
	var view := session.player_reputation()
	check.call(view.factions.keys() == ["raiders"] and view.factions.raiders == {
			"relations": -3, "trade_trust": 0, "military_reliability": 0, "prestige": 1, "notoriety": 1},
			"Affect only the opposing patrol controller")
	check.call(view.revision == world.revision() and view.is_read_only() and view.factions.is_read_only()
			and view.factions.raiders.is_read_only() and view.personal_trust.is_read_only()
			and initial.factions.is_empty(), "Frozen detached standing snapshots")
	check.call(not JSON.stringify(view).contains("test_patrol") and not view.has("ships"), "No opponent roster")
	check.call(session.commit_battle(trial.result, "again", 6).error_code == "duplicate_result"
			and session.player_reputation() == view, "Reject duplicate award")
	var forged := {"id": "forged", "actor_id": PLAYER, "type": "set_reputation",
			"expected_revision": 6, "payload": {"relations": 100}}
	check.call(not session.submit(PLAYER, forged).accepted and session.player_reputation() == view, "No direct score command")
	check.call(session.learn_skill("base:market_literacy", 6).accepted
			and session.player_reputation().factions == view.factions, "Skill spending cannot grant trust")
	check.call(session.start_generated("new", "base:systems_30", 7).error_code == ""
			and session.player_reputation().factions.is_empty(), "Replacement starts neutral")
	var defeat := Battle.cinder(session, true)
	check.call(session.commit_battle(defeat.result, "lost", 5).error_code == ""
			and session.player_reputation().factions.raiders.prestige == 0, "No victory prestige on defeat")


static func _controllers(check: Callable) -> void:
	var standing := Standing.new()
	var organisations := {"ally": true, "rival": true, "reserve": true, "owner": true}
	var ships := {}
	for id in [PLAYER, "ally", "rival", "reserve", "other_person"]:
		ships[id] = {"controller_id": id, "legal_owner_id": "owner",
				"side": "left" if id in [PLAYER, "ally"] else "right",
				"status": "reserve" if id == "reserve" else "survived"}
	ships.second = ships.ally.duplicate()
	var result := {"ships": ships, "winner": ""}
	standing.battle(PLAYER, result, organisations)
	var rows: Dictionary = standing.view(0).factions
	check.call(rows.keys() == ["ally", "rival"], "Exclude reserves, absent owners and individual controllers")
	check.call(rows.ally.relations == 1 and rows.ally.military_reliability == 2
			and rows.ally.notoriety == 0 and rows.ally.prestige == 0, "Count allied support once per controller")
	check.call(rows.rival.relations == -3 and rows.rival.military_reliability == 0
			and rows.rival.prestige == 0, "No prestige for a draw")
	ships.player.status = "reserve"
	standing.battle(PLAYER, result, organisations)
	check.call(standing.view(0).factions == rows, "Player reserves do not participate")
	ships.erase(PLAYER)
	standing.battle(PLAYER, result, organisations)
	check.call(standing.view(0).factions == rows, "No credit for unrelated battles")
	ships.player = {"controller_id": PLAYER, "side": "left", "status": "survived"}
	for i in 120:
		standing.battle(PLAYER, result, organisations)
	rows = standing.view(0).factions
	check.call(rows.ally.military_reliability == 100 and rows.rival.relations == -100, "Bound long campaigns")


static func _shipyard(check: Callable) -> void:
	var world: World = Yard.Scenario.create().world
	var initial := world.player_reputation(PLAYER)
	check.call(initial.factions.is_empty() and world.player_reputation("exchange").is_empty(), "Private yard standing")
	var order := Yard._request(world, "lumen", "aurora")
	order.payload.price_cr = 0
	check.call(not world.submit(PLAYER, order).accepted and world.player_reputation(PLAYER) == initial,
			"No trust for a rejected order")
	check.call(Yard._move(world, "lumen", "aurora").accepted, "Settle a purchase")
	var view := world.player_reputation(PLAYER)
	check.call(view.factions.keys() == ["exchange"] and view.factions.exchange.trade_trust == 1
			and view.factions.exchange.relations == 0, "Only dealer gains trade trust")
	check.call(Yard._move(world, "lumen", "meridian").accepted and Yard._move(world, "lumen", "stock").accepted
			and Yard._move(world, "lumen", "aurora").accepted and world.player_reputation(PLAYER).factions == view.factions,
			"Transfers and repeated title changes cannot farm trust")
	check.call(Staff._order(world, Staff.P.ASSIGN, "wren", "off_a")
			and world.player_reputation(PLAYER).personal_trust == {"off_a": 1}, "Trust only for the appointed officer")
	check.call(not Staff._order(world, Staff.P.ASSIGN, "wren", "off_b")
			and world.player_reputation(PLAYER).personal_trust == {"off_a": 1}, "Rejected posting leaves trust intact")
	check.call(Staff._order(world, Staff.P.RELEASE, "wren", "off_a")
			and Staff._order(world, Staff.P.ASSIGN, "aurora", "off_a")
			and world.player_reputation(PLAYER).personal_trust == {"off_a": 1}, "Reposting cannot farm trust")
	check.call(world.yard_view(PLAYER).officers.off_a.loyalty == 86, "Existing loyalty stays independent")
	var loaded: World = Codec.decode(Codec.encode(world, Yard.Scenario.ID).text).world
	check.call(loaded.player_reputation(PLAYER) == world.player_reputation(PLAYER), "Rebuild trades and appointments")
	check.call(Yard._move(loaded, "lumen", "stock").accepted and loaded.player_reputation(PLAYER).factions == view.factions,
			"Retain first-trade evidence after restore")
	check.call(Yard._move(loaded, "wren", "stock").accepted
			and loaded.player_reputation(PLAYER).factions.exchange.trade_trust == 2, "Distinct hull sale earns a reference")


static func _service(check: Callable) -> void:
	var world := Gate._ready_ship(true)
	check.call(Staff._order(world, Staff.P.ASSIGN, "lumen", "off_a")
			and Staff._order(world, Staff.P.ASSIGN, "aurora", "off_b")
			and Staff._order(world, Staff.P.ASSIGN, "wren", "off_c"), "Assign captain, commander and reserve")
	var session := Battle.Session.new()
	session.activate(Yard.Scenario.ID, world)
	var before := session.player_reputation()
	check.call(session.fight_at_haven("lumen", world.revision()).error_code == "", "Run Haven duel with officers")
	var after := session.player_reputation()
	check.call(after.personal_trust == {"off_a": 2, "off_b": 2, "off_c": 1}, "Only deployed officers served")
	check.call(after.factions == before.factions and before == world.player_reputation(PLAYER),
			"Practice duel leaves faction scores and prior world untouched")


static func _trade(check: Callable) -> void:
	var route := Trade.Route.new()
	check.call(route.start() == "" and route.player_reputation("alliance").is_empty(), "Private trade view")
	var before := route.player_reputation(PLAYER)
	route.preview(PLAYER, Trade.Market.BUY, Trade.ITEM, 10)
	check.call(route.player_reputation(PLAYER) == before, "Quote grants nothing")
	for kind in [Trade.Market.BUY, Trade.Market.SELL]:
		check.call(route.submit(PLAYER, Trade._request(route, kind, 1, "base:food")).accepted
				and route.player_reputation(PLAYER).factions.is_empty(), "Round trip cannot improve an opening shortage")
	for kind in [Trade.Market.BUY, Trade.Route.FLY]:
		check.call(route.submit(PLAYER, Trade._request(route, kind)).accepted
				and route.player_reputation(PLAYER).factions.is_empty(), "No standing before delivery")
	var rejected := Trade._request(route, Trade.Market.SELL, 11)
	check.call(not route.submit(PLAYER, rejected).accepted and route.player_reputation(PLAYER).factions.is_empty(),
			"Failed delivery earns nothing")
	var sale := Trade._request(route, Trade.Market.SELL, 4)
	check.call(route.submit(PLAYER, sale).accepted, "Deliver electronics")
	var delivered := route.player_reputation(PLAYER)
	check.call(delivered.factions.keys() == ["alliance"] and delivered.factions.alliance.trade_trust == 1
			and delivered.factions.alliance.relations == 0, "Only market operator gains trade trust")
	check.call(not route.submit(PLAYER, sale).accepted and route.player_reputation(PLAYER) == delivered,
			"Stale duplicate earns nothing")
	check.call(route.submit(PLAYER, Trade._request(route, Trade.Market.SELL, 6)).accepted
			and route.player_reputation(PLAYER).factions == delivered.factions, "Split sale counts once")
	var standing := Standing.new()
	standing.delivery("operator", {"market_id": "depot", "commodity_id": Trade.ITEM, "on_hand_after": 42},
			{"reserved": 2, "target": 30, "on_hand": 32})
	check.call(standing.view(0).factions.is_empty(), "No shortage relief for a fully stocked market")
	var fresh := Trade.Route.new()
	check.call(fresh.start() == "" and fresh.player_reputation(PLAYER).factions.is_empty(), "Practice resets standing")


static func _history(check: Callable) -> void:
	for version in [8, 9, 10, 14, 15]:
		var text := FileAccess.get_file_as_string("res://tests/fixtures/saves/v%d.json" % version).strip_edges()
		var loaded := Codec.decode(text)
		var view: Dictionary = loaded.world.player_reputation(PLAYER)
		check.call(Codec.encode(loaded.world, loaded.campaign_id).text == text, "Preserve v%d bytes" % version)
		match version:
			8, 15:
				check.call(view.factions.raiders.relations == -3, "Restore patrol result v%d" % version)
			9, 14:
				check.call(view.factions.exchange.trade_trust == (2 if version == 9 else 1),
						"Restore paid title changes v%d" % version)
			10:
				check.call(view.personal_trust == {"off_a": 1, "off_b": 1}, "Restore two appointments")
