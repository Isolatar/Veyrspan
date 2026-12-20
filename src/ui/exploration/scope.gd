extends Control
## Sensor display. Only an observed definition selects a silhouette.

var observed := ""
const ICE := Color("cbe9ef")
const MINT := Color("69efda")
const MID := Color("518fa3")
const DARK := Color("17364c")
const GOLD := Color("ffc66b")


func _draw() -> void:
	var centre := size * 0.5
	draw_rect(Rect2(Vector2.ZERO, size), Color("061422"))
	draw_set_transform(centre)
	for i in range(-4, 5):
		var n := i * 20
		draw_line(Vector2(n, -80), Vector2(n, 80), Color("102b3a"))
		draw_line(Vector2(-96, n), Vector2(96, n), Color("102b3a"))
	for radius in [25, 50, 75]:
		draw_arc(Vector2.ZERO, radius, 0, TAU, 96, Color("285065"), 1, true)
	for i in 48:
		var d := Vector2.from_angle(TAU * i / 48.0)
		draw_line(d * 76, d * (82 if i % 4 == 0 else 78), MID, 1, true)
	match observed:
		"base:ruin_relay":
			_relay()
		"base:ruin_derelict":
			_derelict()
		"base:freighter_light":
			_freighter()
		_:
			for i in range(9, 0, -1):
				draw_circle(Vector2.ZERO, i * 5, Color(0.2, 1, 0.87, 0.075))
			draw_circle(Vector2.ZERO, 5, ICE)
			for i in 3:
				draw_arc(Vector2.ZERO, 16 + 15 * i, -0.8, 0.8, 32, MINT, 2, true)
				draw_arc(Vector2.ZERO, 16 + 15 * i, PI - 0.8, PI + 0.8, 32, MINT, 2, true)


func _relay() -> void:
	for i in 6:
		var angle := TAU * i / 6.0
		draw_set_transform(size * 0.5, angle)
		draw_arc(Vector2.ZERO, 49, -0.42, 0.42, 24, MID, 9, true)
		draw_arc(Vector2.ZERO, 53, -0.42, 0.3, 22, ICE, 2, true)
		draw_arc(Vector2.ZERO, 40, -0.2, 0.35, 16, MINT, 2, true)
		draw_colored_polygon([Vector2(14, 0), Vector2(55, -5), Vector2(65, 0), Vector2(55, 4)], ICE)
		draw_line(Vector2(18, 0), Vector2(56, 0), DARK, 2)
	draw_circle(Vector2.ZERO, 17, MID)
	draw_circle(Vector2.ZERO, 13, DARK)
	draw_circle(Vector2.ZERO, 7, MINT)
	draw_circle(Vector2.ZERO, 4, ICE)


func _derelict() -> void:
	for side in [-1, 1]:
		draw_set_transform(size * 0.5, -0.42, Vector2(1, side))
		draw_colored_polygon([Vector2(-68, 5), Vector2(-20, 36), Vector2(26, 33), Vector2(76, 4),
				Vector2(14, 15), Vector2(-18, 18)], MID)
		draw_colored_polygon([Vector2(-54, 12), Vector2(-20, 36), Vector2(26, 33), Vector2(14, 27)], ICE)
		for i in 5:
			draw_line(Vector2(i * 9 - 22, 14), Vector2(i * 9 - 18, 36), DARK, 3)
		draw_line(Vector2(20, 25), Vector2(61, 10), GOLD, 2, true)
		draw_line(Vector2(-20, 23), Vector2(-55, 8), MINT, 2, true)
	for p in [Vector2(52, 28), Vector2(-24, -49), Vector2(-35, 38), Vector2(-7, 5)]:
		draw_rect(Rect2(p, Vector2(4, 3)), GOLD)


func _freighter() -> void:
	draw_set_transform(size * 0.5, -0.32)
	draw_rect(Rect2(-65, -10, 125, 20), MID)
	for side in [-1, 1]:
		draw_set_transform(size * 0.5, -0.32, Vector2(1, side))
		draw_colored_polygon([Vector2(38, 2), Vector2(46, 19), Vector2(64, 12), Vector2(71, 0)], ICE)
		draw_rect(Rect2(53, 4, 9, 4), DARK)
		draw_rect(Rect2(-68, 3, 22, 15), MID)
		draw_rect(Rect2(-69, 5, 3, 11), GOLD)
		for i in 4:
			var x := -44 + i * 20
			draw_rect(Rect2(x, 4, 17, 21), GOLD if i == 1 else ICE)
			draw_rect(Rect2(x, 19, 17, 6), MID)
			draw_rect(Rect2(x + 3, 6, 11, 9), DARK)
