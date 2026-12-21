extends RefCounted
## Branch a single commissioned posting into three independent outcomes.
## No disk slots or active campaign are touched.

const Scenario := preload("res://src/sim/service_scenario.gd")
const Codec := preload("res://src/persistence/save_codec.gd")
const World := Scenario.World
const Service := World.Service
const OFFICER := Scenario.OFFICER
const HOME := "alliance"
const NEXT := "directorate"


static func _row(world: World, event: String) -> Dictionary:
	var record := world.service_view(OFFICER)
	var ship := world.entity("warden")
	var standing: Dictionary = world.player_reputation(OFFICER).factions.get(HOME, World.Reputation.NEUTRAL)
	return {"event": event, "minute": record.minute, "faction_id": record.faction_id,
			"status": record.status, "rank": record.rank, "wallet_cr": record.wallet_cr,
			"warden_owner": ship.legal_owner_id, "warden_controller": world.entity(ship.fleet_id).controller_id,
			"contested": not record.dispute.is_empty(), "relations": standing.relations,
			"wren_owner": world.entity("wren").legal_owner_id}


static func _reload(world: World) -> World:
	var encoded := Codec.encode(world, "service")
	if encoded.error_code != "":
		return null
	var decoded := Codec.decode(encoded.text)
	if decoded.error_code != "" or decoded.world.campaign_hash() != world.campaign_hash():
		return null
	return decoded.world


static func example() -> Dictionary:
	var world := Scenario.create()
	if world == null or Scenario.order(world, Service.JOIN, {"faction_id": HOME}) != "":
		return {}
	var rows := [_row(world, "Contract signed")]
	if Scenario.order(world, Service.START) != "":
		return {}
	world.advance_time(Service.WATCH_MIN)
	if Scenario.order(world, Service.PROMOTE, {}, HOME) != "":
		return {}
	rows.append(_row(world, "Commissioned"))
	if Scenario.order(world, Service.START) != "":
		return {}
	world.advance_time(Service.WATCH_MIN)
	rows.append(_row(world, "Patrol paid"))
	var resigned := _reload(world)
	if resigned == null or Scenario.order(resigned, Service.RESIGN) != "":
		return {}
	resigned = _reload(resigned)
	if resigned == null:
		return {}
	var outcomes := [_row(resigned, "Resigned")]
	if Scenario.order(world, Service.DEFECT, {"faction_id": NEXT}) != "":
		return {}
	rows.append(_row(world, "Defected"))
	for decision in ["return", "cede"]:
		var branch := _reload(world)
		if branch == null or Scenario.order(branch, Service.SETTLE, {"decision": decision}, HOME) != "":
			return {}
		var restored := _reload(branch)
		if restored == null:
			return {}
		outcomes.append(_row(restored, "Recalled" if decision == "return" else "Ceded"))
	for row in outcomes:
		if (row.wren_owner != OFFICER or row.wallet_cr != 200 or row.contested
				or row.warden_owner != (NEXT if row.event == "Ceded" else HOME)
				or row.warden_controller != row.warden_owner):
			return {}
	if not rows.back().contested or world.payroll_view(HOME).available_cr != Scenario.FUNDS[HOME] - 200:
		return {}
	return {"history": rows, "outcomes": outcomes, "private_ship": "wren", "government_ship": "warden"}


static func run(json: bool) -> int:
	var report := example()
	if report.is_empty():
		return 1
	if json:
		print(JSON.stringify(report))
		return 0
	print("Veyrspan M08.03   |   Faction service   |   Wren remains private throughout")
	print("Two funded watches earn 80 CR as a contractor and 120 CR as a lieutenant.\n")
	print("Event              Employer       Role          CR   Warden owner    Control      Alliance")
	for row in report.history + report.outcomes:
		if row.event == "Resigned":
			print("\nAlternative endings after the patrol (resign or defect with either settlement)")
		var role: String = row.rank if row.rank != "" else row.status.capitalize()
		var control: String = "Frozen" if row.contested else row.warden_controller.capitalize()
		print("%-18s %-14s %-12s %4d   %-15s %-12s %8d" % [row.event, row.faction_id.capitalize()
				if row.faction_id != "" else "-", role, row.wallet_cr, row.warden_owner.capitalize(), control, row.relations])
	print("\nPASS: Service payroll, resignation, disputed custody and both settlements survived replay.")
	return 0
