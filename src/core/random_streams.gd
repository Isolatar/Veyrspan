extends RefCounted
## Independent campaign-local streams. Their seeds never depend on construction order.

const NAMES := ["generation", "economy", "ai", "battles", "events"]

var _seed: int
var _streams: Dictionary[String, RandomNumberGenerator] = {}


func _init(campaign_seed: int) -> void:
	_seed = campaign_seed
	for stream_name in NAMES:
		var generator := RandomNumberGenerator.new()
		var key := "%d:%s" % [_seed, stream_name]
		generator.seed = key.sha256_buffer().decode_s64(0)
		_streams[stream_name] = generator


## randi returns an unsigned 32-bit value. -1 signals an unknown name without a draw.
func draw(stream_name: String) -> int:
	if not _streams.has(stream_name):
		return -1
	return _streams[stream_name].randi()


func snapshot() -> Dictionary:
	var states := {}
	for stream_name in NAMES:
		states[stream_name] = str(_streams[stream_name].state)
	return {"seed": str(_seed), "states": states}


## Restore positions after seeding. A partial stream set would break replay.
func restore_states(states: Dictionary) -> bool:
	if states.size() != NAMES.size():
		return false
	for stream_name in NAMES:
		if not states.get(stream_name) is int:
			return false
	for stream_name in NAMES:
		_streams[stream_name].state = states[stream_name]
	return true
