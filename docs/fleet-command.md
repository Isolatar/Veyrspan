# Fleet command at Haven

[Plan M04.04](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-06) · [Fleet design](design/Veyrspan_Master_Game_Design_V1.0.md#section-05) · [Command model](design/Veyrspan_Technical_Design_V1.0.md#section-07) · [Fleet workspace](design/Veyrspan_UI_UX_Specification_V1.0.md#section-07)

Choose **Shipyard → Fleet command** or press **G** at Haven. Each visit starts a fresh practice session. **Save** and **Load** use the yard slot. The voyage and fleet drill remain separate.

## Try a command plan

1. In Aurora, check the opening load of 7 against capacity 7. Sentinel and Wren use eight fuel per light-year and three supplies a day. The exercise stocks give 15 LY of clear-space range and ten days of supplies.
2. Choose **Select visible**, then **Assign here** beside **Line**. Review the preview and confirm. The first active group costs one point. At 8/7, the planning interval grows from six to seven simulation ticks. Neither resource forecast changes.
3. Choose **Edit** on Line, rename it and choose **Engage**. Review and confirm. **Store** the plan in Alpha. Use the class filter to select the frigate, then move it to Wing. Both groups now cost two points in total. **Apply** Alpha to preview and restore the original plan.
4. Press **C**. Appoint Mara as Wren's captain. Return with **G**. Aurora now has capacity 11 and plans every six ticks again. The [crew guide](crew.md) covers the flagship, captain and commander posts.
5. **Save**. In **Trade**, transfer Wren to Meridian. Its old group membership and Aurora's flagship bonus disappear. The Alpha layout no longer matches. **Load** to restore the ships, template and officers together.

## Command and endurance

The design specifies a weighted load, additive capacity and capped overload penalty. The [Haven values](../src/sim/shipyard_scenario.gd) are provisional.

| Quantity | Rule |
| --- | --- |
| Hull load | Each live frigate costs 3, destroyer 4, cruiser 7, and freighter, tanker or salvage ship 2. |
| Group load | Add 1 for each group containing a live ship. Ungrouped ships pay their hull weight only. |
| Capacity | Base 5 plus the existing live flagship bonus of 2, flagship captain skill and commander skill. Without a flagship only the base remains. |
| Overload | Divide the excess above capacity by capacity, using at least 1 as the denominator. |
| Coordination | Multiply overload by 6, round up and add up to 3 ticks to the normal 6-tick planning interval. |
| Endurance | Divide fleet fuel by summed fuel per LY and supplies by summed daily use. Empty fleets show dashes. Aurora starts with 120 fuel and 30 supplies, Meridian with 80 and 20. |

Fuel and supply figures are independent planning estimates from current fleet stores and [catalogue rates](ship-catalogue.md). Transfers change which hulls draw from those stores. [Routine hull repairs](ship-repairs.md) consume the selected fleet’s supplies. The yard has no travel or resupply orders. Storms can shorten actual range. Crew availability, berth limits and the tactical deployment cap remain separate.

The [tactical order book](../src/battle/ORDERS.md) takes each group's default stance and planning interval from the reserved encounter. New orders, contact changes and safety releases still trigger immediate replanning. The delay affects routine tactical updates only. Delegated resolution has no movement planner. The yard has no battle launch button. [Simulation tests](../tests/core/test_fleet_command.gd) exercise that handoff and settlement.

## Groups, permissions and templates

- Each fleet has two editable groups and two template slots. A ship may be ungrouped or belong to one group. Names are display labels. Renaming preserves identity. Changing a filter clears the previous selection. **Select visible** includes all matching rows, including those below the scroll area.
- Operational control permits organising government-assigned Sentinel. Title and sale rights remain unchanged. A foreign, duplicate, departed, locked or disabled member blocks the entire assignment. The [simulation](../src/core/fleet_command.gd) prepares a detached candidate and validates the request again on confirmation.
- A template records group names, stances and positions by hull definition and slot-to-equipment definition mapping. Matching uses stable ship ID order within a hull type. The fleet must have the same live hulls by type and matching fits. A mismatch blocks the whole template. Templates change grouping and doctrine only. Equipment, officer posts, flagship, cash and ownership remain intact.
- A transfer, sale or committed disablement removes the ship from its group. Saved templates remain available if compatibility returns. [Schemas 11 and 12](../src/persistence/README.md#schema-and-migration-log) restore the sequence of orders and results.
- The playable exercise retains three berths per fleet. A separate [100-row UI fixture](../tests/ui/test_fleet_panel.gd) verifies filtering and batch selection. The simulation suite checks a 100-ship assignment and template round trip. These checks establish neither tactical frame rates nor production-scale UI performance.
