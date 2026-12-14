extends Control
## Original faceted silhouette for the fleet outliner.

func _draw() -> void:
	var ice := Color("c7e6f5")
	var metal := Color("6d92af")
	var shadow := Color("304961")
	var trim := Color("ffb865")
	for side in [-1, 1]:
		draw_set_transform(Vector2(8, 27), 0, Vector2(0.85, side * 0.85))
		draw_colored_polygon([Vector2(6, 6), Vector2(32, 4), Vector2(18, 23), Vector2(0, 25)], shadow)
		draw_colored_polygon([Vector2(1, 24), Vector2(15, 10), Vector2(33, 6), Vector2(13, 22)], metal)
		draw_colored_polygon([Vector2(4, 11), Vector2(9, 5), Vector2(37, 7), Vector2(14, 14)], ice)
		draw_rect(Rect2(3, 7, 9, 5), shadow)
		draw_rect(Rect2(1, 7, 3, 5), Color("67eeff"))
		draw_colored_polygon([Vector2(10, 0), Vector2(20, 9), Vector2(44, 6), Vector2(71, 0)], metal)
		draw_colored_polygon([Vector2(19, 0), Vector2(29, 5), Vector2(44, 5), Vector2(71, 0)], ice)
		draw_colored_polygon([Vector2(38, 0), Vector2(40, 2), Vector2(54, 0)], shadow)
		draw_line(Vector2(31, 1), Vector2(28, 6), trim, 3)
		draw_line(Vector2(8, 22), Vector2(14, 21), trim, 2)
