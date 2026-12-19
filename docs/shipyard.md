# Haven shipyard

[Plan M04.02](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-06) · [Ship ownership](design/Veyrspan_Master_Game_Design_V1.0.md#section-06) · [Technical design §07](design/Veyrspan_Technical_Design_V1.0.md#section-07) · [Fleet workspace](design/Veyrspan_UI_UX_Specification_V1.0.md#section-07)

Choose **Shipyard** on the main menu. Haven is a standalone exercise with two local fleets and a dealer. Your navigation save, current voyage and starting balance stay separate. Each visit opens a fresh yard. Use **Load** to continue a saved exercise.

## First transaction

1. Select **Lumen** in yard stock. Choose **Buy for Aurora**. The confirmation shows 100,000 CR falling to 65,000 CR. Cancel to leave everything unchanged or confirm to fill Aurora's third berth.
2. Choose **Save**. This writes to the dedicated `yard_practice` slot.
3. With Lumen still selected, choose **Move to Meridian**. The transfer changes the fleet and keeps your balance at 65,000 CR.
4. Choose **Sell to yard**. Lumen returns to stock and your balance returns to 100,000 CR. Choose **Load** to restore the purchased ship in Aurora and the 65,000 CR balance.
5. Select **Sentinel**. The government owns it and you have operational control. Sale and transfer are unavailable. Press **Esc** or choose **Main menu** to leave.

Click a row or use Up and Down to select ships. Tab and Enter navigate and activate buttons. A disabled action explains its restriction. Trade shows the catalogue crew requirement. Open [Crew & officers](crew.md) to inspect the actual complement and assign personnel. Open [Fleet command](fleet-command.md) or press **G** to manage groups, apply templates and check endurance. Open [Repairs](ship-repairs.md) or press **R** to book hull work or specialist restoration. Open [Salvage](salvage.md) or press **S** to claim a surveyed wreck. Press **F** for [Refit / duel](yard-gate.md) to exchange a weapon or send a personal flagship into delegated combat.

## Exercise assumptions

The [scenario](../src/sim/shipyard_scenario.gd) supplies seven roster ships and two disabled hulls awaiting salvage in fresh exercises. The player starts with Wren and Solace plus the government assignment. The dealer has four ships for sale. All are at one station. No ship is generated when money changes hands.

| Rule | Exercise value |
| --- | --- |
| Personal account | 100,000 CR |
| Dealer account | 50,000 CR |
| Aurora and Meridian | Three berths each, including assigned assets |
| Dealer capacity | Seven berths |
| Purchase and sale | Same [prototype hull reference price](ship-catalogue.md#default-budgets), no fees |
| Transfer | Free between the two personal fleets |

These numbers allow both successful and rejected trades. Atlas exceeds the initial player budget. Solace costs more than the dealer initially holds. Buying Lumen gives the dealer enough funds to buy Solace. The ordinary starter voyage keeps 8,000 CR. It has no ship trading yet. Market pricing and multi-ship travel are outside this exercise.

## Transaction boundary

The [screen](../src/ui/shipyard/shipyard.gd) reads a frozen roster and offers from a dedicated campaign session. The customer receives its balance and eligibility reasons. Dealer cash and the private journal stay inside the simulation.

`buy_ship`, `sell_ship` and `transfer_ship` use the existing [command envelope](../src/core/command.gd). Payload fields are exactly `station_id`, `ship_id`, `from_id` and `to_id`. The session supplies the trusted actor. The [yard](../src/core/shipyard.gd) verifies the route, actual membership, legal title, control, encounter locks, condition, available berth and payer funds. The command carries no price or balance. Rejections consume no revision or command ID.

[WorldState](../src/core/world_state.gd) settles both accounts, moves the existing ship between fleet indexes and updates title in one synchronous commit. The ship ID, installed equipment, prior condition and battle history persist. The combined balance remains 150,000 CR. The station owner and territorial sovereign stay distinct.

[Schemas 9–14](../src/persistence/README.md#schema-and-migration-log) record the yard journal. Its replay reconstructs legal ownership at each battle before validating later sales. [Domain tests](../tests/core/test_shipyard.gd) exercise that integration and malformed saves. [Viewport tests](../tests/ui/test_shipyard.gd) cover selection, confirmation, save, load and voyage isolation. Run [the headless checks](../README.md#headless-checks) to repeat both suites.
