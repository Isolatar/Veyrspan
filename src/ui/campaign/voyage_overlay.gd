extends Control
## Shared controls for the voyage overlays.

const SKY := preload("res://src/ui/campaign/nebula.gdshader")
const NAVY := Color("081321")
const PANEL := Color("102135")
const EDGE := Color("2c475e")
const TEXT := Color("e8f5ff")
const DIM := Color("a3bdd1")
const MINT := Color("73ead4")
const GOLD := Color("ffce85")

var page: Control


func _backdrop() -> void:
	size = Vector2(1280, 720)
	var sky := ColorRect.new()
	sky.size = size
	var shader := ShaderMaterial.new()
	shader.shader = SKY
	sky.material = shader
	sky.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(sky)


func _box(rect: Rect2, fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	if rect.has_area():
		var panel := Panel.new()
		panel.position = rect.position
		panel.size = rect.size
		panel.mouse_filter = MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", style)
		page.add_child(panel)
	return style


func _text(x: int, y: int, width: int, title: String, px := 16, colour := TEXT,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.position = Vector2(x, y)
	label.size = Vector2(width, px + 10)
	label.text = title
	label.horizontal_alignment = align
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", colour)
	page.add_child(label)
	return label


func _line(x: int, y: int, width: int, colour := EDGE, h := 1) -> void:
	var line := ColorRect.new()
	line.color = colour
	line.position = Vector2(x, y)
	line.size = Vector2(width, h)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	page.add_child(line)


func _button(id: String, rect: Rect2, title: String, action: Callable, accent := false) -> Button:
	var button := Button.new()
	button.name = id
	button.position = rect.position
	button.size = rect.size
	button.text = title
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 15)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var fill := MINT if accent else Color("172d43")
		var edge := MINT if accent else EDGE
		if state == "focus":
			fill = Color.TRANSPARENT
			edge = TEXT
		elif state in ["hover", "pressed"]:
			fill = fill.lightened(.12)
			edge = MINT
		elif state == "disabled":
			fill = PANEL
			edge = EDGE
		var style := _box(Rect2(), fill, edge)
		if state == "focus":
			style.set_border_width_all(2)
		button.add_theme_stylebox_override(state, style)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, NAVY if accent else TEXT)
	button.add_theme_color_override("font_disabled_color", DIM)
	button.pressed.connect(action)
	page.add_child(button)
	return button
