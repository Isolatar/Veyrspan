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
const CONFIG := {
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


static func create(fresh: bool = true) -> Dictionary:
	var world := World.new(42)
	if not populate(world, fresh) or not world.finish_setup():
		return {"error_code": "invalid_shipyard"}
	return {"error_code": "", "world": world}


## Rebuild this same opening before replaying saved title changes.
static func populate(world: World, fresh: bool, legacy_battles: int = 0) -> bool:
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
	return world.configure_yard(CONFIG, definitions, registry, fresh, legacy_battles)
