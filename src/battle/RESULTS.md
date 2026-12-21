# Battle results and delegation

[Plan M03.06](../../docs/design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-05) · [Technical design §06](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-06) · [UI specification §06](../../docs/design/Veyrspan_UI_UX_Specification_V1.0.md#section-06) · [Tests](../../tests/battle/test_battle_results.gd)

## Review the report

Import the project using the [pinned Godot version](../../README.md#run-locally). Run this from the source checkout in a graphical session.

```sh
godot --path . --script res://tests/ui/review_after_action.gd
```

The [review script](../../tests/ui/review_after_action.gd) creates an isolated starter voyage with a registered test patrol. It travels to Cinder, saves and reloads in memory at minute 889, then delegates the encounter. At minute 890 the Kestrel has 90 hull, zero armour and one ship XP. The patrol never appears in the player report. Use Enter, Escape or **Return to map** to dismiss the report. The campaign stays paused. The review uses no disk slot unless the reviewer subsequently chooses Save.

Normal voyages still stop at the observed signal. A sensor observation alone does not create an enemy fleet. Test fixtures and the review launcher are excluded from exports.

## Trusted resolution path

1. Reserve participants and activate the [deployment](README.md). Pass the exact immutable snapshot returned by `world.encounter(id)` to the resolver. A fresh copy or a matching encounter ID from another campaign cannot settle the reservation.
2. For tactical control, [advance the driver](FLOW.md) until the outcome is final, then request `sim.result()`. An unfinished driver returns null. For delegation call `Auto.resolve(encounter, catalogue, fits, policies)`. An invalid setup returns null. Both use the same [result type](battle_result.gd).
3. A trusted caller submits `session.commit_battle(result, command_id, expected_revision)`. A simulation without UI may call the same method on `WorldState`. Check `error_code` before consuming the receipt. Only successful receipts contain the result ID and ordered campaign events.
4. The session pauses for a player report. The map handles `report_ready` or takes a queued report on opening. `take_report()` consumes the notification. Restoring a campaign rebuilds state without reissuing reports. The report contains only the controlled fleet's ship rows, outcome and totals.

The campaign checks the reservation, participants, controller and legal owner, command ID, revision, outcome consistency, cap and remaining time range. The ledger records the commitment before locks are released. Resolution, commitment and closure are synchronous. No command can intervene between them. A retry using the same or a new command ID returns `duplicate_result`, including after reload.

## Persistence and conservation

Each [schema 8](../persistence/README.md#schema-and-migration-log) entry has one stable result ID per encounter, ship IDs, operating fleets, controllers, legal owners, side, deployment status, starting and final hull, armour and slot ammo, XP delta and any wreck ID. It also records the system, resolution mode, winning side, elapsed ticks and campaign minutes. The latest condition and cumulative XP derive from committed entries. In Haven, [completed hull work](../../docs/ship-repairs.md) updates the starting hull for subsequent encounters while preserving the original result.

Subsequent reservations exclude disabled ships. Other participants must start from the recorded hull, armour and ammo. Reserves that never entered must retain all three and receive no XP. A disabled hull retains its original identity, fleet and owner. Its unique wreck ID can support a [separate salvage claim at Haven](../../docs/salvage.md) for an eligible personal ship. Settlement alone grants no cargo or new title. A disabled Kestrel cannot move until [rescue](../../docs/defeat-recovery.md). Its character and map remain available.

## Provisional rules for review

- One ship XP per deployed hull, including retreat or disablement. Haven tracks crew losses, faults and repairs separately. See [player progression](../../docs/player-progression.md) and the [Cinder boarding drill](../../docs/boarding.md). Only the drill enables surrender and post-battle seizure. The test stat does not award character levels.
- Round tactical time up to whole campaign minutes, bounded to 1–60. Advance even when the map was paused. Process due events in scheduler order and preserve later work. If another active encounter keeps time frozen, defer the sum until the last one commits. Reject overflow before mutating state.
- The [delegated model](auto_resolver.gd) samples one exchange per second for up to 60 phases. It uses a private generator seeded from the encounter, stable ship ordering, simultaneous losses, shared side caps and the existing test damage profiles. Each phase samples readiness and recovery once. It approximates range and forward shielding without simulating movement. Default fleet preferences are 80 m and retreat at 20% of starting hull. Remaining opponents withdraw at the limit for a draw.
- The [design index](../../docs/design/README.md#differences-requiring-review) records the distinction between estimates and actual participant data. Only the trusted resolver sees the locked roster. No new pre-battle intelligence is exposed. Controlled one-sided and mutual-loss fixtures compare tactical and delegated ship outcomes. Broader calibration remains open.
