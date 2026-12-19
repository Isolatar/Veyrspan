extends RefCounted
## Versioned local exercise. These are existing ships at one yard.
## No voyage money, navigation state or unregistered counterparties.

const World := preload("res://src/core/world_state.gd")
const Galaxy := preload("res://src/core/galaxy.gd")
const ID := "shipyard"
const MANIFEST := "base:shipyard@1"
const PERSONNEL := "base:personnel@1"
const COMMAND := "base:fleet_command@1"
const SERVICE := "base:ship_repairs@1"
const SALVAGE := "base:salvage@1"
const REFIT := "base:ship_refits@1"
const CONFIG := {
	"refit": {"copies": 2, "fee_cr": 1000},
	"salvage": {
		"hold": 24, "strip_supplies": 2, "tow_supplies": 5, "tow_price_cr": 9000,
		"recovery_percent": 20, "lifetime": 1440,
		"intake": {
			"haven_01": {"ship_id": "moth", "hull_id": "base:frigate_scout", "expires_min": 720},
			"haven_02": {"ship_id": "relay", "hull_id": "base:freighter_light", "expires_min": 1440},
		},
		"lots": {
			"base:ship_components": {"name": "Ship components", "quantity": 3, "cargo": 6, "value_cr": 360},
			"base:drive_standard": {"name": "Standard drive", "quantity": 1, "cargo": 12, "value_cr": 2400},
			"base:reactor_standard": {"name": "Standard reactor", "quantity": 1, "cargo": 14, "value_cr": 4200},
			"base:shield_directional": {"name": "Directional shield", "quantity": 1, "cargo": 10, "value_cr": 1800},
		},
	},
	"service": {
		"components": 6, "hp_per_supply": 100, "minutes_per_supply": 30, "threshold_percent": 40,
		"damage": {"solace": {"hull": 540, "fault_id": "structural_fatigue"}},
		"faults": {
			"structural_fatigue": {"severity": 20, "recipe": "base:renew_frames"},
			"fractured_bracing": {"severity": 10, "recipe": "base:replace_braces"},
		},
		"recipes": {
			"base:renew_frames": {"price_cr": 12000, "components": 4, "minutes": 360},
			"base:replace_braces": {"price_cr": 6000, "components": 2, "minutes": 180},
		},
	},
	"command": {
		"base": 5, "group_cost": 1,
		"weights": {"frigate": 3, "destroyer": 4, "cruiser": 7, "freighter": 2, "tanker": 2, "salvage": 2},
		"groups": {"line": {"name": "Line", "stance": "hold"}, "wing": {"name": "Wing", "stance": "engage"}},
		"stores": {"aurora": {"fuel": 120, "supplies": 30}, "meridian": {"fuel": 80, "supplies": 20}},
	},
	"personnel": {
		"counts": {"wren": 32, "sentinel": 90, "solace": 35}, "xp": 60, "morale": 90,
		"reserve": {"count": 60, "xp_total": 600},
		"flagships": {"aurora": "wren", "meridian": "solace"},
		"officers": {
			"off_a": {"name": "Mara Venn", "skill": 4, "trait": "Steadfast", "loyalty": 86},
			"off_b": {"name": "Ivo Rell", "skill": 3, "trait": "Resourceful", "loyalty": 92},
			"off_c": {"name": "Tala Orin", "skill": 5, "trait": "Decisive", "loyalty": 74},
		},
	},
	"station_id": "haven", "customer": "player", "dealer": "exchange", "stock_id": "stock",
	"berths": {"stock": 7, "aurora": 3, "meridian": 3},
	"balances": {"player": 100000, "exchange": 50000},
}
const SHIPS := {
	"wren": ["base:frigate_patrol", "player", "aurora"],
	"sentinel": ["base:destroyer_line", "government", "aurora"],
	"solace": ["base:tanker_light", "player", "meridian"],
	"lumen": ["base:frigate_scout", "exchange", "stock"],
	"argent": ["base:freighter_light", "exchange", "stock"],
	"kite": ["base:salvager_light", "exchange", "stock"],
	"atlas": ["base:cruiser_assault", "exchange", "stock"],
}


static func create(fresh: bool = true, salvage: bool = true) -> Dictionary:
	var world := World.new(42)
	if not populate(world, fresh, 0, fresh and salvage) or not world.finish_setup():
		return {"error_code": "invalid_shipyard"}
	return {"error_code": "", "world": world}


## Rebuild this same opening before replaying saved title changes.
static func populate(world: World, fresh: bool, legacy_battles: int = 0,
		intake: bool = false, pre_salvage: int = 0) -> bool:
	var registry := Galaxy.Registry.new()
	if not registry.load_file(Galaxy.SHIPS).is_empty():
		return false
	world.create_character("player")
	world.create_organisation("government")
	world.create_organisation("exchange")
	world.create_territory("government", "reach")
	world.create_holding("reach", "exchange", "exchange", "haven")
	world.create_fleet("exchange", "exchange", "stock")
	world.create_fleet("player", "player", "aurora")
	world.create_fleet("player", "player", "meridian")
	var definitions := {}
	for id in SHIPS:
		var spec: Array = SHIPS[id]
		if world.assign_ship(world.create_ship(spec[1], id), spec[2]) != OK:
			return false
		definitions[id] = spec[0]
	if intake:
		for wreck in CONFIG.salvage.intake.values():
			if world.create_ship("exchange", wreck.ship_id) != wreck.ship_id:
				return false
			definitions[wreck.ship_id] = wreck.hull_id
	return world.configure_yard(CONFIG, definitions, registry, fresh, legacy_battles, intake, pre_salvage)
