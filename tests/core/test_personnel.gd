extends RefCounted

const YardTests := preload("res://tests/core/test_shipyard.gd")
const Scenario := YardTests.Scenario
const World := Scenario.World
const P := World.Yard.Personnel
const Codec := YardTests.Codec
const GOLDEN := "res://tests/fixtures/saves/v10.json"


static func run(check: Callable) -> void:
	_crew(check)
	_posts(check)
	_loss(check)
	_history(check)


static func _request(world: World, kind: String, target: String, officer: String = "") -> Dictionary:
	var payload := {"target_id": target}
	if officer != "":
		payload.officer_id = officer
	return {"id": "staff_%d" % world.revision(), "type": kind, "actor_id": "player",
			"expected_revision": world.revision(), "payload": payload}


static func _order(world: World, kind: String, target: String, officer: String = "") -> bool:
	return world.submit("player", _request(world, kind, target, officer)).accepted


static func _crew(check: Callable) -> void:
	var world: World = Scenario.create().world
	var opening := world.yard_view("player")
	check.call(opening.ships.wren.personnel.is_read_only() and opening.officers.off_a.is_read_only()
			and not opening.ships.lumen.has("personnel") and world.yard_view("government").is_empty(),
			"Only the player sees personnel and only on controlled ships")
	var req := _request(world, P.RECRUIT, "wren")
	req.payload.xp_total = 100
	YardTests._reject(world, check, req, "invalid_payload")
	req = _request(world, P.RECRUIT, "wren")
	req.actor_id = "exchange"
	YardTests._reject(world, check, req, "not_customer", "exchange")
	YardTests._reject(world, check, _request(world, P.RECRUIT, "atlas"), "not_controller")
	YardTests._reject(world, check, _request(world, P.RECRUIT, "aurora"), "invalid_target")
	var stale := _request(world, P.DESIGNATE, "sentinel")
	stale.id = "stale"
	req = _request(world, P.RECRUIT, "wren")
	check.call(world.submit("player", req).accepted, "Fill Wren from reserve")
	YardTests._reject(world, check, req, "duplicate_command")
	YardTests._reject(world, check, stale, "stale_revision")
	YardTests._reject(world, check, _request(world, P.RECRUIT, "wren"), "crew_full")
	var view := world.yard_view("player")
	check.call(opening.reserve.count == 60 and view.reserve == {"count": 52, "xp_total": 520}
			and view.ships.wren.personnel.count == 40 and view.ships.wren.personnel.xp_total == 2000,
			"Eight recruits reduce mean XP from 60 to 50 without destroying XP")
	check.call(YardTests._move(world, "argent", "meridian").accepted and _order(world, P.RECRUIT, "argent")
			and YardTests._move(world, "lumen", "aurora").accepted and _order(world, P.RECRUIT, "lumen"),
			"Staff newly bought hulls")
	view = world.yard_view("player")
	check.call(view.reserve.count == 0 and view.ships.lumen.personnel.count == 22, "Partial complement at pool limit")
	YardTests._reject(world, check, _request(world, P.RECRUIT, "lumen"), "no_recruits")


static func _posts(check: Callable) -> void:
	var world: World = Scenario.create().world
	YardTests._reject(world, check, _request(world, P.ASSIGN, "haven", "off_b"), "invalid_target")
	YardTests._reject(world, check, _request(world, P.ASSIGN, "stock", "off_b"), "not_controller")
	YardTests._reject(world, check, _request(world, P.ASSIGN, "wren", "missing"), "invalid_officer")
	check.call(_order(world, P.ASSIGN, "wren", "off_a"), "Appoint a captain")
	YardTests._reject(world, check, _request(world, P.ASSIGN, "wren", "off_b"), "post_occupied")
	YardTests._reject(world, check, _request(world, P.ASSIGN, "meridian", "off_a"), "officer_busy")
	YardTests._reject(world, check, _request(world, P.RELEASE, "wren", "off_c"), "wrong_post")
	check.call(_order(world, P.ASSIGN, "aurora", "off_c")
			and world.yard_view("player").fleets.aurora.command_bonus == 11, "Only flagship captain and commander stack")
	check.call(_order(world, P.DESIGNATE, "sentinel") and world.yard_view("player").fleets.aurora.command_bonus == 7,
			"Replace the flagship under operational control")
	YardTests._reject(world, check, _request(world, P.DESIGNATE, "sentinel"), "already_flagship")
	check.call(_order(world, P.DESIGNATE, "wren") and YardTests._move(world, "wren", "meridian").accepted,
			"Transfer a flagship")
	var view := world.yard_view("player")
	check.call(view.fleets.aurora.command_bonus == 0 and view.fleets.aurora.commander_id == "off_c"
			and view.fleets.meridian.flagship_id == "solace" and view.ships.wren.personnel.captain_id == "off_a"
			and view.ships.wren.personnel.xp_total == 1920, "Captain follows the ship, designation stays vacant")
	check.call(YardTests._move(world, "wren", "stock").accepted, "Sell a staffed ship")
	view = world.yard_view("player")
	check.call(view.officers.off_a.target_id == "" and view.reserve == {"count": 92, "xp_total": 2520},
			"Sale returns crew and XP, releases captain")
	check.call(_order(world, P.RELEASE, "aurora", "off_c") and _order(world, P.ASSIGN, "sentinel", "off_c"),
			"Released commander may captain a government vessel")
	check.call(YardTests._move(world, "wren", "aurora").accepted and _order(world, P.RECRUIT, "wren")
			and world.yard_view("player").ships.wren.personnel.xp_total == 1095
			and world.yard_view("player").reserve.xp_total == 1425, "Rehire from a mixed pool without rounding drift")


static func _loss(check: Callable) -> void:
	var world: World = Scenario.create().world
	_order(world, P.ASSIGN, "wren", "off_a")
	_order(world, P.ASSIGN, "aurora", "off_b")
	var groups := {"dawn": ["aurora"], "dusk": ["stock"]}
	check.call(world.reserve_encounter("trial", "reach", Vector2i.ZERO, groups, world.revision(), 0) == "",
			"Reserve staffed fleet")
	for req in [_request(world, P.RELEASE, "aurora", "off_b"), _request(world, P.RECRUIT, "wren"),
			_request(world, P.DESIGNATE, "sentinel"), _request(world, P.ASSIGN, "sentinel", "off_c")]:
		YardTests._reject(world, check, req, "participant_reserved")
	world.advance_encounter("trial", "deploy", world.revision(), "deployment")
	world.advance_encounter("trial", "start", world.revision(), "active")
	var encounter := world.encounter("trial")
	check.call(encounter.fleets.aurora.command_bonus == 9 and encounter.ships.wren.personnel.count == 32
			and not encounter.ships.atlas.has("personnel"), "Freeze command inputs at reservation")
	var starts := {}
	var ends := {}
	for id in encounter.ships:
		starts[id] = {"hull": 100, "armour": 0, "ammo": {}}
		var live: bool = id == "sentinel"
		ends[id] = {"hull": 50 if live else 0, "armour": 0, "ammo": {},
				"status": "survived" if live else "disabled"}
	var result := World.Result.new(encounter, "tactical", 60, "dawn", starts, ends)
	check.call(world.commit_battle(result, "settle", world.revision()).error_code == "", "Win despite flagship loss")
	var view := world.yard_view("player")
	check.call(view.fleets.aurora.command_bonus == 0 and view.fleets.aurora.flagship_id == ""
			and view.officers.off_a.target_id == "" and view.ships.wren.personnel.count == 0,
			"Disabling flagship removes bonuses and releases captain")
	var reputation := world.player_reputation("player")
	check.call(reputation.personal_trust == {"off_a": -1, "off_b": -1},
			"Record the lost ship against captain and commander once before the post clears")
	var survivors: Dictionary = view.ships.sentinel.personnel
	check.call(survivors.count == 45 and survivors.xp_total == 2745 and survivors.morale == 45,
			"Losses remove aggregate XP and survivors gain experience")
	check.call(world.commit_battle(result, "again", world.revision()).error_code == "duplicate_result"
			and world.yard_view("player") == view and world.player_reputation("player") == reputation,
			"Never apply losses twice")
	YardTests._reject(world, check, _request(world, P.DESIGNATE, "wren"), "ship_disabled")
	check.call(_order(world, P.DESIGNATE, "sentinel") and _order(world, P.RECRUIT, "sentinel")
			and world.yard_view("player").fleets.aurora.command_bonus == 5, "Restore command with a live flagship")
	var restored := Codec.decode(Codec.encode(world, Scenario.ID).text)
	check.call(restored.error_code == "" and restored.world.player_reputation("player") == world.player_reputation("player"),
			"Rebuild personal trust using the posts held at battle time")
	check.call(restored.error_code == "" and restored.world.yard_view("player") == world.yard_view("player")
			and restored.world.yard_view("player").ships.sentinel.personnel.xp_total == 3195,
			"Replay personnel on both sides of a battle once")


static func sample() -> World:
	# Keep the pre-repair opening for the historical byte fixture.
	var world: World = Scenario.create(false).world
	_order(world, P.RECRUIT, "wren")
	_order(world, P.ASSIGN, "wren", "off_a")
	_order(world, P.ASSIGN, "meridian", "off_b")
	YardTests._move(world, "wren", "meridian")
	_order(world, P.DESIGNATE, "wren")
	return world


static func _history(check: Callable) -> void:
	var prior := Codec.decode(FileAccess.get_file_as_string(YardTests.GOLDEN))
	check.call(prior.error_code == "" and prior.world.yard_view("player").fleets.aurora.flagship_id == ""
			and _order(prior.world, P.DESIGNATE, "sentinel"), "Reconstruct a v9 sale before the first personnel order")
	var world := sample()
	var saved := Codec.encode(world, Scenario.ID)
	check.call(saved.text == FileAccess.get_file_as_string(GOLDEN).strip_edges(), "Stable schema 10 bytes")
	var restored := Codec.decode(saved.text)
	check.call(restored.error_code == "" and restored.world.player_reputation("player") == world.player_reputation("player"),
			"Restore trust after moving a staffed ship between fleets")
	check.call(restored.error_code == "" and restored.world.yard_view("player") == world.yard_view("player")
			and restored.world.campaign_hash() == world.campaign_hash(), "Restore staffed yard and posts")
	for fault in ["digest", "target", "duplicate", "shape", "downgrade", "manifest"]:
		var data: Dictionary = JSON.parse_string(saved.text)
		var yard: Dictionary = data.history.yard
		data.schema_version = 10
		match fault:
			"digest": yard.personnel_hash = "bad"
			"target": yard.moves[1].payload.target_id = "sentinel"
			"duplicate": yard.moves[2].payload.officer_id = "off_a"
			"shape": yard.moves[0].price_cr = "0"
			"downgrade":
				data.schema_version = 9
				yard.erase("personnel_hash")
				data.content_manifest.pop_back()
			"manifest": data.content_manifest.pop_back()
		data.erase("checksum")
		data.checksum = JSON.stringify(data, "", true, true).sha256_text()
		var rejected := Codec.decode(JSON.stringify(data))
		check.call(rejected.error_code != "" and not rejected.has("world"), "Reject re-signed personnel " + fault)
