# Ship repairs at Haven

[Plan M04.05](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-06) · [Ship design](design/Veyrspan_Master_Game_Design_V1.0.md#section-06) · [Technical design §07](design/Veyrspan_Technical_Design_V1.0.md#section-07) · [Fleet workspace](design/Veyrspan_UI_UX_Specification_V1.0.md#section-07)

Open **Shipyard → Repairs**, or press **R** at Haven. Click a ship or use Up and Down. The bar shows current hull in teal, repairable damage in dark blue and capacity lost to structural faults in gold. Every new exercise starts with a damaged tanker named Solace. Loading a previous exercise preserves its existing condition.

## Try both services

1. Select **Solace**. Its 900 HP base hull has a 720 HP limit from structural fatigue. It currently has 540 HP.
2. Choose **Repair hull**. Check the cost and duration before booking. Cancelling the preview leaves the bay free. Booking consumes two Meridian supplies. Choose **Wait and collect** to advance 60 minutes. Solace reaches 720 HP and still has structural fatigue.
3. Choose **Restore** on the fault. Book 360 minutes of specialist work for 12,000 CR and four yard components. **Save** while work is pending. Collect the ship. The hull limit returns to 900 HP and current hull stays at 720 HP.
4. **Load** to return to the paid booking. Collect again from this saved state and check that the balance is 88,000 CR. A final routine repair costs another two supplies and 60 minutes. Solace ends at 900 HP after 480 minutes. **Fleet command → Meridian** shows 16 supplies remaining.

The [yard](shipyard.md) has its own practice save. Saving can replace an older exercise. See the [save compatibility guide](../src/persistence/README.md#schema-and-migration-log) before switching builds. The voyage and fleet drill remain separate.

## Provisional exercise rules

The [scenario](../src/sim/shipyard_scenario.gd) supplies the balance values, intake damage and specialist recipes. Each live hull has a base value from its catalogue definition. Multiply the base by each remaining fraction after a fault, round down once and keep at least one HP of capacity. Eligible disabled vessels require [recovery](salvage.md) before repairs.

| Work | Effect on collection | Cost at booking | Time |
| --- | --- | --- | --- |
| Routine hull repair | Increase current hull to its effective maximum | One fleet supply per 100 missing HP, rounded up | 30 minutes per supply |
| Renew frames | Remove structural fatigue, a 20% reduction | 12,000 CR and four components | 360 minutes |
| Replace braces | Remove fractured bracing, a 10% reduction | 6,000 CR and two components | 180 minutes |

- A surviving ship that loses at least 40% of its starting hull in one committed battle receives the first missing fault in the table. Each type can occur once. Two faults leave 72% capacity. A fault records its source, severity and restoration recipe. The [Haven duel](yard-gate.md) lets you inspect these effects on your flagship.
- A single bay serves the exercise. Work requires an eligible personal ship at Haven, operational control and no encounter lock. Government assignments and disabled ships are excluded. A booked ship cannot be sold, transferred or deployed until collection. Its fleet must wait before entering an encounter.
- The bay starts with six specialist components. Routine supplies come from the ship's fleet and affect its endurance estimate. The dealer receives the specialist fee. Salvaged ship components replenish the bay. Booked work cannot be cancelled.
- **Wait and collect** advances only the remaining campaign minutes. The bay stays reserved until collection. Waiting cannot bypass a paused clock, an open encounter, pending time advancement or a scheduled event within the requested wait.
- Repairs leave ship identity, title, fit, crew, XP, ammunition and armour intact. [Service history](../src/core/ship_repairs.gd) records each completed job. [Save replay](../src/persistence/README.md#schema-and-migration-log) applies the work between the original battle results. See the [simulation](../tests/core/test_ship_repairs.gd) and [viewport](../tests/ui/test_repair_panel.gd) checks.
