extends Control
## Original top-down yard illustrations. The outlines are presentation only.

const ICE := Color("e8f6ff")
const STEEL := Color("90b8d2")
const DARK := Color("33536e")
const GLASS := Color("132b46")
const MINT := Color("6cf2d6")
const GOLD := Color("ffc178")

var model := ""


func _plate(coords: Array, shade: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(Vector2(coords[i], coords[i + 1]))
	draw_colored_polygon(points, shade)


func _draw() -> void:
	var mid := size * 0.5
	var grid := Color("76c6ed32")
	for x in range(0, int(size.x), 30):
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid)
	for y in range(0, int(size.y), 30):
		draw_line(Vector2(0, y), Vector2(size.x, y), grid)
	for r in [76, 103]:
		draw_arc(mid, r, 0, TAU, 96, Color("7de2ee59"), 1, true)
	var cargo := model in ["freighter", "tanker", "salvage"]
	var heavy := model in ["cruiser", "destroyer"]
	var reach := 63 if heavy else (50 if cargo else 72)
	var length := 126 if heavy else (99 if cargo else 112)
	for side in [-1, 1]:
		draw_set_transform(mid, -0.13, Vector2(1, side))
		var lit := ICE if side < 0 else STEEL
		_plate([-98, 6, -97, 25, -50, 34, 51, 16, length, 0], DARK)
		_plate([-101, 23, -85, 42, -52, 42, 51, 12, 6, 9], STEEL)
		if cargo:
			for i in 4:
				var x := -76 + i * 36
				var tint := GOLD if model == "salvage" else lit
				draw_rect(Rect2(x, 18, 32, 34), DARK)
				draw_rect(Rect2(x + 1, 18, 30, 29), tint)
				draw_rect(Rect2(x + 3, 24, 26, 3), STEEL if side < 0 else DARK)
				draw_rect(Rect2(x + 4, 44, 24, 2), GLASS)
		else:
			var tip := -39 if heavy else (-80 if model == "scout" else -69)
			_plate([-86, 25, -93, reach, tip, reach, 62, 13, 19, 9], DARK)
			_plate([-82, 26, -91, reach-4, tip, reach-4, 62, 13, 19, 9], lit)
			_plate([-79, 29, -88, reach-8, tip, reach-8, 4, 18], STEEL if side < 0 else DARK)
			_plate([-44, 24, -75, reach-6, -63, reach-9, -20, 23], GOLD)
		_plate([-99, 17, -98, 32, -48, 33, -6, 18, -31, 11], GLASS)
		_plate([-97, 16, -94, 28, -49, 29, 9, 15, -37, 12], lit)
		for i in 4:
			draw_line(Vector2(-88 + i*6, 20), Vector2(-85 + i*6, 25), DARK, 3)
		_plate([-87, 0, -76, 11, 16, 21, length - 16, 9, length, 0], lit)
		_plate([-55, 1, -34, 7, 25, 15, length - 25, 7, length, 0], STEEL if side < 0 else DARK)
		_plate([12, 0, 37, 10, 76, 5, 84, 0], GLASS)
		_plate([26, 1, 42, 7, 70, 4, 77, 1], MINT if side < 0 else Color("29999e"))
		_plate([-102, 18, -138, 24, -102, 30], Color("38eeff42"))
		draw_rect(Rect2(-103, 18, 5, 12), MINT)
		draw_rect(Rect2(-87, 1, 4, 9), MINT)
		if heavy:
			_plate([-75, 44, -68, 58, -15, 53, 64, 26, 30, 21], lit)
			_plate([-62, 47, -52, 52, -19, 49, 32, 29], DARK)
			draw_rect(Rect2(-68, 45, 6, 11), GOLD)
	draw_set_transform(Vector2.ZERO)
