# Hyperspace travel

[Plan M02.03](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-04) · [Master design](design/Veyrspan_Master_Game_Design_V1.0.md#section-04) · [Technical design](design/Veyrspan_Technical_Design_V1.0.md#section-04) · [Interaction contract](design/Veyrspan_UI_UX_Specification_V1.0.md#section-04)

The player can travel to arbitrary coordinates in the starter scenario or a seeded galaxy. A course is a straight line or a sequence of manual waypoints. No system ID, lane or gate is required. This implementation runs through the [campaign session](../src/app/campaign_session.gd). The menu still opens without a campaign.

## Reproduce a flight

Use a trusted headless caller. Obtain the actor identity and observed storm cells separately from the order. The following example starts at Hearth and crosses one known storm on the way to an empty coordinate.

```gdscript
var session := CampaignSession.new()
var start := session.start_fixture("demo")
assert(start.error_code.is_empty())
var points := [Vector2i(3000, 0)]
var chart := [Vector2i(1, 0)]
var plan := session.preview_route("player", "player_fleet", points, chart)
assert(plan.error_code.is_empty() and plan.arrival_min == 180)
var order := {
    "id": "flight_1", "type": "set_course", "actor_id": "player",
    "expected_revision": plan.expected_revision,
    "payload": {"fleet_id": "player_fleet", "expected_min": plan.expected_min,
            "waypoints_mly": points},
}
var result := session.submit("player", order, chart)
assert(result.accepted)
session.advance_time(90)
var halfway := session.navigation("player", "player_fleet")
assert(halfway.position_mly == Vector2i(1500, 0) and halfway.fuel_micro == 54000000)
```

| Route from Hearth in LY | Minutes | Storm exposure in LY | Fuel used | Fuel left |
| --- | ---: | ---: | ---: | ---: |
| Straight to (3, 0) with no observations | 180 | 0 | 9 | 51 |
| Straight to (3, 0) with storm at (1, 0) | 180 | 1 | 12 | 48 |
| Same chart via (1, −0.1) and (2, −0.1) | 182 | 0 | 9.029928 | 50.970072 |
| Straight to Pale Orchard (3, 4) with no observations | 300 | 0 | 15 | 45 |

The [route suite](../tests/sim/test_hyperspace.gd) runs with the [core checks](../README.md#headless-checks). It also follows the two-leg flight via (3, 0) to Pale Orchard across a save at minute 91. The fleet arrives once at minute 420 with 36 fuel.

## Order and clock rules

- `navigation` returns the controlling actor's position, available fuel, clock minute, command revision and final arrival minute. An idle fleet has `arrival_min = -1`.
- `preview_route` returns detached legs with endpoints, departure minute, travel rate, arrival minute, distances, observed crossings, cost and reserve. Subtract endpoints for the heading vector. A preview consumes no resources. A negative reserve returns `insufficient_fuel` with the estimate.
- Submit a fresh command ID, current revision and preview minute. The simulation recomputes the course using the trusted chart. On rejection the old course and deadline survive. A successful `set_course` replaces them and clears the docked station. Use `cancel_course` with just `fleet_id` and `expected_min` in the payload to stop. Neither action refunds completed travel.
- At each campaign clock boundary the simulation calculates the position from the leg's start and elapsed minutes. It accounts for fuel before event handlers run. Pausing freezes both. The clock reserves `hyperspace_arrived` and the lowest signed priority at the final deadline. An existing event occupying that slot blocks the order. Only the last leg schedules arrival. The fleet stops in space without docking.

## Provisional tuning and limits

- The single Kestrel travels at 1 LY per campaign hour. Each leg takes at least one minute. Round Euclidean distance up to a millionth of a LY, then round time up to a minute. Coordinates use signed integer thousandths of a LY (`Vector2i`, ±1,000,000 LY per axis). Accept 1–32 endpoints and reject zero-length legs.
- Pass up to 256 distinct known storm cells as integer LY grid coordinates. A cell includes its lower edges and excludes its upper edges. Clip the segment to each cell, counting a shared edge once and a corner touch as zero. The chart is fixed at confirmation. The planner has no access to hidden hazards. An empty chart gives a baseline estimate without establishing that space is safe.
- Use the existing Kestrel rate of 3 fuel per LY. Double it only over observed storm distance. Whole units come out of the tank as they accrue. Carry the remainder in millionths of a fuel unit across orders and [saves](../src/persistence/README.md#schema-and-migration-log). Bill the rounded position that a cancellation would retain. Use `navigation().fuel_micro` for the effective balance.
- Speed, storm multiplier, grid resolution and input limits are review assumptions. Changes to the calculation require reviewing the `base:navigation@1` save contract. See [fleet logistics](fleet-logistics.md) for upkeep, reserve warnings and the resupply hook. After arrival, use [local orders](local-navigation.md) to approach and dock. See [map controls and observations](command-map.md). Automated detours, generated hazards and mixed fleets remain separate work.
