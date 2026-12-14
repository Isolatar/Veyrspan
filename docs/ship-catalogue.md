# Prototype ship catalogue

[Implementation plan M04.01](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-06) · [Hull table](design/Veyrspan_Game_Content_Bible_V1.0.md#section-05) · [Equipment table](design/Veyrspan_Game_Content_Bible_V1.0.md#section-06) · [Technical design §07](design/Veyrspan_Technical_Design_V1.0.md#section-07) · [Tests](../tests/content/test_ship_fitting.gd)

The [ship catalogue](../content/base/ships.json) contains eight hulls, twelve weapons and three core systems. From the repository root run the following with the [pinned Godot editor](../README.md#run-locally).

```sh
godot --headless --path . --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/ships.json
```

Expect `Validated 23 definitions` and exit 0. Invalid records produce a file, field path, code and message. Publication occurs only after every default fit passes.

## Default budgets

Each fraction shows points used over available points. The drive and reactor are included in the hull. The first five hulls include a directional shield costing 8 fitting and 15 power. Prices are hull references in credits. The Bible provides no purchase prices for individual equipment.

| Hull | Small / medium / large | Fitting | Power | Reference CR |
| --- | --- | --- | --- | ---: |
| Kestrel | 3 / 0 / 0 | 20 / 35 | 40 / 100 | 42,000 |
| Lantern | 2 / 0 / 0 | 16 / 24 | 32 / 75 | 35,000 |
| Bastion | 2 / 2 / 0 | 35 / 60 | 71 / 180 | 105,000 |
| Pike | 2 / 2 / 0 | 40 / 60 | 49 / 180 | 115,000 |
| Anvil | 4 / 2 / 1 | 67 / 100 | 137 / 320 | 340,000 |
| Wayfarer | 1 / 0 / 0 | 3 / 15 | 5 / 45 | 55,000 |
| Reservoir | 1 / 0 / 0 | 3 / 15 | 5 / 45 | 62,000 |
| Tern | 2 / 0 / 0 | 7 / 25 | 13 / 60 | 75,000 |

### Prototype assumptions

- Slot compatibility is exact size. The source gives S/M/L counts and leaves cross-size and family restrictions open. Civilian hulls have no shield slot in this pass. All authored defaults fill every slot.
- A preview may leave weapon slots empty. Drive, reactor and any hull-defined shield remain required. Only the standard drive and reactor and the directional shield are available.
- The catalogue stores the supplied crew figure, cargo, fuel per light-year and supplies per day. Fuel tank capacity stays separate. Existing starter navigation still uses its 60-unit tank.
- Production geometry, motion, mass, armour, shield capacities, ammunition and prices for equipment remain unresolved. The M03 drill retains its exercise profiles. M04.01 creates no shop, refit transaction, yard service or additional UI.

## Definition and preview contract

The [schema 1 registry](content-schema.md) requires stable IDs and localisation keys. Ship records use `stage = prototype` and `status = provisional`. Each includes an English `display_name` and empty `assets` and `prerequisites` arrays. Unresolved dependencies and unknown fields are rejected. Balance quantities are positive whole game units up to 1,000,000,000 except for included systems with zero fitting and power costs. Cycles are in milliseconds, ranges in metres and shield arc in degrees.

Hull `slots` maps stable local slot IDs to `S`, `M`, `L`, `drive`, `reactor` or `shield`. Core slots use their own type as ID. Up to 256 total slots are allowed per record. A `default_fit` is an array of `slot_id` and `definition_id` pairs. This keeps duplicate assignments visible to validation. Repeating one definition in distinct slots is legal and charges for each copy.

```gdscript
var registry := preload("res://src/content/content_registry.gd").new()
var errors := registry.load_file("res://content/base/ships.json")
if not errors.is_empty():
    return
var id := "base:frigate_patrol"
var draft: Array = registry.definition(id).default_fit
var summary := registry.preview_fit(id, draft)
if summary.error_code.is_empty():
    print(summary.fit, " / ", summary.fit_budget)  # 20 / 35
```

[Preview](../src/content/ship_fitting.gd) resolves all IDs against the current catalogue. It rejects missing, duplicate, unknown or incompatible assignments and checks both budgets. It returns a detached slot map and totals on success. A rejection returns `error_code`, `path` and `message` without a partial fit. No preview changes a campaign.

## Campaign and save boundary

The [starter scenario](starter-scenario.md), generated campaigns and [save restoration](../src/persistence/world_records.gd) load the same catalogue. A missing or invalid catalogue rejects the candidate before session replacement. During setup the world resolves the default by hull ID and binds the resulting slot map to the persistent ship ID. `WorldState.ship_fit(ship_id)` returns a copy for trusted callers. An encounter freezes its own copy alongside separate current condition.

The opening Kestrel fit is an immutable part of `base:starter@1`. Schemas 2–8 already store its hull ID. Rebuilding the derived map preserves the original save bytes and requires no new mutable fields. Schema 1 has no starter galaxy. Preserve the original mapping when introducing a new content version. Before allowing player refits, version the save format, migrate existing ships and persist their individual slot assignments.
