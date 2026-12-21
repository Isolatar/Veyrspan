# World state

[WorldState](world_state.gd) holds identity and relationships for one campaign.
It is a plain GDScript `RefCounted` with no dependency on a scene, input, wall time
or autoload. The session supplies explicit orders and time advances.

A [starter world](../../docs/starter-scenario.md) also contains galaxy
components. Body IDs share the instance namespace and resolve within the
galaxy. The application and views never receive the underlying component
tables. `galaxy()` returns a detached copy for trusted domain inspection.

The [field exercise](../../docs/expedition.md) attaches [field sites](field_sites.gd) during setup. Read `field_view(actor)` for private observations and use `preview_field` before submitting through the world command boundary. Only trusted tests inspect other actors. The exercise is excluded from campaign saves.

The [boarding drill](../../docs/boarding.md) derives eligible targets from a committed battle. `boarding_view(actor)` and `preview_boarding` expose the estimate. Only a successful `board_ship` contest transfers title. The drill uses a separate replay checkpoint.

## Trusted setup

- Each world owns a registry shared by all entity kinds. Treat IDs as opaque
  strings scoped to that world. Creation with an empty ID allocates the next
  available ID deterministically. Trusted fixtures may supply unique ASCII
  identifiers. Content keys such as `base:directorate` belong to definitions.
- Create referenced records first. A failed `create_*` returns `""` without
  registering a record or advancing the counter. `entity(id)` returns a detached
  read-only record or an empty dictionary for a missing ID.
- Characters and organisations may own or control a fleet or holding.
  A ship retains its legal owner when assigned. Only a territory records its
  sovereign, an organisation ID or `""` for unclaimed territory. Resolve
  a holding's sovereign via its territory so changing government cannot
  rewrite the holding's ownership or control.
- A ship's `fleet_id` is the sole membership record. An empty ID means
  unassigned. `assign_ship` validates both endpoints before updating the ship
  and reverse index. A second assignment to any fleet returns
  `ERR_ALREADY_IN_USE`. Invalid endpoints return `ERR_INVALID_PARAMETER`.
  `fleet_members` returns a detached list sorted by ID, empty for an unknown
  or empty fleet. This order carries no gameplay priority.

Call `finish_setup()` once the starting records are valid. This permanently
closes construction. Direct creation then returns `""`, and direct assignment
and sovereignty changes return `ERR_LOCKED`. Calling it again cannot reset
the revision or replay history.

## Commands

Pass the acting identity from trusted simulation code, independently of the
request. Do not trust an actor ID supplied by a view. This example uses
existing IDs in a world that has finished setup.

```gdscript
var result := world.submit(captain_id, {
    "id": "order-17",
    "actor_id": captain_id,
    "type": "assign_ships",
    "payload": {"fleet_id": fleet_id, "ship_ids": [first_ship_id, second_ship_id]},
    "expected_revision": preview_revision,
})
```

- Capture the revision with `world.revision()` when preparing a preview.
  Revision zero describes the initial state. The request must have exactly
  the fields shown. IDs are nonempty strings without surrounding whitespace.
  The expected revision must be a nonnegative integer.
- The first command exercises existing relationships. For this fixture the
  actor must control the target fleet and legally own every ship. An actor
  may control a fleet owned by someone else. Membership never transfers
  ownership. Delegated rights over other owners' ships remain unspecified.
- Supply at least one distinct, unassigned ship. Validation checks every
  reference and permission before the first write. The commit runs on the
  simulation thread with no callbacks or yields.
- A successful batch returns `accepted = true`, an empty `error_code`, the
  incremented `revision` and one event in `events`. The `ships_assigned` event
  has a world-local ID, the current campaign minute as its tick, the fleet ID followed by
  sorted ship IDs in `entity_ids`, and the command and actor IDs in `payload`.
  Events are detached outputs. Do not apply them back to the world.
- Rejections return `accepted = false`, a machine-readable `error_code`, the
  unchanged revision and no events. Only accepted IDs are reserved. Reuse
  across actors or payloads returns `duplicate_command` even if the original
  revision is stale. On `stale_revision`, obtain a fresh preview before retrying.

See [envelope validation](command.gd) and [command tests](../../tests/core/test_commands.gd).

The [hyperspace planner](hyperspace.gd) computes free-coordinate routes.
`set_course` and `cancel_course` require both revision and minute guards.
Only the controller may preview or change the course. See the
[units, example and provisional assumptions](../../docs/hyperspace.md).

[Fleet logistics](fleet_logistics.gd) charges upkeep at clock boundaries
and calculates effective reserves. Navigation and route previews expose
[range, supply coverage, warnings and stranding](../../docs/fleet-logistics.md).
The resupply hook requires a separate trusted inventory and a stopped fleet.

[Local navigation](local_navigation.gd) handles movement in kilometres, first
contact along a segment and port access. The world reserves either one local
deadline or one hyperspace deadline. See the [order contract](../../docs/local-navigation.md).

[Encounter reservations](../battle/README.md) lock entire fleets and their ships.
The detector submits a complete set of sides at a simulation boundary.
Only trusted simulation code may inspect participant snapshots. Keep those
records out of observer projections and accept no phase changes from a view.

## Campaign time and scheduled work

`WorldState.new(seed)` starts at minute zero on 1 January 2180, 00:00,
the proposed epoch in [TDD §03](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-03).
The seed defaults to zero. `now_min()` is an integer. `calendar()` derives
Gregorian fields without reading system time or the local time zone.
Advancing the clock alone does not increment the command revision.

- `schedule_event(tick, priority, event_type)` queues a named deadline at
  an absolute campaign minute. Earlier ticks run first. At the same tick,
  lower priority numbers run first, then earlier insertion sequence.
  Past deadlines and blank event types return `ERR_INVALID_PARAMETER`.
  Navigation reserves `hyperspace_arrived`, `local_arrived`, `local_encounter`
  and the minimum signed priority
  at its arrival tick. Movement and fuel update before dispatch.
- `advance_time(minutes, budget, dispatch)` returns `error`, the ordered
  read-only event records in `events`, and a `backlog` flag. The default limit
  is 256 events per call. Use `advance_time(0)` with the same handler to
  drain pending work without requesting more minutes. Additional minutes
  extend the previous target even if some earlier work remains.
- The optional trusted handler accepts one event dictionary. It runs
  synchronously at that event's tick and must not yield. Enqueue follow-ups
  instead of advancing recursively. Nested advancement returns `ERR_BUSY`.
  Without a handler, due records are returned and removed from the queue.
- `set_paused(true)` freezes dispatch and the clock, retaining any backlog.
  Time requested during pause is discarded. Resume with `set_paused(false)`.
  No scene or frame rate determines how many minutes pass.

## Reproducible simulation

`draw_random(name)` draws a 32-bit unsigned value from `generation`, `economy`,
`ai`, `battles` or `events`. An unknown name returns −1 without consuming
a draw. Each Godot generator is seeded from the first eight bytes of the
SHA-256 digest of the decimal campaign seed, a colon and the stream name,
interpreted as a signed little-endian integer.

Compare `campaign_hash()` at completed transaction boundaries on the pinned
engine. It hashes compact, sorted-key JSON of canonical records, allocator,
setup status, revision, committed IDs, clock, pending work, sequence and
random state. Seed and generator states use decimal strings. Derived indexes,
display dates and callbacks are excluded. This is a regression check only.
[Replay tests](../../tests/core/test_campaign_time.gd) exercise the same
inputs with different time steps.

## Boundaries for subsequent tasks

These are internal domain operations on trusted data. Keep the registry away
from views and AI. Submit commands through the trusted simulation boundary.
`chart(actor_id)` exposes only the player's read-only navigation, assets,
local information and [observations](sensor_log.gd). The clock drives sensor
updates independently of display refresh. See the [map guide](../../docs/command-map.md).
[Persistence](../persistence/README.md) takes a detached snapshot after
setup, outside event dispatch and with no open encounters. Loading constructs a fresh world, rebuilds
fleet membership from validated ships and restores the allocator, committed
IDs, revision, clock, queue and random streams before closing setup.
Keep enum ordinals and internal record layouts out of the save contract.

[Design contract](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-02) · [Tests](../../tests/core/test_world_state.gd)
