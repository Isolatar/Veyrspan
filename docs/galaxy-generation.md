# Seeded galaxies · M02.02

[Implementation plan §04](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-04) · [Master design §02](design/Veyrspan_Master_Game_Design_V1.0.md#section-02) · [Technical design §04](design/Veyrspan_Technical_Design_V1.0.md#section-04) · [Tests](../tests/sim/test_galaxy_generation.gd)

## Create a test world

Use the pinned [Godot build](../README.md#run-locally). Trusted code can call
`App.session.start_generated("campaign_1", "base:systems_150", 42)`.
The result has an empty `error_code` on success. A failed request leaves the
current world intact. The title screen still starts empty. To inspect a
candidate without activating it, use the [generator](../src/sim/galaxy_generator.gd)
in a headless test.

```gdscript
var result := GalaxyGenerator.generate("base:systems_150", 42)
if not result.error_code.is_empty():
    push_error("%s at %s" % [result.error_code, result.path])
    return
print(result.world.campaign_hash())
print(result.neighbour)
```

The [fixed ten-system scenario](starter-scenario.md) remains the default
fixture. The [profiles](../src/core/galaxy_layout.gd) below exercise the five
proposed sizes internally. They have no shipping or performance guarantee.
Choose a listed ID and a signed 64-bit integer seed. Strings, floats and
unknown IDs return `invalid_seed` or `unsupported_preset`.

## Placement and starting conditions

1. Read the validated starter template. Preserve the named systems, their
   roles, the three authored faction identities, their initial holdings and
   the non-sovereign hostile actor. Each world starts from detached data.
2. Consume two draws from the world's generation stream. SHA-256 of the
   resulting hexadecimal key and a label seeds separate one-use generators
   for positions, stars, bodies and settlements. These generators finish
   before activation. The five persistent campaign streams retain their
   actual states. No global random calls or wall time influence a world.
3. Place Hearth within five LY of each axis at the centre, then reserve a
   safe fuel market at Ember within 8 LY of Hearth. Keep Cinder beyond that
   radius. Uniformly sample whole-LY coordinates inside the selected disc.
   Each accepted star excludes all points closer than 4 LY. Placement stops
   after 128 attempts per sampled star. On `placement_exhausted`, inspect the
   returned system ID and try a different seed or a less dense profile.
4. Draw stellar classes A, F, G, K and M, and one to four rocky, terrestrial,
   icy or gas giant bodies per system. Keep the authored primary bodies.
   Each additional system has a one-in-eight chance of an outpost controlled
   by a randomly selected founding faction. The others start unclaimed.
5. Check unique IDs, body and station links, ownership, the Kestrel and
   starting resources. Require a safe neighbouring refinery within the
   initial fuel budget. At the provisional 3 fuel per LY, the direct leg
   needs at most 24 of 60 starting fuel. Seal the world only after validation.

The radii, spacing, body distribution and settlement probability are
provisional test parameters. The opening check assumes a hazard-free
straight line. It neither spends fuel nor creates mandatory lanes.
Generated games support navigation and [frontier observations](command-map.md#reading-the-maps) in tests. The menu opens the starter scenario only.

[Schema 3](../src/persistence/README.md#schema-and-migration-log) preserves
the preset ID, seed, actual stars, bodies, holdings, stores and random states.
Existing saves load from stored geography. Changing a generation algorithm
must not regenerate old worlds.

## Verification and measurements

Run the [core suite](../README.md#headless-checks) to validate seeds 0–99
for every registered preset. An independent sweep ordered by x-coordinate
checks minimum separation. Seed 42 also exercises replay and save restoration
at each size. Repeat the optional timing measurement from the repository root.

```sh
godot --headless --path . --script res://tests/benchmark_generation.gd --quit-after 120
```

| Internal preset | Radius (LY) | Valid starts | Median (ms) | p95 (ms) | Seed 42 save (bytes) |
| --- | ---: | ---: | ---: | ---: | ---: |
| `base:systems_30` | 24 | 100/100 | 1.645 | 1.808 | 20,213 |
| `base:systems_75` | 38 | 100/100 | 3.631 | 4.442 | 45,916 |
| `base:systems_150` | 54 | 100/100 | 6.968 | 7.345 | 91,913 |
| `base:systems_300` | 76 | 100/100 | 13.909 | 14.616 | 182,665 |
| `base:systems_500` | 98 | 100/100 | 23.511 | 25.015 | 302,508 |

Measured on 13 December 2026 with Godot `4.7.2.stable.official.ed1daf0bf`
on Debian 13 x86-64, AMD EPYC 9V45 host, two CPU quota and 8 GiB memory
limit. One run per seed, including template read, placement, validation and
world setup. Save encoding is excluded from the timings and only
its UTF-8 size is reported. No rendering, active fleets in motion, AI or
long-running simulation was measured. Timing varies with the host.
