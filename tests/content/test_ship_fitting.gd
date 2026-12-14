extends RefCounted

const Registry := preload("res://src/content/content_registry.gd")
const Session := preload("res://src/app/campaign_session.gd")
const Galaxy := Session.Starter.Galaxy
const FILE := Galaxy.SHIPS
const KESTREL := "base:frigate_patrol"
const START := {"s1": "base:autocannon_s", "s2": "base:laser_s", "s3": "base:pd_s",
		"drive": "base:drive_standard", "reactor": "base:reactor_standard", "shield": "base:shield_directional"}
# Independent acceptance values from Bible §§05–06, including shield overhead.
const HULLS := {
	"frigate_patrol": ["Kestrel", 1000, 40, 40, 3, 1, 42000, 35, 100, 20, 40, "autocannon_s laser_s pd_s"],
	"frigate_scout": ["Lantern", 650, 25, 35, 2, 1, 35000, 24, 75, 16, 32, "laser_s pd_s"],
	"destroyer_line": ["Bastion", 2400, 90, 60, 5, 2, 105000, 60, 180, 35, 71, "pd_s pd_s cannon_m laser_m"],
	"destroyer_missile": ["Pike", 1800, 70, 50, 5, 2, 115000, 60, 180, 40, 49, "pd_s pd_s missile_m missile_m"],
	"cruiser_assault": ["Anvil", 5500, 220, 100, 10, 4, 340000, 100, 320, 67, 137,
			"pd_s pd_s autocannon_s autocannon_s cannon_m cannon_m railgun_l"],
	"freighter_light": ["Wayfarer", 800, 30, 300, 4, 1, 55000, 15, 45, 3, 5, "pd_s"],
	"tanker_light": ["Reservoir", 900, 35, 60, 4, 1, 62000, 15, 45, 3, 5, "pd_s"],
	"salvager_light": ["Tern", 1100, 45, 160, 4, 2, 75000, 25, 60, 7, 13, "autocannon_s pd_s"],
}
const WEAPONS := {
	"autocannon_s": ["S", "ballistic", 24, 600, 500, 4, 8],
	"laser_s": ["S", "energy", 32, 1000, 650, 5, 12],
	"pd_s": ["S", "point_defence", 12, 300, 280, 3, 5],
	"missile_s": ["S", "missile", 80, 6000, 1000, 5, 6],
	"cannon_m": ["M", "ballistic", 105, 2000, 800, 10, 18],
	"laser_m": ["M", "energy", 85, 1500, 900, 11, 28],
	"missile_m": ["M", "missile", 220, 9000, 1500, 13, 12],
	"plasma_m": ["M", "energy", 170, 3000, 550, 13, 35],
	"flak_m": ["M", "point_defence", 40, 700, 450, 9, 12],
	"railgun_l": ["L", "ballistic", 390, 5000, 1400, 25, 60],
	"beam_l": ["L", "energy", 300, 4000, 1200, 26, 75],
	"torpedo_l": ["L", "missile", 650, 15000, 1600, 28, 18],
}


static func run(check: Callable) -> void:
	var registry := Registry.new()
	var issues := registry.load_file(FILE)
	check.call(issues.is_empty() and registry.ids().size() == 23, "Load all prototype records " + str(issues))
	if not issues.is_empty():
		return
	_tables(registry, check)
	_drafts(registry, check)
	_invalid_data(registry, check)
	_opening(check)


static func _tables(registry: Registry, check: Callable) -> void:
	for key in WEAPONS:
		var item := registry.definition("base:" + key)
		check.call(item.get("kind") == "weapon" and item.cycle_ms is int and item.power is int
				and [item.size, item.family, item.damage, item.cycle_ms, item.range_m, item.fit, item.power] == WEAPONS[key],
				"Prototype values for " + key)
	var shield := registry.definition("base:shield_directional")
	check.call(shield.arc_deg == 120 and shield.fit == 8 and shield.power == 15, "Directional shield overhead")
	for key in HULLS:
		var id: String = "base:" + key
		var hull := registry.definition(id)
		var fit := registry.default_fit(id)
		check.call(fit.error_code == "" and fit.installed.size() == hull.slots.size(), "Complete default " + key)
		if fit.error_code != "":
			continue
		var names: Array[String] = []
		for line in hull.default_fit:
			if hull.slots[line.slot_id] in ["S", "M", "L"]:
				names.append(line.definition_id.trim_prefix("base:"))
		check.call([hull.display_name, hull.hull_hp, hull.crew, hull.cargo, hull.fuel_per_ly, hull.supplies_per_day,
				hull.price_cr, fit.fit_budget, fit.power_budget, fit.fit, fit.power, " ".join(names)] == HULLS[key],
				"Default equipment, costs and stats for " + key)
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	rows.reverse()
	check.call(registry.load_json(JSON.stringify(rows)).is_empty() and registry.default_fit(KESTREL).installed == START,
			"Equipment may be defined before or after hulls")


static func _drafts(registry: Registry, check: Callable) -> void:
	var draft: Array = registry.definition(KESTREL).default_fit
	var original := registry.default_fit(KESTREL)
	check.call(original.installed == START and original.fit == 20 and original.power == 40, "Exact Kestrel fit")
	check.call(registry.default_fit("missing").error_code == "invalid_hull"
			and registry.preview_fit("base:pd_s", []).error_code == "invalid_hull", "No fallback hull")
	for bad in [null, 1, {}, "s1"]:
		check.call(registry.preview_fit(KESTREL, bad).error_code == "invalid_fit", "Require array of assignments")
	for case in [[null, "invalid_assignment"], [{"slot_id": "s1"}, "invalid_assignment"],
			[{"slot_id": "s1", "definition_id": "base:pd_s", "fit": 0}, "invalid_assignment"],
			[{"slot_id": 0, "definition_id": "base:pd_s"}, "unknown_slot"],
			[{"slot_id": "s4", "definition_id": "base:pd_s"}, "unknown_slot"],
			[{"slot_id": "s2", "definition_id": "base:pd_s"}, "duplicate_slot"],
			[{"slot_id": "s1", "definition_id": null}, "missing_reference"],
			[{"slot_id": "s1", "definition_id": "base:absent"}, "missing_reference"],
			[{"slot_id": "s1", "definition_id": KESTREL}, "wrong_kind"],
			[{"slot_id": "s1", "definition_id": START.drive}, "wrong_kind"],
			[{"slot_id": "s1", "definition_id": "base:cannon_m"}, "incompatible_slot"]]:
		var invalid := draft.duplicate(true)
		invalid[0] = case[0]
		var outcome := registry.preview_fit(KESTREL, invalid)
		check.call(outcome.error_code == case[1] and not outcome.has("installed"), "Reject draft " + str(case))
	draft.reverse()
	check.call(registry.preview_fit(KESTREL, draft) == original, "Slot identity is independent of line order")
	draft[0].definition_id = START.drive
	check.call(registry.preview_fit(KESTREL, draft).error_code == "incompatible_slot", "Reject wrong system type")
	draft.remove_at(0)
	check.call(registry.preview_fit(KESTREL, draft).error_code == "missing_slot", "Cannot drop required shield")
	draft = registry.definition(KESTREL).default_fit
	draft.remove_at(0)
	var partial := registry.preview_fit(KESTREL, draft)
	check.call(partial.error_code == "" and partial.fit == 16 and partial.power == 32, "Draft may omit a hardpoint")
	draft[0].definition_id = "base:pd_s"
	var preview := registry.preview_fit(KESTREL, draft)
	check.call(preview.fit == 14 and preview.power == 25, "Repeated definition charged per slot")
	preview.installed.clear()
	check.call(registry.default_fit(KESTREL) == original, "Drafts and previews never edit defaults")


static func _invalid_data(registry: Registry, check: Callable) -> void:
	var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var before := registry.default_fit(KESTREL)
	var ids := registry.ids()
	# Resolve fixture positions by stable ID, even if the file is reordered.
	var positions := {}
	for i in rows.size():
		positions[rows[i].id] = i
	var h: int = positions[KESTREL]
	var w: int = positions[START.s1]
	var drive: int = positions[START.drive]
	var shield: int = positions[START.shield]
	for case in [[h, "price_cr", -1], [h, "price_cr", 0.25], [h, "cargo", "40"], [h, "crew", null],
			[h, "fit_budget", 0], [h, "power_budget", 1000000001], [w, "cycle_ms", false],
			[w, "power", -1], [w, "fit", 0], [w, "damage", 1.5], [w, "range_m", 0],
			[drive, "power", 1], [shield, "arc_deg", 361]]:
		var bad := rows.duplicate(true)
		bad[case[0]][case[1]] = case[2]
		var errors := registry.load_json(JSON.stringify(bad), "bad")
		check.call(not errors.is_empty() and errors[0].code == "invalid_points" and errors[0].source == "bad"
				and errors[0].path == "$[%d].%s" % [case[0], case[1]], "Reject noncanonical cost or stat " + str(case))
	for code in ["missing_reference", "duplicate_slot", "missing_slot", "incompatible_slot", "wrong_kind",
			"invalid_system", "invalid_slot", "invalid_size", "invalid_family", "unsupported_dependency",
			"invalid_fit", "fit_exceeded", "power_exceeded"]:
		var bad := rows.duplicate(true)
		match code:
			"missing_reference": bad[h].default_fit[0].definition_id = "other:unknown"
			"duplicate_slot": bad[h].default_fit.append(bad[h].default_fit[0])
			"missing_slot": bad[h].default_fit.pop_front()
			"incompatible_slot": bad[h].slots.s1 = "M"
			"wrong_kind": bad[h].default_fit[0].definition_id = KESTREL
			"invalid_system": bad[h].slots.reactor = "drive"
			"invalid_slot": bad[h].slots.s1 = "XL"
			"invalid_size": bad[w]["size"] = "XL"
			"invalid_family": bad[w].family = "unknown"
			"unsupported_dependency": bad[h].assets = ["res://script.gd"]
			"invalid_fit": bad[h].erase("default_fit")
			"fit_exceeded": bad[h].fit_budget = 19
			"power_exceeded": bad[h].power_budget = 39
		var errors := registry.load_json(JSON.stringify(bad))
		check.call(not errors.is_empty() and errors[0].code == code and registry.ids() == ids
				and registry.default_fit(KESTREL) == before, "Atomic rejection of " + code)
	rows[h].fit_budget = 20
	rows[h].power_budget = 40
	check.call(registry.load_json(JSON.stringify(rows)).is_empty(), "Exact budget boundary accepted")
	var draft: Array = registry.definition(KESTREL).default_fit
	draft[0].definition_id = "base:missile_s"
	check.call(registry.preview_fit(KESTREL, draft).error_code == "fit_exceeded", "Draft exceeds fit alone")
	draft[0].definition_id = "base:laser_s"
	rows[h].fit_budget = 21
	check.call(registry.load_json(JSON.stringify(rows)).is_empty()
			and registry.preview_fit(KESTREL, draft).error_code == "power_exceeded", "Draft exceeds power alone")


static func _opening(check: Callable) -> void:
	var candidate := Session.World.new()
	var data: Dictionary = Session.Starter.read_template().data
	Session.Starter._populate(candidate, data)
	check.call(not candidate.finish_setup(data) and not candidate.finish_setup(data, Registry.new())
			and candidate.ship_fit(data.player.ship_id).is_empty(), "Missing catalogue leaves candidate unsealed")
	check.call(candidate.finish_setup(data, Galaxy.starting_catalogue().registry)
			and candidate.ship_fit(data.player.ship_id) == START, "Retry with validated catalogue")
	for result in [Session.Starter.load_fixture(), Session.Generator.generate("base:systems_30", 42)]:
		var world: Session.World = result.world
		var ship: String = world.galaxy().player.ship_id
		var before := world.campaign_hash()
		check.call(world.ship_fit(ship) == START and world.ship_fit("unknown").is_empty(), "Apply Kestrel by ship ID")
		world.ship_fit(ship).clear()
		check.call(world.ship_fit(ship) == START and world.campaign_hash() == before, "Detached fit query")
	for version in range(2, 9):
		var source := FileAccess.get_file_as_string("res://tests/fixtures/saves/v%d.json" % version).strip_edges()
		var restored := Session.Saves.Codec.decode(source)
		var world: Session.World = restored.world
		check.call(world.ship_fit(world.galaxy().player.ship_id) == START
				and Session.Saves.Codec.encode(world, restored.campaign_id).text == source,
				"Rebuild derived fit without changing schema %d bytes" % version)
