# M08.01 · Faction planning

[Implementation plan §08](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08) · [Technical design §10](design/Veyrspan_Technical_Design_V1.0.md#section-10) · [Construction examples](design/Veyrspan_Game_Content_Bible_V1.0.md#section-08)

## Run the five-hour scenario

Use the [pinned Godot build](../README.md#run-locally) from the repository root.

```sh
godot --headless --path . --import
godot --headless --path . --quit-after 15 -- --faction-report
godot --headless --no-header --path . --quit-after 15 -- --faction-report --json
```

From PowerShell in an extracted Windows build, run the same scenario with the console executable.

```powershell
.\Veyrspan.console.exe --headless --quit-after 15 -- --faction-report
```

The [report](../src/app/faction_example.gd) runs separately from voyage play. It exits automatically. Require a zero exit code, no engine errors and a line beginning with `PASS: Three contracts paid`. JSON mode prints a single object with decisions, contract outcomes, depot commitments and conserved balances. This is a developer audit across all actors. Its private data is unavailable to the planners.

## What to expect

Hearth has spare stock. Pale Orchard has two shortages after subtracting reserves. The Alliance commits 625 CR from a 1,000 CR contract budget. Three Kestrels each begin with 2,000 CR, ten fuel and 23 supplies. Each buys ten fuel and two supplies at Hearth for 180 CR. The procurement cap is 250 CR and each fleet protects 1,000 CR of operating cash.

| Fleet | Decision | Cargo purchase | Sale proceeds | Final wallet | Separate fee |
| --- | --- | ---: | ---: | ---: | ---: |
| Consortium · Swift | Deliver 10 electronics | 400 | 1,059 | 2,479 | 250 |
| Alliance · Watch | Escort Swift | 0 | 0 | 1,820 | 600 |
| Directorate · Relay | Deliver 15 fuel | 210 | 667 | 2,277 | 375 |

All monetary values are CR. Both traders initially prefer electronics. The Consortium gives commerce a higher priority, so Swift dispatches first. Its exposed shipment triggers a 600 CR escort offer paid from the Consortium's separate sponsor account. Watch takes that job. Relay sees that the electronics contract is taken and loads fuel instead.

Every fleet spends 15 tank fuel and accrues 300 minutes of supply use. At minute 299 the port still lacks both goods. At minute 300 the market takes physical delivery and the book verifies each arrival. The initial 129,200 CR includes two market tills, three ship wallets, four sponsor budgets and the Alliance depot. The audit counts escrow once, tracks tariffs and fees, and adds spent fuel back only for the material balance. The funded raiders hold 5,000 CR and remain inactive in this exercise.

## How decisions work

- The [dispatcher](../src/sim/faction_dispatch.gd) receives a controlled fleet, local offers and dated route notices. A known destination can quote a specific shipment. Remote inventory, other bidders' accounts and private contract progress stay outside the decision. The service also handles advertised trading lots without a commission.
- The [planner](../src/core/faction_planner.gd) checks affordability before ranking. It subtracts cargo cost, estimated fuel and supply replacement at local asks, and a risk allowance from proceeds plus the available fee. Quotes include spread and tariff. Doctrine weights multiply positive estimates. These scores prioritise orders and never transfer funds. A future fee cannot finance a purchase.
- The [scheduler](../src/sim/faction_scenario.gd) rechecks the remaining candidates after each commitment. Equal scores use stable IDs. Each fleet may buy stores once and undertake one passage in this period. A committed fleet cannot switch destinations for another bid.
- The [contract service](../src/sim/contract_service.gd) checks eligibility before a combined delivery acceptance and [freight dispatch](physical-freight.md). A failed load leaves the offer open. A successful load reserves the destination payment and capacity. Only freight evidence releases commission. Losing Swift also invalidates Watch's escort, while Relay can still deliver.

## Hearth depot

The [depot planner](../src/sim/faction_projects.gd) uses a separate appropriation and physical stocks. Its local reserve, Shield, already exists. The normal fleet assignment command transfers Shield into the home guard. The depot assigns 40 crew, 30 fuel and ten supplies to that ship.

| Plan | Resources held |
| --- | --- |
| Kestrel replacement | 8,000 CR, 180 metals, 90 components, 20 electronics and 20 light-yard days. Requires an existing blueprint. |
| Drift expedition | 6,000 CR, 50 colonists, 50 transport berths, 40 supplies, ten components and one infrastructure kit. Requires a current suitable, reachable and secured site survey. |

The depot retains 2,000 CR. A released reservation restores its resources once and starts a one-day cooldown. The simulation checks territorial authority again before committing settlement funds. No new ship, population, colony or claim is created. Ship launch belongs to M10.02 and colony founding to M11.01.

## Review boundary

The [68 checks](../tests/sim/test_faction_planners.gd) cover competition, stale orders, limits, loss, project permissions, stock conservation and deterministic replay. Run [the full suite](../README.md#headless-checks) to include the existing contract, market and voyage tests.

This is a bounded simulation with provisional doctrine weights, survey data, reserve levels, risk and project costs. Patrol here means convoy protection. The ordinary game menu and voyage saves are unchanged. No diplomacy, membership, long-running campaign harness or new dependencies are included.
