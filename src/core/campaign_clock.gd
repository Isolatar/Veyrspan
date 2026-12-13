extends RefCounted
## Integer campaign time and scheduled work. Only the simulation advances this clock.

const DEFAULT_BUDGET := 256
const MAX_MINUTE := 9223372036854775807
const CYCLE_MINUTES := 146097 * 1440  # A Gregorian 400-year cycle, including weekdays.

var _epoch := Time.get_unix_time_from_datetime_dict({"year": 2180, "month": 1, "day": 1})
var _now_min := 0
var _target_min := 0
var _paused := false
var _sequence := 0
var _advancing := false
# Descending dispatch order keeps the next event at the inexpensive end to pop.
var _queue: Array[Dictionary] = []


func now_min() -> int:
	return _now_min


func calendar() -> Dictionary:
	# Convert only the remainder so even long campaigns stay within Unix second range.
	var seconds := (_now_min % CYCLE_MINUTES) * 60
	var date := Time.get_datetime_dict_from_unix_time(_epoch + seconds)
	@warning_ignore("integer_division")
	date.year += 400 * (_now_min / CYCLE_MINUTES)
	return date


func set_paused(value: bool) -> void:
	_paused = value


func is_paused() -> bool:
	return _paused


func schedule(tick: int, priority: int, event_type: String) -> Error:
	if tick < _now_min or event_type.is_empty() or event_type.strip_edges() != event_type:
		return ERR_INVALID_PARAMETER
	var event := {"tick": tick, "priority": priority, "sequence": _sequence, "type": event_type}
	_sequence += 1
	_queue.insert(_queue.bsearch_custom(event, _later), event)
	return OK


static func _later(a: Dictionary, b: Dictionary) -> bool:
	if a.tick != b.tick:
		return a.tick > b.tick
	if a.priority != b.priority:
		return a.priority > b.priority
	return a.sequence > b.sequence


func _due() -> bool:
	return not _queue.is_empty() and _queue.back().tick <= _target_min


func _backlog() -> bool:
	return _now_min < _target_min or _due()


## Minutes add to the requested horizon. Drain remaining work with advance(0).
## Optional trusted dispatch runs at the exact event tick and may enqueue follow-ups.
func advance(minutes: int, budget: int, dispatch: Callable) -> Dictionary:
	var events: Array[Dictionary] = []
	if _advancing:
		return {"error": ERR_BUSY, "events": events, "backlog": _backlog()}
	if minutes < 0 or minutes > MAX_MINUTE - _target_min or budget <= 0:
		return {"error": ERR_INVALID_PARAMETER, "events": events, "backlog": _backlog()}
	if not dispatch.is_null() and (not dispatch.is_valid() or dispatch.get_argument_count() != 1):
		return {"error": ERR_INVALID_PARAMETER, "events": events, "backlog": _backlog()}
	if _paused:
		return {"error": OK, "events": events, "backlog": _backlog()}

	_advancing = true
	_target_min += minutes
	while not _paused and events.size() < budget and _due():
		var event: Dictionary = _queue.pop_back()
		_now_min = event.tick
		event.make_read_only()
		events.append(event)
		if not dispatch.is_null():
			dispatch.call(event)
	if not _paused and not _due():
		_now_min = _target_min
	_advancing = false
	return {"error": OK, "events": events, "backlog": _backlog()}


func snapshot() -> Dictionary:
	return {
		"now_min": _now_min, "target_min": _target_min, "paused": _paused,
		"sequence": _sequence, "queue": _queue.duplicate(true),
	}
