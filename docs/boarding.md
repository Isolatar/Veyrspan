# M07.04 · Boarding at Cinder

[Plan §08](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08) · [Master design §06](design/Veyrspan_Master_Game_Design_V1.0.md#section-06) · [Technical design §06](design/Veyrspan_Technical_Design_V1.0.md#section-06) and [§07](design/Veyrspan_Technical_Design_V1.0.md#section-07) · [Content Bible §05](design/Veyrspan_Game_Content_Bible_V1.0.md#section-05) · [Interface §08](design/Veyrspan_UI_UX_Specification_V1.0.md#section-08)

## Play the drill

Choose **New voyage → Boarding** or press **B** on the map. The drill opens after Watch, a Bastion destroyer, wins a delegated engagement at Cinder. Choose a target and a party, review the risks and confirm. Use the mouse or **Tab** and **Enter**. **Esc** dismisses a confirmation or returns to the original voyage. The map clock stays on hold and entering the drill again starts a fresh battle.

1. **Try a small party.** Pick four boarders for Keel. Confirm the order. The defenders repel the party. The raiders keep the disabled freighter. Eight boarders and two supplies remain. No second attempt on Keel is possible.
2. **Restart and split the teams.** Take Keel with eight boarders. Choose **Inspect Wisp** and send the last four. The scout surrendered during the battle but the Meridian Consortium still holds title. Review the standing cost before seizing it.
3. **Try a full commitment.** Restart, send all twelve to one ship and inspect the other. Boarding is unavailable with no teams left.

## Rules for review

The [exercise](../src/sim/boarding_exercise.gd) uses the [ship catalogue](../content/base/ships.json) and the same [delegated loadout conversion](../src/battle/delegated_loadout.gd) as the Haven duel. These thresholds, party costs and consequences are provisional.

| Target | Condition after combat | Legal owner before boarding | Effect of a successful seizure |
| --- | --- | --- | --- |
| Keel, Wayfarer freighter | Disabled at 0 of 800 HP | Raiders | Raider relations −2 and notoriety +1 |
| Wisp, Lantern scout | Surrendered at 310 of 650 HP | Meridian Consortium | Consortium relations −8 and notoriety +3 |

- Only Wisp has a surrender threshold. Delegation tests for zero hull first, then surrender at or below 55% of starting hull, then retreat. A surrender leaves the hull intact at its remaining HP and creates no wreck. Other exercises retain their existing policies.
- A [committed result](../src/battle/RESULTS.md) must have a surviving boarding ship on the winning side. Retreats, reserves, friendly ships and ships already owned by the boarding actor are excluded. The player sees eligible targets, their observed condition, operator, legal owner, risk and costs.
- Watch has 12 trained boarders and three supplies for this drill. Each team commits four people and one supply for the rest of the exercise, even on failure. This represents personnel tied up on duty. It does not assign casualties.
- Nominal resistance is the target's crew complement divided by four for disablement or eight for surrender, rounded up. Fewer boarders than this estimate means high risk, equality means moderate risk and more means low risk. An accepted attempt draws once from the battles stream and adjusts resistance by −1, 0 or +1. Matching or exceeding the result succeeds. Previews and rejected commands consume no draw.
- The prior owner takes the standing consequence. A third-party title carries a greater cost. These practice scores record seizures only. No treaties, faction planning or production permissions are involved.

## Ownership and replay

The [boarding rules](../src/core/boarding.gd) verify the result ID, actor, source, destination, current title and condition. [WorldState](../src/core/world_state.gd) checks command ID, revision and encounter locks before resolving. On success the transaction used for trade and salvage updates title and fleet membership for the original ship. The immutable battle history retains the old title. Live condition clears the wreck ID and records the new controller. Damage, fitted equipment, ammunition and ship XP carry over. Captured hulls cannot deploy in the exercise. They receive no repairs, replacement crew, blueprints or manufacturing rights.

The exercise is independent of voyage saves. The schema 1 drill checkpoint stores only the ordered choices and an expected state fingerprint. Restore reconstructs the seeded battle and replays at most two choices, rejecting invalid sequences or mismatched results. [Simulation checks](../tests/sim/test_boarding.gd) exercise this in memory before, between and after attempts. There is no disk slot for the drill.

## Verify from source

Run with [Godot 4.7.2](../README.md#run-locally). The first row is a separate failed attempt. The last two rows are consecutive captures after restart.

```sh
godot --headless --path . --script res://tests/boarding_example.gd --quit-after 15
godot --headless --no-header --path . --script res://tests/boarding_example.gd --quit-after 15 -- --json
bash tools/smoke.sh
```

| Target | Party | Resistance | Outcome | Final owner | Fleet | HP |
| --- | ---: | ---: | --- | --- | --- | ---: |
| Keel | 4 | 7 | Repelled | Raiders | Red Wing | 0 |
| Keel | 8 | 7 | Captured | Player | Patrol | 0 |
| Wisp | 4 | 3 | Captured | Player | Patrol | 310 |

[Input checks](../tests/ui/test_boarding_panel.gd) cover the [panel](../src/ui/battle/boarding_panel.gd), decisions, confirmation, resource limits and return to the voyage. The opening trade, combat and salvage loop remains the separate M07 gate.
