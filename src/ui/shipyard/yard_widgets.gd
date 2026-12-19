extends Control

const NAVY := Color("081420")
const PANEL := Color("102337")
const TEXT := Color("edf7ff")
const DIM := Color("a4bfd3")
const TEAL := Color("6ce6d5")
const GOLD := Color("ffcf8c")
const BLUE := Color("9ccdf9")
const LINE := Color("2b465f")


func _rect(parent: Control, area: Rect2, colour: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.position = area.position
	rect.size = area.size
	rect.color = colour
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect


func _label(parent: Control, x: int, y: int, value: String, px: int, colour: Color) -> Label:
	var label := Label.new()
	label.position = Vector2(x, y)
	label.text = value
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", colour)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	return style


func _button(parent: Control, id: String, area: Rect2, title: String, action: Callable, active: bool = false) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.position = area.position
	button.size = area.size
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", TEAL if active else TEXT)
	button.add_theme_stylebox_override("normal", _style(Color("124149") if active else PANEL, TEAL if active else LINE))
	button.add_theme_stylebox_override("hover", _style(Color("214965"), BLUE))
	button.add_theme_stylebox_override("pressed", _style(Color("20525b"), TEAL))
	button.add_theme_stylebox_override("disabled", _style(NAVY, LINE))
	button.pressed.connect(action)
	parent.add_child(button)
	return button
