# Tactical motion

[Plan M03.02](../../docs/design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-05) · [Technical design §05](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-05) · [Kinematics](tactical_motion.gd) · [Separation](separation.gd) · [Tests](../../tests/battle/test_tactical_motion.gd)

## Running the simulation

A trusted driver creates one motion instance per [active encounter](README.md) and passes a placement and profile for every deployed ship. Keys are persistent ship IDs. Reserves stay locked outside the moving set. The runtime holds no reference to the campaign or its clock. Its mutable state lives only for the encounter.

```gdscript
const Motion := preload("res://src/battle/tactical_motion.gd")

var sim := Motion.new()
var error := sim.start(active_snapshot, spawns, Rect2(-1000, -1000, 2000, 2000))
if not error.is_empty():
    return
var initial := sim.snapshot()
error = sim.step(initial.tick, {"a": {"brake": true}, "b": {"heading_rad": PI / 2}})
if error.is_empty():
    print(sim.snapshot().ships.a.position_m)
```

The [fixture](../../tests/battle/test_tactical_motion.gd) supplies ships `a` and `b`. Each placement contains the following fields.

| Field | Units and constraints |
| --- | --- |
| `position_m`, `velocity_mps` | Finite Vector2 values in metres and metres per second. Discs start inside the arena, without overlap or excess speed. |
| `heading_rad` | Radians from positive X. Orientation is independent of the velocity vector. |
| `mass_kg`, `thrust_n` | Positive mass in kg and available thrust in newtons. |
| `max_accel_mps2`, `speed_cap_mps` | Positive limits on acceleration and speed magnitudes. |
| `turn_rate_rad_s`, `radius_m` | Positive angular speed limit and clearance radius. |

A successful `step(expected_tick, requests)` advances one 60 Hz tick. Submit integer ticks in order. Empty inputs coast. A request can specify a world-space `thrust_n` vector or `brake = true`, plus an optional `heading_rad`. These are internal controller inputs. Only the [order book](ORDERS.md) and trusted tests should drive this interface. Keep player input above this layer. Invalid batches and stale ticks return an error string without advancing any ship. Snapshots are read-only and private to the battle runtime.

## Integration and safety

1. Limit the requested force by available thrust. Divide by mass, apply the acceleration ceiling and clamp the resulting velocity magnitude. Braking uses available deceleration opposite drift, ending at zero. The rounding allowance is at most 0.0001 m/s and 0.1% of a braking step.
2. Turn along the shortest arc by at most the turn rate divided by 60. A change of heading alone preserves drift.
3. Build a spatial hash in stable ID order. Size cells to cover potential travel and clearance within the three-second lookahead. Predict closest approach from the same proposed velocities for both sides. Use bounded lateral acceleration when the projected separation is under 1.25 times the combined radius. Brake if the projected stop would leave the inset arena.
4. Move by updated velocity times the fixed interval. If thrust cannot prevent contact, sweep the discs and walls, stop the affected bodies at first contact and recheck the remaining interval. The collision stop is an inelastic approximation with up to 1 mm of separation padding. It can exceed normal braking deceleration. `intervention` reports `avoid`, `boundary`, `contact` or an empty string.

## Braking reference

Run the [core tests](../../README.md#headless-checks) without importing assets. With 60 m/s initial speed, 20,000 N available thrust and a 40 m/s² ceiling, deceleration is mass-limited. The technical design's continuous estimate is v² / (2a). The chosen integrator moves with **updated** velocity, so for an integral stopping time of N ticks, the discrete distance is v₀ × (N − 1) / 120. The tests require agreement within 1 cm and no reversal.

| Test mass | Deceleration | Stop tick | Continuous estimate | Fixed-step distance |
| ---: | ---: | ---: | ---: | ---: |
| 1,000 kg | 20 m/s² | 180 | 90 m | 89.50 m |
| 2,000 kg | 10 m/s² | 360 | 180 m | 179.50 m |

The 60 Hz rate, example profiles, avoidance parameters and contact response are provisional. The content bible leaves mass, thrust and geometry open. These fixtures set no production hull values. Dense groups can still require many neighbour checks. Advanced formation templates, collision damage, tactical screens and combat time controls remain outside M03.02. The campaign save contract is unchanged.
