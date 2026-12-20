extends Control
## Original line marks, drawn in a 24 px square.

const INK := {"electronics": "77c8ff", "food": "8cddad", "metals": "9ab3da",
		"volatiles": "bdabff", "ore": "e2aa88", "components": "73d7db",
		"fuel": "ffbc76", "supplies": "e3cf95"}

var item: String


func _init(key: String) -> void:
	item = key.get_slice(":", 1)
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(24, 24)


func _path(coords: Array, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		points.append(Vector2(coords[i], coords[i + 1]))
	draw_polyline(points, color, 1.7, true)


func _draw() -> void:
	var c := Color(INK[item])
	match item:
		"electronics":
			draw_rect(Rect2(5, 5, 14, 14), c, false, 1.7, true)
			draw_rect(Rect2(9, 9, 6, 6), c)
			for x in [8, 12, 16]:
				_path([x, 1, x, 5], c)
				_path([x, 19, x, 23], c)
				_path([1, x, 5, x], c)
				_path([19, x, 23, x], c)
		"food":
			_path([3,22, 16,9], c)
			_path([7,18, 5,13, 7,8, 12,5, 21,3, 19,13, 16,17, 12,19, 7,18], c)
		"metals":
			_path([2,12, 7,6, 21,6, 22,12, 17,18, 3,18, 2,12, 16,12, 21,6], c)
			_path([16,12, 17,18], c)
		"ore":
			_path([2,13, 7,5, 15,3, 22,12, 18,19, 7,21, 2,13, 12,10, 15,3], c)
			_path([12,10, 18,19], c)
		"volatiles":
			for i in 3:
				var x := 6 + 6 * i
				_path([x,21, x-2,16, x+2,9, x,3], c)
		"components":
			for i in 6:
				var a := Vector2.RIGHT.rotated(i * TAU / 6)
				draw_line(Vector2(12,12) + a*7, Vector2(12,12) + a*11, c, 4, true)
			draw_circle(Vector2(12,12), 7, c, false, 2.5, true)
			draw_circle(Vector2(12,12), 2, c)
		"fuel":
			_path([12,2, 19,13, 19,17, 16,21, 8,21, 5,17, 5,13, 12,2], c)
			_path([9,14, 9,16, 11,18], c)
		"supplies":
			_path([3,7, 12,2, 21,7, 21,17, 12,22, 3,17, 3,7, 12,12, 21,7], c)
			_path([12,12, 12,22], c)
			_path([8,5, 16,10], c)
