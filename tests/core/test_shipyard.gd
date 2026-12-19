extends RefCounted

const Scenario := preload("res://src/sim/shipyard_scenario.gd")
const World := Scenario.World
const Yard := World.Yard
const Session := preload("res://src/app/campaign_session.gd")
const Codec := Session.Saves.Codec
const Fixtures := preload("res://tests/battle/test_tactical_combat.gd")
const Auto := preload("res://src/battle/auto_resolver.gd")
const GOLDEN := "res://tests/fixtures/saves/v9.json"
const PLAYER := "player"


static func run(check: Callable) -> void:
	_transactions(check)
	_rejections(check)
	_history(check)
	_battle(check)


static func _request(world: World, ship: String, to: String) -> Dictionary:
	var option: Dictionary = world.yard_view(PLAYER).ships[ship].actions[to]
	return {"id": "deal_%d" % world.revision(), "type": option.type, "actor_id": PLAYER,
			"payload": option.payload.duplicate(), "expected_revision": world.revision()}


static func _move(world: World, ship: String, to: String) -> Dictionary:
	return world.submit(PLAYER, _request(world, ship, to))


static func _reject(world: World, check: Callable, request: Dictionary, code: String, actor: String = PLAYER) -> void:
	var before := world.campaign_hash()
	var old := world.yard_view(PLAYER)
	var receipt := world.submit(actor, request)
	check.call(not receipt.accepted and receipt.error_code == code and receipt.events.is_empty()
			and world.campaign_hash() == before and old == world.yard_view(PLAYER),
			"Atomic rejection of %s, got %s" % [code, receipt.error_code])


static func _transactions(check: Callable) -> void:
	var world: World = Scenario.create().world
	var view := world.yard_view(PLAYER)
	check.call(view.credits_cr == 100000 and view.ships.size() == 7 and view.fleets.stock.ships.size() == 4,
			"Initial yard has seven existing hulls")
	check.call(view.is_read_only() and view.ships.lumen.actions.aurora.payload.is_read_only()
			and world.yard_view("exchange").is_empty() and not view.has("balances"), "Read-only scoped offers")
	check.call(view.ships.sentinel.owner_id == "government" and view.ships.sentinel.controller_id == PLAYER
			and view.ships.sentinel.actions.stock.error_code == "not_owner", "Government command is distinct from title")
	var count := world.entity_count()
	var fit := world.ship_fit("lumen")
	var request := _request(world, "lumen", "aurora")
	var bought := world.submit(PLAYER, request)
	check.call(bought.accepted and bought.revision == 1 and bought.events.size() == 1
			and bought.events[0].payload.price_cr == 35000, "Purchase once at authoritative price")
	check.call(world.entity("lumen").legal_owner_id == PLAYER and world.fleet_members("aurora").has("lumen")
			and not world.fleet_members("stock").has("lumen") and world.entity_count() == count, "Move stock without cloning")
	check.call(world.snapshot().yard.balances == {"player": 65000, "exchange": 85000}, "Buyer pays seller")
	check.call(view.credits_cr == 100000 and view.ships.lumen.owner_id == "exchange", "Old view unchanged")
	_reject(world, check, request, "duplicate_command")
	request.id = "again"
	_reject(world, check, request, "stale_revision")
	request.expected_revision = 1
	_reject(world, check, request, "ship_unavailable")
	request.payload.to_id = "bogus"
	bought.events[0].payload.price_cr = 1
	check.call(world.snapshot().yard.moves[0].payload.to_id == "aurora" and world.yard_view(PLAYER).credits_cr == 65000,
			"Request and receipt cannot alter ledger")
	_reject(world, check, _request(world, "argent", "aurora"), "fleet_full")
	var transfer := _move(world, "lumen", "meridian")
	check.call(transfer.accepted and transfer.events[0].payload.price_cr == 0
			and world.yard_view(PLAYER).credits_cr == 65000 and world.entity("lumen").legal_owner_id == PLAYER,
			"Free transfer preserves title and money")
	check.call(world.fleet_members("meridian") == ["lumen", "solace"] and not world.fleet_members("aurora").has("lumen"),
			"Both membership indexes updated")
	check.call(_move(world, "lumen", "stock").accepted and world.entity("lumen").legal_owner_id == "exchange"
			and world.snapshot().yard.balances == Scenario.CONFIG.balances, "Sale returns stock and credits")
	check.call(_move(world, "lumen", "aurora").accepted and world.ship_fit("lumen") == fit and world.entity_count() == count,
			"Repurchase retains identity and default equipment")
	check.call(world.entity("reach").sovereign_id == "government" and world.entity("haven").legal_owner_id == "exchange",
			"Trade has no effect on sovereignty or station ownership")


static func _rejections(check: Callable) -> void:
	var world: World = Scenario.create().world
	_reject(world, check, _request(world, "atlas", "meridian"), "insufficient_funds")
	_reject(world, check, _request(world, "solace", "stock"), "dealer_funds")
	_reject(world, check, _request(world, "sentinel", "stock"), "not_owner")
	_reject(world, check, _request(world, "sentinel", "meridian"), "not_owner")
	var request := _request(world, "lumen", "aurora")
	_reject(world, check, request, "invalid_actor", "government")
	request.actor_id = "government"
	_reject(world, check, request, "not_customer", "government")
	for pair in [["price_cr", 0], ["owner_id", PLAYER], ["ship_id", 123], ["from_id", null], ["to_id", []]]:
		request = _request(world, "lumen", "aurora")
		request.payload[pair[0]] = pair[1]
		_reject(world, check, request, "invalid_payload")
	for pair in [["ship_id", "missing", "ship_unavailable"], ["to_id", "unknown", "invalid_fleet"],
			["station_id", "remote", "yard_unavailable"], ["to_id", "stock", "invalid_fleet"]]:
		request = _request(world, "lumen", "aurora")
		request.payload[pair[0]] = pair[1]
		_reject(world, check, request, pair[2])
	for kind in [Yard.SELL, Yard.TRANSFER]:
		request = _request(world, "lumen", "aurora")
		request.type = kind
		_reject(world, check, request, "invalid_route")
	check.call(_move(world, "lumen", "aurora").accepted, "Rejected commands consumed no ID")
	_reject(world, check, _request(world, "kite", "meridian"), "insufficient_funds")
	check.call(_move(world, "solace", "stock").accepted and world.fleet_members("meridian").is_empty(),
			"Purchase funds a previously unaffordable sale")
	check.call(_move(world, "lumen", "meridian").accepted, "Empty fleet can receive a transfer")
	check.call(world.snapshot().yard.balances == {"player": 127000, "exchange": 23000}, "Conserve total funds")


static func sample() -> World:
	# Keep the pre-repair opening for the historical byte fixture.
	var world: World = Scenario.create(false).world
	_move(world, "lumen", "aurora")
	_move(world, "lumen", "meridian")
	_move(world, "wren", "stock")
	return world


static func _history(check: Callable) -> void:
	var world := sample()
	var opening: World = Scenario.create().world
	var initial := Codec.decode(Codec.encode(opening, Scenario.ID).text)
	check.call(initial.error_code == "" and initial.world.campaign_hash() == opening.campaign_hash(),
			"Save a fresh shipyard before the first order")
	var saved := Codec.encode(world, Scenario.ID)
	check.call(saved.text == FileAccess.get_file_as_string(GOLDEN).strip_edges(), "Stable schema 9 bytes")
	var restored := Codec.decode(saved.text)
	check.call(restored.error_code == "" and restored.world.campaign_hash() == world.campaign_hash()
			and restored.world.yard_view(PLAYER) == world.yard_view(PLAYER), "Exact balances, ownership and fit on reload")
	var request := _request(restored.world, "wren", "meridian")
	request.id = "deal_0"
	_reject(restored.world, check, request, "duplicate_command")
	check.call(_move(restored.world, "wren", "meridian").accepted, "Stock available after reload")
	for fault in ["price", "quoted", "hull", "cash", "amount", "invent", "owner", "fleet", "order", "duplicate", "battle", "route", "loan"]:
		var data: Dictionary = JSON.parse_string(saved.text)
		var yard: Dictionary = data.history.yard
		match fault:
			"price": yard.moves[0].payload.price_cr = "1"
			"quoted": yard.moves[0].price_cr = "0"
			"hull": yard.moves[0].hull_id = "base:cruiser_assault"
			"cash": yard.balances.player = "999999"
			"amount": yard.balances.exchange = "001"
			"invent": data.world.entities.pop_back()
			"owner", "fleet":
				for ship in data.world.entities:
					if ship.id == "lumen":
						ship["legal_owner_id" if fault == "owner" else "fleet_id"] = "exchange"
			"order": yard.moves.reverse()
			"duplicate": yard.moves[1].id = yard.moves[0].id
			"battle": yard.moves[0].after_battles = "2"
			"route": yard.moves[0].type = Yard.TRANSFER
			"loan": yard.moves[2].payload.ship_id = "sentinel"
		data.erase("checksum")
		data.schema_version = 9
		data.checksum = JSON.stringify(data, "", true, true).sha256_text()
		var rejected := Codec.decode(JSON.stringify(data))
		check.call(rejected.error_code != "" and not rejected.has("world"), "Reject re-signed yard " + fault)
	var session := Session.new()
	session.activate(Scenario.ID, world)
	var slot := "yard_" + Crypto.new().generate_random_bytes(10).hex_encode()
	check.call(session.save_slot(slot).error_code == "", "Verify staged yard on disk")
	session.activate("other", Scenario.create().world)
	check.call(session.load_slot(slot, Scenario.ID).error_code == "" and session.campaign_hash() == world.campaign_hash(),
			"Restore yard through session")
	var path := Session.Saves.DIRECTORY.path_join("slot_" + slot + ".json")
	var impostor := Codec.encode(Session.Starter.load_fixture().world, Scenario.ID)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(impostor.text)
	file.close()
	check.call(session.load_slot(slot, Scenario.ID).error_code == "unexpected_campaign"
			and session.campaign_hash() == world.campaign_hash(), "Matching campaign label alone cannot replace a yard")
	DirAccess.remove_absolute(path)


static func _battle(check: Callable) -> void:
	var world: World = Scenario.create().world
	_move(world, "lumen", "aurora")
	var groups := {"dawn": ["aurora"], "dusk": ["stock"]}
	check.call(world.reserve_encounter("trial", "reach", Vector2i.ZERO, groups, 1, 0) == "", "Reserve yard participants")
	_reject(world, check, _request(world, "lumen", "meridian"), "participant_reserved")
	_reject(world, check, _request(world, "solace", "aurora"), "participant_reserved")
	_reject(world, check, _request(world, "argent", "meridian"), "participant_reserved")
	world.advance_encounter("trial", "deploy", 2, "deployment")
	world.advance_encounter("trial", "start", 3, "active")
	var encounter := world.encounter("trial")
	check.call(encounter.ships.lumen.installed == world.ship_fit("lumen"), "Snapshot carries acquired fit")
	var fits := {}
	for id in encounter.ships:
		var fit := Fixtures._fit()
		if encounter.ships[id].side == "dawn":
			fit.mounts["front"] = Fixtures._slot()
		else:
			fit.hull = 10
		fits[id] = fit
	var result := Auto.resolve(encounter, Fixtures._catalogue(), fits)
	check.call(world.commit_battle(result, "settle", 4).error_code == "", "Settle under owner at battle time")
	_reject(world, check, _request(world, "argent", "meridian"), "ship_disabled")
	var prior := world.battle_state("lumen")
	check.call(_move(world, "lumen", "stock").accepted and world.battle_state("lumen") == prior,
			"Sale keeps the battle record")
	var restored := Codec.decode(Codec.encode(world, Scenario.ID).text)
	check.call(restored.error_code == "" and restored.world.campaign_hash() == world.campaign_hash()
			and restored.world.entity("lumen").legal_owner_id == "exchange"
			and restored.world.battle_state("lumen").legal_owner_id == PLAYER,
			"Replay ownership changes on either side of a battle")
