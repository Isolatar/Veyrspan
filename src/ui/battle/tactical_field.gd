extends Control
## Draw controller observations only. Camera and selection live in the view.

signal wing_picked(id: String)
signal picked(ids: Array, additive: bool)
signal destination(point: Vector2, target: String)

const Drill := preload("res://src/app/fleet_drill.gd")
const TEAL := Color("69eddb")
const CORAL := Color("ff927f")
const GOLD := Color("ffd089")
const ICE := Color("c2e6ff")
const GRID := Color("648cb729")
const SKY := preload("res://src/ui/campaign/nebula.gdshader")

var view := {}
var selected := []
var wing := ""
var armed := ""
var zoom := 1.0
var centre := Vector2.ZERO
var _pan := false
var _drag := false
var _origin := Vector2.ZERO
var _cursor := Vector2.ZERO
var _flashes := {}


func _ready() -> void:
	clip_contents = true
	# The sky is static. Render the procedural backdrop once, independently
	# of both the tactical tick rate and the camera's overlay redraws.
	if DisplayServer.get_name() != "headless":
		var sky := SubViewport.new()
		sky.size = Vector2i(size)
		sky.disable_3d = true
		sky.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(sky)
		var cloud := ColorRect.new()
		cloud.size = size
		var shader := ShaderMaterial.new()
		shader.shader = SKY
		cloud.material = shader
		sky.add_child(cloud)
		set_meta("sky", sky.get_texture())


func update_view(next: Dictionary, selection: Array, command: String) -> void:
	if not view.is_empty():
		for id in next.conditions:
			var old: Dictionary = view.conditions[id]
			var now: Dictionary = next.conditions[id]
			if old.hull > now.hull or old.armour > now.armour or old.shield[0] > now.shield[0]:
				_flashes[id] = next.tick
	view = next
	selected = selection.duplicate()
	armed = command
	mouse_default_cursor_shape = CURSOR_CROSS if not command.is_empty() else CURSOR_ARROW
	queue_redraw()


func _scale() -> float:
	return zoom * minf(size.x / Drill.ARENA.size.x, size.y / Drill.ARENA.size.y)


func screen(point: Vector2) -> Vector2:
	return size * 0.5 + (point - centre) * _scale()


func world(point: Vector2) -> Vector2:
	return centre + (point - size * 0.5) / _scale()


func _limit() -> void:
	var extent := (Drill.ARENA.size * 0.5 - size * 0.5 / _scale()).max(Vector2.ZERO)
	centre = centre.clamp(-extent, extent)
	queue_redraw()


func focus_selection() -> void:
	if wing != "":
		zoom = 2.5
		centre = view.fighters.wings[wing].position_m
		_limit()
		return
	if selected.is_empty():
		return
	var bounds := Rect2(view.ships[selected[0]].position_m, Vector2.ZERO)
	for id in selected:
		bounds = bounds.expand(view.ships[id].position_m)
	zoom = clampf(minf(size.x / (bounds.size.x + 160), size.y / (bounds.size.y + 160)), 1.0, 2.5)
	centre = bounds.get_center()
	_limit()


func reset_camera() -> void:
	zoom = 1.0
	centre = Vector2.ZERO
	_limit()


func _nearest(point: Vector2, include_contacts: bool) -> String:
	var best := ""
	var distance := 17.0 * minf(zoom, 1.65)
	var pools := [view.ships]
	if include_contacts:
		pools.append(view.contacts)
	for pool in pools:
		for id in pool:
			var gap := point.distance_to(screen(pool[id].position_m))
			if gap < distance:
				distance = gap
				best = id
	return best


func _gui_input(event: InputEvent) -> void:
	if view.is_empty():
		return
	if event is InputEventMouseMotion:
		_cursor = event.position
		if _pan:
			centre -= event.relative / _scale()
			_limit()
		elif _drag:
			queue_redraw()
	if not event is InputEventMouseButton:
		return
	_cursor = event.position
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var anchor := world(_cursor)
				zoom = clampf(zoom * (1.2 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2), 1.0, 4.0)
				centre += anchor - world(_cursor)
				_limit()
		MOUSE_BUTTON_MIDDLE:
			_pan = event.pressed
		MOUSE_BUTTON_RIGHT:
			if event.pressed:
				destination.emit(world(_cursor), _nearest(_cursor, true))
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				_origin = _cursor
				_drag = true
			elif _drag:
				_drag = false
				var ids := []
				if _cursor.distance_to(_origin) > 5:
					var area := Rect2(_origin, _cursor - _origin).abs()
					for id in view.ships:
						if area.has_point(screen(view.ships[id].position_m)):
							ids.append(id)
				elif not armed.is_empty():
					destination.emit(world(_cursor), _nearest(_cursor, true))
					return
				else:
					if view.has("fighters"):
						for id in view.fighters.wings:
							var row: Dictionary = view.fighters.wings[id]
							if row.airborne and _cursor.distance_to(screen(row.position_m)) <= 14.0:
								wing_picked.emit(id)
								return
					var hit := _nearest(_cursor, false)
					if not hit.is_empty():
						ids.append(hit)
				picked.emit(ids, event.shift_pressed)
				queue_redraw()


func _grid() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("081523"))
	if has_meta("sky"):
		draw_texture(get_meta("sky"), Vector2.ZERO)
	var area := Rect2(screen(Drill.ARENA.position), Drill.ARENA.size * _scale())
	for i in range(-420, 421, 70):
		draw_line(screen(Vector2(i, -280)), screen(Vector2(i, 280)), GRID)
	for i in range(-280, 281, 70):
		draw_line(screen(Vector2(-420, i)), screen(Vector2(420, i)), GRID)
	draw_rect(area, Color("678eab77"), false, 1.0)
	var region: Rect2 = view.region_m
	draw_rect(Rect2(screen(region.position), region.size * _scale()), Color("4ee7c516"))
	draw_dashed_line(screen(Vector2(region.end.x, region.position.y)), screen(region.end), Color("72e6d18a"), 1, 6)
	var anchor := screen(Vector2(-380, 0))
	for offset in [-9, 0, 9]:
		var p := anchor + Vector2(offset, 0)
		draw_polyline([p + Vector2(5, -9), p + Vector2(-3, 0), p + Vector2(5, 9)], Color("8deed59c"), 2, true)
	draw_string(ThemeDB.fallback_font, anchor + Vector2(-16, 29), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEAL)


func _intent(row: Dictionary) -> void:
	var at := screen(row.position_m)
	if row.goal_m != null:
		var goal := screen(row.goal_m)
		var colour := GOLD if not row.target_id.is_empty() else TEAL
		if at.distance_to(goal) > 14:
			draw_dashed_line(at, goal, Color(colour, 0.56), 1.4, 5.0, false, true)
			draw_circle(goal, 4, colour, false, 1.3, true)
		if view.contacts.has(row.target_id):
			var target := screen(view.contacts[row.target_id].position_m)
			draw_line(goal, target, Color(GOLD, 0.26), 1.0, true)
			draw_arc(target, 22, 0, TAU, 36, Color(GOLD, 0.7), 1, true)
		if row.desired_heading_rad != null:
			var axis := Vector2.from_angle(row.desired_heading_rad)
			draw_line(at + axis * 22, at + axis * 29, colour, 2, true)
	var velocity: Vector2 = row.velocity_mps
	if velocity.length_squared() > 16:
		var stop := screen(row.position_m + velocity * velocity.length() / (2 * Drill.ACCEL))
		draw_line(at, stop, Color(ICE, 0.5), 1, true)
		draw_circle(stop, 7 * _scale(), Color(ICE, 0.5), false, 1, true)


func _vessel(id: String, body: Dictionary, own: bool) -> void:
	var at := screen(body.position_m)
	if not Rect2(Vector2.ZERO, size).grow(48).has_point(at):
		return
	var colour := TEAL if own else CORAL
	var scale_factor := minf(zoom, 1.8)
	if own and id in selected:
		draw_circle(at, 19 * scale_factor, Color(TEAL, 0.10))
		for i in 4:
			var start := PI * (0.125 + i * 0.5)
			draw_arc(at, 20 * scale_factor, start, start + PI * 0.25, 12, TEAL, 2.0, true)
	if view.tick - _flashes.get(id, -100) < 14:
		draw_circle(at, 17 * scale_factor, Color("ffba6f85"))
	draw_set_transform(at, body.heading_rad, Vector2.ONE * scale_factor)
	if own:
		var charge: int = view.conditions[id].shield[0]
		if charge > 0:
			draw_arc(Vector2.ZERO, 15, -PI / 3, PI / 3, 16, Color(ICE, 0.25 + charge * 0.016), 1.5, true)
		var trail: float = body.velocity_mps.length() * 0.19
		draw_colored_polygon([Vector2(-8,-3), Vector2(-14-trail,0), Vector2(-8,3)], Color("66e9fc88"))
		if view.has("fighters") and id == view.fighters.carrier:
			draw_colored_polygon([Vector2(-18,-9), Vector2(9,-9), Vector2(19,0), Vector2(9,9),
					Vector2(-18,9), Vector2(-11,0)], TEAL)
			draw_rect(Rect2(-12,-6,22,12), Color("183949"))
			for y in [-4,4]:
				draw_line(Vector2(-14,y), Vector2(11,y), ICE, 2)
			draw_line(Vector2(-5,0), Vector2(8,0), GOLD, 2)
		else:
			draw_colored_polygon([Vector2(-11,-10), Vector2(8,0), Vector2(-11,10), Vector2(-7,0)], colour)
			draw_colored_polygon([Vector2(-9,-5), Vector2(14,0), Vector2(-9,5)], Color("d6f2ff"))
			draw_colored_polygon([Vector2(-8,-2), Vector2(6,0), Vector2(-8,2)], Color("255673"))
	else:
		draw_colored_polygon([Vector2(-12,0), Vector2(-3,-9), Vector2(13,0), Vector2(-3,9)], colour)
		draw_colored_polygon([Vector2(-9,0), Vector2(-3,-5), Vector2(7,0), Vector2(-3,5)], Color("511f36"))
		draw_line(Vector2(-3,0), Vector2(9,0), Color("ffe1b5"), 2, true)
	draw_set_transform(Vector2.ZERO, 0)
	if own:
		var hp: int = view.conditions[id].hull
		var bar := at + Vector2(-10, 13) * scale_factor
		draw_line(bar, bar + Vector2(20 * scale_factor, 0), Color("344558"), 2)
		draw_line(bar, bar + Vector2(20 * scale_factor * hp / Drill.HULL, 0), TEAL if hp > 40 else GOLD, 2)


func _formation(id: String, row: Dictionary) -> void:
	var at := screen(row.position_m)
	var colour := GOLD if id == wing else ICE
	var factor := minf(zoom, 1.6)
	if id == wing:
		draw_circle(at, 22 * factor, Color(GOLD, 0.12))
		draw_arc(at, 22 * factor, 0, TAU, 36, GOLD, 1.5, true)
		if row.goal_m != null:
			var goal := screen(row.goal_m)
			draw_dashed_line(at, goal, Color(GOLD, 0.7), 1.5, 6, true, true)
			draw_circle(goal, 9, GOLD, false, 1.3, true)
	draw_set_transform(at, row.heading_rad, Vector2.ONE * factor)
	var offsets := [Vector2(10,0), Vector2(0,-9), Vector2(0,9), Vector2(-10,0)]
	for i in row.strength:
		var p: Vector2 = offsets[i]
		draw_line(p, p - Vector2(18,0), Color(colour, 0.42), 1.5, true)
		draw_colored_polygon([p + Vector2(6,0), p + Vector2(-4,4), p - Vector2(2,0), p + Vector2(-4,-4)], colour)
	draw_set_transform(Vector2.ZERO, 0)
	var label := at + Vector2(-24,-29 * factor)
	draw_rect(Rect2(label - Vector2(4,14), Vector2(59,19)), Color("071525e0"))
	draw_string(ThemeDB.fallback_font, label, id.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 51, 13, colour)


func _draw() -> void:
	if view.is_empty():
		return
	_grid()
	for id in selected:
		_intent(view.ships[id])
	for id in view.contacts:
		_vessel(id, view.contacts[id], false)
	for id in view.ships:
		_vessel(id, view.ships[id], true)
	if view.has("fighters"):
		for id in view.fighters.wings:
			var wing_row: Dictionary = view.fighters.wings[id]
			if wing_row.airborne:
				_formation(id, wing_row)
			if not wing_row.effect.is_empty():
				var start := screen(wing_row.effect.from)
				var end := screen(wing_row.effect.to)
				draw_line(start, end, Color(GOLD, 0.3), 6.0, true)
				draw_line(start, end, GOLD, 1.7, true)
		var carrier: String = view.fighters.carrier
		if view.ships.has(carrier):
			var at := screen(view.ships[carrier].position_m)
			draw_string(ThemeDB.fallback_font, at + Vector2(-40, 35 * minf(zoom, 1.8)),
					"CARRIER", HORIZONTAL_ALIGNMENT_CENTER, 80, 13, TEAL)
	for pulse in view.pulses:
		var p := screen(pulse.position_m)
		var c := TEAL if pulse.friendly else CORAL
		draw_circle(p, 6, Color(c, 0.2))
		draw_circle(p, 3, c)
		draw_circle(p, 1.5, Color.WHITE)
	if _drag:
		var area := Rect2(_origin, _cursor - _origin).abs()
		draw_rect(area, Color("90d6ff22"))
		draw_rect(area, ICE, false, 1.5)
