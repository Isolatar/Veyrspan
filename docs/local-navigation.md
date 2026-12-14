# Local movement and docking

[Plan M02.05](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-04) · [Technical design §04](design/Veyrspan_Technical_Design_V1.0.md#section-04) · [UI contract §05](design/Veyrspan_UI_UX_Specification_V1.0.md#section-05) · [Regression tests](../tests/sim/test_local_navigation.gd)

A stopped fleet at a system's galactic coordinates can move locally. An arriving fleet starts at (0, 0) km. The opening Kestrel is already docked at Hearth. Use `session.local_status(actor_id, fleet_id)` for its system, berth, position, target, approach ID and nominal arrival minute. The call returns `outside_system` during hyperspace travel and at empty galactic coordinates.

## Fly to Pale Orchard

This headless example starts with an empty session. It deliberately separates the approach from permission to dock.

```gdscript
var session := CampaignSession.new()
var start := session.start_fixture("local_demo")
assert(start.error_code.is_empty())
var send := func(kind: String, fields: Dictionary) -> Dictionary:
    var state := session.navigation("player", "player_fleet")
    var payload := {"fleet_id": "player_fleet", "expected_min": state.now_min}
    payload.merge(fields)
    return session.submit("player", {
        "id": "order_%d" % state.revision, "actor_id": "player",
        "type": kind, "expected_revision": state.revision, "payload": payload,
    })
var flight: Dictionary = send.call("set_course", {"waypoints_mly": [Vector2i(3000, 4000)]})
assert(flight.accepted)
session.advance_time(300)
var port := {"station_id": "orchard_port"}
var approach: Dictionary = send.call("approach_station", port)
assert(approach.accepted)
session.advance_time(7)
var access := session.station_access("player", "player_fleet", "orchard_port")
assert(access.can_dock and access.services.is_empty())
var berth: Dictionary = send.call("dock", port)
assert(berth.accepted)
var docked := session.station_access("player", "player_fleet", "orchard_port")
assert(docked.services == ["resupply"])
```

## Orders and access

All orders require a controlled fleet, fresh command ID, expected revision and current campaign minute. Rejections leave the old order, position and scheduler intact.

| Order | Additional payload | Effect |
| --- | --- | --- |
| `undock` | None | Leave the berth at its coordinates. Departure remains available if access is revoked. |
| `move_local` | `target_km` as `Vector2i` | Start a straight local leg. Cancel any existing leg first. |
| `approach_station` | `station_id` | Resolve a same-system station, check its controller and travel to its position. |
| `cancel_local` | None | Keep the position reached and remove the outstanding deadline. |
| `dock` | `station_id` | Recheck controller and distance while stopped. Move to the berth and enable services. |

An accepted hyperspace order can launch from a berth or from a stopped local position. Active local travel blocks both hyperspace previews and commits. Changing systems clears the local position.

The trusted simulation sets port policy through `set_docking_hostility(controller_id, hostile)`. This applies to ports under that organisation's operational control, independently of ownership, sovereignty and the opening map's `safe_market` flag. Revocation during a targeted approach stops the fleet and reports `interrupted` with `reason = "hostile_port"`. Free movement does not grant docking rights. The current world has no station removal operation.

A registered station's [resupply stock](fleet-logistics.md#exercise-a-rescue-transfer) must use the station ID. The transfer requires a berth there and rechecks service permission. The existing trusted rescue path accepts separate non-station inventories. The service caller owns stock and its persistence. No market prices, purchases, live diplomacy or player-facing controls are included.

## Encounter checks

The [local planner](../src/core/local_navigation.gd) checks the complete segment against the activity region in the hostile minor organisation's system. It schedules the first entry instead of an arrival when the segment touches or crosses that region. The controller sees the nominal destination and ETA until contact. The fleet stops at the point of entry before other work at that tick. The campaign clock may continue to the requested horizon. Leaving from inside the region does not retrigger contact. Re-entry does.

In the fixed scenario fly to Cinder at (7, 13) LY. From its arrival point, request (6,000, 0) km. At local minutes 2 and 3 the uninterrupted positions would be 2,000 and 3,000 km. Both are outside the 2,400–2,600 km crossing. The segment test emits `local_encounter` at campaign minute 889 and stops the fleet at (2,400, 0) km. A single long advance and one-minute advances yield identical events and world hashes.

## Provisional assumptions

- The arrival region is one position at the existing 0.001 LY resolution. Local coordinates are integer kilometres within ±100,000 km per axis. Ports use stable offsets derived from station IDs until authored coordinates exist.
- A leg travels at up to 1,000 km per campaign minute, rounding duration up to whole minutes. Local time consumes normal supply upkeep. There is no extra hyperspace fuel charge. A ship stranded for hyperspace can still approach a local port.
- Docking is allowed within 100 km inclusive. All non-hostile berths currently support the resupply hook when the caller provides stock.
- Cinder uses one stationary 100 km radius region centred at (2,500, 0) km. Detection ends the movement leg. The [map](command-map.md) shows a sensor report. Moving contacts, fleet reservation and battle creation remain separate work.
- [Schema 6](../src/persistence/README.md#schema-and-migration-log) reconstructs motion from these rules. Review the content version before changing placement, speed or encounter geometry.
