# M08.04 · Ten unattended years

[Implementation plan §08](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08) · [Simulation clock](design/Veyrspan_Technical_Design_V1.0.md#section-03) · [Faction AI](design/Veyrspan_Technical_Design_V1.0.md#section-10) · [Regression checks](../tests/sim/test_campaign_run.gd)

## Reproduce the runs

Use [Godot 4.7.2](../README.md#run-locally) from the project root. Run the three reference seeds, replay one, or capture both machine-readable formats. Store diagnostic output outside the checkout.

```sh
godot --headless --path . --import
godot --headless --path . --quit-after 15 -- --campaign-report
godot --headless --path . --quit-after 15 -- --campaign-report --seed=42
godot --headless --no-header --path . --quit-after 15 -- --campaign-report --json > ../campaign.json
godot --headless --no-header --path . --quit-after 15 -- --campaign-report --log > ../campaign.jsonl
```

In PowerShell from the extracted review build, run the packaged exercise.

```powershell
.\Veyrspan.console.exe --headless --quit-after 15 -- --campaign-report
```

The [console adapter](../src/app/campaign_example.gd) runs synchronously, then exits. A successful default run ends with `PASS: 3 unattended ten-year campaigns` in text mode. Expect zero exit status and no engine errors. A simulation failure stops the run with status 1. Invalid options return 2. Use a single signed integer seed and only one output format at a time.

## What runs

Each [campaign](../src/sim/campaign_run.gd) starts on 1 January 2180. The same world, markets, accounts, hulls and random streams persist to 1 January 2190. There are 3,653 daily settlements, including leap days in 2180, 2184 and 2188. No annual reset or player orders occur.

- **Map.** Generate the 30-system preset. Carry the registered territories, station ownership and Hearth and Ember coordinates into an independent simulation without a player. Only these two markets are active. The route length sets actual journey time and fuel consumption. The other stations supply no goods or credits.
- **Trade.** The three major factions sign bilateral trade agreements. Each operates one courier. Weekly [spot lots](../src/sim/campaign_route.gd) move Hearth food and Ember volatiles in opposite directions. The buyer seeks 42–46 units on hand, capped at 30 units per load. Fleet planners buy stores, price the trip, account for observer-specific risk and rank feasible bids. The best score wins each direction. Equal scores follow the fixed major faction order. No subsidies or contract payouts enter this exercise.
- **Markets.** Hearth grows 24 food and consumes 20 per day. Ember extracts 20 volatiles and consumes 16. Each port also consumes four of the other product. Both start with 3 million CR, 30,000 fuel and 12,000 supplies. Each carrier starts with 100,000 CR, 30 fuel and ten supplies. Finite stores, prices, tariffs, actual fuel burn and upkeep apply throughout.
- **Security.** The raiders declare war on the Alliance over trade. One seeded opportunity per year falls on a planning day. A local raid interrupts loading. [Patrol decisions](../src/sim/campaign_patrol.gd) require a current hostile contact in range. Each side has ten ships registered before the clock starts. Survivors retain damage and ammunition. A disabled ship stays on the roster and an available reserve replaces it. Each encounter costs each side 100 CR and one supply. The patrol starts with 3,000 CR and 30 supplies, the raiders with 5,000 CR and 12 supplies. A surviving threat can keep the route closed the following day. Exhausted raiders withdraw or stand down. Recovery requires a confirmed delivery.
- **Clock.** Reserve production at the start of each day. Run pending security or dispatch work. Count combat minutes toward the day, resolve freight arrivals at their exact ticks, then settle production and consumption. The world and freight clocks must agree at day end. The economy, AI, event and battle streams have separate responsibilities.

The scenario sizes, budgets, risk distribution, supply targets and raid cadence are provisional test inputs. This harness exercises local engagements and a single trade route. It does not simulate every system's economy or write voyage saves. The separate [service exercise](faction-service.md) covers membership persistence.

## Read the evidence

The JSON summary includes annual cumulative figures, world and economy fingerprints, per-carrier wallets, market reconciliations and military spending. The JSON Lines log has one record per operation with seed, sequence, campaign minute, event and data. Monthly rows close the preceding month. Delivery rows include exact departure and arrival times even though the audit records them at day close. The log contains private balances for developers. It is never fed back to the AI.

For each seed start with an empty digest. For every sequenced line, hash the previous hexadecimal digest followed by the compact UTF-8 line without its line ending using SHA-256. The unsequenced `complete` trailer and summary contain the final digest and event count. Replay any failing seed with `--log` to inspect the first failure. No generated logs belong in Git.

Daily checks cover time, roster links, control and title, entity count, locks, market reservations, inventories, deposits, shipment settlement, credits, operating floors and sortie budgets. The goods balance counts consumption and production separately and adds fuel and supplies used back to closing inventory. Each year both markets replay their journals, and the harness requires continued trade, competition and resolution of disruptions. Individual tests inject accounting and roster faults to check rejection.

### Reference results on the pinned Linux editor

| Seed | Deliveries | Cargo units | Fuel used | Contested lots | Battles | Reopenings | Unmet units |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 42 | 1,044 | 29,229 | 20,054 | 522 | 12 | 9 | 0 |
| 137 | 1,044 | 29,231 | 23,851 | 521 | 12 | 9 | 0 |
| 2180 | 1,044 | 29,228 | 22,145 | 521 | 12 | 9 | 0 |

Every run recorded 120 monthly and ten annual closes. The raiders exhausted their supplies after 12 engagements and skipped the final opportunity. Both markets drew down their opening cash to roughly 2.29–2.33 million CR. These results establish ten-year accounting consistency for this fixture. Longer-term solvency, additional production chains and the 100-year stress target remain unverified.
