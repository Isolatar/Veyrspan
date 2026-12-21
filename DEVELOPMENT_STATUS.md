# Development status

**M08.04 is in review.** M08.03 merged at `2f905b7` in [PR #46](https://github.com/Isolatar/Veyrspan/pull/46). M08.02 merged at `5ac72f3` in [PR #45](https://github.com/Isolatar/Veyrspan/pull/45). M08.01 merged at `d3611fe` in [PR #44](https://github.com/Isolatar/Veyrspan/pull/44). The M07 opening gate merged at `8b257af` in [PR #43](https://github.com/Isolatar/Veyrspan/pull/43). M07.04 merged at `9e51419` in [PR #42](https://github.com/Isolatar/Veyrspan/pull/42). M07.03 merged at `a915939` in [PR #41](https://github.com/Isolatar/Veyrspan/pull/41). M07.02 merged at `1fdd92b` in [PR #40](https://github.com/Isolatar/Veyrspan/pull/40). M07.01 merged at `7a107c1` in [PR #39](https://github.com/Isolatar/Veyrspan/pull/39). The M06 gate merged at `45b213f` in [PR #38](https://github.com/Isolatar/Veyrspan/pull/38). M06.04 merged at `79d42e7` in [PR #37](https://github.com/Isolatar/Veyrspan/pull/37). M06.03 merged at `bb2567f` in [PR #36](https://github.com/Isolatar/Veyrspan/pull/36). M06.02 merged at `a88dfca` in [PR #35](https://github.com/Isolatar/Veyrspan/pull/35). M06.01 merged at `2c4252a` in [PR #34](https://github.com/Isolatar/Veyrspan/pull/34). The M05 economy gate merged at `e6d3698` in [PR #33](https://github.com/Isolatar/Veyrspan/pull/33). M05.04 merged at `0491b41` in [PR #32](https://github.com/Isolatar/Veyrspan/pull/32). M05.03 merged at `afcbd9b` in [PR #31](https://github.com/Isolatar/Veyrspan/pull/31). M05.02 merged at `d7767b7` in [PR #30](https://github.com/Isolatar/Veyrspan/pull/30). M05.01 merged at `df27374` in [PR #29](https://github.com/Isolatar/Veyrspan/pull/29). M04 merged at `901e8c8` in [PR #28](https://github.com/Isolatar/Veyrspan/pull/28). M04.07 merged at `fc459f7` in [PR #27](https://github.com/Isolatar/Veyrspan/pull/27). M04.06 merged at `555803c` in [PR #26](https://github.com/Isolatar/Veyrspan/pull/26). M04.05 merged at `6611393` in [PR #25](https://github.com/Isolatar/Veyrspan/pull/25). M04.04 merged at `8882dd5` in [PR #24](https://github.com/Isolatar/Veyrspan/pull/24). M04.03 merged at `865a673` in [PR #23](https://github.com/Isolatar/Veyrspan/pull/23). M04.02 merged at `f291afd` in [PR #22](https://github.com/Isolatar/Veyrspan/pull/22). M04.01 merged at `e7fa791` in [PR #21](https://github.com/Isolatar/Veyrspan/pull/21). M03 merged at `166320b` in [PR #20](https://github.com/Isolatar/Veyrspan/pull/20). M02 merged at `07d1d0f` in [PR #13](https://github.com/Isolatar/Veyrspan/pull/13). The foundation merged at `ae61411` after [PR #7](https://github.com/Isolatar/Veyrspan/pull/7).

[Implementation plan](docs/design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08) · [Open design differences](docs/design/README.md#differences-requiring-review) · [Verification commands](README.md#headless-checks)

## Faction AI

| Task | State | Scope |
| --- | --- | --- |
| M08.01 | Merged | [Budgeted procurement, trade, convoy patrol, reinforcement and project reservations](docs/faction-planners.md). |
| M08.02 | Merged | [Treaties, defence calls, war, peace and military objectives based on observed contacts](docs/diplomacy.md). |
| M08.03 | Merged | [Faction service, rank, pay, resignation and contested government property](docs/faction-service.md). |
| M08.04 | In review | [Ten unattended years across three seeds with operational logs](docs/campaign-harness.md). |
| M08 gate | Next after acceptance | Autonomous trade, combat, recovery and competition plus saved membership changes. |

## M08.04 verification · 2026-12-21

- Base `2f905b7`, branch `feat/M08-04-campaign-harness`. Godot `4.7.2.stable.official.ed1daf0bf` passed 3,812 core and 4,102 full checks, including [50 campaign checks](tests/sim/test_campaign_run.gd).
- Seeds 42, 137 and 2180 each reached 1 January 2190 with 3,653 days, 1,044 deliveries, 12 battles and nine route reopenings. No invariant failed. [Results and assumptions](docs/campaign-harness.md) include the finite supply and cash drawdown.
- This exercise operates two markets in a generated 30-system region. Review the M08 gate separately, including service save and reload evidence. No milestone tag or M09 work.

## M08.03 verification · 2026-12-21

- Base `5ac72f3`, branch `feat/M08-03-faction-service`. Godot `4.7.2.stable.official.ed1daf0bf` passed 3,762 core and 4,052 full checks, including [94 service checks](tests/sim/test_faction_service.gd).
- The [service report](src/app/service_example.gd) compares resignation, recall and cession after two funded watches. [Schema 17](src/persistence/README.md#schema-and-migration-log) restores a pending claim and validates command history against current ownership. Tests include a real disk slot and its previous generation.
- Review pay, rank criteria, departure consequences and settlement authority. This is a standalone career exercise. Normal voyage play and earlier schemas remain unchanged. The M08 gate still requires the autonomous campaign tests.

## M08.02 verification · 2026-12-21

- Base `d3611fe`, branch `feat/M08-02-diplomacy-objectives`. Godot `4.7.2.stable.official.ed1daf0bf` passed 3,668 core and 3,958 full checks, including [73 diplomacy checks](tests/sim/test_diplomacy.gd).
- The [Alliance report](src/app/diplomacy_example.gd) rejects a protected declaration and a stale interception. A verified defence call and a fresh observation allow one delegated battle. Bilateral peace starts at minute 7.
- Review the proposed breach rule, treaty effects and patrol thresholds. The local incident runs outside the voyage. It changes no save schema and adds no diplomacy screen.

## M08.01 verification · 2026-12-21

- Base `8b257af`, branch `feat/M08-01-faction-planners`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 3,595 core and 3,885 full checks, including [68 faction planning checks](tests/sim/test_faction_planners.gd).
- The [report](src/app/faction_example.gd) settles two deliveries and an escort at minute 300. The audit conserves 129,200 CR and accounts for materials, fuel, crew and settlers. Losing the protected shipment denies both affected fees.
- Review the independent budgets, priorities, convoy patrol and project commitments. This scenario runs outside the voyage. Ship construction and settlement stop at reservations. No persistent schema changes.

## Contracts and exploration

| Task | State | Scope |
| --- | --- | --- |
| M07.01 | [Merged in PR #39](https://github.com/Isolatar/Veyrspan/pull/39) | [Need registry, five templates, sponsor escrow, expiry and cancellation](docs/contracts.md). |
| M07.02 | [Merged in PR #40](https://github.com/Isolatar/Veyrspan/pull/40) | [Five verified contract outcomes, one-time payments and Hearth practice](docs/contract-execution.md). |
| M07.03 | [Merged in PR #41](https://github.com/Isolatar/Veyrspan/pull/41) | [Explore three contacts and compete for limited salvage](docs/expedition.md). |
| M07.04 | [Merged in PR #42](https://github.com/Isolatar/Veyrspan/pull/42) | [Disabled and surrendered ships, boarding and contested capture](docs/boarding.md). |
| M07 gate | [Merged in PR #43](https://github.com/Isolatar/Veyrspan/pull/43) | [Opening trade, delegated combat and salvage at Pale Orchard](docs/opening-gate.md). |

## M07 gate verification · 2026-12-21

- Base `9e51419`, branch `feat/M07-opening-loop`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 3,527 core and 3,817 full checks.
- The [gate report](tests/opening_gate.gd) covers safe trade, delivery plus patrol and escort plus patrol. The [simulation checks](tests/sim/test_opening_run.gd) verify one-time payments, wreck contents, the two market ledgers and stale orders. The [input checks](tests/ui/test_contract_board.gd) cover both choices and return to the unchanged voyage.
- Review the optional patrol, provisional salvage balance and practice boundary. The run does not persist to a voyage slot. Gate acceptance and a playable tag remain pending. M08.01 budget-driven faction planning follows acceptance.

## M07.04 verification · 2026-12-21

- Base `a915939`, branch `feat/M07-04-boarding-capture`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 3,451 core and 3,734 full checks. All five design originals matched their recorded hashes.
- Added [88 simulation checks](tests/sim/test_boarding.gd) and [14 input checks](tests/ui/test_boarding_panel.gd). The [example](tests/boarding_example.gd) reproduces a repelled party, then two captures after a restart. Both retain original identity, equipment and HP. Replayed decisions preserve the same outcome.
- Verified both targets and the return to the voyage at 1280×720 using software OpenGL. Review the provisional surrender threshold, resistance, resource limits and standing costs. The drill has an in-memory checkpoint and leaves the voyage save format unchanged. The M07 integration gate remains open.

## M07.03 verification · 2026-12-20

- Base `1fdd92b`, branch `feat/M07-03-exploration-salvage`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 3,363 core and 3,632 full checks. All five original design documents matched their hashes.
- Added [76 simulation checks](tests/sim/test_expedition.gd) and [15 input checks](tests/ui/test_expedition_panel.gd). The [three-route report](tests/expedition_example.gd) verifies rival depletion, 14 units of recovered cargo or the original freighter at 160 HP. A local survey settles the assigned contract exactly once.
- Checked the practice panel at 1280×720 using software OpenGL. Review the provisional costs, contents and rival turn at minute 90. The separate exercise does not persist to voyage saves. Boarding, capture and the M07 gate remain pending.

## M07.02 verification · 2026-12-20

- Base `7a107c1`, branch `feat/M07-02-contract-execution`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 3,287 core and 3,541 full checks. The five source document hashes matched. All five templates validated.
- Added [60 simulation checks](tests/sim/test_contract_execution.gd) and [ten board checks](tests/ui/test_contract_board.gd). The [report](tests/contract_execution_example.gd) verified 250, 600, 1,200, 400 and 800 CR payments in independent scenarios. Each completed job had zero escrow left.
- Checked both jobs at 1280×720 using software OpenGL. The board holds the voyage clock and preserves the wallet and route preview. Only delivery and escort have playable exercises. Contract balances remain in memory. Review survey and recovery evidence before M07.03.

## M07.01 verification · 2026-12-20

- Base `45b213f`, branch `feat/M07-01-contract-foundations`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 3,227 core and 3,471 full checks. These include [65 contract checks](tests/sim/test_contracts.gd). The five original design document hashes matched and all five contract templates validated.
- The [convoy example](tests/contracts_example.gd) compared 25 free fuel after delivery with ten after loss. The sponsor reserved 250 CR. Independent freight restored the 20-unit target and released the entire fee at minute 2,160.
- Review the provisional fees, deadlines, sponsor budgets and rebidding rules. The simulation remains in memory. No changes to the playable voyage or save format. Contract execution follows acceptance.

## Player progression and recovery

| Task | State | Scope |
| --- | --- | --- |
| M06.01 | [Merged in PR #34](https://github.com/Isolatar/Veyrspan/pull/34) | [Backgrounds, player XP and skill prerequisites](docs/player-progression.md) across six branches. |
| M06.02 | [Merged in PR #35](https://github.com/Isolatar/Veyrspan/pull/35) | [Faction reputation, commercial standing and personal relationships](docs/player-reputation.md). |
| M06.03 | [Merged in PR #36](https://github.com/Isolatar/Veyrspan/pull/36) | [Defeat recovery presets and Ironman policy](docs/defeat-recovery.md). |
| M06.04 | [Merged in PR #37](https://github.com/Isolatar/Veyrspan/pull/37) | [Character, faction standing, rescue and skippable First flight guide](docs/character.md). |
| M06 gate | [Merged in PR #38](https://github.com/Isolatar/Veyrspan/pull/38) | [Verify XP, skill selection and recovery across nine save checkpoints](docs/progression-gate.md). |

## M06 gate verification · 2026-12-20

- Base `79d42e7`, branch `feat/M06-progression-gate`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 3,162 core and 3,406 full checks, including [75 gate checks](tests/core/test_progression_gate.gd). All five original document hashes matched.
- Ran the progression, reputation and recovery examples. Repeated gate runs produced identical JSON. All three presets preserved 300 XP through three fresh loads each. Each captain spent two points, settled one rescue and reached Pale Orchard with the same campaign hash as the uninterrupted run.
- Review the [fixture and expected outcomes](docs/progression-gate.md). No gameplay or save changes. M07.01, the need registry and five contract templates, follows acceptance.

## M06.04 verification · 2026-12-20

- Base `bb2567f`, branch `feat/M06-04-character-tutorial`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 3,087 core and 3,331 full checks. All five design hashes matched. The full runner now allows 240 frames for the additional viewport events and still requires a final pass line.
- [41 new checks](tests/ui/test_character.gd) cover keyboard and mouse input, clock isolation, skill previews and purchases, cancelled quotes, the four confirmed trade orders, skip and restart, Cinder preview, standing and rescue. Reviewed the 1280×720 screens on software OpenGL.
- Review the six-branch display and the separate practice wallet. No save format change. The M06 gate remains pending until acceptance.

## M06.03 verification · 2026-12-20

- Base `a88dfca`, branch `feat/M06-03-defeat-recovery`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 3,087 core and 3,290 full checks including [94 recovery checks](tests/core/test_defeat_recovery.gd). All five original hashes matched.
- The [Cinder demonstration](tests/recovery_example.gd) lost the sole ship, recovered, reloaded and flew to Pale Orchard under each preset. A second Hardcore loss with no cash remained recoverable. Tests cover hostile ports, history replay, Ironman rollback, failed writes and backup recovery.
- Review the proposed fees, store losses, repair percentages and emergency aid. Version 16 saves require a compatible build. The one-ship voyage has no assigned officers or trade cargo. Their loss rules await integration. Debt collection and setup controls remain open. M06.04 follows review.

## M06.02 verification · 2026-12-20

- Base `2c4252a`, branch `feat/M06-02-reputation`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,993 core and 3,196 full checks. These include [58 reputation checks](tests/core/test_player_reputation.gd) and [three additional personnel checks](tests/core/test_personnel.gd). All five design hashes matched.
- The [example](tests/reputation_example.gd) isolated Cinder battle standing, Alliance trade trust at Pale Orchard and the Haven dealer and officer records. Save versions 8, 9, 10, 14 and 15 rebuilt standing and re-encoded unchanged.
- Review the provisional scoring rules and limits. The trade and shipyard exercises remain separate from the voyage. No change to character UI, loyalty, prices, diplomacy or save schema. Recovery follows acceptance.

## M06.01 verification · 2026-12-20

- Base `e6d3698`, branch `feat/M06-01-player-progression`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,932 core and 3,135 full checks including [92 progression checks](tests/core/test_player_progression.gd). All five original hashes matched. Smoke checks validated the existing catalogues and 21 progression definitions.
- The [Cinder example](tests/progression_example.gd) reached level 3 with 300 XP. The player learned Market literacy, reloaded with one point left and learned Trade administration. A repeated battle and an early specialist purchase were rejected. Versions 7 and 8 retained their original bytes until the first purchase.
- Review the proposed XP curve, opening skill, branch coverage and projected caps. The mercenary remains the only playable background. No changes to the interface or ownership rules. Version 15 requires this build or a compatible successor.

## Economy

| Task | State | Scope |
| --- | --- | --- |
| M05.01 | [Merged in PR #29](https://github.com/Isolatar/Veyrspan/pull/29) | [Local commodity markets](docs/commodity-markets.md), stock, prices, spreads and tariffs. |
| M05.02 | [Merged in PR #30](https://github.com/Isolatar/Veyrspan/pull/30) | [Daily economy](docs/daily-economy.md), reserved inputs, budgets and transaction accounting. |
| M05.03 | [Merged in PR #31](https://github.com/Isolatar/Veyrspan/pull/31) | [Physical freight](docs/physical-freight.md), delivery, cancellation, convoy loss and resupply. |
| M05.04 | [Merged in PR #32](https://github.com/Isolatar/Veyrspan/pull/32) | [Trade route](docs/trade-route.md), local quotes, cargo, payment, safe passage and refuelling. |
| M05 gate | [Merged in PR #33](https://github.com/Isolatar/Veyrspan/pull/33) | [Reconcile 30 days of market activity](docs/economy-gate.md) across both ports and fleets. |

## M05 gate verification · 2026-12-20

- Base `0491b41`, branch `feat/M05-economy-gate`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,840 core and 3,043 full checks, including [119 monthly economy checks](tests/sim/test_economy_month.gd). All five original hashes matched. Smoke checks validated 3 fixture, 23 ship, 8 commodity and 8 recipe definitions.
- The [gate run](tests/economy_gate.gd) reconciled all eight commodities and 124,000 CR at each daily close. The 298 market postings and 75 courier events reproduced under smaller clock steps. Of 30 shipments, 28 settled, one was cancelled and one was lost. The receiver recorded 30 units of unmet fuel demand.
- Review [scenario assumptions and limits](docs/economy-gate.md#review-boundary) before accepting M05. No change to the playable game or save format. M06.01 follows acceptance. Funded contracts remain scheduled for M07.

## M05.04 verification · 2026-12-20

- Base `afcbd9b`, branch `feat/M05-04-trade-route`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,721 core and 2,924 full checks, including [60 simulation checks](tests/sim/test_trade_route.gd) and [25 exchange input checks](tests/ui/test_exchange.gd). All five original hashes matched. Smoke checks validated 3 fixture, 23 ship, 8 commodity and 8 recipe definitions.
- The [first run](docs/trade-route.md#first-run) bought ten electronics for 410 CR, carried them 5 LY to Pale Orchard, sold them for 2,468 CR and replaced 15 fuel for 210 CR. Closing cash was 9,848 CR. Both market ledgers reconciled. Rejected quantities, cancellation and expired quotes preserved balances.
- Review the practice stock, tariff and estimate assumptions. The separate training session leaves the voyage and saves unchanged. Next after review is the M05 month-long reconciliation gate. M06 awaits M05 acceptance.

## M05.03 verification · 2026-12-20

- Base `d7767b7`, branch `feat/M05-03-physical-freight`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,661 core and 2,839 full checks. All five original hashes matched. Smoke checks validated 3 fixture, 23 ship, 8 commodity and 8 recipe definitions.
- [104 freight checks](tests/sim/test_freight.gd) cover competing shipments, arrival order, duplicate requests, cancellation, committed battle loss, budgeted resupply, time stepping and conservation. Each [example](tests/freight_example.gd) accounted for 154 fuel and 108,000 CR across both ports and the participating courier. Delivery left 15 fuel available at a 39 CR reference price. Cancellation or loss left none available at 120 CR.
- Review the [cancellation, loss and clock assumptions](docs/physical-freight.md#assumptions-for-review) before M05.04. Freight stays in memory outside the voyage. The trade screen, safe route and M05 month-long verification remain pending.

## M05.02 verification · 2026-12-20

- Base `df27374`, branch `feat/M05-02-daily-economy`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,557 core and 2,735 full checks. All five original hashes matched. The smoke check validated 3 fixture, 23 ship, 8 commodity and 8 recipe definitions.
- [100 new checks](tests/core/test_daily_production.gd) cover recipe validation, competing facilities, restricted funds and space, settlement order, shortages, deterministic replay and detection of unrecorded changes.
- The [30-day local example](tests/economy_example.gd) reconciled 62 journal entries, 58,000 CR and eight commodity balances. Demand for 38 supplies went unmet while two units stayed reserved. Independent recalculation matched all 240 daily commodity balances and 30 cash balances.
- Review [site assumptions](docs/daily-economy.md#accounting-and-limits) before M05.03. This example excludes shipments and leaves campaign saves unchanged. The complete M05 gate remains open.

## M05.01 verification · 2026-12-19

- Base `901e8c8`, branch `feat/M05-01-commodity-markets`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,457 core and 2,635 full checks. All five original hashes matched. The smoke check validated 3 fixture, 23 ship and 8 commodity definitions.
- [114 market checks](tests/core/test_commodity_market.gd) cover legal stock, reserved quantities, quote validation, cash limits and bulk versus split trades. The [headless example](tests/market_example.gd) moved fuel from 30 to 105 CR and back to 30, conserving 22 units and 58,000 CR across three balances.
- Review the [provisional pricing rules](docs/commodity-markets.md#pricing-rules-for-review), especially whole-credit rounding. The fixture is independent of the voyage. No campaign save or player-facing UI change.

## Ship and fleet management

| Task | State | Scope |
| --- | --- | --- |
| M04.01 | [Merged in PR #21](https://github.com/Isolatar/Veyrspan/pull/21) | [Prototype catalogue and fit validation](docs/ship-catalogue.md), default Kestrel equipment at start and reload. |
| M04.02 | [Merged in PR #22](https://github.com/Isolatar/Veyrspan/pull/22) | [Haven shipyard](docs/shipyard.md), atomic purchases, sales, transfers, ownership, roster and separate yard saves. |
| M04.03 | [Merged in PR #23](https://github.com/Isolatar/Veyrspan/pull/23) | [Crew and officers](docs/crew.md), recruitment, experience, morale, appointments, flagship bonuses and loss. |
| M04.04 | [Merged in PR #24](https://github.com/Isolatar/Veyrspan/pull/24) | [Fleet command](docs/fleet-command.md), weighted load, planning delay, battle groups, templates and endurance. |
| M04.05 | [Merged in PR #25](https://github.com/Isolatar/Veyrspan/pull/25) | [Ship repairs](docs/ship-repairs.md), persistent structural faults, timed routine work and paid restoration. |
| M04.06 | [Merged in PR #26](https://github.com/Isolatar/Veyrspan/pull/26) | [Salvage](docs/salvage.md), automated and manual selection, consumable wrecks, hull recovery and component stock. |
| M04.07 | [Merged in PR #27](https://github.com/Isolatar/Veyrspan/pull/27) | [Carrier drill](docs/carrier-drill.md), fighter doctrine, manual orders, deck service and losses. |
| M04 gate | [Merged in PR #28](https://github.com/Isolatar/Veyrspan/pull/28) | [Haven walkthrough](docs/yard-gate.md) connects purchase, refit, staffing, combat, repairs and reload. |

## M04 gate verification · 2026-12-19

- Base `fc459f7`, branch `feat/M04-verification-gate`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed all 61 new checks both headless and on virtual X11 with Mesa llvmpipe. V-Sync control was unavailable.
- [52 simulation checks](tests/core/test_yard_gate.gd) cover fitting, stock, title, reservation, rejection, repeat combat, previous yard formats and [schema 14](src/persistence/README.md#schema-and-migration-log). [Nine input checks](tests/ui/test_yard_gate.gd) cover confirmation, cancellation, the report and save replay.
- The graphical walkthrough restored the same campaign hash. Lumen retained Aurora flagship status, Autocannon S, 15 crew, 1 XP and structural fatigue at 520 of 650 base HP. The yard had 64,000 CR and Aurora had 28 supplies.
- [PR #28](https://github.com/Isolatar/Veyrspan/pull/28) merged the [walkthrough](docs/yard-gate.md) and provisional exercise rules. The market simulation remains separate from the yard.

## M04.07 verification · 2026-12-19

- Base `555803c`, branch `feat/M04-07-fighter-squadrons`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,291 core and 2,460 full checks. All five original design hashes matched and both catalogues validated.
- [65 simulation checks](tests/battle/test_fighter_squadrons.gd) cover fighter budgets, order precedence, target visibility, shortages, retreat, losses and speed independence. [22 viewport checks](tests/ui/test_carrier_drill.gd) cover mouse and keyboard control, blocking reasons, the final report and voyage isolation.
- All 87 additions passed on virtual X11 with Mesa llvmpipe. V-Sync control was unavailable. The automated five-on-five exercise took 737 ticks and recorded four fighter losses, two replacements and four general supplies spent.
- Review the [test carrier assumptions](docs/carrier-drill.md#provisional-exercise-rules). Fighters and their reports are exercise-only. Full carrier content remains deferred.
- **M04 remains open.** Verify purchase or recovery, fitting, crew, flagship, combat, repair and reload in one continuous player flow. Haven and the drills are still separate. Review any missing integration before starting M05.01.

## M04.06 verification · 2026-12-19

- Base `6611393`, branch `feat/M04-06-salvage`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,226 core and 2,373 full checks. All five original design hashes matched and both catalogues validated.
- [83 simulation checks](tests/core/test_salvage.gd) cover claim rights, costs, cargo, expiry, battle losses, identity, repairs, duplicate orders and [schema 13](src/persistence/README.md#schema-and-migration-log). [12 input checks](tests/ui/test_salvage_panel.gd) cover selection, cancellation, confirmation and save replay.
- All 95 new checks passed on virtual X11 with Mesa llvmpipe. V-Sync control was unavailable. Dismantling Moth for components and towing Relay left 91,000 CR, 23 Aurora supplies, nine components and one reactor.
- Review the [exercise rules](docs/salvage.md#provisional-exercise-rules) before M04.07. Only Haven offers salvage. Battle integration is tested in simulation. Recovered equipment stays in storage.

## M04.05 verification · 2026-12-19

- Base `8882dd5`, branch `feat/M04-05-ship-repairs`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,143 core and 2,278 full checks. Five original design hashes matched. Both catalogues validated.
- [100 simulation checks](tests/core/test_ship_repairs.gd) cover service eligibility, supplies, credit conservation, component shortages, reserved time, battle wear, historical outcomes, identity and [schema 12](src/persistence/README.md#schema-and-migration-log). [13 viewport checks](tests/ui/test_repair_panel.gd) exercise keyboard and mouse actions, previews, cancellation, booking, collection and reload.
- All 113 additions passed on virtual X11. Mesa llvmpipe reported unsupported V-Sync control. The Solace exercise ended at 900 HP, 88,000 CR and 480 minutes with 16 Meridian supplies and two specialist components.
- Review the [exercise assumptions](docs/ship-repairs.md#provisional-exercise-rules) before M04.06. Only Haven offers these services. Battle integration runs through the simulation tests. A disabled hull still requires a future recovery system.

## M04.04 verification · 2026-12-19

- Base `865a673`, branch `feat/M04-04-fleet-command`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 2,043 core and 2,165 full checks. Five original document hashes matched. Both catalogues validated and the Windows x86-64 release exported.
- [68 simulation checks](tests/core/test_fleet_command.gd) cover the overload cap, authority, tactical handoff, endurance, disabled ships, [schema 11](src/persistence/README.md#schema-and-migration-log) and a 100-ship group and template. [19 viewport checks](tests/ui/test_fleet_panel.gd) cover selection, filters, preview, cancellation, doctrine, transfer and reload.
- All 87 additions passed on a virtual X11 display. Mesa llvmpipe reported unsupported V-Sync control. Source and exported pack runs agreed on command load, planning interval, group assignment and campaign hashes through save, edits, template application and reload.
- Review the [exercise values](docs/fleet-command.md#command-and-endurance) and two group and template slots per fleet. Endurance uses fixed yard stores. The tactical planning penalty is exercised through simulation tests. Haven has no battle launcher or travel clock.

## M04.03 verification · 2026-12-15

- Base `f291afd`, branch `feat/M04-03-crew-officers`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64 passed 1,975 core and 2,078 full checks. Five original document hashes matched. Both catalogues validated and the Windows x86-64 release exported.
- [51 personnel checks](tests/core/test_personnel.gd) cover weighted experience, conflicting posts, command authority, locked encounters, flagship loss, reassignment and [schema 10](src/persistence/README.md#schema-and-migration-log). [13 more UI checks](tests/ui/test_shipyard.gd) cover keyboard and mouse orders, cancellation, conflict controls, save and load.
- All 51 personnel and 26 yard input checks also passed on a virtual X11 display. Mesa llvmpipe reported unsupported V-Sync control. Source and exported pack runs agreed on bonuses, reserve totals and campaign hashes through appointment, recruitment and reload.
- Review the [practice assumptions](docs/crew.md#practice-assumptions-for-review) before M04.04. Only Haven exposes staffing. Battle losses use the existing simulation result boundary and are covered by tests. The yard has no battle launcher.

## M04.02 verification · 2026-12-14

- Base `e7fa791`, branch `feat/M04-02-ship-ownership`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,924 checks and the full suite passed 2,014. All five design originals matched. Windows x86-64 cross-export succeeded.
- [69 shipyard checks](tests/core/test_shipyard.gd) cover funds, inventory, authority, duplicate commands, berth limits, reservation locks, history on both sides of a battle and [schema 9](src/persistence/README.md#schema-and-migration-log). [13 UI checks](tests/ui/test_shipyard.gd) cover input, cancellation, saving, loading and voyage isolation.
- All 82 new checks passed on a virtual X11 display. The Mesa llvmpipe driver reported unsupported V-Sync control. Source, graphical and exported pack runs on Linux agreed on balances and campaign hashes through purchase, transfer, sale and reload.
- The [practice economy](docs/shipyard.md#exercise-assumptions) uses a separate budget, fixed reference prices and three berths per player fleet. The ordinary voyage keeps its starting funds and navigation rules. Review these boundaries before M04.03.

## M04.01 verification · 2026-12-14

- Base `166320b`, branch `feat/M04-01-ship-catalogue`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,855 checks and the full suite passed 1,932. All five design originals matched. Windows x86-64 cross-export succeeded.
- [96 catalogue checks](tests/content/test_ship_fitting.gd) cover the source tables, slot compatibility, draft isolation, exact limits, atomic rejection, new campaigns and byte-identical save fixtures for schemas 2–8. An additional [encounter check](tests/battle/test_encounters.gd) verifies the locked Kestrel fit.
- Source and the exported pack on Linux resolved identical slot maps and budget totals for all eight hulls, then saved and reloaded the same starter fit. Kestrel uses 20 of 35 fitting and 40 of 100 power. See the [prototype assumptions](docs/ship-catalogue.md#prototype-assumptions).

## Tactical combat foundation

| Task | State | Scope |
| --- | --- | --- |
| M03.01 | [Merged in PR #14](https://github.com/Isolatar/Veyrspan/pull/14) | [Encounter reservation and deployment](src/battle/README.md), participant snapshots, shared side caps and reserves. |
| M03.02 | [Merged in PR #15](https://github.com/Isolatar/Veyrspan/pull/15) | [Tactical motion](src/battle/MOTION.md), braking, turning, speed limits and avoidance. |
| M03.03 | [Merged in PR #16](https://github.com/Isolatar/Veyrspan/pull/16) | [Order precedence](src/battle/ORDERS.md), controller-scoped targeting and autonomous movement. |
| M03.04 | [Merged in PR #17](https://github.com/Isolatar/Veyrspan/pull/17) | [Tactical damage](src/battle/COMBAT.md), hardpoints, arcs, range, beams, pulses and layered ship condition. |
| M03.05 | [Merged in PR #18](https://github.com/Isolatar/Veyrspan/pull/18) | [Battle flow](src/battle/FLOW.md), withdrawal, reinforcement, tactical outcomes and separate clocks. |
| M03.06 | [Merged in PR #19](https://github.com/Isolatar/Veyrspan/pull/19) | [Committed results](src/battle/RESULTS.md), bounded campaign time, after-action UI, save schema 8 and basic delegation. |
| M03.07 | [Merged in PR #20](https://github.com/Isolatar/Veyrspan/pull/20) | [Fleet drill](docs/tactical-command.md), selection, contextual orders, pause, feedback and 20 ships per side. |

## M03.07 verification · 2026-12-14

- Base `a18b204`, branch `feat/M03-07-tactical-command`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,758 checks. The full suite passed 1,835. All five design originals matched. Windows x86-64 cross-export succeeded.
- [31 drill checks](tests/battle/test_fleet_drill.gd) cover atomic selection, contact privacy, order priority, confirmation and matching 1× and 4× reports after settlement and reload. [23 UI checks](tests/ui/test_tactical_command.gd) exercise viewport input, withdrawal and return to an unchanged voyage.
- [Frame times and AI observations](docs/tactical-command.md#reference-run--2026-12-14) cover 1,097 ticks through the report. At full strength the software renderer recorded a 22.017 ms median and a 29.224 ms 95th percentile. Hardware GPU performance remains unverified.
- [PR #20](https://github.com/Isolatar/Veyrspan/pull/20) merged after hosted Linux and Windows checks, including the [controlled tactical and delegated tests](tests/battle/test_battle_results.gd).

## M03.06 verification · 2026-12-14

- Base `98a8d54`, branch `feat/M03-06-battle-results`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,727 checks. The full suite passed 1,781. All five design checksums matched. Windows x86-64 cross-export succeeded.
- [98 result checks](tests/battle/test_battle_results.gd) include tactical and delegated outcomes, ownership, duplicate rejection across reload, defeat, simultaneous losses, ordered events and seven legacy save formats. [12 UI checks](tests/ui/test_after_action.gd) cover focus, shortcuts, dismissal and duplicate delivery.
- Source and exported pack on Linux restored Cinder at minute 890 with identical schema 8 bytes. The graphical review ran on Mesa llvmpipe with a virtual display. Enter and mouse dismissal succeeded. The virtual driver reported unsupported V-Sync.
- In disposable copies, removing the duplicate guard failed nine checks, omitting legal ownership validation failed one and bypassing time adjustment failed 22. All three runs exited 1.
- [Review assumptions](src/battle/RESULTS.md#provisional-rules-for-review) include provisional ship XP, duration bounds and delegated balance. The patrol is test-only. Production recovery, crew and salvage are still pending.

## M03.05 verification · 2026-12-14

- Base `75c4767`, branch `feat/M03-05-battle-flow`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,629 checks. The full suite passed 1,671. All five design originals matched their checksums. Windows x86-64 cross-export succeeded.
- The [73 battle flow checks](tests/battle/test_battle_flow.gd) include competing allies, reserve-only controllers, contested entry, group withdrawal, simultaneous losses, three sides, fixed-step speed changes and frozen campaign backlog.
- In a two-side replay on Linux, source and exported pack matched byte for byte. At tick 211 a reserve filled the withdrawing ship’s slot. The other side withdrew at tick 422. Campaign time stayed at minute zero.
- In disposable copies, allowing an extra active ship failed three checks, testing the centre alone for exit failed one and bypassing the clock freeze failed two. Each run exited 1.
- The [fixture policies](src/battle/FLOW.md#provisional-choices-for-review) require explicit reserve decisions. Local conclusions retain campaign locks. Save files, base content and the playable voyage are unchanged.

## M03.04 verification · 2026-12-14

- Base `7979c2d`, branch `feat/M03-04-tactical-damage`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,556 checks. The full suite passed 1,598. All five original checksums matched. Windows x86-64 cross-export succeeded.
- The [80 combat checks](tests/battle/test_tactical_combat.gd) cover invalid definitions, resource limits, swept contacts, shield behaviour, overkill and controller visibility. Reversing spawn and order submission produced identical replay records. A pulse in flight resolved once after its source was disabled.
- Source and exported pack on Linux produced byte-identical samples for a six-pulse encounter and four shield modes. In disposable copies, removing ammo consumption failed eight checks, bypassing the slot arc failed one and bypassing the directional shield arc failed one. Each run exited 1.
- [Provisional rules](src/battle/COMBAT.md#condition-and-review-assumptions) use test-only effects. Zero hull removes a participant locally. The campaign, save schema, base content and playable interface are unchanged.

## M03.03 verification · 2026-12-14

- Base `31ff8dd`, branch `feat/M03-03-fleet-orders`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,476 checks. The full suite passed 1,518. Five original checksums matched. Windows cross-export succeeded.
- The [87 order checks](tests/battle/test_fleet_orders.gd) cover command authority, stale orders, observer isolation, escort and range keeping. A 20-ship replay with reversed group input produced the same controller view. Two autonomous ships held 2.50 m of hull clearance and resumed their original orders.
- Source and exported pack on Linux produced identical traces for override release, safety interruption and contact loss. In disposable copies, putting group orders first failed three checks, exposing hidden contacts failed four, and suppressing interruption feedback failed one. Each run exited 1.
- Groups are fixed at setup. A trusted simulation caller supplies live contacts. Doctrine values are provisional. No tactical UI, firing, damage or retreat resolution is connected. Campaign saves are unchanged.

## M03.02 verification · 2026-12-14

- Base `3a8fa09`, branch `feat/M03-02-tactical-motion`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,389 checks and the full suite passed 1,431. The five original checksums matched. Windows cross-export succeeded.
- The [64 motion checks](tests/battle/test_tactical_motion.gd) exercise deployed ships in an active encounter. Equal thrust stopped 1,000 kg and 2,000 kg fixtures at 89.50 m and 179.50 m respectively. Head-on and crossing passes maintained more than 2 m of hull clearance. An unavoidable high-speed crossing stopped at first contact.
- Source and exported pack produced identical braking, turning and passing traces on Linux. In disposable copies, ignoring mass when braking failed two checks, instant rotation failed three and disabling avoidance failed six. Each run exited 1.
- Profiles, prediction distances and contact behaviour are provisional. This headless step leaves navigation, campaign saves and input unchanged. No fleet orders, tactical UI, damage or result service is connected.

## M03.01 verification · 2026-12-14

- Base `07d1d0f`, branch `feat/M03-01-encounter-reservations`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,325 checks and the full suite passed 1,367. The five originals matched their checksums and the Windows cross-export succeeded.
- The [106 encounter checks](tests/battle/test_encounters.gd) cover conflicting and independent reservations, allied fleets, manual choices, deterministic replay, pre-activation cancellation and save boundaries. In disposable copies, adding an extra slot failed 13 checks and bypassing participant locks failed seven. Both exited 1.
- A seed 42 experiment with two allied fleets of 13 and 11 against 26 ships deployed 20 on each side, leaving four and six reserves. Source and exported pack produced identical reports. The default cap and automatic rotation are provisional.
- The Cinder test supplies a registered opponent only in its own world. The live voyage still has an unresolved signal. No tactical scene, movement or outcome service is connected. Existing saves and content are unchanged.

## Galaxy and navigation

| Task | State | Scope |
| --- | --- | --- |
| M02.01 | [Merged in PR #8](https://github.com/Isolatar/Veyrspan/pull/8) | Load and validate the [ten-system fixture](docs/starter-scenario.md) and preserve the campaign on disk. |
| M02.02 | [Merged in PR #9](https://github.com/Isolatar/Veyrspan/pull/9) | [Seeded systems and bodies](docs/galaxy-generation.md), authored factions and validated starting conditions. |
| M02.03 | [Merged in PR #10](https://github.com/Isolatar/Veyrspan/pull/10) | [Free-coordinate travel](docs/hyperspace.md), storm estimates, arrival, cancellation and save continuation. |
| M02.04 | [Merged in PR #11](https://github.com/Isolatar/Veyrspan/pull/11) | [Fleet logistics](docs/fleet-logistics.md), low reserves, stranding and resupply. |
| M02.05 | [Merged in PR #12](https://github.com/Isolatar/Veyrspan/pull/12) | [Local movement](docs/local-navigation.md), docking, station access and spatial encounter detection. |
| M02.06 | [Merged in PR #13](https://github.com/Isolatar/Veyrspan/pull/13) | [Command map](docs/command-map.md), sensor observations, route preview, time controls and outliner. |

## M02.06 verification · 2026-12-14

- Base `89d7391`, branch `feat/M02-06-command-map`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,219 checks. The full suite passed 1,261. All five original checksums matched. The Windows cross-export succeeded.
- [Observation tests](tests/sim/test_observations.gd) cover free previews, Rivet storm costs, hidden information, survey persistence, contact ageing and [schema 7](tests/fixtures/saves/v7.json). Bypassing local sensor range in a disposable checkout failed three checks and exited 1.
- [Input tests](tests/ui/test_command_map.gd) cover keyboard and mouse orders, cancellation, docking and resume. With the exported data pack on Linux, F9 and Load voyage restored the same paused flight at minute 30 with 58.50 fuel. The Kestrel docked at Orchard Port at minute 307.
- Reviewed rendered title, galaxy, system and contact screens with Mesa software OpenGL. The [guide](docs/command-map.md) records provisional tuning and limits. PR #13 subsequently merged.

## M02.05 verification · 2026-12-14

- Base `ed44e7d`, branch `feat/M02-05-local-navigation`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,174 checks. The full suite passed 1,199. All five original checksums matched and the Windows cross-export succeeded.
- The [99 local checks](tests/sim/test_local_navigation.gd) cover fixed and generated systems, hostile access, cancellation, resupply and [schema 6](tests/fixtures/saves/v6.json). The Kestrel reached Pale Orchard at minute 300, reloaded mid-approach and arrived at the berth at minute 307 before an explicit docking order.
- At Cinder a fast crossing stopped at 2,400 km on minute 889. Requiring the destination to lie inside the region in a disposable checkout failed four checks and exited 1.
- Distances, speed, docking radius, static encounter geometry and local upkeep assumptions are provisional. The controller policy is a trusted input. No map UI, live diplomacy, market purchase or tactical battle is included.

## M02.04 verification · 2026-12-14

- Base `8a3eed4`, branch `feat/M02-04-fleet-logistics`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core passed 1,075 checks. The full suite passed 1,100. All five originals matched their checksums and the Windows cross-export succeeded.
- The [79 logistics checks](tests/sim/test_fleet_logistics.gd) include 1,000 short routes with a reload. Together they used 3 fuel over 1 LY and 1,000 minutes of upkeep. Discarding supply remainders in a disposable checkout failed 20 checks and exited 1.
- The 20 LY test exhausted the tank exactly. A transfer of 9 fuel and 2 supplies restored 3 LY of clear-space range. Failed transfers left both balances unchanged. Replaying after reload could not debit stock twice.
- [Schema 5](src/persistence/README.md#schema-and-migration-log) retains fractional upkeep. Older fixtures are unchanged. The trusted caller supplies and owns the source inventory. Docked upkeep, advisory supply exhaustion and warnings at 2 LY or 2 supply days are provisional. No live rescue service, market or map UI is included.

## M02.03 verification · 2026-12-14

- Base `1a38c7d`, branch `feat/M02-03-hyperspace-routes`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. The core suite passed 996 checks. The full suite passed 1,021 checks. All five originals matched their checksums. The Windows cross-export succeeded.
- The [84 navigation checks](tests/sim/test_hyperspace.gd) cover direct and off-system targets, detours, rejected orders, cancellation, clock boundaries, save validation and a generated campaign on disk. The 5 LY trip to Pale Orchard took 300 minutes. Cancelling halfway left 52.5 fuel. Deliberately resetting the remainder in a disposable checkout failed three checks with exit 1.
- The [schema 4 flight](tests/fixtures/saves/v4.json) resumed inside a known storm and arrived at minute 420 with 36 fuel. Advancing in one step or 500 one-minute steps produced the same events and hash. The three earlier fixtures are unchanged.
- Travel is headless and limited to the single Kestrel. Speed and storm pricing remain provisional. Tests supply observations. Map controls and live sensors belong to M02.06.

## M02.02 verification · 2026-12-13

- Base `97ab1bb`, branch `feat/M02-02-seeded-galaxy`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. Core-only passed 912 checks and the full suite passed 937. Five design originals matched their checksums.
- [Generation tests](tests/sim/test_galaxy_generation.gd) validated 100 seeds for each of 30, 75, 150, 300 and 500 systems. All 500 starts passed. Reducing minimum spacing to 3 LY in a disposable checkout caused all 500 seed checks to fail and exit 1.
- The Windows cross-export succeeded. Running seed 42 from its data pack with the Linux editor reproduced the same world hashes at all five sizes. The first two save fixtures are unchanged.
- [Benchmark results](docs/galaxy-generation.md#verification-and-measurements) cover headless startup only. These are internal presets. No travel, UI controls or shipping performance claims are included.

## M02.01 verification · 2026-12-13

- Base `ae61411`, branch `feat/M02-01-starter-galaxy`. Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. The [scenario suite](tests/sim/test_starter_scenario.gd) adds 67 checks. The core-only run passed 360 checks and the full suite passed 385.
- The independent mercenary starts at Hearth with one Kestrel, 8,000 CR, 40 crew, 60 fuel, 25 supplies and no property or territory. Pale Orchard is 5 LY away. The same-system case and 9 LY failed as expected. Exactly 8 LY passed.
- Reversing input arrays preserved the hash. Saving an edited map and restoring it retained the changed coordinates. The original M01 save fixture remains unchanged.
- The menu still starts empty. The fixture uses provisional coordinates and resources. No navigation, production economy, fitting or contract simulation is active.

## Foundation

| Task | State | Scope and acceptance evidence |
| --- | --- | --- |
| M01.01 | [Merged in PR #1](https://github.com/Isolatar/Veyrspan/pull/1) | Pinned engine, repository layout, preserved baseline, setup, menu and smoke checks. See verification below. |
| M01.02 | [Merged in PR #2](https://github.com/Isolatar/Veyrspan/pull/2) | WorldState, persistent IDs, references and ownership distinctions. Reject duplicate IDs, dangling references and conflicting fleet membership. |
| M01.03 | [Merged in PR #3](https://github.com/Isolatar/Veyrspan/pull/3) | Validate commands, commit atomically and emit events. Replays must have no duplicate effects. |
| M01.04 | [Merged in PR #4](https://github.com/Isolatar/Veyrspan/pull/4) | Integer-minute clock, ordered events and named random streams. Verify pause and deterministic replay. |
| M01.05 | [Merged in PR #5](https://github.com/Isolatar/Veyrspan/pull/5) | Validate content schemas and references. Extend the runner with headless domain fixtures. |
| M01.06 | [Merged in PR #6](https://github.com/Isolatar/Veyrspan/pull/6) | Versioned save envelope, safe replacement, recovery and round-trip tests. |
| M01.07 | [Merged in PR #7](https://github.com/Isolatar/Veyrspan/pull/7) | Keep the world across menu changes, exercise session recovery and launch a Windows export in CI. |

[Foundation CI](https://github.com/Isolatar/Veyrspan/actions/runs/49171511891) passed on the merged commit. See PR #7 for Windows release launch evidence. No release tag has been created.

## M01.07 verification · 2026-12-13

- Base `af85ac1`, review branch `feat/M01-07-session-windows`. See the [session contract](src/app/README.md), [session tests](tests/app/test_session.gd), [scene checks](tests/run.gd) and [export instructions](README.md#windows-smoke-export).
- Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. The core-only suite passed 293 checks. `bash tools/smoke.sh --export-windows` passed 318 checks, verified all five originals, imported, launched, validated the catalogue and produced the Windows release files.
- Two menu open and close cycles retained the application, session, campaign identity, hash and duplicate-command guard. Simulated Enter and a left click each triggered Exit once. Forcing a new session on each scene change in a disposable checkout caused four failures and exit 1.
- The Windows data pack reached the menu with the matching Linux release executable in an isolated directory. The Windows CI job separately runs the packaged executable on Windows. See the review PR for hosted results. Rendering, installer behaviour and power-loss durability remain outside this headless check.

## M01.06 verification · 2026-12-13

- Base `93e1d7d`, review branch `feat/M01-06-versioned-saves`. See the [save contract](src/persistence/README.md), [schema 1 fixture](tests/fixtures/saves/v1.json) and [tests](tests/persistence/test_saves.gd).
- Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. The core-only run passed 268 checks. `bash tools/smoke.sh` passed 274 checks including 67 save checks, imported and launched the project, validated the sample catalogue and verified all five design originals.
- Two separate Godot processes saved and reloaded the paused fixture. Resuming both produced identical event logs, the same next economy draw (`1870771340`) and matching campaign hashes before and after advancing.
- Blocking each staging path left both existing generations unchanged. A corrupt primary recovered from backup without changing the damaged file. An unsupported schema blocked both fallback and overwrite.
- Storage is synchronous and tested on Linux. Windows replacement behaviour, power loss and session integration remain unverified. Schema 1 is the first format. There are no released older saves to migrate.

## M01.05 verification · 2026-12-13

- Base `d5c4264`, review branch `feat/M01-05-content-registry`. See the [schema](docs/content-schema.md) and [registry tests](tests/content/test_content_registry.gd).
- Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. The core-only run passed 201 checks and the full suite passed 207, including 55 content checks. All five design originals matched their checksums.
- The CLI accepted three definitions and rejected the invalid catalogue with four diagnostics. A file larger than 1 MiB exited 1. Missing CLI input exited 2. Weakening the negative quantity guard in a disposable copy caused two failures and exit code 1.
- Tested trusted placeholder commodities and cargo manifests only. No production definitions, campaign integration, save format or mod loading were added.

## M01.04 verification · 2026-12-13

- Base `8f38624`, review branch `feat/M01-04-campaign-time`. See the [clock contract](src/core/README.md#campaign-time-and-scheduled-work) and [tests](tests/core/test_campaign_time.gd).
- Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. The core-only run passed 146 checks. `bash tools/smoke.sh` passed 152 checks including menu coverage, imported and launched the project, and verified all five original documents.
- Two separate Godot processes using seed 12345 dispatched a ship assignment at minute 8. Advancing 20 minutes at once or in steps of 2, 6, 1 and 11 produced identical events and campaign hashes. Reversing priority order in a disposable copy failed two checks and exited 1.
- Time is driven by trusted simulation calls. No speed controls, gameplay update systems or save files are included. Replay evidence applies to the pinned build.

## M01.03 verification · 2026-12-13

- Base `4912a5a`, review branch `feat/M01-03-commands`. See the [command contract](src/core/README.md#commands) and [tests](tests/core/test_commands.gd).
- Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. The core-only run passed 100 checks. `bash tools/smoke.sh` passed 106 checks including the project and menu, verified all five document checksums, imported assets and launched headlessly.
- A disposable copy with the committed-ID guard disabled failed five checks and exited with code 1.
- The fixture assigns ships in one batch. No rewards or other gameplay systems exist yet. Accepted IDs live in memory with the world. M01.04 supplies time and M01.06 must preserve revisions and replay protection across loads.

## M01.02 verification · 2026-12-13

- Base `2671a3e`, review branch `feat/M01-02-world-state`. See the [domain contract](src/core/README.md) and [fixtures](tests/core/test_world_state.gd).
- Godot `4.7.2.stable.official.ed1daf0bf` on Debian 13 x86-64. The core-only command passed 45 checks without a scene or imported assets. Coverage includes 1,000 generated ship IDs, explicit collisions, bad references, rejected assignments, detached reads and changes of sovereignty.
- `bash tools/smoke.sh` verified the five original documents, completed editor import and launch, and passed all 51 checks including the six existing project and menu checks.
- In a disposable copy, disabling the membership guard caused five failures and exit code 1.
- No UI or save format changed. The records cover identity and relationships only. No campaign session, command processing, clock or persistence is active.

## M01.01 verification · 2026-12-13

- Repository [Isolatar/Veyrspan](https://github.com/Isolatar/Veyrspan), public. Base commit `7457107`. Review branch `feat/M01-01-project-foundation`.
- Godot `4.7.2.stable.official.ed1daf0bf`, standard Linux x86-64, Debian 13 cloud environment, 3 virtual CPUs and 8 GiB memory limit. Software OpenGL via Mesa llvmpipe. This is a functional check only.
- `bash tools/smoke.sh` passed locally. Five DOCX checksums matched, editor import and three-frame launch succeeded, and all six runner checks passed. In a disposable copy a changed title produced one failure and exit code 1 as expected.
- Graphical launch showed the mark, title and focused Exit control. Enter closed the application. The virtual display could not change V-Sync. No rendering benchmark was performed.
- Windows execution, target hardware selection, save tests and exports remain unverified. The hosted smoke check passed on PR #1. The Linux smoke check does not establish Windows readiness.
