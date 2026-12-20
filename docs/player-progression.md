# Player progression · M06.01

[Implementation plan §07](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) · [Design differences](design/README.md#differences-requiring-review) · [Definitions](../content/base/progression.json) · [Regression tests](../tests/core/test_player_progression.gd)

## Try the Cinder encounter

Run this from the repository root with the [pinned Godot editor](../README.md#run-locally).

```sh
godot --headless --path . --script res://tests/progression_example.gd --quit-after 15
```

The [example](../tests/progression_example.gd) registers a test patrol, uses the campaign command path and round-trips the campaign in memory. It leaves player slots untouched. The ordinary starter voyage has an unresolved signal at Cinder and no registered patrol.

| Step | Total XP | Level | Available points |
| --- | ---: | ---: | ---: |
| First signal | 100 | 2 | 1 |
| Commit the battle | 300 | 3 | 2 |
| Retry the battle and attempt Trade administration early | 300 | 3 | 2 |
| Learn Market literacy | 300 | 3 | 1 |
| Save and reload | 300 | 3 | 1 |
| Learn Trade administration | 300 | 3 | 0 |

Expect `duplicate_result` and `missing_prerequisite` for the two rejected commands. The final line reads `PASS: Cinder progression and save round trip`.

## Outcomes and levels

The following balance values are proposals for review. A player begins at level 1 with zero XP and zero points. Advancing costs `100 × current level` XP. Each level awards one point and carries excess XP forward. Cumulative thresholds for levels 2, 3 and 4 are 100, 300 and 600 XP.

| Source | When the player earns XP | Unique key | XP |
| --- | --- | --- | ---: |
| Frontier | Survey a previously uncharted generated star | Frontier system ID | 50 |
| Signal | Detect the local hostile emission for the first time | Signal system ID | 100 |
| Battle | Commit a result with at least one participating player-controlled ship outside reserve | Result ID | 200 |

Keys are scoped by outcome type within the voyage. A battle counts once regardless of fleet size or victory. Ship experience remains separate. Previews, repeated sightings, rejected results and practice sessions pay no player XP. Campaign trade, contracts, technology and political achievements need their own completed outcomes before they can grant XP.

## Backgrounds and skills

The independent mercenary still starts with the Kestrel, 8,000 CR and no territory. Fleet tactics represents the proposed Warfare familiarity and costs no opening point. Seven further backgrounds from the Content Bible are recorded for future review. Only the mercenary is playable.

The plan requests all six branches. The Content Bible proposes Warfare and Commerce for the prototype. This implementation models two nodes in each branch and defers which to display to the character interface review. All purchases cost one point. Each specialist requires the entry in its row.

| Branch | Entry | Specialist |
| --- | --- | --- |
| Warfare | Fleet tactics | Precision fire |
| Leadership | Command organisation | Battle groups |
| Engineering | Damage control | Restoration |
| Commerce | Market literacy | Trade administration |
| Exploration | Survey protocols | Salvage assessment |
| Statecraft | Negotiation | Intelligence networks |

[CampaignSession](../src/app/campaign_session.gd) exposes `player_progression()` for the active player. Pass a skill definition ID and the view's revision to `learn_skill(skill_id, revision)`. The world checks identity, revision, command uniqueness and a safe campaign boundary before spending. A successful purchase advances the revision and emits `skill_learned`. Ship ownership has no level requirement.

The view reports a provisional 200 basis points per learned entry and 300 per specialist, capped at 500 (5%) per branch. These values have no effect on combat, prices or other systems yet. Skill spending is available through campaign commands and the example. Character UI is scheduled for M06.04.

## Save compatibility

The [save codec](../src/persistence/README.md#schema-and-migration-log) reconstructs awards from observations and committed battles. Existing voyages can receive credit for evidence already recorded. The first purchased skill switches the next save to version 15. Keep an earlier slot for rollback because older builds reject this version. Changes to the award rules will require a versioned migration to preserve earned progress.
