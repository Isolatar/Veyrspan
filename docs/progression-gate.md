# M06 · Progression and recovery verification

Can a captain lose the only ship, spend a point while waiting for rescue, reload the game and keep flying? The [M06 gate](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) checks this sequence under Forgiving, Standard and Hardcore. Each run compares a voyage interrupted by three saves with an uninterrupted continuation of the same defeat.

## Reproduce

From the repository root with [Godot 4.7.2](../README.md#run-locally), run either command.

```sh
godot --headless --path . --script res://tests/progression_gate.gd --quit-after 30
godot --headless --path . --script res://tests/progression_gate.gd --quit-after 30 -- --json
```

The [runner](../tests/progression_gate.gd) prints each checkpoint and ends with `PASS: M06 progression gate (75 checks)`. With `--json` it emits one JSON object after the engine banner on success. Each run includes the checkpoint values and hashes, the settlement at Hearth and both arrival hashes. Require exit code zero, the requested output and no engine errors.

The [fixture](../tests/core/test_progression_gate.gd) uses nine random, temporary slots under `user://saves`. It requires write access and removes each test save after loading it. It never selects a player slot. Both the core suite and the full [smoke check](../README.md#headless-checks) execute the same fixture.

## What survives a reload

The [Cinder test patrol](../tests/battle/test_battle_results.gd) disables the Kestrel. The first signal grants 100 XP and the committed battle adds 200 XP. Both continuations start at level 3 with two awards. Only Raiders standing changes. A loss grants no victory prestige.

| Checkpoint | Skill choices | Points left | Rescue | Standard schema | Forgiving and Hardcore schema |
| --- | --- | ---: | --- | ---: | ---: |
| Pending | No purchase yet | 2 | Pending | 8 | 16 |
| Partial | Market literacy | 1 | Pending | 15 | 16 |
| Complete | Market literacy and Trade administration | 0 | Settled once | 16 | 16 |

Each checkpoint loads the primary file into a fresh campaign session. Its campaign hash, XP, skills, standing and recovery terms must match the saved state. Loading must leave the after-action report queue empty. The [save codec](../src/persistence/README.md#schema-and-migration-log) records a non-default recovery policy in version 16 from the outset. Standard can reconstruct a pending rescue from the battle history until a claim is settled.

The fixture tries to repeat the battle, buy the specialist first, travel while disabled, accept an outdated rescue quote and repeat settled commands. Rejections must leave the campaign unchanged. In particular, learning Market literacy changes the revision, so the captain must use the current rescue quote.

## Expected settlement at Hearth

| Preset | Paid (CR) | Cash (CR) | Debt (CR) | Hull out of 10 | Fuel | Supplies |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Forgiving | 0 | 8,000 | 0 | 10 | 30 | 25 |
| Standard | 2,000 | 6,000 | 0 | 6 | 30 | 12 |
| Hardcore | 8,000 | 0 | 2,000 | 3 | 30 | 6 |

Fuel and supplies are whole store counts immediately after rescue. The [recovery rules](defeat-recovery.md) retain fractional travel and upkeep costs. Both continuations fly five light years to Pale Orchard, arriving at minute 1,190. The complete campaign hashes must match for each pair.

## Review scope

These are regression expectations for the current provisional balance. The ordinary voyage has a signal at Cinder. The patrol is exclusive to test scenarios. For a visual review use the [Character walkthrough](character.md#standing-and-recovery). The [separate Ironman tests](../tests/core/test_defeat_recovery.gd) cover automatic checkpoints and rollback protection. This gate uses manual saves and introduces no changes to gameplay, persistence or assets. M07 requires acceptance of M06.
