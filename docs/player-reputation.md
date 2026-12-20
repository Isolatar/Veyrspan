# Player reputation · M06.02

[Implementation plan §07](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) · [Scoring rules](../src/core/player_reputation.gd) · [Regression tests](../tests/core/test_player_reputation.gd)

## Reproduce the outcomes

Run the [example](../tests/reputation_example.gd) from the repository root with the [pinned Godot editor](../README.md#run-locally).

```sh
godot --headless --path . --script res://tests/reputation_example.gd --quit-after 15
```

The script runs three independent sessions in memory. The voyage and yard are saved and reloaded without touching a player slot. Expect `PASS: Cinder, Pale Orchard and Haven reputation`.

| Session | Committed action | Result |
| --- | --- | --- |
| Cinder test voyage | Defeat the registered patrol | Raiders record −3 relations, +1 notoriety and +1 prestige. The three other factions stay neutral. |
| Trade route | Deliver ten electronics to Pale Orchard | The Free Systems Alliance, which operates the station, records +1 trade trust. |
| Haven shipyard | Buy Lumen and assign Mara Venn to Wren | The exchange records +1 trade trust and Mara gains +1 personal trust. The government and other officers are unaffected. |

The ordinary voyage has an unresolved signal at Cinder. The example adds a patrol to test battle settlement. The two practice sessions never award standing in the voyage.

## Proposed rules for review

The master design distinguishes faction relations, military reliability, trade trust, notoriety, prestige and individual loyalty. The following numbers and triggers are provisional. Each score starts at zero and stays between −100 and +100. There is no global score or automatic change for other factions.

- **Voyage battles** use operational control at settlement. When a player ship participates, each deployed organisation on the same side records +1 relations and +2 military reliability. Each opposing organisation records −3 relations and +1 notoriety. A player victory adds +1 prestige with each participant. A draw or defeat adds none. Only one change applies per controller per result. Reserves, a sensor contact, legal title alone and territorial sovereignty confer no credit.
- **Ship trading** earns +1 trade trust with the dealer for the first paid transfer of each distinct ship. Private fleet transfers are free. Repeated resale of one hull adds nothing.
- **Trade practice** earns +1 trade trust with the station operator the first time a sale improves an opening shortage of a particular commodity at that market. Opening stock less reservations must be below target and stock after sale must exceed opening stock. Buying and selling back local stock, splitting a sale and refreshing quotes cannot multiply credit.
- **Officer relationships** track personal trust separately from the officer's existing loyalty. The first appointment adds one. Finishing a battle with the assigned ship still operational adds one, while a disabled ship costs two. A commander receives a single change for the fleet, losing two if any deployed ship was disabled and gaining one otherwise. Posts are read before a disabled ship releases its captain. Reserve and unassigned officers receive no service change. The yard duel has no diplomatic consequences.

## Access and saves

`CampaignSession.player_reputation()` returns a read-only snapshot for the active player. The trade exercise exposes `TradeRoute.player_reputation(actor)` on its own session. The snapshot contains the revision, `factions` keyed by organisation ID and `personal_trust` keyed by officer ID. An absent entry means neutral. Only affected parties appear. Unauthorised requests return an empty dictionary. Players cannot submit score changes.

Voyage and yard saves already contain the required evidence. The loader replays validated actions in their original order, including staff changes between battles. No new save field or schema version is needed. The current rules therefore apply to older evidence too. Future balance changes that need to preserve previously earned values will require versioned rules. Trade practice resets on exit.

[Character → Standing](character.md#standing-and-recovery) shows the voyage scores. The scores have no effect yet on prices, docking, diplomacy, officer loyalty or access to ships. Contracts and faction membership remain separate tasks.
