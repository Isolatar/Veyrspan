# World state

[WorldState](world_state.gd) holds identity and relationships for one campaign.
It is a plain GDScript `RefCounted` with no dependency on a scene, input, clock
or autoload. The menu does not start a campaign.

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
  has a world-local ID, tick zero until M01.04, the fleet ID followed by
  sorted ship IDs in `entity_ids`, and the command and actor IDs in `payload`.
  Events are detached outputs. Do not apply them back to the world.
- Rejections return `accepted = false`, a machine-readable `error_code`, the
  unchanged revision and no events. Only accepted IDs are reserved. Reuse
  across actors or payloads returns `duplicate_command` even if the original
  revision is stale. On `stale_revision`, obtain a fresh preview before retrying.

See [envelope validation](command.gd) and [command tests](../../tests/core/test_commands.gd).

## Boundaries for subsequent tasks

These are internal domain operations on trusted data. Keep the registry away
from views and AI. Submit commands through the trusted simulation boundary.
Observer-specific projections will limit what each viewer can see. When
M01.06 adds saves, preserve the allocator counter, revision, committed command IDs and
persistent entity IDs. Then rebuild the reverse index from validated ship records. The current record
layout and enum ordinals are internal implementation details.

[Design contract](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-02) · [Tests](../../tests/core/test_world_state.gd)
