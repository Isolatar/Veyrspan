# Fleet fuel and supplies

[Plan M02.04](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-04) · [Kestrel rates](design/Veyrspan_Game_Content_Bible_V1.0.md#section-05) · [Technical design](design/Veyrspan_Technical_Design_V1.0.md#section-04) · [Route examples](hyperspace.md) · [Regression tests](../tests/sim/test_fleet_logistics.gd)

The starter Kestrel uses 3 fuel per light-year and 1 supply per campaign day. Its tank holds 60 fuel. General supplies share a 40-unit hold, currently the only cargo in this scenario. The same rules apply to the fixed and seeded starts.

## What the clock charges

- Travel charges the distance reached, including observed storm exposure. A millionth of a fuel unit is the smallest accounting unit. Orders, cancellations, reloads and transfers preserve fractional costs. A fleet that cannot afford its requested course stays on its previous course or remains stopped.
- Upkeep runs while docked, stopped or travelling. One supply covers exactly 1,440 unpaused campaign minutes. The current item leaves inventory when fully used. The clock tracks elapsed minutes on that item across tick boundaries, including time after arrival. At zero stock, consumption stops. Future deliveries are usable in full.
- Fuel limits hyperspace travel. Depleted supplies raise a warning so a fleet with fuel can still reach help. Continuous docked upkeep, the warning thresholds and the effects of shortages are provisional. No penalties for repairs, readiness or combat have been assigned.

## Reading the reserves

Use `session.navigation(actor_id, fleet_id)` for the current values. Before committing a route, compare `session.preview_route(...).projected` to them. A successful preview also gives `supply_cost_min` and the signed `reserve_micro` fuel balance. Malformed routes have no projection. A preview changes neither inventory nor the clock.

| Field | Meaning |
| --- | --- |
| `range_mly` | Whole thousandths of a LY affordable in clear space, rounded down. Check actual storm costs on the selected course. |
| `supply_min` | Minutes of upkeep remaining. A negative projection gives the size of the shortfall. The actual balance stops at zero. |
| `warnings` | `low_fuel` at 6 fuel or less, then `low_supplies` at 2,880 supply minutes or less. |
| `stranded` | In space with less fuel than the minimum clear-space step of 0.001 LY. A docked ship with an empty tank can still receive stock. |
| `out_of_supplies` | No upkeep coverage remains. |

The controller can inspect these values. The simulation recomputes them from the effective balances instead of saving separate warning flags. The [command map](command-map.md) shows the current reserves and forecast.

## Exercise a rescue transfer

This trusted headless example flies exactly 20 LY, then transfers 9 fuel and 2 supplies. The caller owns a finite source inventory and authorises the transfer. Use the same command ID for retries.

```gdscript
var session := CampaignSession.new()
var start := session.start_fixture("rescue_demo")
assert(start.error_code.is_empty())
var course := {
    "id": "outbound", "type": "set_course", "actor_id": "player", "expected_revision": 0,
    "payload": {"fleet_id": "player_fleet", "expected_min": 0,
            "waypoints_mly": [Vector2i(20000, 0)]},
}
var departure := session.submit("player", course)
assert(departure.accepted)
session.advance_time(1200)
var status := session.navigation("player", "player_fleet")
assert(status.stranded and status.fuel_micro == 0 and status.supply_min == 34800)
var stock := {"id": "rescue", "fuel": 12, "supplies": 3}
var receipt := {
    "id": "delivery_1", "type": "resupply", "actor_id": "player",
    "expected_revision": status.revision,
    "payload": {"fleet_id": "player_fleet", "expected_min": status.now_min,
            "source_id": "rescue", "fuel": 9, "supplies": 2},
}
var delivery := session.resupply("player", receipt, stock)
assert(delivery.accepted and stock.fuel == 3 and stock.supplies == 1)
var recovered := session.navigation("player", "player_fleet")
assert(not recovered.stranded and recovered.range_mly == 3000 and recovered.supply_min == 37680)
```

Only a trusted service may pass mutable stock to `resupply`. Resolve the source independently of the order. Never pass a view's inventory or a detached copy of a real source. Ordinary `submit` cannot authorise a delivery. The hook checks controller, fleet, revision, clock, source ID, available stock and capacity. Deliver whole nonnegative quantities with at least one positive item to a stopped fleet. The hook rejects the entire request on failure. Success debits the source, credits the fleet, records the ID and emits one `fleet_resupplied` event.

This hook covers the receiving fleet and a caller-owned inventory. The [save format](../src/persistence/README.md#schema-and-migration-log) persists the fleet and replay guard. The caller owns source persistence. The test source is a fixture. Registered station stock requires [docking and current access](local-navigation.md#orders-and-access). Live rescuer availability, pricing and market storage remain separate work.
