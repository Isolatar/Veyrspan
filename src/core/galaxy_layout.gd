extends RefCounted
## Internal generation profiles, version 1. All positions are integer light-years.

const PRESETS := {
	"base:systems_30": {"count": 30, "radius_ly": 24},
	"base:systems_75": {"count": 75, "radius_ly": 38},
	"base:systems_150": {"count": 150, "radius_ly": 54},
	"base:systems_300": {"count": 300, "radius_ly": 76},
	"base:systems_500": {"count": 500, "radius_ly": 98},
}
const MIN_SPACING := 4
const MAX_BODIES := 4
const STAR_CLASSES := ["A", "F", "G", "K", "M"]
const BODY_KINDS := ["rocky", "terrestrial", "icy", "gas_giant"]

var _radius: int
var _blocked := {}


func _init(radius_ly: int) -> void:
	_radius = radius_ly


## Reserve the open disc around each star. Exactly MIN_SPACING is legal.
func reserve(point: Vector2i) -> bool:
	if point.length_squared() > _radius * _radius or _blocked.has(point):
		return false
	for dx in range(1 - MIN_SPACING, MIN_SPACING):
		for dy in range(1 - MIN_SPACING, MIN_SPACING):
			if dx * dx + dy * dy < MIN_SPACING * MIN_SPACING:
				_blocked[point + Vector2i(dx, dy)] = true
	return true
