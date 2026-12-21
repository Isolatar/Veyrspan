extends Control
## Original profiles for two ships in the post-battle sensor report.

const METAL := Color("7795af")
const ICE := Color("d3e5eb")
const GOLD := Color("f4af57")
const INK := Color("162535")
const TRIM := Color("5ae7df")
var scout := false


func _draw() -> void:
	for side in [-1, 1]:
		draw_set_transform(size / 2, -0.28, Vector2(1, side))
		if scout:
			_scout()
		else:
			_freighter()


func _scout() -> void:
	draw_colored_polygon([Vector2(-51, 32), Vector2(-38, 8), Vector2(35, 6), Vector2(-26, 30)], METAL)
	draw_colored_polygon([Vector2(-47, 29), Vector2(-22, 12), Vector2(17, 10), Vector2(-24, 23)], ICE)
	draw_colored_polygon([Vector2(-56, 35), Vector2(-41, 19), Vector2(-31, 23)], TRIM)
	draw_rect(Rect2(-52, 9, 27, 9), INK)
	draw_rect(Rect2(-56, 10, 6, 7), TRIM)
	draw_rect(Rect2(-43, 9, 22, 4), METAL)
	draw_colored_polygon([Vector2(-49, 0), Vector2(-36, 10), Vector2(13, 13), Vector2(67, 0)], ICE)
	draw_colored_polygon([Vector2(-43, 0), Vector2(-17, 6), Vector2(6, 7), Vector2(36, 0)], INK)
	draw_colored_polygon([Vector2(5, 0), Vector2(11, 5), Vector2(27, 0)], TRIM)
	for i in 4:
		draw_line(Vector2(-36 + i * 5, 1), Vector2(-35 + i * 5, 5), METAL, 2)


func _freighter() -> void:
	draw_rect(Rect2(-60, 0, 110, 11), METAL)
	draw_rect(Rect2(-54, 0, 96, 3), ICE)
	draw_rect(Rect2(-55, 6, 15, 14), METAL)
	draw_rect(Rect2(-60, 8, 8, 10), INK)
	draw_rect(Rect2(-60, 10, 4, 6), GOLD)
	draw_colored_polygon([Vector2(30, 0), Vector2(41, 18), Vector2(57, 13), Vector2(65, 0)], ICE)
	draw_rect(Rect2(42, 3, 15, 4), INK)
	draw_rect(Rect2(44, 4, 9, 2), GOLD)
	for i in 4:
		var x := -39 + i * 18
		draw_rect(Rect2(x, 5, 16, 22), METAL)
		draw_rect(Rect2(x + 1, 6, 14, 16), GOLD if i == 1 else ICE)
		draw_rect(Rect2(x + 3, 9, 10, 10), INK)
		draw_line(Vector2(x + 4, 9), Vector2(x + 11, 18), METAL, 2)
