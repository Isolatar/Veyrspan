extends RefCounted
## Value-only command boundary. No state lookups, callbacks or mutation.

const MOVE_LOCAL := "move_local"
const APPROACH := "approach_station"
const CANCEL_LOCAL := "cancel_local"
const DOCK := "dock"
const UNDOCK := "undock"
const RESUPPLY := "resupply"
const SET_COURSE := "set_course"
const CANCEL_COURSE := "cancel_course"
const ASSIGN_SHIPS := "assign_ships"
const FIELDS := ["id", "actor_id", "type", "expected_revision", "payload"]
const ASSIGN_FIELDS := ["fleet_id", "ship_ids"]


static func validate_envelope(request: Variant) -> String:
	if not request is Dictionary or request.size() != FIELDS.size() or not request.has_all(FIELDS):
		return "invalid_command"
	if not _identifier(request.id) or not _identifier(request.actor_id) or not _identifier(request.type):
		return "invalid_command"
	if not request.expected_revision is int or request.expected_revision < 0:
		return "invalid_command"
	if not request.payload is Dictionary:
		return "invalid_payload"
	return ""


static func validate_local(kind: String, payload: Dictionary) -> String:
	var station_order := kind in [APPROACH, DOCK]
	var move := kind == MOVE_LOCAL
	if (not payload.get("fleet_id") is String or not payload.get("expected_min") is int
			or payload.size() != (3 if station_order or move else 2)
			or (station_order and not _identifier(payload.get("station_id")))
			or (move and not payload.get("target_km") is Vector2i)):
		return "invalid_payload"
	return ""


static func validate_assignment(payload: Dictionary) -> String:
	if payload.size() != ASSIGN_FIELDS.size() or not payload.has_all(ASSIGN_FIELDS):
		return "invalid_payload"
	if not _identifier(payload.fleet_id) or not payload.ship_ids is Array or payload.ship_ids.is_empty():
		return "invalid_payload"
	var seen: Dictionary[String, bool] = {}
	for id in payload.ship_ids:
		if not _identifier(id):
			return "invalid_payload"
		if seen.has(id):
			return "duplicate_ship"
		seen[id] = true
	return ""


static func _identifier(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.strip_edges() == value


static func rejected(revision: int, error: String) -> Dictionary:
	return {"accepted": false, "error_code": error, "revision": revision, "events": []}


static func accepted(revision: int, event: Dictionary) -> Dictionary:
	return {"accepted": true, "error_code": "", "revision": revision, "events": [event]}
