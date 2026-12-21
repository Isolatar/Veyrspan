# M08.03 · Faction service

[Implementation plan §08](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08) · [Career rules](design/Veyrspan_Master_Game_Design_V1.0.md#section-03) · [Career ladder](design/Veyrspan_Game_Content_Bible_V1.0.md#section-09) · [Technical design §10](design/Veyrspan_Technical_Design_V1.0.md#section-10)

## Follow one officer

Use [Godot 4.7.2](../README.md#run-locally) in the project root.

```sh
godot --headless --path . --import
godot --headless --path . --quit-after 15 -- --service-report
godot --headless --no-header --path . --quit-after 15 -- --service-report --json
```

In PowerShell from the extracted Windows folder, use the console launcher.

```powershell
.\Veyrspan.console.exe --headless --quit-after 15 -- --service-report
```

The [report](../src/app/service_example.gd) runs an independent exercise and exits. Expect a line beginning with `PASS: Service payroll`, exit code zero and no engine errors. JSON mode returns the shared history and three alternative endings. It uses the save codec in memory and leaves player slots alone. The normal voyage and its character screen are unchanged.

Wren belongs to the player. Warden belongs to the Free Systems Alliance. The player signs as a contractor, earns 80 CR on port watch and receives a lieutenant's commission. This gives the player command of Watch, the government fleet containing Warden. A patrol watch earns another 120 CR. At this point the report branches.

| Choice | Alliance relations | Warden | Player after the decision |
| --- | ---: | --- | --- |
| Resign | −2 | Returned to Alliance command | Independent |
| Defect to the Directorate | −40 | Frozen under Alliance title while disputed | Contractor with an outstanding claim |
| Alliance recalls Warden | −40 | Available to the Alliance again | Directorate contractor |
| Alliance cedes Warden | −40 | Directorate property in fleet Pike | Directorate contractor |

Recall and cession are alternative decisions by the former owner. All endings leave the player with Wren and 200 CR. A new commission requires service with the new employer.

## Proposed rules for review

The design establishes separate title and control, the rank names, paid assignments, changes to standing and possible recall or dispute. The following rates, timing, promotion thresholds and settlement procedure are exercise assumptions.

| Service status or rank | CR per completed watch | Watches needed for next promotion |
| --- | ---: | ---: |
| Contractor (uncommissioned) | 80 | 1 |
| Lieutenant | 120 | 2 |
| Commander | 160 | 2 |
| Captain | 200 | 2 |
| Commodore | 250 | 2 |
| Rear Admiral | 300 | 2 |
| Fleet Admiral | 400 | — |

- The [scenario](../src/sim/service_scenario.gd) allocates 4,000 CR to Alliance payroll, 2,400 to the Directorate and 600 to the Consortium. Entry requires relations of at least −20. Employers authorize promotions. Each promotion resets the count toward the next rank.
- A [watch](../src/core/faction_service.gd) reserves its full pay for 1,440 campaign minutes. Port duty uses the personal fleet and patrol duty uses the assigned fleet. These are timed postings. The exercise simulates no physical patrol route. The fleet cannot deploy simultaneously. Pay settles once at the deadline and earns one point of military reliability. Another watch requires a new order.
- Resignation requires an idle posting and returns the fleet. Defection forfeits unfinished pay back to the old treasury, removes the commission, costs ten reliability and adds five notoriety with the old employer. Earned wages stay with the officer. An uncommissioned contractor has no government fleet to contest.
- During a dispute the former owner holds command but cannot deploy the fleet. Further duties and membership changes wait for settlement. Only that government may release the hold or cede the ships to the new government's fleet. The [world](../src/core/world_state.gd) derives the ship list, checks every title and uses the existing transfer operation. The sender's empty fleet remains registered. No replacement hull appears.
- The officer can inspect the assignment and personal balance. Each employer can inspect its own payroll. Commands carry a trusted actor, command ID, revision and expected minute. Existing encounter locks prevent command changes during battle.

## Save and review

[Schema 17](../src/persistence/README.md#schema-and-migration-log) is exclusive to this scenario. The [reference save](../tests/fixtures/saves/v17.json) follows a different branch from the report. The officer defects halfway through the second watch, keeps 80 CR, and returns 120 CR to Alliance payroll. The dispute remains open on load.

[Regression checks](../tests/sim/test_faction_service.gd) exercise both settlements, salary deadlines, battle history before transfer, malformed records, a fresh disk slot and its backup. The M08.04 autonomous campaign harness and faction career UI are separate work.
