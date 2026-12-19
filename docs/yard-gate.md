# M04 verification at Haven

[Implementation plan §06](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-06) · [Ship design](design/Veyrspan_Master_Game_Design_V1.0.md#section-06) · [Technical design §07](design/Veyrspan_Technical_Design_V1.0.md#section-07) · [Fitting UI](design/Veyrspan_UI_UX_Specification_V1.0.md#section-08)

Use **Shipyard** from the main menu for a fresh practice session. It has its own roster, credits, clock and save slot. Back up `slot_yard_practice.json` and its `.bak` before replacing an older exercise. Earlier builds cannot read [schema 14](../src/persistence/README.md#schema-and-migration-log).

## Walkthrough

| Action | What to check |
| --- | --- |
| Buy Lumen for Aurora in Trade. | 65,000 CR remain. Wren still leads Aurora. |
| Press **F** for **Refit / duel**. Choose S2, Autocannon S and **Review exchange**. | Fitting rises from 16 to 17 of 24 and power rises from 32 to 35 of 75. Cancel once to verify that the point defence stays installed. |
| Review again and install. | 64,000 CR remain. Haven has one Autocannon S and three Point Defence S weapons. |
| Press **C**. Recruit 25 crew and make Lumen the flagship. | The reserve falls from 60 to 35. Lumen replaces Wren. |
| Press **F**, review the duel against Kite and confirm **Fight**. | After 13 seconds of simulated combat Lumen wins with 378 of 650 HP, no armour, 15 crew, 47 rounds in each mount and 1 ship XP. The yard clock advances one minute. |
| Return to the yard. Press **R**, book routine repair for Lumen and collect the job. | Two supplies and 60 minutes repair 142 HP. Structural fatigue keeps the hull at 520 of its original 650 HP. |
| **Save**. Book specialist restoration without saving again. **Load** and return to **F**. | The job disappears. Lumen is still Aurora's flagship with its S2 autocannon, surviving crew, spent ammunition and XP. Confirm 520 HP, 64,000 CR, 28 Aurora supplies and minute 61 in the yard panels. |

## Provisional exercise rules

- The [scenario](../src/sim/shipyard_scenario.gd) gives Haven two copies of each catalogue weapon. The [exchange](../src/core/ship_refits.gd) costs 1,000 CR per swap and takes back the old weapon. It never refills ammunition. Drives, shields, reactors and loose salvage stay outside the exchange. Equipment pricing, mass and production combat tuning remain open.
- The [duel](../src/app/haven_duel.gd) requires a fully crewed personal flagship with a loaded anti-ship weapon and a free service bay. The Exchange fields Kite or, if unavailable, Lumen. A challenger must be armed, in stock and operational. Other ships remain in reserve.
- Delegation resolves one phase per second at 200 m with retreat at 40% of starting hull. The exercise uses catalogue damage, cycle, range and power. It uses direct hits, equal damage multipliers, 20 initial armour, 20 shield points per duel on shielded hulls and 60 initial rounds per mount. Point defence has no ship target. Spent rounds and armour carry forward. There is no strategic ammunition upkeep.
- Both sides keep damage. The [report](../src/ui/battle/after_action.gd) only displays the player's side. [Repairs](ship-repairs.md) and [recovery](salvage.md) follow existing rules. This exercise has no manual piloting. The voyage and standalone drills remain separate.

## Verification

The screen submits station, ship, hardpoint and weapon IDs with the current revision. The yard checks title, control, encounter locks, condition, service, the complete fit, stock and credits before applying a single journal entry. A duel stages reservation, deployment and settlement on a validated copy of the current world. The session adopts the result only on success.

Run the [headless checks](../README.md#headless-checks). The [simulation tests](../tests/core/test_yard_gate.gd) compare outcomes with and without the refit, fight again after reload and check earlier saves. The [input test](../tests/ui/test_yard_gate.gd) uses a temporary slot and compares the full campaign hash before and after loading.
