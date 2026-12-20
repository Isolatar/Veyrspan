extends SceneTree
## Exercise real campaign commands in memory, without writing a player slot.

const Battle := preload("res://tests/battle/test_battle_results.gd")
const Session := Battle.Session
const ENTRY := "base:market_literacy"
const SPECIALIST := "base:trade_administration"


func _initialize() -> void:
	if not _run():
		push_error("Unexpected progression result")
		quit(1)
		return
	print("PASS: Cinder progression and save round trip")
	quit()


func _show(stage: String, view: Dictionary) -> void:
	print("%s | %d XP | Level %d | %d unspent | %d awards" % [
			stage, view.total_xp, view.level, view.points, view.award_count])


func _run() -> bool:
	var session := Session.new()
	var trial := Battle.cinder(session)
	var signal_view := session.player_progression()
	print("Cinder test patrol | ", signal_view.background)
	_show("First signal", signal_view)
	if signal_view.total_xp != 100 or session.commit_battle(trial.result, "commit", 5).error_code != "":
		return false
	var outcome := session.player_progression()
	_show("Battle committed", outcome)
	if outcome.total_xp != 300 or outcome.points != 2:
		return false
	var replay := session.commit_battle(trial.result, "retry", 6)
	var locked := session.learn_skill(SPECIALIST, 6)
	print("Replay rejected with ", replay.error_code, " | Specialist blocked by ", locked.error_code)
	if (replay.error_code != "duplicate_result" or locked.error_code != "missing_prerequisite"
			or session.player_progression() != outcome or not session.learn_skill(ENTRY, 6).accepted):
		return false
	var learned := session.player_progression()
	_show(learned.skills[ENTRY].name, learned)
	var encoded := Battle.Codec.encode(trial.world, "progression")
	if encoded.error_code != "":
		return false
	var loaded := Battle.Codec.decode(encoded.text)
	if loaded.error_code != "" or session.activate(loaded.campaign_id, loaded.world) != "":
		return false
	_show("Reloaded", session.player_progression())
	if learned != session.player_progression() or not session.learn_skill(SPECIALIST, 7).accepted:
		return false
	var final := session.player_progression()
	_show(final.skills[SPECIALIST].name, final)
	return final.points == 0 and final.branch_bps.commerce == 500
