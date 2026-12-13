extends SceneTree
## Optional headless measurements. Timing never feeds back into generation.

const Generator := preload("res://src/sim/galaxy_generator.gd")
const Codec := preload("res://src/persistence/save_codec.gd")


func _initialize() -> void:
	print("preset,median_us,p95_us,seed42_save_bytes")
	for preset in Generator.Layout.PRESETS:
		var times: Array[int] = []
		var bytes := 0
		for campaign_seed in 100:
			var start := Time.get_ticks_usec()
			var result := Generator.generate(preset, campaign_seed)
			times.append(Time.get_ticks_usec() - start)
			if not result.error_code.is_empty():
				printerr(preset, " seed ", campaign_seed, ": ", result)
				quit(1)
				return
			if campaign_seed == 42:
				var packed := Codec.encode(result.world, "seed42")
				if not packed.error_code.is_empty():
					printerr(packed)
					quit(1)
					return
				bytes = packed.text.to_utf8_buffer().size()
		times.sort()
		print("%s,%d,%d,%d" % [preset, roundi((times[49] + times[50]) / 2.0), times[94], bytes])
	quit()
