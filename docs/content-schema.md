# Content catalogue · schema 1

The registry validates trusted JSON content without creating a world. It supports
cargo fixtures, the [ship catalogue](ship-catalogue.md), [commodity markets](commodity-markets.md), [daily recipes](daily-economy.md), [player progression](player-progression.md) and [contract templates](contracts.md).

[Valid sample](../tests/fixtures/content/valid.json) · [Invalid sample](../tests/fixtures/content/invalid.json) · [Registry](../src/content/content_registry.gd) · [Tests](../tests/content/test_content_registry.gd)

## Validate a file

Run from the repository root using the [pinned Godot editor](../README.md#run-locally).
No editor import is needed for this command.

```sh
godot --headless --path . --script res://tests/validate_content.gd -- res://tests/fixtures/content/valid.json
```

The sample reports three definitions and exits 0. Replace `valid.json` with
`invalid.json` to check the failure path. Exit 1 means a read, parse or
validation failure. Exit 2 means the CLI needs exactly one file argument.

Each diagnostic includes the source, a zero-based field path, a stable code
and a message. For example, the first cargo line in the invalid sample has a
negative quantity.

```text
res://tests/fixtures/content/invalid.json $[0].items[0].quantity [invalid_quantity] Expected whole units between 0 and 9007199254740991.
```

## File and record rules

One file contains one complete, nonempty JSON array of definitions.
`load_file` reads UTF-8 JSON up to 1 MiB directly under `res://content/base`
or `res://tests/fixtures/content`. Use a simple ASCII identifier as the
filename followed by `.json`. Tests read the fixture files directly, so
their directory is excluded from Godot asset import.

All common fields are required. Unknown fields are errors.

| Field | Contract |
| --- | --- |
| `schema` | Numeric version 1 |
| `id` | Unique across all kinds in the catalogue. Use `namespace:local_id`. Each part begins with a lowercase ASCII letter followed by lowercase letters, digits or underscores. Reserve `base:` for first-party content and use `fixture:` for examples. |
| `kind` | `commodity`, `cargo_manifest`, `production_recipe`, `contract_template`, `background`, `skill`, `progression_rules`, `hull`, `weapon` or `system` |
| `name_key`, `description_key` | Localisation keys with at least two dot-separated parts using the same character rules as ID parts. Translation availability is outside this check. |
| `stage` | `fixture` for cargo fixtures, `prototype` for ships, priced commodities, recipes, progression and contracts |
| `status` | `placeholder` for cargo fixtures, `provisional` for ships, priced commodities, recipes, progression and contracts |

A fixture commodity has only the common fields. A prototype commodity
also requires a trimmed, nonempty `display_name`, a whole `base_price_cr`
between 10 and 1,000,000 and `half_spread_bps` between 1 and 2,500.
These bounds keep whole-credit sale proceeds positive even at the minimum
price and maximum 5,000 basis point tariff. The tariff belongs to the market.

A prototype `production_recipe` has a `source` of `deposit`, `renewable` or
`process`. It requires a namespaced `output_id`, `output_units`, `workers`,
`cost_cr` and an `inputs` object. Each quantity, worker count and cost
is a whole number from 1 through 1,000,000. Processing needs at least
one input keyed by a namespaced commodity ID distinct from the output.
Extraction and renewable sources require empty inputs. The [recipe
catalogue](../content/base/production.json) is separate from commodity
definitions. Site setup checks every configured recipe against the local
market's commodity IDs before publishing the opening stock.

A cargo manifest additionally requires
a nonempty `items` array. Each line contains exactly two fields.

| Field | Contract |
| --- | --- |
| `commodity_id` | An existing commodity in this catalogue. Each commodity may appear once per manifest. Forward references work. |
| `quantity` | Finite whole base units from 0 through 2⁵³ − 1. Godot parses JSON numbers as doubles. Validation checks the parsed value before converting to an integer. |

## Runtime contract

Create a separate `ContentRegistry` for each catalogue. Call `load_file(path)`
or `load_json(text, source)`. Both return an array of diagnostics. The loader
indexes IDs before resolving references. Only an empty diagnostics array
replaces the live catalogue. A failed load leaves the old catalogue intact,
and old records cannot satisfy references in a new load.

`ids()` returns sorted IDs. `definition(id)` returns a detached copy including
nested items, or an empty dictionary for an unknown ID. Campaign records
should refer to stable content IDs and hold their own mutable quantities.

This is a trusted fixture loader using Godot's JSON parser. It does not
check raw JSON for duplicate object keys, resolve mod dependencies, execute
scripts or load assets. Add domain-specific schemas, asset and prerequisite
checks when the corresponding content is approved.

[Technical Design §13](design/Veyrspan_Technical_Design_V1.0.md#section-13) · [Content Bible §15](design/Veyrspan_Game_Content_Bible_V1.0.md#section-15) · [Implementation Plan §03](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-03)

## Player progression

The [prototype catalogue](../content/base/progression.json) has 21 records. Each has a `display_name` and the common schema fields.

- `background` declares a `hull_id`, boolean `playable`, descriptive `advantage` and `starting_skill` (empty or an entry skill). Voyage setup resolves every hull against the ship catalogue and checks the active background against the starting hull.
- `skill` declares a `branch`, `cost` (1–100 points), `bonus_bps` (1–1,000) and `requires` (empty or an entry skill in that branch). Links resolve after parsing so definition order is irrelevant. Voyage setup requires an entry for each of the [six branches](player-progression.md#backgrounds-and-skills).
- `progression_rules` at `base:progression` sets `level_step_xp` (1–100,000), `points_per_level` (1–100), `branch_cap_bps` (1–1,000) and an `awards` object with exactly `frontier`, `signal` and `battle` (1–100,000 XP each). All numeric fields require whole values.

## Contract templates

Each [contract template](../content/base/contracts.json) declares a `display_name`, an `objective` matching its supported template ID, an integer `fee_cr` from 1 to 1,000,000 and a `duration_min` from 1 to 525,600. The [contract book](contracts.md) requires all five prototype templates before accepting a sponsor budget. One delivery fee applies per requested unit. Every other offer reserves one fee. Runtime targets, quantities, deadlines and financial records belong to the simulation.
