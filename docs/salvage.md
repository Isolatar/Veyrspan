# Salvage and ship recovery at Haven

[Plan M04.06](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-06) · [Ship design](design/Veyrspan_Master_Game_Design_V1.0.md#section-06) · [Technical design §07](design/Veyrspan_Technical_Design_V1.0.md#section-07) · [Salvage UI](design/Veyrspan_UI_UX_Specification_V1.0.md#section-08)

Open **Shipyard → Salvage** or press **S**. A fresh exercise offers two surveyed wrecks. Select a fleet and use the arrows or Up and Down to inspect each ship. Each confirmation consumes one entire wreck. Cancelling changes nothing.

## Try both outcomes

1. Start with Aurora and Moth. **Auto · value** selects a reactor and shield for 24 cargo units. Toggle any lot to change the selection. Adding the drive exceeds capacity and blocks confirmation.
2. Choose **Auto · components**. Review and confirm dismantling. The fleet spends two supplies to unload three ship components and a reactor at Haven. The hull and other lots are lost. The components raise the [specialist bay](ship-repairs.md) stock from six to nine. Estimated value does not pay out credits.
3. Optionally **Save** to the dedicated `yard_practice` slot. This can overwrite an older exercise. Back it up before testing. Earlier builds cannot read schema 13.
4. Choose **Tow to Aurora** on Relay. Confirm 9,000 CR and five supplies. Aurora now has 23 supplies and the account has 91,000 CR. Press **R** to inspect Relay at 160 HP with a 640 HP limit. Press **C** to recruit a crew.
5. If you saved after dismantling, **Load** and return to Salvage. Only Relay should be available. Aurora should have 28 supplies and the account should hold 100,000 CR.

## Provisional exercise rules

These [scenario values](../src/sim/shipyard_scenario.gd) are for review. They do not settle campaign prices, salvage rights or final balance.

- The Exchange releases Moth and Relay for recovery until campaign minutes 720 and 1,440 respectively. Waiting for repairs advances the clock. Time spent reading the screen does not.
- A single haul can carry up to 24 cargo units, limited by the selected fleet's live cargo capacity less its supplies. Equipment occupies whole lots. The value priority sorts by credits per cargo unit with stable slot ordering for ties. The component priority takes a component pack first when it fits. Both skip oversized lots. Players can edit either draft.
- Dismantling retires the ship and clears its fit. Haven stores equipment by definition ID. Only ship components have a use in this exercise. The [weapon exchange](yard-gate.md) uses separate stock.
- Towing keeps the original ship ID and equipment. It requires an available berth unless the ship already occupies one in the selected fleet. The fee goes to the Exchange. The ship returns at 20% of base HP with structural fatigue. Existing faults, armour, ammunition and ship XP persist. The tow supplies no crew or extra cargo.
- A committed yard battle adds a claim only for a disabled ship under both personal ownership and control. The window lasts 1,440 minutes from settlement. A disabled ship remains on its original roster until dismantled or transferred. Expiry ends the claim and leaves an unrecovered casualty disabled. A new loss after recovery has a distinct wreck ID.
- A [delegated duel](yard-gate.md) can disable a personal flagship. [Simulation tests](../tests/core/test_salvage.gd) cover that integration. The voyage and standalone drill remain separate. The [expedition exercise](expedition.md) covers surveying and competing salvagers in a separate world.

## Validation and replay

The [panel](../src/ui/shipyard/salvage_panel.gd) reads a customer view and drafts a selection. `salvage_parts` accepts `wreck_id`, `fleet_id` and an array of slot IDs in `items`. `recover_hull` accepts only the two IDs. [Salvage](../src/core/salvage.gd) recomputes availability, locks, ownership, cargo, berths and costs at commit. [WorldState](../src/core/world_state.gd) applies the same ownership and fleet updates as trade. The [save codec](../src/persistence/README.md#schema-and-migration-log) rebuilds claims in order before adopting a save. [Viewport checks](../tests/ui/test_salvage_panel.gd) cover input, cancellation and reload.
