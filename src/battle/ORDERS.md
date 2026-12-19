# Fleet orders and autonomous movement

[Plan M03.03](../../docs/design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-05) · [Master design §05](../../docs/design/Veyrspan_Master_Game_Design_V1.0.md#section-05) · [Technical design §05](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-05) · [UI contract §06](../../docs/design/Veyrspan_UI_UX_Specification_V1.0.md#section-06) · [Tests](../../tests/battle/test_fleet_orders.gd)

The [order book](fleet_orders.gd) translates high-level intent into autonomous movement for the duration of an active encounter. A trusted driver owns the instance. Views can request named orders and read their controller's projection. They cannot steer, set heading, apply thrust or provide contacts through an order.

## Exercise an override

Use the active snapshot and [placements](MOTION.md) from the five-ship fixture in the tests. Fleet `blue` is controlled by `alpha`. Ship `a` belongs to `beta` but serves in that fleet.

```gdscript
const Orders := preload("res://src/battle/fleet_orders.gd")

var sim := Orders.new()
var error := sim.start(active, spawns, Rect2(-1000, -1000, 2000, 2000),
        {"wing": ["a", "b"]}, {"blue": {"stance": "hold"}})
if not error.is_empty():
    return
error = sim.submit("alpha", {"id": "advance", "scope": "group", "subject_id": "wing",
        "expected_revision": 0, "expected_tick": 0,
        "order": {"kind": "move", "point_m": Vector2(80, 30)}})
if not error.is_empty():
    return
error = sim.submit("alpha", {"id": "wait", "scope": "ship", "subject_id": "a",
        "expected_revision": 1, "expected_tick": 0, "order": {"kind": "hold"}})
if error.is_empty() and sim.step(0).is_empty():
    print(sim.observe("alpha").ships.a.source)  # ship
    print(sim.observe("alpha").ships.b.source)  # group
```

Authenticate the acting controller independently. Supply a fresh ID per accepted order and use the revision and tick from `observe(actor)`. Revision and replay history belong to that controller in this encounter. A rejected request leaves the previous order intact and consumes no ID. Only deployed ships participate. Each optional group has a stable ID and contains distinct members of one fleet. Membership is fixed at setup and groups cannot overlap.

For `scope = "selection"`, `subject_id` is a nonempty array of distinct deployed ship IDs. The order book checks every member and destination, sorts the IDs and writes one batch of ship overrides with a shared command ID and revision. Clearing the selection removes only those overrides. The [drill](../../docs/tactical-command.md) remembers control groups as local lists of IDs and ignores retired members when recalling them.

## How precedence works

1. A ship override takes priority over its group, then its fleet, then the group's default stance or fleet doctrine. Updating a broader order preserves narrower instructions.
2. `clear` removes only the selected layer. A released ship follows the latest applicable instruction. Explicit `hold` anchors at the position when issued. The default hold doctrine uses the deployment position.
3. Safety can interrupt any order. The [motion runtime](MOTION.md) checks clearance and arena limits at 60 Hz. Once clear, the ship replans from its actual position. It retains the order ID unless the controller issues a replacement.
4. The read-only projection reports each controlled ship's source, order ID, kind, current and desired heading, visible target, destination, position, velocity, state and reason. `last_interruption` keeps the latest safety reason, start tick and resumption tick (−1 while interrupted). States are `active`, `blocked` or `interrupted`. An active order can remain in force at rest.

## Order vocabulary

| Kind | Other fields | Movement |
| --- | --- | --- |
| `move`, `withdraw` | `point_m` | Translate the formation centroid to the point while preserving offsets. Reject the entire request if any final disc would leave the arena. The [battle driver](FLOW.md) validates withdrawal regions and retires ships on arrival. |
| `hold`, `clear` | None | Hold position or release this order layer. |
| `engage` | None | Select an observed opponent by doctrine and approach the preferred range. |
| `attack`, `focus_fire` | `target_id` | Approach a designated opponent. Group focus keeps the same target across the group. The [combat driver](COMBAT.md) handles effects and damage. |
| `escort`, `screen` | `target_id` | Follow behind an ally or occupy a slot between it and the nearest observed opponent. Without an opponent, screen ahead of the ally. |
| `flank`, `intercept` | `target_id` | Approach a side slot relative to target heading or lead a moving target by up to two seconds. |
| `maintain_range` | `target_id`, `range_m` | Use the explicit positive separation instead of the fleet preference. |

## Knowledge and timing

Only trusted simulation code calls `set_contacts(actor, expected_tick, ids)`. Supply the complete set of current contacts whenever visibility changes. The set starts empty and remains valid until replaced. Other controlled ships are always known. A missing explicit contact removes the cached goal and facing immediately, reports `contact_lost` and commands braking. Reacquisition restores the same order. Automatic selection can switch to a remaining contact and reports `no_visible_target` if none exists. Physical separation still considers every moving body. Enemy orders and hidden positions never enter the controller projection.

The [movement planner](movement_ai.gd) normally replans each ship every sixth tick (10 Hz), staggered in stable ID order. An overloaded [Haven fleet](../../docs/fleet-command.md) adds up to three ticks to routine replanning. Its frozen group assignments and stances also apply to reserves when they enter. New intent, changed contacts and safety release invalidate plans. Guidance recalculates braking and velocity matching every tick. A controller's preferred target is the nearest or slowest visible opponent, with stable ship ID breaking ties.

Provisional fleet settings are `stance` (default `hold` or optional `engage`), `priority` (default `nearest` or optional `slowest`), `range_m` (80 m) and `tolerance_m` (1 m). The fixture uses three times the fleet's largest radius for spacing between target-relative slots. These values are test assumptions. Tactical sensor integration remains future work. No campaign save format changes.

## Squadron orders

The [test carrier](../../docs/carrier-drill.md) enables `scope = "squadron"` in BattleFlow. The subject is one squadron ID. Use `auto` or `recall` alone, `patrol` with `point_m`, or `escort`, `intercept` and `strike` with `target_id`. These orders share the controller revision, tick and duplicate checks with ship orders. They never enter the ship override table. Manual recall holds until reassignment. A withdrawing carrier recalls all fighters and blocks relaunch.
