# Application and session lifetime

[Technical design §01](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-01) · [Session tests](../../tests/app/test_session.gd) · [Scene tests](../../tests/run.gd)

[App](app.gd) is the sole autoload. Godot creates it beside the current scene
and keeps it for the life of the process. Its [CampaignSession](campaign_session.gd)
is a plain GDScript object. The title starts empty. **New voyage** explicitly starts
the fixture and pauses it. Only the [command map](../../docs/command-map.md)
requests elapsed minutes during play. Returning to the menu retains the session.

## Trusted calls

- Start empty. A trusted setup service calls `activate(id, candidate)` after
  completing world setup. A successful call returns an empty string and
  transfers ownership. Do not retain a mutable world reference in a view.
- [Commit a battle](../battle/RESULTS.md) through the session to queue a one-time,
  controller-scoped after-action report. Notifications never enter saved history.
- Use `submit(actor_id, request)` from a trusted caller. Obtain actor identity
  independently from the request. The world validates and commits commands.
- [Preview or replace a course](../../docs/hyperspace.md) using a trusted
  actor and known storm cells. `navigation(actor_id, fleet_id)` returns
  the current position, arrival and fuel. `advance_time(minutes)` advances
  the campaign explicitly and returns scheduled events and backlog status.
- Query [local position and docking access](../../docs/local-navigation.md)
  with `local_status` and `station_access`. Submit movement and docking orders
  through `submit`. Only the simulation may call `set_docking_hostility`.
- A trusted service can call [`resupply(actor_id, request, stock)`](../../docs/fleet-logistics.md#exercise-a-rescue-transfer)
  with an authorised, mutable inventory. Keep source access and storage in
  the service. Only the fleet balance and command history belong to the session.
- `save_slot(slot)` uses the active identity. `load_slot(slot, expected_id)`
  checks a fresh [repository result](../persistence/README.md) against the
  selected campaign. Inspect `error_code` before using the returned metadata.
  A successful load keeps the world inside the session.
- A backup may belong to an earlier campaign in a reused slot.
  `unexpected_campaign` reports its identity and source while preserving the
  active campaign. Explicitly select that identity to recover it. A failed
  load or a swap during event dispatch leaves the current world in place.
- `campaign_hash()` is for trusted diagnostics. Use `player_map()` for an immutable player view,
  `player_preview(points)` to forecast and `player_order` to commit. The
  session supplies the actor, fleet and same storm bulletin for both calls. Keep world records, command authority and
  storage decisions out of the menu.

Trusted tests can call `start_fixture(id)` to activate the
[starter scenario](../../docs/starter-scenario.md) or
`start_generated(id, preset_id, campaign_seed)` for a [seeded world](../../docs/galaxy-generation.md). A failed start keeps the
previous campaign. There is no automatic start, save or resume.
