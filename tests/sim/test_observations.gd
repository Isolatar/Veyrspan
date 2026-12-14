extends RefCounted

const Session := preload("res://src/app/campaign_session.gd")
const World := Session.World
const Codec := Session.Saves.Codec
const GOLDEN := "res://tests/fixtures/saves/v7.json"
const CINDER := Vector2i(7000, 13000)


static func run(check: Callable) -> void:
	_boundary(check)
	_report(check)
	_survey(check)
	_reload(check)
	_rejections(check)


static func _boundary(check: Callable) -> void:
	var world: World = Session.Starter.load_fixture().world
	var before := world.campaign_hash()
	for id in ["", "raiders", "alliance", "unknown"]:
		check.call(world.chart(id) == {"error_code": "invalid_observer"}, "Reject unauthorised map " + id)
	var chart := world.chart("player")
	check.call(chart.is_read_only() and chart.nav.is_read_only() and chart.stars.is_read_only()
			and chart.stars[0].is_read_only() and chart.ports[0].services.is_read_only(),
			"Projections are recursively immutable")
	check.call(chart.stars.size() == 10 and chart.ports.size() == 1 and chart.bodies.size() == 1,
			"Public stars and local objects only")
	check.call(chart.contacts.is_empty() and chart.ships == ["Kestrel"] and chart.credits == 8000,
			"Only the player's own assets appear")
	var text := JSON.stringify(chart)
	for private_key in ["raiders", "pirate_activity", "orchard_port", "entity_ids", "hostile_controllers",
			"committed_ids", "starter_ship", "deadline", "cinder_prime"]:
		check.call(not text.contains(private_key), "Withhold " + private_key)
	check.call(before == world.campaign_hash(), "Map access never changes state")
	var session := Session.new()
	check.call(session.player_map().error_code == "no_campaign", "No blank campaign projection")
	session.start_fixture(Session.VOYAGE)
	var opening := session.campaign_hash()
	var points := [Vector2i(-6000, -3000)]
	var plan := session.player_preview(points)
	check.call(plan.exposure_uly > 0 and plan.fuel_micro > plan.distance_uly * 3,
			"Known storm included in the preview")
	check.call(session.campaign_hash() == opening, "Preview is free")
	var order := session.player_order("set_course", {"waypoints_mly": points}, 0, 0)
	check.call(order.accepted, "Confirm the preview")
	session.advance_time(plan.arrival_min)
	check.call(session.player_map().nav.fuel_micro == plan.reserve_micro, "Forecast matches actual storm fuel")


static func _report(check: Callable) -> void:
	var session := Session.new()
	session.start_fixture("intel")
	session.player_order("set_course", {"waypoints_mly": [CINDER]}, 0, 0)
	session.advance_time(886)
	check.call(session.player_map().contacts.is_empty(), "Out-of-range contact stays unknown at Cinder")
	session.player_order("move_local", {"target_km": Vector2i(6000, 0)}, 1, 886)
	session.advance_time(1)
	var first: Dictionary = session.player_map().contacts[0]
	check.call(first.live and first.seen_min == 887 and first.source == "Fleet sensors", "In-range observation")
	session.advance_time(2)
	session.pause_campaign(true)
	var live: Dictionary = session.player_map().contacts[0]
	check.call(live.live and live.seen_min == 889 and first.seen_min == 887,
			"New readings never mutate an older projection")
	check.call(live.estimate == "Unresolved signal" and not live.has("ships")
			and not live.has("owner_id"), "Do not infer fleet composition from a signal")
	var golden := FileAccess.get_file_as_string(GOLDEN).strip_edges()
	var saved := Codec.decode(golden)
	check.call(saved.error_code.is_empty() and saved.world.campaign_hash() == session.campaign_hash()
			and Codec.encode(saved.world, "intel").text == golden, "Schema 7 contact and paused clock")
	var world: World = saved.world
	world.set_paused(false)
	session.pause_campaign(false)
	var order := {"id": "helm_2", "actor_id": "player", "type": "move_local", "expected_revision": 2,
			"payload": {"expected_min": 889, "fleet_id": "player_fleet", "target_km": Vector2i.ZERO}}
	world.submit("player", order)
	session.player_order("move_local", {"target_km": Vector2i.ZERO}, 2, 889)
	world.advance_time(3)
	for i in 3:
		session.advance_time(1)
	var old: Dictionary = session.player_map().contacts[0]
	check.call(not old.live and old.seen_min == 890 and old.age_min == 2,
			"Last seen minute survives leaving the footprint")
	check.call(world.campaign_hash() == session.campaign_hash(), "Sweeps agree across tick sizes")
	session.advance_time(60)
	var stale: Dictionary = session.player_map().contacts[0]
	check.call(stale.position_km == old.position_km and stale.seen_min == old.seen_min
			and stale.uncertainty_km > old.uncertainty_km
			and is_equal_approx(stale.confidence, old.confidence * .5), "Confidence decays without tracking")
	session.player_order("set_course", {"waypoints_mly": [CINDER + Vector2i(1000, 0)]}, 3, 952)
	session.advance_time(60)
	check.call(session.player_map().contacts[0].seen_min == old.seen_min
			and session.player_map().local.error_code == "outside_system", "No remote signal refresh")


static func _survey(check: Callable) -> void:
	var session := Session.new()
	session.start_generated("survey", "base:systems_30", 1)
	var initial := session.player_map()
	var frontier := Vector2i(-3000, 3000)
	check.call(initial.stars.size() < 30 and not _includes(initial.stars, frontier),
			"Generated uncharted geography is withheld")
	session.player_order("set_course", {"waypoints_mly": [frontier]}, 0, 0)
	session.advance_time(120)
	check.call(_includes(session.player_map().stars, frontier), "Discover a frontier system in sensor range")
	var slot := "survey_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var loaded := Session.new()
	check.call(session.save_slot(slot).error_code == "" and loaded.load_slot(slot, "survey").error_code == ""
			and loaded.player_map() == session.player_map(), "Restore discovered geography in transit")
	DirAccess.remove_absolute(Session.Saves.DIRECTORY.path_join("slot_" + slot + ".json"))
	loaded.player_order("set_course", {"waypoints_mly": [initial.nav.position_mly]}, 1, 120)
	loaded.advance_time(121)
	check.call(_includes(loaded.player_map().stars, frontier), "Discovered stars outlast sensor coverage")


static func _includes(stars: Array, point: Vector2i) -> bool:
	for star in stars:
		if star.position_mly == point:
			return true
	return false


static func _reload(check: Callable) -> void:
	var session := Session.new()
	session.start_fixture(Session.VOYAGE)
	var points := [Vector2i(3000, 0), Vector2i(3000, 4000)]
	session.player_order("set_course", {"waypoints_mly": points}, 0, 0)
	session.advance_time(75)
	session.pause_campaign(true)
	var before := session.player_map()
	var slot := "chart_" + Crypto.new().generate_random_bytes(12).hex_encode()
	var copy := Session.new()
	check.call(session.save_slot(slot).error_code == "" and copy.load_slot(slot, Session.VOYAGE).error_code == "",
			"Save and load active navigation")
	DirAccess.remove_absolute(Session.Saves.DIRECTORY.path_join("slot_" + slot + ".json"))
	copy.advance_time(50)
	check.call(before == copy.player_map() and before.route == points and before.paused and before.nav.now_min == 75,
			"Restore time, pause, route, position and balances")
	copy.pause_campaign(false)
	copy.advance_time(105)
	check.call(copy.player_map().route == [points[1]], "Only remaining legs appear")
	var fuel: int = copy.player_map().nav.fuel_micro
	copy.player_order("cancel_course", {}, 1, 180)
	copy.advance_time(300)
	check.call(copy.player_map().route.is_empty() and copy.player_map().nav.fuel_micro == fuel,
			"A cancelled course stays cancelled")


static func _rejections(check: Callable) -> void:
	var golden := FileAccess.get_file_as_string(GOLDEN)
	for fault in ["future", "bad_id", "wrong_system", "missing_field", "manifest", "bad_time"]:
		var doc: Dictionary = JSON.parse_string(golden)
		var obs: Dictionary = doc.world.observations
		match fault:
			"future": obs.seen_min = "890"
			"bad_id": obs.discovered = ["missing"]
			"wrong_system": obs.signal_system = "vs_01"
			"missing_field": obs.erase("seen_min")
			"manifest": doc.content_manifest.pop_back()
			"bad_time": obs.seen_min = "0889"
		doc.erase("checksum")
		doc.schema_version = 7
		doc.checksum = JSON.stringify(doc, "", true, true).sha256_text()
		var result := Codec.decode(JSON.stringify(doc))
		check.call(not result.error_code.is_empty() and not result.has("world"), "Reject report " + fault)
