extends RefCounted
## Fork one committed defeat. Continue once without saving and once through
## three real save slots, comparing the whole campaign after the same flight.

const Battle := preload("res://tests/battle/test_battle_results.gd")
const Session := Battle.Session
const Saves := Session.Saves
const ENTRY := "base:market_literacy"
const SPECIALIST := "base:trade_administration"
const COURSE := {"waypoints_mly": [Vector2i(3000, 4000)]}
const EXPECTED := {
	"forgiving": {"paid": 0, "debt": 0, "hull": 10, "supplies": 25},
	"standard": {"paid": 2000, "debt": 0, "hull": 6, "supplies": 12},
	"hardcore": {"paid": 8000, "debt": 2000, "hull": 3, "supplies": 6},
}


static func run(check: Callable) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for preset: String in EXPECTED:
		var result := _voyage(preset, check)
		check.call(not result.is_empty(), preset + " completed the progression gate")
		if not result.is_empty():
			rows.append(result)
	return rows


static func _reload(session: Session, stage: String, schema: int, stages: Array, check: Callable) -> Session:
	var progress := session.player_progression()
	var rescue := session.player_recovery()
	var before := session.campaign_hash()
	var label: String = rescue.preset + " " + stage
	var slot := "test_m06_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var path := Saves._path(slot)
	for suffix in ["", ".bak", ".tmp", ".bak.tmp"]:
		if FileAccess.file_exists(path + suffix):
			check.call(false, label + " requires a fresh slot")
			return null
	var saved := session.save_slot(slot)
	var fresh := Session.new()
	var loaded := fresh.load_slot(slot, session.campaign_id())
	var version := 0
	if saved.error_code == "":
		var envelope: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if envelope is Dictionary:
			version = int(envelope.get("schema_version", 0))
	var cleaned := true
	for suffix in ["", ".tmp"]:
		if FileAccess.file_exists(path + suffix) and DirAccess.remove_absolute(path + suffix) != OK:
			cleaned = false
	check.call(cleaned, label + " removes its temporary save")
	if saved.error_code != "" or loaded.error_code != "":
		check.call(false, "%s write %s load %s" % [label, saved.error_code, loaded.error_code])
		return null
	check.call(loaded.source == "primary" and version == schema,
			label + " loads the expected primary schema")
	check.call(fresh.campaign_hash() == before and session.campaign_hash() == before,
			label + " preserves the whole campaign")
	check.call(fresh.player_progression() == progress and fresh.player_recovery() == rescue
			and fresh.player_reputation() == session.player_reputation() and fresh.take_report().is_empty(),
			label + " restores choices, quote and standing without replaying a report")
	var view := fresh.player_progression()
	stages.append({"stage": stage, "schema": version, "revision": view.revision,
			"xp": view.total_xp, "level": view.level, "awards": view.award_count, "points": view.points,
			"entry": view.skills[ENTRY].learned, "specialist": view.skills[SPECIALIST].learned,
			"rescue_pending": fresh.player_recovery().pending, "campaign_hash": fresh.campaign_hash()})
	return fresh


static func _voyage(preset: String, check: Callable) -> Dictionary:
	var control := Session.new()
	var trial := Battle.cinder(control, true, preset)
	if trial.is_empty():
		check.call(false, preset + " failed to set up the Cinder patrol")
		return {}
	var signal_view := control.player_progression()
	check.call(signal_view.total_xp == 100 and signal_view.award_count == 1 and signal_view.points == 1,
			preset + " earns one signal award before the patrol")
	if control.commit_battle(trial.result, "commit", signal_view.revision).error_code != "":
		check.call(false, preset + " failed to commit the defeat")
		return {}
	var standing: Dictionary = control.player_reputation().factions
	check.call(standing.keys() == ["raiders"] and standing.raiders.relations == -3
			and standing.raiders.notoriety == 1 and standing.raiders.prestige == 0,
			preset + " records only the opponent and no victory prestige")
	var stages := []
	var pending := _reload(control, "pending", 8 if preset == "standard" else 16, stages, check)
	if pending == null:
		return {}
	var loss := pending.player_recovery()
	var progress := pending.player_progression()
	check.call(progress.total_xp == 300 and progress.level == 3 and progress.points == 2
			and progress.award_count == 2 and not progress.skills[ENTRY].learned and loss.pending,
			preset + " carries two unspent points and a disabled flagship")
	var before := pending.campaign_hash()
	check.call(pending.commit_battle(trial.result, "retry", progress.revision).error_code == "duplicate_result"
			and pending.learn_skill(SPECIALIST, progress.revision).error_code == "missing_prerequisite"
			and pending.player_order("set_course", COURSE, loss.revision, loss.minute).error_code == "ship_disabled"
			and pending.campaign_hash() == before, preset + " rejects replay, locked skill and departure atomically")

	# Advance the original and restored sessions independently from the fork.
	for branch: Session in [control, pending]:
		if not branch.learn_skill(ENTRY, progress.revision).accepted:
			check.call(false, preset + " failed to learn Market literacy")
			return {}
	var partial := _reload(pending, "partial", 15 if preset == "standard" else 16, stages, check)
	if partial == null:
		return {}
	var skills := partial.player_progression()
	var quote := partial.player_recovery()
	check.call(skills.points == 1 and skills.skills[ENTRY].learned and skills.skills[SPECIALIST].error_code == ""
			and quote.pending and quote.result_id == loss.result_id, preset + " preserves the unlock during defeat")
	var expected: Dictionary = EXPECTED[preset]
	check.call(quote.preset == preset and quote.paid_cr == expected.paid and quote.debt_after_cr == expected.debt
			and quote.fee_cr == expected.paid + expected.debt and quote.station_id == "hearth_port",
			preset + " quotes the correct fee and tow after the skill choice")
	before = partial.campaign_hash()
	check.call(partial.rescue_flagship(loss.result_id, loss.revision, loss.minute).error_code == "stale_revision"
			and partial.campaign_hash() == before, preset + " rejects the pre-purchase quote")
	for branch: Session in [control, partial]:
		var offer := branch.player_recovery()
		if not branch.rescue_flagship(offer.result_id, offer.revision, offer.minute).accepted:
			check.call(false, preset + " failed to rescue the flagship")
			return {}
		if not branch.learn_skill(SPECIALIST, branch.player_progression().revision).accepted:
			check.call(false, preset + " failed to learn Trade administration")
			return {}
	var complete := _reload(partial, "complete", 16, stages, check)
	if complete == null:
		return {}
	var final := complete.player_progression()
	var rescue := complete.player_recovery()
	var chart := complete.player_map()
	var player: Dictionary = trial.world.galaxy().player
	var ship: Dictionary = trial.world.battle_state(player.ship_id)
	check.call(control.campaign_hash() == complete.campaign_hash() and player.ship_id == loss.ship_id
			and ship.hull == expected.hull and ship.status == "recovered" and player.fuel == 30
			and player.supplies == expected.supplies, preset + " restores the same hull and emergency stores")
	check.call(not rescue.pending and rescue.rescues == 1 and rescue.debt_cr == expected.debt
			and chart.credits == 8000 - expected.paid and chart.local.station_id == "hearth_port",
			preset + " pays once and preserves the debt")
	check.call(final.points == 0 and final.total_xp == 300 and final.award_count == 2
			and final.skills[ENTRY].learned and final.skills[SPECIALIST].learned
			and final.branch_bps.commerce == 500 and complete.player_reputation().factions == standing,
			preset + " retains both choices and unchanged standing")
	before = complete.campaign_hash()
	check.call(complete.rescue_flagship(quote.result_id, quote.revision, quote.minute).error_code == "duplicate_command"
			and complete.learn_skill(SPECIALIST, final.revision).error_code == "already_learned"
			and complete.campaign_hash() == before, preset + " prevents double spending after the last load")
	for branch: Session in [control, complete]:
		var state := branch.player_recovery()
		if not branch.player_order("set_course", COURSE, state.revision, state.minute).accepted:
			check.call(false, preset + " failed to set the onward course")
			return {}
		branch.pause_campaign(false)
		if branch.advance_time(300).error != OK:
			check.call(false, preset + " failed to advance to Pale Orchard")
			return {}
	var arrival := complete.player_map()
	check.call(arrival.local.system_id == "vs_06" and arrival.nav.now_min == rescue.minute + 300
			and complete.campaign_hash() == control.campaign_hash(), preset + " matches uninterrupted travel to Pale Orchard")
	return {"preset": preset, "checkpoints": stages, "paid_cr": quote.paid_cr, "debt_cr": rescue.debt_cr,
			"cash_cr": chart.credits, "hull": ship.hull, "fuel": player.fuel, "supplies": player.supplies,
			"arrival_system": arrival.local.system_id, "arrival_min": arrival.nav.now_min,
			"uninterrupted_hash": control.campaign_hash(), "resumed_hash": complete.campaign_hash()}
