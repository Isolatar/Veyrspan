extends SceneTree
## One real Cinder defeat per preset. All saves stay in memory.

const Battle := preload("res://tests/battle/test_battle_results.gd")


func _initialize() -> void:
	for preset in ["forgiving", "standard", "hardcore"]:
		if not _recover(preset):
			push_error("Recovery failed for " + preset)
			quit(1)
			return
	print("PASS: all three captains reached Pale Orchard after defeat")
	quit()


func _recover(preset: String) -> bool:
	var session := Battle.Session.new()
	var sample := Battle.cinder(session, true, preset)
	if session.commit_battle(sample.result, "commit", 5).error_code != "":
		return false
	var quote := session.player_recovery()
	if not quote.pending or not session.rescue_flagship(quote.result_id, quote.revision, quote.minute).accepted:
		return false
	var saved := Battle.Codec.encode(sample.world, "contact")
	if saved.error_code != "":
		return false
	var loaded := Battle.Codec.decode(saved.text)
	if loaded.error_code != "" or session.activate("contact", loaded.world) != "":
		return false
	var recovered := session.player_recovery()
	var player: Dictionary = loaded.world.galaxy().player
	print("%s | paid %d CR | cash %d CR | debt %d CR | hull %d/10 | supplies %d | fuel %d" % [
			preset, quote.paid_cr, player.credits_cr, recovered.debt_cr,
			loaded.world.battle_state(player.ship_id).hull, player.supplies, player.fuel])
	var course := {"waypoints_mly": [Vector2i(3000, 4000)]}
	if not session.player_order("set_course", course, recovered.revision, recovered.minute).accepted:
		return false
	session.pause_campaign(false)
	session.advance_time(300)
	return session.player_map().local.system_id == "vs_06"
