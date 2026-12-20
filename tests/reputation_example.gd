extends SceneTree
## Independent examples. No player save slots are touched.

const Battle := preload("res://tests/battle/test_battle_results.gd")
const Trade := preload("res://tests/sim/test_trade_route.gd")
const Staff := preload("res://tests/core/test_personnel.gd")
const Yard := Staff.YardTests


func _initialize() -> void:
	if not _voyage() or not _market() or not _yard():
		push_error("Unexpected reputation result")
		quit(1)
		return
	print("PASS: Cinder, Pale Orchard and Haven reputation")
	quit()


func _voyage() -> bool:
	var session := Battle.Session.new()
	var trial := Battle.cinder(session)
	if not session.player_reputation().factions.is_empty():
		return false
	if session.commit_battle(trial.result, "commit", 5).error_code != "":
		return false
	var view := session.player_reputation()
	print("Voyage | Cinder patrol | ", JSON.stringify(view.factions))
	var saved := Battle.Codec.encode(trial.world, "contact")
	var loaded := Battle.Codec.decode(saved.text)
	return (view.factions.size() == 1 and view.factions.raiders.relations == -3
			and loaded.error_code == "" and loaded.world.player_reputation("player") == view)


func _market() -> bool:
	var route := Trade.Route.new()
	if route.start() != "":
		return false
	for kind in [Trade.Market.BUY, Trade.Route.FLY, Trade.Market.SELL]:
		if not route.submit("player", Trade._request(route, kind)).accepted:
			return false
	var view := route.player_reputation("player")
	print("Trade practice | Ten electronics delivered | ", JSON.stringify(view.factions))
	return view.factions.size() == 1 and view.factions.alliance.trade_trust == 1


func _yard() -> bool:
	var world: Battle.World = Yard.Scenario.create().world
	if not Yard._move(world, "lumen", "aurora").accepted or not Staff._order(world, Staff.P.ASSIGN, "wren", "off_a"):
		return false
	var view := world.player_reputation("player")
	print("Shipyard practice | Lumen purchase | ", JSON.stringify(view.factions))
	print("Shipyard practice | Mara Venn appointed | ", JSON.stringify(view.personal_trust))
	var saved := Battle.Codec.encode(world, Yard.Scenario.ID)
	var loaded := Battle.Codec.decode(saved.text)
	return (view.factions.size() == 1 and view.factions.exchange.trade_trust == 1
			and view.personal_trust == {"off_a": 1} and loaded.error_code == ""
			and loaded.world.player_reputation("player") == view)
