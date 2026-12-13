# World state

[WorldState](world_state.gd) holds identity and relationships for one campaign.
It is a plain GDScript `RefCounted` with no dependency on a scene, input, clock
or autoload. The menu does not start a campaign.

## Domain contract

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

## Boundaries for subsequent tasks

These are internal domain operations on trusted data. Keep the registry away
from views and AI. M01.03 will validate command authority and revisions.
Observer-specific projections will limit what each viewer can see. When
M01.06 adds saves, preserve the allocator counter and persistent IDs and
rebuild the reverse index from validated ship records. The current record
layout and enum ordinals are internal implementation details.

[Design contract](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-02) · [Tests](../../tests/core/test_world_state.gd)
