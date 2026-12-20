extends RefCounted

const Demo := preload("res://src/sim/expedition.gd")
const Field := Demo.Field
const Contracts := preload("res://src/sim/contract_service.gd")
const Needs := preload("res://src/sim/contract_needs.gd")
const Codec := preload("res://src/persistence/save_codec.gd")
const RELAY := "contact_01"
const VESSEL := "contact_02"
const DRIFT := Demo.DRIFT
const PLAYER := Demo.PLAYER


static func run(check: Callable) -> void:
	_visibility(check)
	_commands(check)
	_contract(check)
	_choices(check)
	_deadlines(check)
	var report := examples(check)
	check.call(report.size() == 3, "All three expeditions complete")


static func _start() -> Demo:
	var demo := Demo.new()
	return demo if demo.start() == "" else null


static func _order(demo: Demo, id: String, kind: String, items := []) -> Dictionary:
	var view := demo.view()
	return Demo.payload(view.contacts[id], view.minute, kind, items)


static func _act(demo: Demo, id: String, kind: String, items := []) -> String:
	return demo.act(kind, _order(demo, id, kind, items), demo.view().revision)


static func _visibility(check: Callable) -> void:
	var demo := _start()
	check.call(demo != null and demo.start() == "already_started", "One isolated exercise per world")
	if demo == null:
		return
	var first := demo.view()
	check.call(first.contacts.size() == 3 and first.teams.size() == 2 and first.revision == 0, "Two local crews")
	check.call(first.is_read_only() and first.contacts.is_read_only() and first.teams.echo.hold.is_read_only(),
			"Read-only field projection")
	check.call(demo.world.field_view("exchange").is_empty() and demo.world.field_view("other").is_empty(),
			"Only survey crews have observations")
	check.call(Codec.encode(demo.world, "voyage").error_code == "not_at_boundary", "Never save incomplete field data")
	for id: String in first.contacts:
		var contact: Dictionary = first.contacts[id]
		check.call(contact.size() == 5 and contact.has_all(["id", "signal", "hazard", "fleet_id", "status"])
				and contact.status == "unknown", "Only contact facts before survey of " + id)
		for kind in [Field.TAKE, Field.TOW]:
			var request := _order(demo, id, kind, ["circuits"])
			check.call(demo.preview(kind, request) == {"error_code": "survey_required"}
					and demo.act(kind, request, 0) == "survey_required", "No inventory probe via " + kind + id)
		check.call(Demo.recommended(contact, 99).is_empty(), "No blind recommendation for " + id)
	check.call(demo.view() == first, "Probing reveals nothing and changes nothing")
	var other := demo.world.field_view(Demo.RIVAL)
	check.call(other.contacts.keys() == [DRIFT] and not other.teams.has("delta"), "Rival sees only local signals")
	_act(demo, DRIFT, Field.SURVEY)
	check.call(demo.world.field_view(Demo.RIVAL).contacts == other.contacts, "Survey is private to the observer")
	check.call(first.contacts[DRIFT].status == "unknown", "Old views remain detached")
	var known: Dictionary = demo.view().contacts[DRIFT]
	check.call(known.seen_min == 20 and known.lots.circuits.is_read_only() and known.tow.hull_hp == 160,
			"Survey reveals condition and frozen inventory")


static func _commands(check: Callable) -> void:
	var demo := _start()
	var world := demo.world
	var scan := _order(demo, RELAY, Field.SURVEY)
	var request := {"id": "scan", "type": Field.SURVEY, "actor_id": PLAYER, "expected_revision": 0, "payload": scan}
	var before := demo.view()
	for patch in [{"fleet_id": "delta"}, {"fleet_id": "rival"}, {"site_id": "absent"},
			{"expected_min": 1}, {"cargo": 500}, {"fleet_id": 3}, {"site_id": []}]:
		var bad := scan.merged(patch, true)
		check.call(not world.submit(PLAYER, request.merged({"payload": bad}, true)).accepted
				and demo.view() == before, "Reject malformed or nonlocal survey " + str(patch))
	check.call(world.submit(Demo.RIVAL, request).error_code == "invalid_actor", "Check authenticated actor")
	check.call(world.submit(PLAYER, request.merged({"expected_revision": 1}, true)).error_code == "stale_revision",
			"Guard expected revision")
	world.set_paused(true)
	check.call(world.submit(PLAYER, request).error_code == "clock_busy" and demo.view() == before, "No paused work")
	world.set_paused(false)
	check.call(world.submit(PLAYER, request).accepted and world.now_min() == 20, "Commit survey at completion")
	check.call(world.submit(PLAYER, request).error_code == "duplicate_command", "No second debit on replay")
	check.call(_act(demo, RELAY, Field.SURVEY) == "already_surveyed", "Do not survey twice")
	check.call(_act(demo, RELAY, Field.TOW) == "tow_unavailable", "No hull at the relay")
	check.call(demo.view().teams.echo.supplies == 24 and demo.view().teams.delta.supplies == 25, "Local stores")
	world.schedule_event(30, 0, "test_boundary")
	before = demo.view()
	check.call(_act(demo, RELAY, Field.TAKE, ["record"]) == "clock_busy" and demo.view() == before,
			"Never skip a scheduled boundary")


static func _contract(check: Callable) -> void:
	var demo := _start()
	var needs := Needs.new()
	needs.survey("institute", {RELAY: {"of_interest": true, "surveyed": false}}, RELAY)
	var registry := Contracts.Registry.new()
	var book := Contracts.new(demo.world)
	check.call(registry.load_file(Contracts.CATALOGUE).is_empty() and book.configure(registry, {"institute": 500}) == ""
			and book.assess(needs.rows, 0, 0) == "", "Fund a survey at a real contact")
	var id: String = book.offers()[0].id
	var order := {"type": Contracts.ACCEPT, "id": "accept", "actor_id": PLAYER, "expected_revision": book.revision(),
			"payload": {"fleet_id": "delta", "contract_id": id, "expected_min": 0}}
	check.call(book.submit(PLAYER, order).error_code == "site_unavailable", "Survey requires local ship")
	order.payload.fleet_id = "echo"
	check.call(book.submit(PLAYER, order).accepted, "Assign the survey")
	demo.preview(Field.SURVEY, _order(demo, RELAY, Field.SURVEY))
	_act(demo, VESSEL, Field.SURVEY)
	book.sync()
	check.call(book.commissions(PLAYER).available_cr == 0, "Neither a preview nor another site pays")
	_act(demo, RELAY, Field.SURVEY)
	book.sync()
	book.sync()
	check.call(book.commissions(PLAYER) == {"available_cr": 400, "pending_cr": 0}
			and book.contract(PLAYER, id).state == "paid", "Only the assigned observation pays once")


static func _choices(check: Callable) -> void:
	var demo := _start()
	_act(demo, VESSEL, Field.SURVEY)
	var before := demo.view()
	check.call(_act(demo, VESSEL, Field.TAKE, ["logs", "device"]) == "choose_one" and demo.view() == before,
			"Collapse prevents a second extraction even when both lots fit")
	check.call(_act(demo, VESSEL, Field.TAKE, ["logs"]) == "" and demo.view().teams.echo.hold.keys() == ["echo_02"],
			"Recover logs instead of equipment")
	check.call(_act(demo, VESSEL, Field.TAKE, ["device"]) == "depleted", "Cannot return to the collapsed vessel")
	var replay := _start()
	_act(replay, VESSEL, Field.SURVEY)
	_act(replay, VESSEL, Field.TAKE, ["logs"])
	check.call(replay.world.campaign_hash() == demo.world.campaign_hash(), "Replaying the same expedition matches")
	var alternative := _start()
	_act(alternative, VESSEL, Field.SURVEY)
	_act(alternative, VESSEL, Field.TAKE, ["device"])
	check.call(alternative.world.campaign_hash() != demo.world.campaign_hash(), "Same time and costs, different cargo")
	_act(demo, DRIFT, Field.SURVEY)
	before = demo.view()
	for picks in [[], ["fake"], ["metals", "metals"], [42], ["circuits", "metals"]]:
		check.call(_act(demo, DRIFT, Field.TAKE, picks) != "" and demo.view() == before,
				"Reject invalid cargo atomically " + str(picks))
	var quote := demo.preview(Field.TAKE, _order(demo, DRIFT, Field.TAKE, ["circuits", "metals"]))
	check.call(quote.error_code == "cargo_full" and quote.cargo == 18 and quote.free == 16,
			"Reserve space for supplies through loading")
	check.call(_act(demo, DRIFT, Field.TAKE, ["metals", "frames"]) == "" and demo.view().teams.delta.used == 16,
			"Exact capacity is legal")
	check.call(demo.world.field_view(Demo.RIVAL).teams.rival.hold.is_empty(), "Rival cannot duplicate a prior recovery")


static func _deadlines(check: Callable) -> void:
	var demo := _start()
	_act(demo, DRIFT, Field.SURVEY)
	var order := _order(demo, DRIFT, Field.TAKE, ["frames"])
	demo.world.advance_time(130)
	check.call(demo.act(Field.TAKE, order, 1) == "stale_time", "Clock change invalidates a draft")
	var before := demo.view()
	check.call(_act(demo, DRIFT, Field.TAKE, ["frames"]) == "site_expired" and demo.view() == before,
			"Cannot complete recovery at the expiry boundary")
	demo.world.advance_time(30)
	var expired: Dictionary = demo.view().contacts[DRIFT]
	check.call(expired.status == "expired" and expired.lots.is_empty() and not expired.has("tow"),
			"Expiry removes inventory and tow opportunity")


static func examples(check: Callable) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var demo := _start()
	if demo == null:
		return rows
	for id in [RELAY, VESSEL]:
		check.call(_act(demo, id, Field.SURVEY) == "", "Survey " + id)
		var view := demo.view()
		var items := Demo.recommended(view.contacts[id], view.teams.echo.free)
		check.call(_act(demo, id, Field.TAKE, items) == "", "Recover " + id)
	var player := demo.view()
	var rival := demo.world.field_view(Demo.RIVAL)
	check.call(player.minute == 150 and player.contacts[DRIFT].status == "unknown"
			and not player.contacts[DRIFT].has("lots"), "Rival recovery does not reveal a site")
	check.call(player.teams.echo.hold.keys() == ["echo_01", "echo_03"] and player.teams.echo.used == 16
			and player.contacts[RELAY].coordinates_ly == Vector2i(-8, -14), "Keep the guidance record and assembly")
	check.call(rival.teams.rival.used == 14 and rival.teams.rival.supplies == 22
			and rival.contacts[DRIFT].seen_min == 120, "Second crew surveys and loads at its own expense")
	_act(demo, DRIFT, Field.SURVEY)
	check.call(demo.view().contacts[DRIFT].status == "depleted" and demo.view().contacts[DRIFT].lots.is_empty(),
			"Late survey sees an exhausted freighter")
	check.call(_act(demo, DRIFT, Field.TAKE, ["frames"]) == "depleted" and _act(demo, DRIFT, Field.TOW) == "depleted",
			"No recovery after a rival wins")
	rows.append(_row("Ancient sites first", demo, "rival"))
	demo = _start()
	_act(demo, DRIFT, Field.SURVEY)
	var delta: Dictionary = demo.view().teams.delta
	var best := Demo.recommended(demo.view().contacts[DRIFT], delta.free)
	check.call(best == ["circuits", "frames"], "Stable ranking skips oversized lots")
	check.call(_act(demo, DRIFT, Field.TAKE, best) == "" and demo.view().teams.delta.free == 4,
			"Carry only the two selected lots")
	check.call(demo.world.ship_fit(Demo.FREIGHTER).is_empty() and _act(demo, DRIFT, Field.TOW) == "depleted",
			"Stripping retires this fit and blocks towing")
	rows.append(_row("Cargo first", demo, "delta"))
	demo = _start()
	var fit := demo.world.ship_fit(Demo.FREIGHTER)
	_act(demo, DRIFT, Field.SURVEY)
	check.call(_act(demo, DRIFT, Field.TOW) == "", "Recover the disabled freighter")
	var ship := demo.world.entity(Demo.FREIGHTER)
	check.call(ship.legal_owner_id == PLAYER and ship.fleet_id == "delta" and demo.world.fleet_members("delta").size() == 2
			and demo.view().teams.delta.tow_hp == 160, "Restore title, membership and partial hull together")
	check.call(not fit.is_empty() and demo.world.ship_fit(Demo.FREIGHTER) == fit and demo.view().teams.delta.used == 0,
			"Tow preserves actual fit without taking cargo")
	check.call(_act(demo, DRIFT, Field.TOW) == "depleted" and _act(demo, DRIFT, Field.TAKE, ["metals"]) == "depleted",
			"No duplicate tow or cargo")
	rows.append(_row("Tow first", demo, "delta"))
	return rows


## Trusted diagnostics only. The player's screen never receives the rival's hold.
static func _row(route: String, demo: Demo, fleet: String) -> Dictionary:
	var view := demo.view()
	var actor := PLAYER if fleet == "delta" else Demo.RIVAL
	var team: Dictionary = demo.world.field_view(actor).teams[fleet]
	return {"route": route, "minute": view.minute, "drift_status": view.contacts[DRIFT].status,
			"quiet_reach": view.teams.echo.hold.keys(), "salvager": team.name, "lots": team.hold.keys(),
			"used": team.used, "supplies": team.supplies, "free": team.free, "tow_id": team.tow_id, "tow_hp": team.get("tow_hp", 0)}
