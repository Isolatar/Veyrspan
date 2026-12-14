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


func occupied(tick: int, priority: int, except_type: String) -> bool:
	for event in _queue:
		if event.tick == tick and event.priority == priority and event.type != except_type:
			return true
	return false


func cancel_type(event_type: String) -> void:
	for i in range(_queue.size() - 1, -1, -1):
		if _queue[i].type == event_type:
			_queue.remove_at(i)


func schedule(tick: int, priority: int, event_type: String, replace: bool = false) -> Error:
	if tick < _now_min or event_type.is_empty() or event_type.strip_edges() != event_type:
		return ERR_INVALID_PARAMETER
	if _sequence == MAX_MINUTE:
		return ERR_PARAMETER_RANGE_ERROR
	if replace:
		cancel_type(event_type)
	var event := _record(tick, priority, _sequence, event_type)
	_sequence += 1
	_queue.insert(_queue.bsearch_custom(event, _later), event)
	return OK


static func _record(tick: int, priority: int, sequence: int, event_type: String) -> Dictionary:
	return {"tick": tick, "priority": priority, "sequence": sequence, "type": event_type}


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


func _move_to(tick: int, progress: Callable) -> void:
	if tick != _now_min and not progress.is_null():
		progress.call(_now_min, tick)
	_now_min = tick


## Minutes add to the requested horizon. Drain remaining work with advance(0).
## Optional trusted dispatch runs at the exact event tick and may enqueue follow-ups.
func advance(minutes: int, budget: int, dispatch: Callable, progress: Callable = Callable(),
		frozen: bool = false) -> Dictionary:
	var events: Array[Dictionary] = []
	if _advancing:
		return {"error": ERR_BUSY, "events": events, "backlog": _backlog()}
	if minutes < 0 or minutes > MAX_MINUTE - _target_min or budget <= 0:
		return {"error": ERR_INVALID_PARAMETER, "events": events, "backlog": _backlog()}
	if not dispatch.is_null() and (not dispatch.is_valid() or dispatch.get_argument_count() != 1):
		return {"error": ERR_INVALID_PARAMETER, "events": events, "backlog": _backlog()}
	if _paused or frozen:
		return {"error": OK, "events": events, "backlog": _backlog()}

	_advancing = true
	_target_min += minutes
	while not _paused and events.size() < budget and _due():
		var event: Dictionary = _queue.pop_back()
		_move_to(event.tick, progress)
		event.make_read_only()
		events.append(event)
		if not dispatch.is_null():
			dispatch.call(event)
	if not _paused and not _due():
		_move_to(_target_min, progress)
	_advancing = false
	return {"error": OK, "events": events, "backlog": _backlog()}


func snapshot() -> Dictionary:
	return {
		"now_min": _now_min, "target_min": _target_min, "paused": _paused,
		"sequence": _sequence, "queue": _queue.duplicate(true),
	}


func is_advancing() -> bool:
	return _advancing


## The codec checks field types. Check time and queue invariants before adopting any data.
func restore(data: Dictionary) -> bool:
	if _advancing or data.now_min < 0 or data.target_min < data.now_min or data.sequence < 0:
		return false
	var pending: Array[Dictionary] = []
	var seen: Dictionary[int, bool] = {}
	for event in data.queue:
		if event.tick < data.now_min or event.sequence < 0 or event.sequence >= data.sequence:
			return false
		if event.type.is_empty() or event.type.strip_edges() != event.type or seen.has(event.sequence):
			return false
		if not pending.is_empty() and not _later(pending.back(), event):
			return false
		seen[event.sequence] = true
		pending.append(_record(event.tick, event.priority, event.sequence, event.type))
	_now_min = data.now_min
	_target_min = data.target_min
	_paused = data.paused
	_sequence = data.sequence
	_queue = pending
	return true


## Commit exactly the battle delta, even on a paused map. Keep unfinished
## campaign work outside this interval and leave the pause preference intact.
func apply_battle_minutes(minutes: int, progress: Callable) -> Array:
	var previous_target := _target_min
	var previous_pause := _paused
	_target_min = _now_min
	_paused = false
	var result := advance(minutes, maxi(1, _queue.size()), Callable(), progress)
	_target_min = maxi(previous_target, _target_min)
	_paused = previous_pause
	return result.events
