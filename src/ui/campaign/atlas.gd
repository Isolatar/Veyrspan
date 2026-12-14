extends Control
## Map coordinates use milli-LY or local km. Only projected records enter this view.

signal chosen(point: Vector2i, id: String, append: bool)
signal scale_changed

const GOLD := Color("ffc57a")
const MINT := Color("6eebd4")
const LIGHT := Color("d8e9ff")
const MUTED := Color("97aec7")
const SUNS := ["ffb36b", "80caff", "ffe1a5", "90e5ed", "ffa984", "c4b4ff"]
const FONT := 15

var view := {}
var system := false
var selected := ""
var draft := []
var centres := [Vector2(1500, 1000), Vector2(3200, 0)]
var scales := [0.020, 0.074]
var _hits := []
var _hover := ""

var _sky: ColorRect


func _ready() -> void:
	clip_contents = true
	_sky = ColorRect.new()
	_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = MOUSE_FILTER_IGNORE
	_sky.show_behind_parent = true
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://src/ui/campaign/nebula.gdshader")
	_sky.material = sky_material
	add_child(_sky)
	mouse_default_cursor_shape = CURSOR_CROSS


func _scale() -> float:
	return scales[int(system)]


func screen(point: Vector2i) -> Vector2:
	var relative := Vector2(point) - Vector2(centres[int(system)])
	return size * 0.5 + relative * Vector2(1, -1) * _scale()


func _world(pixel: Vector2) -> Vector2:
	return (pixel - size * 0.5) * Vector2(1, -1) / _scale() + Vector2(centres[int(system)])


func zoom(factor: float, pivot: Vector2 = size * 0.5) -> void:
	var index := int(system)
	var before := _world(pivot)
	scales[index] = clampf(_scale() * factor, .003 if system else .001, .5)
	centres[index] += before - _world(pivot)
	queue_redraw()
	scale_changed.emit()


func focus_fleet() -> void:
	centres[int(system)] = Vector2(view.local.position_km if system else view.nav.position_mly)
	queue_redraw()


func _hit(pixel: Vector2) -> Dictionary:
	var best := {}
	var distance := 26.0
	for item in _hits:
		var d := screen(item.point).distance_to(pixel)
		if d < distance:
			distance = d
			best = item
	return best


func _gui_input(event: InputEvent) -> void:
	if view.is_empty():
		return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			centres[int(system)] -= event.relative * Vector2(1, -1) / _scale()
			queue_redraw()
		var hit := _hit(event.position)
		if _hover != hit.get("id", ""):
			_hover = hit.get("id", "")
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if _hover != "" else CURSOR_CROSS
			queue_redraw()
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: zoom(1.25, event.position)
			MOUSE_BUTTON_WHEEL_DOWN: zoom(0.8, event.position)
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				var hit := _hit(event.position)
				var point := Vector2i(_world(event.position).round())
				chosen.emit(hit.get("point", point), hit.get("id", ""), event.shift_pressed)


func _label(at: Vector2, title: String, color: Color, pixels: int = FONT) -> void:
	var font := ThemeDB.fallback_font
	var baseline := (at - Vector2(font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x / 2, 0)).round()
	draw_string_outline(font, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, 5, Color("081425"))
	draw_string(font, baseline, title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, color)


func _ring(at: Vector2, radius: float, color: Color, width: float = 1.0) -> void:
	draw_arc(at, radius, 0, TAU, 96, color, width, true)


func _reticle(at: Vector2, r: float, color: Color) -> void:
	for quarter in 4:
		var a := quarter * PI / 2
		draw_arc(at, r, a - .43, a + .43, 18, color, 2.0, true)
		draw_line(at + Vector2.RIGHT.rotated(a) * (r + 3), at + Vector2.RIGHT.rotated(a) * (r + 7), color)


func _sun(at: Vector2, radius: float, tint: Color) -> void:
	for i in range(24, 0, -1):
		var t := float(i) / 24.0
		draw_circle(at, radius * (1.0 + 7.0 * t), Color(tint, .015 + .135 * pow(1.0 - t, 5)), true, -1, true)
	for j in 4:
		var axis := Vector2.RIGHT.rotated(j * PI / 2)
		var edge := axis.orthogonal() * 1.6
		draw_colored_polygon([at + edge, at + axis * radius * (5 if j % 2 == 0 else 3), at - edge], Color(tint, .44))
	draw_circle(at, radius, tint, true, -1, true)
	draw_circle(at, radius * .62, tint.lightened(.82), true, -1, true)


func _fleet(at: Vector2) -> void:
	var tip := at + Vector2(-23, -21)
	draw_line(at, tip, MINT, 1.2, true)
	draw_colored_polygon([tip + Vector2(-8, -6), tip + Vector2(12, 0), tip + Vector2(-8, 7), tip + Vector2(-4, 0)], MINT)
	_ring(at, 15, MINT, 1.5)
	_label(tip + Vector2(-10, -12), "KESTREL", MINT, 12)


func _grid() -> void:
	var spacing := 1000
	while spacing * _scale() < 85:
		spacing *= 2
	var step := spacing * _scale()
	var origin := screen(Vector2i.ZERO).posmod(step)
	var ink := Color("668eba22")
	for i in range(ceili(size.x / step)):
		var x := origin.x + step * i
		draw_line(Vector2(x, 0), Vector2(x, size.y), ink)
		for j in range(ceili(size.y / step)):
			var p := Vector2(x, origin.y + step * j)
			draw_line(p - Vector2(3, 0), p + Vector2(3, 0), Color("85b6dc50"))
			draw_line(p - Vector2(0, 3), p + Vector2(0, 3), Color("85b6dc50"))
	for j in range(ceili(size.y / step)):
		var y := origin.y + step * j
		draw_line(Vector2(0, y), Vector2(size.x, y), ink)


func _line(start: Vector2, points: Array, tint: Color, dashed: bool) -> void:
	for point in points:
		var end := screen(point)
		draw_line(start, end, Color(tint, .10), 5, true)
		if dashed:
			draw_dashed_line(start, end, tint, 1.7, 6, true)
		else:
			draw_line(start, end, tint, 2, true)
		_ring(end, 5, tint)
		start = end


func _galaxy() -> void:
	var home := screen(view.nav.position_mly)
	_ring(home, view.nav.range_mly * _scale(), Color(MINT, .24))
	for cell in view.storms:
		var corner := screen((cell + Vector2i(0, 1)) * 1000)
		var span := _scale() * 1000
		var warning := Color("ff966a")
		draw_rect(Rect2(corner, Vector2.ONE * span), Color(warning, .16))
		draw_rect(Rect2(corner, Vector2.ONE * span), warning, false)
		for i in range(0, ceili(span), 6):
			draw_line(corner + Vector2(i, 0), corner + Vector2(0, i), warning)
			draw_line(corner + Vector2(span, i), corner + Vector2(i, span), warning)
	_line(home, view.route, MINT, false)
	_line(home, draft, GOLD, true)
	for star in view.stars:
		var point: Vector2i = star.position_mly
		var p := screen(point)
		if not Rect2(Vector2.ZERO, size).grow(45).has_point(p):
			continue
		_hits.append({"id": star.id, "point": point})
		var tint := Color(SUNS[star.id.hash() % SUNS.size()])
		var active: bool = star.id == selected
		var close: bool = star.id == _hover
		_sun(p, 7 if active or close else 5, tint)
		if active or close:
			_reticle(p, 19, GOLD if active else LIGHT)
		if active or close or _scale() >= .014 or point == view.nav.position_mly:
			var label_y := -32 if active and p.y < home.y else (38 if active else 32)
			_label(p + Vector2(0, label_y), star.name, GOLD if active else LIGHT)
		for signal_data in view.contacts:
			if signal_data.system_id == star.id:
				_label(p + Vector2(0, 54 if active else -31), "LIVE" if signal_data.live else "LAST KNOWN", GOLD, 12)
	if not draft.is_empty() and selected == "":
		_reticle(screen(draft.back()), 15, GOLD)
	_fleet(home)


func _local_map() -> void:
	var home := screen(view.local.position_km)
	var star := screen(Vector2i(3100, -1350))
	var radius: float = view.sensor_km * _scale()
	draw_circle(home, radius, Color(MINT, .035))
	_ring(home, radius, Color(MINT, .42))
	_sun(star, 22, Color("ffb04d"))
	for i in 120:
		var ray := Vector2.RIGHT.rotated(i * 2.4)
		draw_line(star + ray * 19, star + ray * (23 + 7 * sin(i * 7.1)), Color("ffd69b50"), 1, true)
	draw_circle(star, 19, Color("ffdb89"), true, -1, true)
	draw_circle(star, 17, Color("fff0c8"), true, -1, true)
	for i in view.bodies.size():
		var orbit: float = (1150 + i * 620) * _scale()
		_ring(star, orbit, Color("aecdea47"))
		var centre := star + Vector2.RIGHT.rotated(2.35 + i * 2.5) * orbit
		var hue := Color(SUNS[(i + 1) % SUNS.size()])
		for layer in range(12, 0, -1):
			draw_circle(centre, 23 + layer, Color(hue, .024))
		draw_circle(centre, 23, hue, true, -1, true)
		for layer in range(20):
			draw_circle(centre + Vector2(-.36, .36) * layer, 22 - layer * .48,
					hue.darkened(.18 + layer * .036), true, -1, true)
		for k in 94:
			var spot := Vector2.RIGHT.rotated(k * 2.4) * sqrt(k * 4.0)
			draw_circle(centre + spot, 1.7 + sin(k), Color(hue, .11))
		_label(centre + Vector2(0, 43), view.bodies[i].kind.capitalize(), MUTED, 13)
	if view.local.arrival_min >= 0:
		_line(home, [view.local.target_km], MINT, false)
	_line(home, draft, GOLD, true)
	for port in view.ports:
		var p := screen(port.position_km)
		_hits.append({"id": port.station_id, "point": port.position_km})
		_ring(star, star.distance_to(p), Color("aecdea38"))
		var tint := GOLD if port.hostile else LIGHT
		draw_rect(Rect2(p - Vector2(10, 5), Vector2(20, 10)), tint)
		draw_rect(Rect2(p - Vector2(5, 10), Vector2(10, 20)), tint)
		draw_circle(p, 4, Color("153049"))
		if selected == port.station_id or _hover == port.station_id:
			_reticle(p, 22, GOLD)
		_label(p + Vector2(0, 42), port.station_id.capitalize(), tint)
	for contact in view.contacts:
		if contact.system_id == view.local.system_id:
			var p := screen(contact.position_km)
			var hue := Color("ff937b") if contact.live else GOLD
			_ring(p, maxf(11, contact.uncertainty_km * _scale()), hue)
			_label(p + Vector2(0, -58), "LIVE SIGNAL" if contact.live else "LAST KNOWN", hue, 13)
	if not draft.is_empty() and selected == "":
		_reticle(screen(draft.back()), 14, GOLD)
	_fleet(home)


func _draw() -> void:
	_hits.clear()
	if view.is_empty():
		return
	_sky.material.set_shader_parameter("drift", Vector2(centres[int(system)]) * .000002)
	_grid()
	if system:
		_local_map()
	else:
		_galaxy()
