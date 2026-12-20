# Character and First flight · M06.04

[Implementation plan §07](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) · [Opening tasks](design/Veyrspan_UI_UX_Specification_V1.0.md#section-03) · [Character requirements](design/Veyrspan_UI_UX_Specification_V1.0.md#section-09) · [Input tests](../tests/ui/test_character.gd)

## Take a first flight

Choose **New voyage**. The Kestrel starts docked at Hearth. Press **F1** or choose **First flight**. Use **Tab** to move focus and **Enter** to select. The voyage clock stops while the guide or character screen is open.

1. Choose **Inspect skills**. Check the captain's background, starting skill and points. Select any entry or specialist to see its prerequisite and projected bonus.
2. Choose **Start trade run**. Review the purchase of ten electronics at Hearth. The 410 CR total includes the tariff. Confirm it or cancel to check the quote again.
3. Choose **Fly to Pale Orchard**. The safe route takes five hours and uses 15 fuel.
4. Review the sale at Pale Orchard. Selling all ten units brings in 2,468 CR.
5. Refill the 15 fuel for 210 CR. The practice wallet now holds 9,848 CR. Choose **Finish**, then **Back to map** or **Restart guide**.

**Skip guide** or **Esc** exits practice. Close any open confirmation first. The highlighted action advances only after the [trade route](trade-route.md) accepts the order. The exercise uses its own ship, markets and wallet. It leaves the voyage's XP, standing, cargo, credits, clock and route preview intact. The completion marker lasts until you leave the map. **F1** opens the guide again.

## Earn and spend a point

From Hearth, choose **F1 → Preview Cinder on map**. This replaces the draft only. **Set course** commits real voyage travel. At Cinder open **System**, select a position about 6,000 km to the right of the Kestrel and choose **Move here**. First detection of the signal grants 100 XP.

Press **C**. At level 2, select **Market literacy**, choose **Learn** and confirm the permanent one-point purchase. **Esc** cancels the confirmation. **Trade administration** now requires another point. Learn and rescue actions affect the voyage. Use **F5** on the map to save the standard voyage.

The [progression rules](player-progression.md) supply the available points and both skills in each of six branches. Percentages preview proposed effects. Combat, prices and other systems do not yet apply them.

## Standing and recovery

**C → Standing** shows [faction scores](player-reputation.md) recorded for the voyage. Unaffected factions start neutral. The starter signal has no patrol. To inspect a defeat, run this from the repository root after [import](../README.md#run-locally).

```sh
godot --path . --script res://tests/ui/review_after_action.gd -- --defeat
```

Close the report. Choose **Review rescue** and check the destination, hull, lost stores, aid, payment and debt. Choose **Request rescue** and confirm once to [recover the Kestrel](defeat-recovery.md). Omit `-- --defeat` for a victory with two available points. Both scenarios use an isolated test patrol. Avoid saving the demonstration over a player quicksave.

## Review scope

- The [map](command-map.md) owns the active overlay. The character view reads player projections and sends revision-checked commands. The guide reuses exchange confirmations. It adds no save fields, rewards, dependencies or new gameplay rules.
- The opening uses Standard recovery. Other presets and Ironman are available through the session API. The guide directs players to **Fleet drill** and **Shipyard → Salvage** for separate practice. The [M07.01 offer example](contracts.md) runs separately from the voyage.
- Codex drew the badge and branch symbols for Veyrspan in [GDScript](../src/ui/character/insignia.gd). These original project graphics use no external assets and require no third-party attribution. The screen reuses the project's Kestrel and star field.
