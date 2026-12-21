# Flying the Kestrel

[Implementation plan §04](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-04) · [Interface specification §04](design/Veyrspan_UI_UX_Specification_V1.0.md#section-04) · [Sensor tests](../tests/sim/test_observations.gd) · [Input tests](../tests/ui/test_command_map.gd)

Press **K** or choose **Contracts** to [practise a delivery or escort](contract-execution.md). The board holds the voyage clock. **Esc** cancels an abandonment confirmation or returns to the map.

Press **E** or choose **Explore** to [survey three contacts and compare recovery choices](expedition.md). The expedition uses its own clock, ships and cargo. **Esc** cancels an order confirmation or returns to your route.

Press **B** or choose **Boarding** to [practise a post-battle seizure at Cinder](boarding.md). Check the legal owner before committing any teams. **Esc** cancels a confirmation or returns to the map.

## First trip

1. Choose **New voyage** or press **Enter** on first launch. You start paused at Hearth Port with 60 fuel. The amber line to Pale Orchard is a free preview. Its 5 LY take five campaign hours and cost 15 fuel.
2. Select Rivet to see the striped storm and its effect on the forecast. Shift-click to append another leg. **Clear** discards the preview. Click Pale Orchard again for the direct flight.
3. Choose **Set course** to depart. Press **Space** before arrival, then **F5**. Note the clock, remaining fuel and destination. Choose **Cancel order** to stop in open space. Fuel already spent stays spent.
4. Press **F9** and confirm. Check the paused flight against your notes. Press **4** to resume at 8×. Arrival pauses time at 05:00 with 45 fuel left.
5. Open **System**, select **Approach station** and wait for the stop at 05:07. Select **Dock**. The outliner should show Orchard Port and the action should change to **Undock**.

## Controls

| Input | Effect |
| --- | --- |
| Click a star, a station or open space | Preview a destination. Only an explicit order starts or replaces travel. |
| Shift-click on Galaxy | Append a waypoint, up to 32 legs. A preview does not pause an active course. |
| C / F1 | [Character / First flight](character.md). Both hold the clock. Esc cancels a confirmation or returns to the map. |
| G / L | Galaxy / System. System requires a stopped fleet at a star or an active local order. |
| Wheel / middle drag | Zoom about the pointer / pan the current map. |
| F, Find or click Kestrel | Centre the map on the fleet. |
| Space / 1–4 | Toggle pause / resume at 1×, 2×, 4× or 8×. At 1× each second advances six minutes, or one during local travel. |
| Esc | Clear draft points, otherwise return to the title. **Menu** returns directly. Time stands still there. |
| F5 / F9 | Save to the navigation slot / confirm loading it. **Load voyage** also opens that slot. |

**Resume** keeps the current session in memory. Starting over or exiting can lose unsaved travel. There is no autosave. **Save** replaces the single quicksave at `user://saves/slot_navigation.json` and retains one verified backup. A backup recovery displays a warning. Preserve damaged files before retrying. See [save recovery](../src/persistence/README.md). Routes, time, pause and reports persist. Camera, draft and playback speed reset on opening the map.

## Reading the maps

The teal galaxy ring shows clear-space range. The striped cell on the Rivet route comes from a provisional public bulletin. The planner uses it for both [preview and travel](hyperspace.md). The starting ten stars are charted. In generated test worlds, sensors record uncharted frontier stars within 8 LY on integer travel minutes. Once discovered they stay on the map. The menu starts only the [ten-system scenario](starter-scenario.md).

To check contact visibility, start a separate voyage to Cinder. On arrival open **System**. Select empty space roughly 6,000 km directly right of the fleet on the horizontal grid line and choose **Move here**. A signal becomes visible within the 1,600 km sensor ring. The fleet stops on first entry into the [encounter region](local-navigation.md#encounter-checks). Move back toward the entry point at (0, 0) km. The last observation ages as time passes. It reveals no ship identity, strength or inventory.

The outliner covers the single starter fleet. Local stars, orbits and planet positions are illustrative. Fleet, station and signal coordinates use the simulation. Initial signal confidence of 80%, its 60-minute half-life, sensor ranges, storm placement and playback rates are review assumptions. Only a fixed unresolved signal exists. Mobile contacts, markets, rescue controls and battles are outside this build. Save before exhausting your range.
