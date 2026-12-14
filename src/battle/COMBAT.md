# Tactical damage

[Plan M03.04](../../docs/design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-05) · [Technical design §05](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-05) · [Order contract](ORDERS.md) · [Test scenarios](../../tests/battle/test_tactical_combat.gd)

[TacticalCombat](tactical_combat.gd) runs inside an active [encounter](README.md). It owns the order book and advances [motion](MOTION.md) once per accepted tick. The campaign remains the authority on membership and ownership. No scene, input device or wall clock is required.

## Run the two-ship example

Use the test helpers in the linked scenarios. The [catalogue](../../tests/fixtures/battle/effects.json) contains fictional examples for headless tests only.

```gdscript
var sim := Combat.new()
var encounter := _world().encounter("trial")
var error := sim.start(encounter, _spawns(), ARENA, _catalogue(), _fits("test:spark"))
assert(error == "")
error = _engage(sim) # Grant blue a contact and submit a fleet order.
assert(error == "")
for tick in 9:
    error = sim.step(tick)
    assert(error == "")
assert(sim.observe("red").conditions.b.hull == 70)
```

- `start` takes optional groups and doctrines after the fits. Each deployed ship ID needs one fit. A rejected setup can be retried. Accepted data is detached from caller dictionaries.
- The trusted driver supplies contacts. Controllers use `submit` and `observe` exactly as for fleet orders. Only hostile intent with a current target can activate a slot. There is no direct fire command.
- `observe(actor).conditions` contains read-only snapshots for controlled ships, including disabled ones. The live `ships` map omits disabled ships. `trace()` exposes detached events from the last accepted tick and current pulses for private diagnostics. It includes hidden IDs and must stay outside views and saves.

## Data and timing

[Validation](combat_profiles.gd) requires namespaced effect and damage IDs. Each effect declares `style`, `range_m`, `speed_mps` (zero for a beam), `cooldown_ticks`, `power`, `points` and `damage_id`. Fits specify hull, armour, maximum power, recovery per tick, a shield and mounts indexed by stable slot ID. Each slot has a hull-local `offset_m` vector, `bearing_deg`, total `arc_deg`, `effect_id` and finite `ammo`. Counts and costs use whole numbers.

At 60 Hz the driver processes each accepted tick in order.

1. Advance orders and motion. Recover power and eligible shield pools up to their caps.
2. Move existing pulses. Sweep against moving ship discs over the same fraction of the tick, including a shortened final step. The first opposing disc wins, with ties broken by ship ID. An intervening opponent can take the impact. Friendly discs are ignored.
3. Resolve impacts in contact-time order, using emission sequence for ties. Remove disabled ships from motion, orders and contacts. Effects already in flight persist.
4. Check surviving ships and slots in stable ID order. Measure the target centre from the transformed slot. Arc and range include their edges. A successful activation spends one ammo and the listed power. A slot used at tick `t` becomes eligible again at `t + cooldown_ticks`.
5. Queue pulses for the next tick. Resolve beams against the current positions after all surviving ships act. Mutual disablement is possible.

## Condition and review assumptions

[Ship condition](ship_condition.gd) spends raw points on shield, armour and hull in sequence. Positive integer profile coefficients set the loss per raw point for each layer. A partly absorbed point is used once. In the amber fixture, ten points against three shield and five armour spend three points on shield and three on armour. The remaining four cost twelve hull. No pool can fall below zero.

| Mode | Fixture behaviour |
| --- | --- |
| Directional | The example covers 120° centred on the bow. Other angles bypass it. |
| Full | All angles share one pool. |
| Adaptive | Consecutive absorption in the same quadrant costs half charge, rounded up. |
| Segmented | Four independent pools start at the configured capacity each. Index zero faces forward, followed by quarter turns in positive angle order. |
| None | No charge or recharge. |

A pool that absorbed damage waits until its last hit tick plus `delay_ticks` before recovery. Each eligible tick restores `recharge` up to capacity. Charge limits, sector rules, friendly pass-through and integer rounding are test assumptions for review. The additional shield types exercise the data contract without unlocking equipment in the playable voyage.

Zero hull ends participation locally. [Battle flow](FLOW.md) coordinates retreats, reinforcements and local outcomes. Campaign outcomes, permanent faults, production fittings and tactical UI remain separate tasks. The save schema and encounter locks are unchanged.
