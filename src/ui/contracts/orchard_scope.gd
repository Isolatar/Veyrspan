extends Control
## Local range display for the optional patrol outside Pale Orchard.

const Scout := preload("res://src/ui/battle/boarding_hull.gd")
const Ship := preload("res://src/ui/campaign/kestrel.gd")
const ORIGIN := Vector2(140, 124)
const CONTACT := Vector2(497, 98)
const TEAL := Color("73ead4")
const AMBER := Color("ffce85")
var disabled := false
var cleared := false


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	var ship := Ship.new()
	ship.position = ORIGIN - Vector2(50, 36)
	ship.scale = Vector2(1.35, 1.35)
	ship.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(ship)
	if not cleared:
		var enemy := Scout.new()
		enemy.position = CONTACT + Vector2(80, 60)
		enemy.size = Vector2(160, 120)
		enemy.rotation = PI
		enemy.scout = true
		enemy.mouse_filter = MOUSE_FILTER_IGNORE
		if disabled:
			enemy.modulate = Color("a39895")
		add_child(enemy)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("06131f"))
	for x in 21:
		draw_line(Vector2(x * 32, 0), Vector2(x * 32, size.y), Color("0f2333"))
	for y in 8:
		draw_line(Vector2(0, y * 32), Vector2(size.x, y * 32), Color("0f2333"))
	for radius in [75, 145, 215, 285, 355, 425]:
		draw_arc(ORIGIN, radius, 0, TAU, 144, Color("224258"), 1.2, true)
	draw_arc(ORIGIN, 73, 0, TAU, 72, TEAL, 1.5, true)
	if cleared:
		draw_dashed_line(ORIGIN + Vector2(82, 0), CONTACT, TEAL, 2, 7)
		draw_circle(CONTACT, 45, Color("184853"))
		draw_arc(CONTACT, 45, 0, TAU, 72, TEAL, 2, true)
		draw_polyline([CONTACT + Vector2(-19, 0), CONTACT + Vector2(-5, 15),
				CONTACT + Vector2(21, -12)], TEAL, 4, true)
		return
	draw_dashed_line(ORIGIN + Vector2(82, -6), CONTACT + Vector2(-81, 6), AMBER, 2, 7)
	for i in 4:
		draw_arc(CONTACT, 76, i * PI / 2 + .37, i * PI / 2 + 1.2, 24, AMBER, 2, true)
	if disabled:
		for i in 21:
			var point := CONTACT + Vector2.from_angle(i * 2.4) * (47 + i * 1.9)
			draw_circle(point, 1.0 + i % 3 * .65, AMBER)
