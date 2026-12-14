# Starter scenario · M02.01

[Source JSON](../content/base/starter.json) · [Loader](../src/sim/starter_scenario.gd) · [Validation](../src/core/galaxy.gd) · [Tests](../tests/sim/test_starter_scenario.gd)

The [Content Bible §14](design/Veyrspan_Game_Content_Bible_V1.0.md#section-14)
sets the names, starting roles and ownership. The [plan §04](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-04)
scopes this task to a deterministic headless start. The fixture is test data.
Coordinates, body types, station IDs, market flags, tank capacity and raider
budget below are provisional implementation choices.

## Inspect the opening

Run the [core suite](../README.md#headless-checks) without an editor import.
For a trusted simulation test, use the loader directly.

```gdscript
var result := StarterScenario.load_fixture()
if not result.error_code.is_empty():
    push_error("%s at %s" % [result.error_code, result.path])
    return
var world: WorldState = result.world
print(world.galaxy().player)
print(result.neighbour)
```

To install the fixture in the application, trusted code can call
`App.session.start_fixture("test_campaign")`. This replaces the active world
only on success. The [New voyage](command-map.md) action uses `hearth_voyage`. Full galaxy data and the neighbouring
market diagnostic are for tests and simulation, outside the observer UI.

## Geography and opening

| System | Coordinates in LY | Sovereign | Station or feature |
| --- | ---: | --- | --- |
| vs_01 Hearth | (0, 0) | Free Systems Alliance | hearth_port · safe starter market |
| vs_02 Rivet | (−6, −3) | Terran Directorate | rivet_port |
| vs_03 Meridian | (9, −2) | Meridian Consortium | meridian_port |
| vs_04 Ember | (14, 3) | Meridian Consortium | ember_port |
| vs_05 Bastion Gate | (−10, 4) | Terran Directorate | bastion_port |
| vs_06 Pale Orchard | (3, 4) | Free Systems Alliance | orchard_port · safe food market |
| vs_07 Drift | (−3, 10) | Unclaimed | Freighter wreck |
| vs_08 Cinder | (7, 13) | Unclaimed | Pirate activity |
| vs_09 Quiet Reach | (−12, −10) | Unclaimed | Silent relay |
| vs_10 Far Lantern | (15, −9) | Unclaimed | Resource deposit |

The independent mercenary starts at Hearth on 1 January 2180 with one
Kestrel (`base:frigate_patrol`), 8,000 CR, 40 crew, 60 fuel and 25 supplies.
The player owns no holding or territory. The test tank holds 60 fuel and
[the Kestrel's cargo capacity](design/Veyrspan_Game_Content_Bible_V1.0.md#section-05)
is 40. A non-sovereign hostile organisation at Cinder starts with 5,000 CR,
30 fuel and 12 supplies. No economy or AI runs.

Hearth and Pale Orchard are 5 LY apart. At the proposed 3 fuel per LY,
a direct hazard-free leg needs 15 of the 60 starting fuel. The loader checks
a distinct safe system within 8 LY using squared Euclidean distance and
available fuel. It spends nothing and creates no lanes. Market flags and
roles describe fixture intent. The [default Kestrel fit](ship-catalogue.md) resolves at setup and on reload. Funded contracts remain scheduled for M07.

## Data contract

- The only file path is `res://content/base/starter.json`. Read at most
  1 MiB. The scenario uses ID `base:starter` and source schema 1. Its grouped
  records have a separate format from the [catalogue](content-schema.md).
- Instance IDs are unique ASCII identifiers. Definitions use stable
  namespaced IDs. Names are English fixture labels. Arrays sort by ID so
  source order never determines identity. Coordinates are whole LY bounded
  to ±1,000,000 for this fixture. Opening quantities are nonnegative whole units.
- Each system is a territory. Bodies reference systems. Stations orbit a
  body and use a holding for ownership and control. The loader consumes
  the initial owner and sovereign fields when building those records.
  Ship membership remains authoritative on the ship.
- Validate IDs, positions, capacities, relationships and the safe opening
  before sealing a candidate. Errors include a code and a path or record ID.
  No partial candidate is returned. [Save schema 2](../src/persistence/README.md#schema-and-migration-log)
  stores the actual components. Restoring a save never reruns startup grants.
