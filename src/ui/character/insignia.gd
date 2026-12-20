extends Control
## Original service insignia and branch symbols, drawn at the target size.

const COLOURS := {
	"warfare": Color("ff987f"), "leadership": Color("e2b4ff"),
	"engineering": Color("81c6ff"), "commerce": Color("ffd386"),
	"exploration": Color("69e8d3"), "statecraft": Color("a6b2ff"),
}

var branch: String


func _init(symbol := "") -> void:
	branch = symbol
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	if branch.is_empty():
		_badge()
		return
	var ink: Color = COLOURS[branch]
	draw_circle(Vector2.ZERO, 20, Color(ink, .09))
	draw_arc(Vector2.ZERO, 20, 0, TAU, 64, Color(ink, .45), 1, true)
	match branch:
		"warfare":
			for y in [-6, 1]:
				draw_polyline([Vector2(-9, y + 6), Vector2(0, y), Vector2(9, y + 6)], ink, 2, true)
		"leadership":
			for p in [Vector2(0, -6), Vector2(-7, 6), Vector2(7, 6)]:
				draw_line(Vector2.ZERO, p, ink, 2, true)
				draw_circle(p, 3, ink)
		"engineering":
			draw_arc(Vector2.ZERO, 8, 0, TAU, 6, ink, 2, true)
			draw_circle(Vector2.ZERO, 3, ink)
		"commerce":
			for i in 3:
				var x := -7 + i * 7
				draw_line(Vector2(x, 8), Vector2(x, 1 - i * 5), ink, 4)
		"exploration":
			draw_colored_polygon([Vector2(7, -10), Vector2(3, 2), Vector2(-7, 10), Vector2(-3, -2)], ink)
		"statecraft":
			draw_polyline([Vector2(-9, -5), Vector2(9, -5), Vector2(0, -10), Vector2(-9, -5)], ink, 1.5, true)
			for x in [-6, 0, 6]:
				draw_line(Vector2(x, -2), Vector2(x, 5), ink, 2)
			draw_line(Vector2(-9, 8), Vector2(9, 8), ink, 2)


func _badge() -> void:
	var gold := Color("ffcf83")
	var ice := Color("bfebff")
	for i in range(80, 0, -1):
		draw_circle(Vector2.ZERO, i, Color("4ba1c309"))
	for radius in [48, 54, 70]:
		draw_arc(Vector2.ZERO, radius, 0, TAU, 128, Color(ice, .27), 1, true)
	for i in 60:
		var ray := Vector2.from_angle(i * TAU / 60.0)
		draw_line(57 * ray, (66 if i % 5 == 0 else 60) * ray, Color(ice, .58), 1, true)
	for side in [-1, 1]:
		draw_set_transform(Vector2.ZERO, 0, Vector2(side, 1))
		for i in 3:
			var y := -18 + i * 13
			var edge := 95 - i * 17
			draw_colored_polygon([Vector2(13, y + 9), Vector2(edge, y), Vector2(edge - 15, y + 11),
					Vector2(13, y + 18)], [ice, Color("72a6c8"), Color("406a93")][i])
		draw_colored_polygon([Vector2.ZERO, Vector2(44, -23), Vector2(0, 39)],
				Color("264764") if side == -1 else Color("18344b"))
		draw_polyline([Vector2(0, 42), Vector2(46, -24), Vector2(0, -5)], ice, 2, true)
		draw_colored_polygon([Vector2(0, -39), Vector2(7, -13), Vector2(27, -7),
				Vector2(7, 0), Vector2(0, 24)], gold if side == -1 else Color("dfa158"))
	draw_set_transform(Vector2.ZERO)
	draw_circle(Vector2(0, -7), 5, Color("fff6d7"))
