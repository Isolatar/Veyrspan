extends RefCounted
## Console adapter. The campaign runs without input, wall time or a player slot.

const Campaign := preload("res://src/sim/campaign_run.gd")
const SEEDS := [42, 137, 2180]


static func _emit(row: Dictionary) -> void:
	print(JSON.stringify(row))


static func options(args: PackedStringArray) -> Dictionary:
	var seeds := []
	for arg in args:
		if arg.begins_with("--seed="):
			var value := arg.trim_prefix("--seed=")
			if not seeds.is_empty() or not value.is_valid_int() or str(value.to_int()) != value:
				return {}
			seeds.append(value.to_int())
		elif arg not in ["--campaign-report", "--log", "--json"]:
			return {}
	if "--json" in args and "--log" in args:
		return {}
	return {"seeds": SEEDS if seeds.is_empty() else seeds, "json": "--json" in args, "log": "--log" in args}


static func run(args: PackedStringArray) -> int:
	var mode := options(args)
	if mode.is_empty():
		printerr("Usage: --campaign-report [--seed=INTEGER] [--json | --log]")
		return 2
	var reports := []
	if not mode.json and not mode.log:
		print("Veyrspan M08.04   |   Hearth and Ember   |   1 Jan 2180 to 1 Jan 2190")
		print(" Seed    Days   Cargo units   Fuel used   Contested lots   Battles   Reopenings   Unmet units")
	for campaign_seed: int in mode.seeds:
		var report := Campaign.new().run(campaign_seed, _emit if mode.log else Callable())
		if report.error_code != "":
			printerr(JSON.stringify(report))
			return 1
		reports.append(report)
		if mode.log:
			_emit({"seed": campaign_seed, "event": "complete", "events": report.events, "log_hash": report.log_hash})
		elif not mode.json:
			var fuel := 0
			for fleet in report.economy.carriers.values():
				fuel += fleet.fuel_burned
			print("%5d %7d %13d %11d %16d %9d %12d %13d" % [campaign_seed, report.days, report.economy.cargo, fuel,
					report.economy.contested, report.battles, report.reopenings, report.economy.unmet])
	if mode.json:
		_emit({"campaigns": reports})
	elif not mode.log:
		print("\nPASS: %d unattended ten-year campaigns completed with no invariant failures." % reports.size())
	return 0
