extends RefCounted

const Repairs := preload("res://tests/core/test_ship_repairs.gd")
const Yard := Repairs.Yard
const Staff := Repairs.Staff
const Fleet := Repairs.Fleet
const Scenario := Yard.Scenario
const World := Yard.World
const Codec := Yard.Codec
const Duel := Yard.Session.Duel
const INSTALL := World.Yard.Refits.INSTALL
const PART := {"station_id": "haven", "ship_id": "lumen", "slot_id": "s2", "definition_id": "base:autocannon_s"}
const GOLDEN := "res://tests/fixtures/saves/v14.json"


static func run(check: Callable) -> void:
	_exchange(check)
	_duel(check)
	_history(check)


static func _exchange(check: Callable) -> void:
	var world: World = Scenario.create().world
	check.call(world.preview_refit("exchange", PART).error_code == "not_customer"
			and not world.yard_view("player").ships.lumen.has("refit"), "No private fitting history for stock")
	Yard._reject(world, check, Fleet._request(world, INSTALL, PART), "not_controller")
	Yard._move(world, "lumen", "aurora")
	for pair in [
		[{"ship_id": "sentinel"}, "not_owner"], [{"ship_id": "ghost"}, "ship_unavailable"],
		[{"price_cr": 0}, "invalid_payload"], [{"station_id": "other"}, "yard_unavailable"],
		[{"slot_id": "drive"}, "unknown_hardpoint"], [{"definition_id": "base:missing"}, "unknown_weapon"],
		[{"definition_id": "base:pd_s"}, "already_installed"], [{"definition_id": "base:cannon_m"}, "incompatible_slot"]
	]:
		Yard._reject(world, check, Fleet._request(world, INSTALL, PART.merged(pair[0], true)), pair[1])
	var quote := world.preview_refit("player", PART)
	check.call(quote.is_read_only() and quote.installed.is_read_only() and quote.previous == "base:pd_s"
			and quote.fit == 17 and quote.power == 35 and quote.price_cr == 1000, "Quote the complete proposed fit")
	var request := Fleet._request(world, INSTALL, PART)
	check.call(world.submit("player", request).accepted, "Install one weapon")
	Yard._reject(world, check, request, "duplicate_command")
	var view := world.yard_view("player")
	check.call(view.ships.lumen.installed == quote.installed and view.armoury.stock["base:pd_s"] == 3
			and view.armoury.stock[PART.definition_id] == 1 and view.ships.lumen.refit.history.size() == 1
			and world.snapshot().yard.balances == {"player": 64000, "exchange": 86000}, "Conserve credits and stock")
	check.call(Fleet._order(world, INSTALL, PART.merged({"slot_id": "s1"}, true)), "Install last copy")
	world = Repairs._roundtrip(world, check)
	Yard._reject(world, check, Fleet._request(world, INSTALL, PART.merged({"ship_id": "wren"}, true)), "out_of_stock")
	check.call(Yard._move(world, "lumen", "meridian").accepted and Yard._move(world, "lumen", "stock").accepted
			and Yard._move(world, "lumen", "aurora").accepted and world.ship_fit("lumen").s1 == PART.definition_id
			and world.yard_view("player").ships.lumen.refit.history.size() == 2, "Loadout follows the traded hull")
	Repairs._roundtrip(world, check)
	var sides := {"dawn": ["aurora"], "dusk": ["stock"]}
	check.call(world.reserve_encounter("lock", "reach", Vector2i.ZERO, sides, world.revision(), 0) == "",
			"Reserve before editing")
	Yard._reject(world, check, Fleet._request(world, INSTALL, PART), "participant_reserved")


static func _ready_ship(exchange: bool) -> World:
	var world: World = Scenario.create().world
	Yard._move(world, "lumen", "aurora")
	if exchange:
		Fleet._order(world, INSTALL, PART)
	Staff._order(world, Staff.P.RECRUIT, "lumen")
	Staff._order(world, Staff.P.DESIGNATE, "lumen")
	return world


static func _duel(check: Callable) -> void:
	var world: World = Scenario.create().world
	Yard._move(world, "lumen", "aurora")
	var before := world.campaign_hash()
	check.call(Duel.run(world, "lumen", 0).error_code == "stale_revision"
			and Duel.run(world, "lumen", 1).error_code == "crew_required"
			and world.campaign_hash() == before, "Reject stale and uncrewed duels before reservation")
	Staff._order(world, Staff.P.RECRUIT, "lumen")
	check.call(Duel.run(world, "lumen", 2).error_code == "flagship_required", "Only the flagship can deploy")
	Staff._order(world, Staff.P.DESIGNATE, "lumen")
	Fleet._order(world, INSTALL, PART.merged({"slot_id": "s1", "definition_id": "base:pd_s"}, true))
	check.call(Duel.run(world, "lumen", world.revision()).error_code == "weapon_required", "PD cannot attack ships")
	world = _ready_ship(true)
	before = world.campaign_hash()
	var result := Duel.run(world, "lumen", world.revision())
	check.call(result.error_code == "" and world.campaign_hash() == before, "Settle on an independent candidate")
	if result.error_code != "":
		return
	var fought: World = result.world
	var view := fought.yard_view("player")
	var ship: Dictionary = view.ships.lumen
	check.call(ship.hull_hp == 378 and ship.hull_limit == 520 and ship.ammo == {"s1": 47, "s2": 47}
			and ship.personnel.count == 15 and ship.condition.xp == 1 and view.service.minute == 1
			and view.ships.wren.personnel.count == 32, "Combat spends ammunition and carries losses to the yard")
	var original := _ready_ship(false)
	var baseline := Duel.run(original, "lumen", original.revision())
	check.call(baseline.error_code == "" and baseline.world.yard_view("player").ships.lumen.hull_hp != ship.hull_hp,
			"Installed weapons change the duel outcome")
	var swap := PART.merged({"definition_id": "base:pd_s"}, true)
	Repairs._order(fought, Repairs.R.REPAIR, "lumen")
	Yard._reject(fought, check, Fleet._request(fought, INSTALL, swap), "in_service")
	check.call(Duel.run(fought, "lumen", fought.revision()).error_code == "in_service", "No duel during service")
	Repairs._order(fought, Repairs.R.FINISH, "lumen")
	fought = Repairs._roundtrip(fought, check)
	check.call(Fleet._order(fought, INSTALL, swap) and fought.yard_view("player").ships.lumen.ammo == ship.ammo
			and fought.yard_view("player").ships.lumen.hull_hp == 520, "No free ammo or restoration on exchange")
	fought = Repairs._roundtrip(fought, check)
	check.call(Staff._order(fought, Staff.P.RECRUIT, "lumen"), "Reinforce after reload")
	var again := Duel.run(fought, "lumen", fought.revision())
	check.call(again.error_code == "" and again.report.ships.lumen.initial_hull == 520
			and again.report.ships.lumen.initial_armour == 0 and again.world.yard_view("player").ships.lumen.ammo.s1 < 47
			and again.world.yard_view("player").ships.lumen.ammo.s2 == 47, "Next duel uses prior damage and remaining ammo")
	if again.error_code == "":
		Repairs._roundtrip(again.world, check)


static func sample() -> World:
	var world := _ready_ship(true)
	world = Duel.run(world, "lumen", world.revision()).world
	Repairs._order(world, Repairs.R.REPAIR, "lumen")
	Repairs._order(world, Repairs.R.FINISH, "lumen")
	return world


static func _history(check: Callable) -> void:
	for version in range(9, 14):
		var old := Codec.decode(FileAccess.get_file_as_string("res://tests/fixtures/saves/v%d.json" % version))
		var target := "lumen" if version == 9 else "wren"
		var swapped := Fleet._order(old.world, INSTALL, PART.merged({"ship_id": target}, true))
		check.call(swapped, "Exchange on earlier yard v%d" % version)
		Repairs._roundtrip(old.world, check)
	var saved := Codec.encode(sample(), Scenario.ID)
	check.call(saved.text == FileAccess.get_file_as_string(GOLDEN).strip_edges(), "Stable schema 14 repaired flagship")
	for fault in ["fit", "missing", "slot", "price", "manifest", "chronology"]:
		var data: Dictionary = JSON.parse_string(saved.text)
		var yard: Dictionary = data.history.yard
		data.schema_version = 14
		match fault:
			"fit": yard.loadouts.lumen.s2 = "base:pd_s"
			"missing": yard.erase("loadouts")
			"slot": yard.moves[1].payload.slot_id = "shield"
			"price": yard.moves[1].price_cr = "0"
			"manifest": data.content_manifest.pop_back()
			"chronology": yard.moves[1].after_battles = "1"
		data.erase("checksum")
		data.checksum = JSON.stringify(data, "", true, true).sha256_text()
		var rejected := Codec.decode(JSON.stringify(data))
		check.call(rejected.error_code != "" and not rejected.has("world"), "Reject re-signed refit " + fault)
