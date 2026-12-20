# M07.03 · Surveys and salvage

[Plan §08](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08) · [Master design §04](design/Veyrspan_Master_Game_Design_V1.0.md#section-04) and [§06](design/Veyrspan_Master_Game_Design_V1.0.md#section-06) · [Technical design §07](design/Veyrspan_Technical_Design_V1.0.md#section-07) · [Content Bible §10](design/Veyrspan_Game_Content_Bible_V1.0.md#section-10), [§11](design/Veyrspan_Game_Content_Bible_V1.0.md#section-11) and [§14](design/Veyrspan_Game_Content_Bible_V1.0.md#section-14) · [Interface §05](design/Veyrspan_UI_UX_Specification_V1.0.md#section-05) and [§08](design/Veyrspan_UI_UX_Specification_V1.0.md#section-08)

## Try the expedition

Choose **New voyage → Explore** or press **E** on the map. You control Lark at Quiet Reach and Ibis at Drift. Each crew is already in sensor range of its local contacts. They have separate holds and share a practice clock. Choose a signal, review the hazard and confirm the survey. You can switch contacts without spending time.

Use the mouse or **Tab** and **Enter**. **Esc** cancels a pending confirmation or exits to the map. **Restart** asks before clearing both teams. Leaving discards practice progress and returns to the same voyage time, wallet, selection and route preview.

### Three routes to compare

1. **Ancient sites first.** Survey the periodic pulse and recover the Silent relay's partial guidance record. The historical coordinates remain in the report. Survey the faint thermal trace and choose either the Hollow vessel's logs or its relay assembly. Its frame collapses after a single extraction. The rival now takes a turn at Drift. Survey the broken transponder to learn what remains.
2. **Cargo first.** Restart and survey the broken transponder first. Choose electronics and refined metals. They need 18 spaces and only 16 are free. **Auto** suggests electronics and ship components for 14 spaces. Confirm to dismantle the freighter. The rest of the cargo is lost.
3. **Tow first.** Restart, survey the broken transponder and choose **Tow hull**. Confirm to recover the original Wayfarer with 160 of 800 HP and its original equipment. This forfeits the cargo. Check that the same hull cannot be claimed twice.

## Provisional exercise rules

| Action | Minutes | Supplies | Effect |
| --- | ---: | ---: | --- |
| Survey | 20 | 1 | Record a private finding and the observation time. |
| Recover lots | 30 | 2 | Load whole lots once and retire the remaining material. |
| Tow | 45 | 5 | Transfer the released hull and its existing fit to the local fleet. |

Each Kestrel starts with 25 supplies in a 40-unit hold. Loading checks free space before spending the recovery supplies. **Auto** uses the [yard ranking](salvage.md) by value per unit of space. It only drafts a selection. No estimated value becomes money. The freighter, vessel and relay recovery windows close at minutes 180, 240 and 1,440 respectively. Recovery must finish strictly before expiry.

The scripted rival Swift gets one turn after the first confirmed player action ending at or beyond minute 90. Swift must survey, select and load through the same command path, spending its own stores and advancing the shared clock. A player action that reaches the threshold settles first. Only surveyed contacts report depletion. The rival cannot access Quiet Reach or use the player's observations.

## Verification

From the repository root with [Godot 4.7.2](../README.md#run-locally), run the [example](../tests/expedition_example.gd) and the [full checks](../README.md#headless-checks).

```sh
godot --headless --path . --script res://tests/expedition_example.gd --quit-after 15
godot --headless --no-header --path . --script res://tests/expedition_example.gd --quit-after 15 -- --json
bash tools/smoke.sh
```

The diagnostic report includes the winning crew's inventory. The player's panel only receives its own teams and observations.

| Route | End minute | Player's Drift report | Salvor | Cargo | Supplies left | Hull in tow |
| --- | ---: | --- | --- | ---: | ---: | --- |
| Ancient sites first | 170 | Depleted | Swift | 14 | 22 | None |
| Cargo first | 50 | Recovered | Ibis | 14 | 22 | None |
| Tow first | 65 | Recovered | Ibis | 0 | 19 | Original Wayfarer, 160 HP |

## Boundaries and review

- The [scenario](../src/sim/expedition.gd) supplies trusted site and lot definitions, local teams and turn timing. Site placements beyond the starter roles, coordinates, costs, hazards, valuations and timing are provisional. The Exchange holds title to the released freighter until recovery.
- [Field sites](../src/core/field_sites.gd) keep observations per actor and inventory per site. A contact exposes only its ID, local fleet, signal, hazard and survey status until observed. Recovery quotes cannot probe hidden items. [WorldState](../src/core/world_state.gd) rechecks actor, revision, clock, location, capacity and availability before committing. Towing uses the yard's ownership and roster transaction.
- A [contract integration check](../tests/sim/test_expedition.gd) verifies that an assigned survey pays once on the correct observation. The separate Hearth board still covers freight jobs. Expedition practice itself awards no fees or research progress.
- The exercise includes a deterministic state fingerprint and blocks saving this separate world. It leaves the voyage schema and Haven salvage exercise unchanged. A scripted competitor is sufficient for this test. Faction planning, boarding, contested capture and the complete opening loop remain separate tasks.

[Simulation checks](../tests/sim/test_expedition.gd) · [Input checks](../tests/ui/test_expedition_panel.gd) · [Expedition panel](../src/ui/exploration/expedition_panel.gd)
