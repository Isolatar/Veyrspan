extends RefCounted

const World := preload("res://src/core/world_state.gd")


static func run(check: Callable) -> void:
	_test_registry(check)
	_test_references(check)
	_test_membership(check)
	_test_sovereignty(check)


static func _test_registry(check: Callable) -> void:
	var world := World.new()
	var other := World.new()
	var first := world.create_character()
	check.call(not first.is_empty() and world.entity(first).id == first, "ID resolves to its record")
	check.call(other.entity(first).is_empty(), "Worlds do not share records")
	check.call(other.create_character() == first, "Identical worlds allocate deterministically")
	check.call(world.create_organisation(first).is_empty(), "Reject duplicate ID across kinds")
	check.call(world.entity(first).kind == World.Kind.CHARACTER, "Duplicate preserves original")
	check.call(world.create_character("base:actor").is_empty(), "Reject content ID as instance ID")
	check.call(world.create_character(" ").is_empty(), "Reject whitespace ID")
	check.call(world.create_ship("missing").is_empty(), "Reject orphaned ship")
	var second := other.create_organisation()
	check.call(world.create_organisation() == second, "Failures do not consume IDs")

	var seeded := World.new()
	check.call(seeded.create_character(first) == first, "Preserve an explicit ID")
	check.call(seeded.create_organisation() == second, "Allocation skips a reserved ID")
	var seen := {}
	for i in 1000:
		var id := world.create_ship(first)
		if id.is_empty() or seen.has(id) or id == first or id == second:
			check.call(false, "Duplicate or empty ID at ship %d" % i)
			return
		seen[id] = true
	check.call(seen.size() == 1000 and world.entity(first).id == first, "IDs survive registry growth")


static func _test_references(check: Callable) -> void:
	var world := World.new()
	var owner := world.create_character()
	var territory := world.create_territory()
	check.call(world.create_ship("").is_empty(), "A ship needs an owner")
	check.call(world.create_ship(territory).is_empty(), "A territory cannot own a ship")
	check.call(world.create_fleet("absent", owner).is_empty(), "Reject missing fleet owner")
	check.call(world.create_fleet(owner, "absent").is_empty(), "Reject missing fleet controller")
	check.call(world.create_fleet(owner, territory).is_empty(), "Reject non-actor controller")
	check.call(world.create_territory("absent").is_empty(), "Reject missing sovereign")
	check.call(world.create_holding("absent", owner, owner).is_empty(), "Reject missing territory")
	check.call(world.create_holding(owner, owner, owner).is_empty(), "Reject non-territory host")
	check.call(world.create_holding(territory, "absent", owner).is_empty(), "Reject missing owner")
	check.call(world.create_holding(territory, owner, "absent").is_empty(), "Reject missing controller")


static func _test_membership(check: Callable) -> void:
	var world := World.new()
	var government := world.create_organisation()
	var officer := world.create_character()
	var fleet := world.create_fleet(government, officer)
	var other := world.create_fleet(government, government)
	var ship := world.create_ship(government, "ship_z")
	var before := world.entity(ship)
	check.call(before.is_read_only() and before.fleet_id == "", "New ship is unassigned")
	check.call(world.assign_ship("absent", fleet) == ERR_INVALID_PARAMETER, "Reject absent ship")
	check.call(world.assign_ship(ship, "absent") == ERR_INVALID_PARAMETER, "Reject absent fleet")
	check.call(world.assign_ship(officer, fleet) == ERR_INVALID_PARAMETER, "Reject non-ship member")
	check.call(world.assign_ship(fleet, ship) == ERR_INVALID_PARAMETER, "Reject swapped references")
	check.call(world.assign_ship(ship, officer) == ERR_INVALID_PARAMETER, "Reject non-fleet target")
	check.call(world.entity(ship) == before and world.fleet_members(fleet).is_empty(),
			"Invalid references leave both sides unchanged")

	check.call(world.assign_ship(ship, fleet) == OK, "Assign ship")
	check.call(world.entity(ship).fleet_id == fleet and before.fleet_id == "",
			"Membership updates without changing earlier snapshots")
	check.call(world.entity(ship).legal_owner_id == government
			and world.entity(fleet).legal_owner_id == government
			and world.entity(fleet).controller_id == officer, "Control does not transfer ownership")
	check.call(world.assign_ship(ship, fleet) == ERR_ALREADY_IN_USE, "Reject repeated membership")
	check.call(world.assign_ship(ship, other) == ERR_ALREADY_IN_USE, "Reject competing membership")
	check.call(world.entity(ship).fleet_id == fleet and world.fleet_members(fleet) == [ship]
			and world.fleet_members(other).is_empty(), "Rejected assignments preserve both rosters")
	var second := world.create_ship(government, "ship_a")
	check.call(world.assign_ship(second, fleet) == OK, "Assign a second ship")
	var roster := world.fleet_members(fleet)
	check.call(roster == [second, ship], "Roster order depends only on stable IDs")
	roster.clear()
	check.call(world.fleet_members(fleet) == [second, ship], "Roster edits cannot mutate the world")


static func _test_sovereignty(check: Callable) -> void:
	var world := World.new()
	var owner := world.create_character()
	var operator_id := world.create_organisation()
	var government := world.create_organisation()
	var successor := world.create_organisation()
	var territory := world.create_territory(government)
	var holding := world.create_holding(territory, owner, operator_id)
	var before := world.entity(holding)
	check.call(before.legal_owner_id == owner and before.controller_id == operator_id
			and world.entity(before.territory_id).sovereign_id == government,
			"Legal owner, controller and sovereign may all differ")
	check.call(world.set_sovereign(holding, successor) == ERR_INVALID_PARAMETER,
			"Only territory carries sovereignty")
	check.call(world.set_sovereign(territory, owner) == ERR_INVALID_PARAMETER,
			"Reject non-organisation sovereign")
	check.call(world.set_sovereign(territory, "absent") == ERR_INVALID_PARAMETER
			and world.entity(territory).sovereign_id == government, "Reject orphan without mutation")
	check.call(world.set_sovereign(territory, successor) == OK
			and world.entity(before.territory_id).sovereign_id == successor, "Resolve new sovereign")
	check.call(world.entity(holding) == before, "Sovereignty change preserves private rights")
	check.call(world.set_sovereign(territory, "") == OK
			and world.entity(territory).sovereign_id == "", "Allow unclaimed territory")
