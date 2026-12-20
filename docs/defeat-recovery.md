# Defeat recovery · M06.03

[Master design §03](design/Veyrspan_Master_Game_Design_V1.0.md#section-03) · [Plan §07](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) · [Recovery rules](../src/core/defeat_recovery.gd) · [Tests](../tests/core/test_defeat_recovery.gd)

## Reproduce a total loss

Use the [pinned Godot editor](../README.md#run-locally) from the repository root.

```sh
godot --headless --path . --script res://tests/recovery_example.gd --quit-after 15
```

The [example](../tests/recovery_example.gd) adds a test patrol at Cinder. The ordinary voyage only has a signal there. Each run loses the sole Kestrel, recovers at Hearth, reloads in memory and flies 5 LY to Pale Orchard. No player slots are touched. Expect `PASS: all three captains reached Pale Orchard after defeat`.

| Preset | Rescue fee | Hull restored | Stores retained | Cash after | Debt after | Supplies after |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Forgiving | 0 CR | 100% | 100% | 8,000 CR | 0 CR | 25 |
| Standard (default) | 2,000 CR | 60% | 50% | 6,000 CR | 0 CR | 12 |
| Hardcore | 10,000 CR | 30% | 25% | 0 CR | 2,000 CR | 6 |

All values are **provisional**. The example starts with 8,000 CR and a test hull of 10 HP. The three repairs restore 10, 6 and 3 HP respectively. The captain survives in every mode, including Ironman.

## What recovery changes

A committed result disabling the player's current voyage ship creates a pending rescue. Winning while losing that ship still qualifies. A surviving or retreating ship needs no rescue. A defeated player keeps their identity, fleet, title, skills, XP and reputation. Movement remains blocked until recovery. The original battle and its losses stay in history.

- The same hull returns with a percentage of its pre-battle HP rounded down, minimum one HP. Its current wreck claim clears. Armour and ammunition stay at their post-battle values.
- Apply the stores percentage to whole fuel and supplies, rounding down. Emergency aid then guarantees at least 30 fuel and three supplies. Fractional travel and upkeep costs carry forward.
- The player pays up to the available cash. Any shortfall adds to rescue debt. Debt never blocks rescue. No interest or repayment mechanism is specified yet.
- Tow to the first accessible safe market in station ID order. If all safe markets are hostile, the team restores the ship in place. The prototype treats the tow and emergency stores as external aid with no simulated journey time.
- The voyage currently supports one ship and aggregate crew. Named officers and trade goods exist only in separate exercises. Officer casualty rules, commodity losses and multi-ship succession need review when those systems join the voyage. Haven's training duels keep their own damage and salvage rules.

## Campaign commands

Pass a preset and optional Ironman flag when starting a [session](../src/app/campaign_session.gd). Setup controls remain API-only. [Character → Standing](character.md#standing-and-recovery) shows the active preset and lets you review and accept a pending rescue.

```gdscript
session.start_fixture("pilot_01", "standard", false)
# After a committed loss, display the offer before confirming.
var offer := session.player_recovery()
if offer.get("pending", false):
    var receipt := session.rescue_flagship(offer.result_id, offer.revision, offer.minute)
```

Generated starts take the same two options after the galaxy preset and seed. The world calculates charges itself and checks the actor, result, revision, clock and open encounters. A failed request spends nothing. A successful one emits `flagship_recovered` once. Older default saves with a disabled ship can use the same command.

## Optional Ironman policy

Ironman is independent of difficulty and off by default. The [design index](design/README.md#differences-requiring-review) records why the policy is implemented now. Supply a unique campaign ID and use `SaveRepository.ironman_slot(campaign_id)` to resume or save. The repository derives a single slot from that identity. The session checkpoints after a player battle and after rescue. Other actions require an explicit save to the same slot.

Alternate slots, overwriting a checkpoint with an ordinary save, starting over an existing checkpoint and rolling back recorded orders are rejected. A verified backup remains available for corruption recovery. An accepted action with nonempty `checkpoint_error` has already committed in memory. Resolve the storage problem and retry saving to the bound slot. Do not repeat the action. This local policy does not prevent external file manipulation.

[Save version 16](../src/persistence/README.md#schema-and-migration-log) preserves the policy and completed claims. Back up earlier slots before opting in or confirming rescue. Older builds reject version 16.
