class_name GalaxyGenerator
extends RefCounted
## Construct a campaign in isolation. No scene, active session or global RNG access.

const Starter := preload("res://src/sim/starter_scenario.gd")
const Galaxy := preload("res://src/core/galaxy.gd")
const Layout := preload("res://src/core/galaxy_layout.gd")
const World := preload("res://src/core/world_state.gd")
const MAX_ATTEMPTS := 128


static func generate(preset_id: Variant, campaign_seed: Variant,
		defeat: String = World.Recovery.STANDARD, ironman: bool = false) -> Dictionary:
	if not preset_id is String or not Layout.PRESETS.has(preset_id):
		return Galaxy.error("unsupported_preset", "preset_id")
	if not campaign_seed is int:
		return Galaxy.error("invalid_seed", "campaign_seed")
	var source := Starter.read_template()
	if not source.error_code.is_empty():
		return source
	var world := World.new(campaign_seed)
	# Derive independent one-shot streams from two fixed generation draws.
	var key := "%08x%08x" % [world.draw_random("generation"), world.draw_random("generation")]
	var data: Dictionary = source.data
	data.preset_id = preset_id
	var profile: Dictionary = Layout.PRESETS[preset_id]
	var issue := _place_systems(data, profile, _stream(key, "positions"), _stream(key, "stars"))
	if not issue.is_empty():
		return issue
	if not _populate_systems(data, _stream(key, "bodies"), _stream(key, "settlements")):
		return Galaxy.error("missing_body", "vs_04")
	issue = Galaxy.parse(data, false, true)
	if not issue.is_empty():
		return issue
	return Starter.assemble(world, data, defeat, ironman)


static func _stream(key: String, label: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (key + ":" + label).sha256_buffer().decode_s64(0)
	return rng


static func _point(rng: RandomNumberGenerator, radius: int) -> Vector2i:
	return Vector2i(rng.randi_range(-radius, radius), rng.randi_range(-radius, radius))


static func _place_systems(data: Dictionary, profile: Dictionary, positions: RandomNumberGenerator,
		stars: RandomNumberGenerator) -> Dictionary:
	var layout := Layout.new(profile.radius_ly)
	var home := _point(positions, 5)
	if not layout.reserve(home):
		return Galaxy.error("placement_exhausted", "vs_01")
	# Reserve a nearby fuel refinery before competing for the rest of the disc.
	var refinery := home
	for attempt in MAX_ATTEMPTS:
		var offset := _point(positions, Starter.MAX_NEIGHBOUR_LY)
		if offset.length_squared() <= Starter.MAX_NEIGHBOUR_LY ** 2 and layout.reserve(home + offset):
			refinery = home + offset
			break
	if refinery == home:
		return Galaxy.error("placement_exhausted", "vs_04")

	for i in range(data.systems.size(), profile.count):
		var token := "%08x%08x" % [stars.randi(), stars.randi()]
		data.systems.append({"id": "sys_" + token, "name": "Survey " + token.left(8).to_upper(),
				"sovereign_id": "", "role": "frontier"})

	for system in data.systems:
		system.star_class = Layout.STAR_CLASSES[stars.randi_range(0, Layout.STAR_CLASSES.size() - 1)]
		var pos: Vector2i
		if system.id == "vs_01":
			pos = home
		elif system.id == "vs_04":
			pos = refinery
		else:
			var placed := false
			for attempt in MAX_ATTEMPTS:
				pos = _point(positions, profile.radius_ly)
				if system.id == data.hostile.system_id and pos.distance_squared_to(home) <= Starter.MAX_NEIGHBOUR_LY ** 2:
					continue
				if layout.reserve(pos):
					placed = true
					break
			if not placed:
				return Galaxy.error("placement_exhausted", system.id)
		system.x_ly = pos.x
		system.y_ly = pos.y
	return {}


static func _populate_systems(data: Dictionary, bodies: RandomNumberGenerator,
		settlements: RandomNumberGenerator) -> bool:
	var primaries := {}
	for body in data.bodies:
		primaries[body.system_id] = body.id
	if not primaries.has("vs_04"):
		return false
	for station in data.stations:
		if station.body_id == primaries["vs_04"]:
			station.safe_market = true
	for system in data.systems:
		var authored := primaries.has(system.id)
		var count := bodies.randi_range(1, Layout.MAX_BODIES)
		for orbit in range(1 if authored else 0, count):
			var kind: String = Layout.BODY_KINDS[bodies.randi_range(0, Layout.BODY_KINDS.size() - 1)]
			var id := "%s_body_%d" % [system.id, orbit + 1]
			data.bodies.append({"id": id, "system_id": system.id, "kind": kind})
			if orbit == 0:
				primaries[system.id] = id

		# Keep the named sites intact and vary peripheral holdings by seed.
		if not authored and settlements.randi_range(0, 7) == 0:
			var owner: String = data.factions[settlements.randi_range(0, data.factions.size() - 1)].id
			system.sovereign_id = owner
			system.role = "outpost"
			data.stations.append({"id": system.id + "_port", "body_id": primaries[system.id],
					"owner_id": owner, "safe_market": false})
	return true
