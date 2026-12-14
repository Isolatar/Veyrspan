# Encounter reservations

[Plan M03.01](../../docs/design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-05) · [Technical design §06](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-06) · [Deployment rules](encounter.gd) · [Tests](../../tests/battle/test_encounters.gd)

A trusted detector proposes an encounter after campaign event dispatch. [WorldState](../core/world_state.gd) validates the location, time, revision and membership, takes a snapshot and locks every participating fleet and ship. Only the simulation can inspect the snapshot. The [command map](../../docs/command-map.md) continues to use sensor reports.

The Cinder signal in the playable voyage has no confirmed opposing fleet. The headless contact test adds a registered test fleet and requests a reservation at the real movement stop at minute 889. No ship is created from an observation.

The isolated battle driver combines [motion](MOTION.md), [orders](ORDERS.md) and [tactical damage](COMBAT.md) for active participants. The [Fleet drill](../../docs/tactical-command.md) exercises this path through settlement and reload on a separate campaign.

## Exercise the lifecycle

Run this example with the same world as the [test fixture](../../tests/battle/test_encounters.gd). Its two friendly fleets are under distinct controllers. The fixture uses a small cap to make the reserve order easy to inspect.

```gdscript
var sides := {"blue": ["wing", "guard"], "red": ["opposition"]}
var error := world.reserve_encounter("first", "orbit", Vector2i(400, -300),
        sides, world.revision(), world.now_min(), 2)
if not error.is_empty():
    return
error = world.advance_encounter("first", "plan", world.revision(), "deployment")
if not error.is_empty():
    return
var plan: Dictionary = world.encounter("first").deployment
print(plan.blue.deployed)  # guard_000, wing_000
print(plan.red.reserves)   # opposition_002, opposition_003
error = world.advance_encounter("first", "withdraw", world.revision(), "cancelled")
```

| Phase | Campaign behaviour |
| --- | --- |
| Detected | The trusted caller supplies system ID, local coordinates in km and participating fleets by side. Discarding a detection has no effect. The campaign checks the player's actual location and movement. The detector is responsible for NPC proximity until those fleets have travel records. |
| Reserved | Validate every participant before drawing once from `battles`. Use the reservation ID as the first command ID. Preserve ship ownership, membership, fleet control, allegiance, time, location, seed and cap. Include the player hull definition where available. |
| Deployment | Choose initial ships for every side. Keep all others in that side's reserve list. Every hull stays locked, including reserves. |
| Active | Campaign time freezes. The initial plan is fixed. A phase request cannot cancel, fabricate a result or release locks. Use a completed resolution to close the reservation. |
| Cancelled | Before activation, release this encounter's locks and remove its record. Retain the accepted IDs and consumed random draw for deterministic continuation. |

The [state graph](encounter.gd) also specifies active → resolved → committed → closed. Only a validated [battle result](RESULTS.md) can drive that path. The [motion runtime](MOTION.md) uses the deployed ship IDs from the active snapshot. The [order book](ORDERS.md) directs those ships through fleet, group and individual orders. [Battle flow](FLOW.md) manages reserves, exits, time controls and local outcomes. The campaign records a result once and queues the player report. The tactical command screen remains future work.

## Allocation policy

- The cap is a positive integer per side, provisionally 20. This is independent of fleet ownership and total roster size. The tests exercise 1, 20, 40, 60 and 100 as allocation limits. They establish no tactical performance targets.
- Each side can contain multiple fleets. Each controller must be on a single side. Automatic selection takes one ship per fleet per round, using sorted fleet and ship IDs. Both sides use the same policy.
- To choose a subset, pass a final argument such as `{"blue": ["wing_001"]}` when entering deployment. Omitted sides use automatic selection. A supplied list must be nonempty, unique, within the cap and drawn from that side. Selection changes membership, while the canonical order stays deterministic.
- The current registry contains ships only. Fighters and projectiles have no entries in these rosters. No new hull statistics or loadouts are inferred.

## Transaction and save boundaries

Use a fresh command ID and current revision for each transition. Failed requests consume no IDs, revisions or random draws. Use `encounter_for(entity_id)` to inspect the lock holder inside trusted code. A second disjoint encounter may coexist. Commands that change locked fleet membership, movement, docking or supplies are rejected. Old snapshots remain immutable.

Save before reserving. The [save codec](../persistence/README.md) and session replacement reject open reservations with `not_at_boundary`. The campaign hash includes open encounters. Once the last reservation is cancelled, existing save schemas already preserve revisions, command IDs and random stream positions. No migration is required.
