# VEYRSPAN — Development Implementation Plan

DEVELOPMENT ROADMAP / VERSION 1.0

A dependency-led plan for building the Godot 4 space sandbox progressively, from an empty repository to a tested Steam Early Access release.

## Purpose and authority

Complements the Master Game Design Document (GDD), Technical Design Document (TDD), Game Content Bible and UI/UX Specification, all V1.0. Confirmed product choices remain unchanged; engineering tasks, targets and release gates are proposed. This is a delivery plan, not a Codex prompt or a commitment to dates.

## Contents

| Section                                              | Page |
|---|---|
| [01 Delivery strategy and dependency map](#section-01) | 2 |
| [02 Repository, GitHub and Codex workflow](#section-02) | 3 |
| [03 M01 \| Project foundation](#section-03) | 4 |
| [04 M02 \| Galaxy and navigation](#section-04) | 5 |
| [05 M03 \| Tactical combat foundation](#section-05) | 6 |
| [06 M04 \| Ship and fleet management](#section-06) | 7 |
| [07 M05–06 \| Economy and player progression](#section-07) | 8 |
| [08 M07–08 \| Contracts, exploration and faction AI](#section-08) | 9 |
| [09 M09–10 \| Technology and private industry](#section-09) | 10 |
| [10 M11–12 \| Colonies, politics and intelligence](#section-10) | 11 |
| [11 M13 \| Long-term simulation and automation](#section-11) | 12 |
| [12 M14–15 \| Commercial preparation and Early Access](#section-12) | 13 |
| [13 Testing, performance and release controls](#section-13) | 14 |
| [14 Risk register and first development handoff](#section-14) | 15 |

Status: planning baseline. Veyrspan is the approved project name; commercial title clearance remains pending. No repository, code, build, benchmark or Steam submission has been verified by this document.

<a id="section-01"></a>

## 01 · Delivery strategy and dependency map

Build one small working sandbox first. Preserve the full vision by stabilising domain contracts before adding new content or complexity.

| Delivery stage               | Milestones / TDD gate       | Outcome                                                 |
|------------------------------|-----------------------------|---------------------------------------------------------|
| Foundation                   | M01 / TDD M1                | Headless simulation and versioned saves.                |
| Movement                     | M02 / TDD M2                | Seeded world, free hyperspace, local navigation.        |
| Battle                       | M03 / TDD M3                | Fleet orders and persistent battle outcomes.            |
| Fleet                        | M04 / TDD M4                | Refit, logistics, officers, recovery.                   |
| First playable               | M05–07 / TDD M5 (partial)   | Economy, progression, need-driven missions and salvage. |
| Autonomous sandbox           | M08–09 / TDD M6             | AI, membership, technology; close first playable gate.  |
| Economic and political scale | M10–12 / TDD M7–8 (partial) | Industry, colonies, governance and intelligence.        |
| Early Access                 | M13–15 / TDD M8             | Long-run stability, polish and commercial readiness.    |

### Dependency spine

M01 → M02 → M03 → M04 → M05 → M06 → M07 → M08 → M09 → M10 → M11 → M12 → M13 → M14 → M15. Content validation, accessibility, profiling and persistence run throughout. Each gate depends on the previous accepted gate; independent issues within a milestone may branch from the same accepted baseline. Do not postpone early save compatibility or deterministic fixtures until release.

### First playable vs commercial scope

First playable target: ten systems, three authored major factions and a funded hostile minor actor, eight hulls, twelve weapons, eight commodities, five contracts, up to 20 ships per fleet and a small colony/technology proof by M11. The opening combat/trade loop is playable after M07; the AI-driven prototype gate closes after M09, with colony ownership proven at M11. Full production targets remain conditional on measured performance and player feedback.

### Scope control

P = first playable; EA = Early Access; Later = full release or subsequent updates. Preserve no mandatory victory, immortal player, orders-only combat, fixed starting faction lore, optional crises and free travel. Tactical ground combat, scenario editor and broad mechanics modding are deferred. No new feature may silently change an approved design decision.

<a id="section-02"></a>

## 02 · Repository, GitHub and Codex workflow

Use one private GitHub repository initially. The exact remote, owner, Godot version and developer hardware are not yet specified; record them before M01 is accepted.

### Repository baseline

project.godot \| src/core/ \| src/sim/ \| src/battle/<br>
src/persistence/ \| src/ui/ \| content/base/ \| tests/<br>
tools/ \| docs/ \| .github/workflows/ \| AGENTS.md

Keep source documents in docs/design/ and maintain concise Markdown decision records, issue IDs and a content schema reference in the repository. Keep generated .godot/ cache, exports, local credentials and private logs out of Git. Track source asset licences and use Git LFS only if binary size warrants it.

| Workflow step | Required practice                                                                                                                                                             |
|---------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Issue ready   | One task ID, outcome, dependencies, scope exclusions, files/systems affected, acceptance checks and test fixture.                                                             |
| Branch        | Start from accepted main; branch feat/Mxx-task or fix/Mxx-task. Keep changes small and avoid unrelated formatting/refactors.                                                  |
| Codex session | Supply repository, task ID, relevant design sections and existing tests. Inspect current code first; implement one task and report changed files, tests and unresolved risks. |
| Review        | Inspect diff, ensure no invented dependencies or design drift, run tests locally or in CI. Review licensing and any schema changes.                                           |
| Merge         | Merge only after green required checks and human review. Record decisions, update changelog and tag the playable gate; never force-push main.                                 |
| Recovery      | Revert a faulty merge; preserve saves and migration fixtures. Restore from known-good tag if a gate regresses.                                                                |

### Definition of done (all tasks)

Acceptance tests pass; invalid inputs fail safely without partial mutation; save compatibility and observer permissions checked where relevant; UI errors are actionable; documentation and tests updated; no hidden workarounds or unexplained failures. If execution is unavailable, mark tests not run and do not accept the gate.

### GitHub and Codex prerequisites

User creates or selects the repository and explicitly grants Codex access via supported connection. Verify repository visibility and branch permissions in the intended environment. Use issue-level sessions, not a single instruction to generate the game. No prompts or remote changes are included in this plan.

<a id="section-03"></a>

## 03 · M01 \| Project foundation

P \| TDD sections 01–03, 13–16. No other milestone starts until the foundation is testable.

| Task / prerequisites | Implementation output                                                                                           | Acceptance evidence                                                                   |
|----------------------|-----------------------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------|
| 01.01 / none         | Pin Godot 4 version, GDScript, project shell, Git and documentation; define OS/toolchain and dependency policy. | Clean clone imports and launches; version and dependency list recorded.               |
| 01.02 / 01.01        | Create WorldState, stable ID registry, entity references, owner/controller/sovereign distinction.               | Unique IDs; orphaned refs and duplicate fleet membership rejected.                    |
| 01.03 / 01.02        | Command envelope, validation, atomic commit, revisions and event output.                                        | Rejected or repeated command does not change state or duplicate rewards.              |
| 01.04 / 01.03        | Integer minute clock, Gregorian date, scheduled event order and named RNG streams.                              | Pause stops clock; same seed/commands give same campaign hash.                        |
| 01.05 / 01.04        | Content registry, schema and reference checks; fixture loader and headless harness.                             | Invalid IDs, negative quantities and illegal references fail with useful diagnostics. |
| 01.06 / 01.05        | Versioned save envelope, atomic writes, backup recovery, round-trip test.                                       | Reload reproduces canonical state; failed save leaves previous save valid.            |
| 01.07 / 01.06        | Minimal menu, session composition root, CI checks and Windows smoke export.                                     | Headless tests run from clean clone; shell opens and closes without resetting world.  |

### Verification gate

Tag M01 only after clean import, headless tests, state round-trip and basic export succeed. Document actual commands and exact engine version.

### Scope boundary

No tactical combat, finished art, procedural economy or Steam SDK. Use trusted placeholder data; never couple state mutation to a scene.

<a id="section-04"></a>

## 04 · M02 \| Galaxy and navigation

P \| TDD sections 03–04, 12; UI/UX sections 03–05. Implement navigation before combat.

| Task / prerequisites | Implementation output                                                                                              | Acceptance evidence                                                                                       |
|----------------------|--------------------------------------------------------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------|
| 02.01 / M01          | Load ten-system Content Bible fixture: coordinates, bodies, stations, faction ownership and opening player record. | One Kestrel at Hearth; 8,000 CR, 40 crew, 60 fuel, 25 supplies; no territory; valid route to safe market. |
| 02.02 / 02.01        | Seeded star/body generation using authored faction definitions and configurable supported presets.                 | 100 seeds per enabled preset validate unique IDs, spacing and reachable starts.                           |
| 02.03 / 02.02        | Hyperspace route planner; direct travel through arbitrary coordinates, hazard estimates, arrival and cancellation. | No compulsory hyperlanes; destination reached at correct time; cancel preserves spent fuel.               |
| 02.04 / 02.03        | Fuel/supplies accounting with remainders; low reserves, stranded state and resupply hook.                          | Repeated short routes cannot exploit rounding; insufficient fuel handled safely.                          |
| 02.05 / 02.04        | Local movement, docking/service access and spatial encounter detection.                                            | Fast fleets cannot skip encounter checks; hostile docking rejected correctly.                             |
| 02.06 / 02.05        | Sensor observations and map/system read-only projections; route preview, time controls and outliner.               | Preview costs no fuel; unknown ships not revealed; save/load restores routes and time.                    |

### Verification gate

Player starts, plots course, moves through free hyperspace, docks, cancels a route and reloads mid-travel. Repeat the same seed to verify deterministic state.

### Scope boundary

The ten-system fixture is the default test environment, not the eventual maximum galaxy. Advanced fog decay and trade overlays mature in M12.

<a id="section-05"></a>

## 05 · M03 \| Tactical combat foundation

P \| TDD sections 05–06; UI/UX section 06. Use placeholder silhouettes and a bounded 2D combat scene.

| Task / prerequisites | Implementation output                                                                            | Acceptance evidence                                                                   |
|----------------------|--------------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------|
| 03.01 / M02          | Encounter reservation and state machine; deployment cap, reserve list and participant snapshots. | A ship cannot join two encounters; symmetric configurable caps applied.               |
| 03.02 / 03.01        | Fixed-step acceleration, braking, turn rate, speed cap and avoidance.                            | Known braking fixture matches tolerance; ships do not instant-turn or teleport.       |
| 03.03 / 03.02        | Fleet/group/ship orders and doctrine precedence, targeting and movement AI.                      | Individual override works; safety interruption is visible; no manual piloting.        |
| 03.04 / 03.03        | Hardpoints, firing arcs, weapon range, projectiles and shield/armour/hull damage.                | Different shield types and damage profiles follow data; no negative HP/ammo.          |
| 03.05 / 03.04        | Retreat, reinforcement, victory/defeat conditions and combat time controls.                      | Reserves count once; retreat exits validly; campaign clock frozen in active battle.   |
| 03.06 / 03.05        | BattleResult commit, bounded campaign duration, after-action UI and basic auto-resolution.       | Duplicate result cannot duplicate losses, XP or wrecks; both modes respect ownership. |
| 03.07 / 03.06        | Tactical UI group selection, contextual orders, pause, visible feedback and stress harness.      | Complete 20-ship-per-side fixture; record frame times and AI behaviour.               |

### Verification gate

Play battle from campaign encounter through results and save/load. Compare controlled auto-resolve fixtures against tactical outcomes; all result invariants pass.

### Scope boundary

Full 100-ship deployment, carrier complexity and final combat effects are not acceptance criteria here. Test larger caps incrementally and expose only supported presets.

<a id="section-06"></a>

## 06 · M04 \| Ship and fleet management

P \| TDD section 07; UI/UX sections 07–08. Make ships persistent possessions rather than interchangeable unit counts.

| Task / prerequisites | Implementation output                                                                             | Acceptance evidence                                                                        |
|----------------------|---------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| 04.01 / M03          | Import eight hulls and twelve weapons from Content Bible; validate slots, costs and default fits. | Illegal fits rejected; starter Kestrel loadout fits all budgets.                           |
| 04.02 / 04.01        | Ship purchases, sales, transfers, ownership and fleet roster.                                     | Funds, inventory and rights validated atomically; government assets restricted.            |
| 04.03 / 04.02        | Crew numbers, experience, officer records, assignment and flagship bonuses.                       | One officer per post; crew losses/recruits affect experience; lost flagship bonus removed. |
| 04.04 / 04.03        | Command-load calculation, battle groups, templates and fuel/supply endurance.                     | Command overload explains penalties; group/template actions respect permissions.           |
| 04.05 / 04.04        | Routine repair, persistent faults and specialist restoration jobs.                                | Ordinary repair retains permanent faults; paid restoration removes eligible fault.         |
| 04.06 / 04.05        | Basic automated and detailed salvage; recoverable hulls and component stock.                      | Wreck depleted once; cargo limits and costs respected; identity retained where applicable. |
| 04.07 / 04.06        | Fighter squadron automation/manual orders using test carrier; full carrier content later.         | Manual recall overrides doctrine; replenishment consumes supplies; losses recorded.        |

### Verification gate

Player buys or recovers a second ship, fits it, assigns crew/flagship, fights, repairs and reloads with damage and identity preserved.

### Scope boundary

Fleet logistics remain fuel plus general supplies; no separate strategic ammunition or food upkeep. Crew aggregate, named officers only. Full capture and defeat recovery follow in M06–07.

<a id="section-07"></a>

## 07 · M05–06 \| Economy and player progression

P \| TDD sections 07–08; UI/UX section 09. M06 begins after M05 acceptance.

| Task / prerequisites | Implementation output                                                                  | Acceptance evidence                                                                         |
|----------------------|----------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------|
| 05.01 / M04          | Eight commodities, market stockpiles, prices, buy/sell spreads and tariffs.            | No negative stock; same trade cannot create credits; shortage raises price.                 |
| 05.02 / 05.01        | Daily production/consumption and reserved inputs; budgets and transaction ledger.      | Material balance reconciles opening stock, sources, sinks and closing stock.                |
| 05.03 / 05.02        | Physical freight shipments, arrival, cancellation, convoy destruction and resupply.    | Destroyed cargo never arrives; delivery applied once; fuel and supplies deducted.           |
| 05.04 / 05.03        | Trade UI with cost, stock, cargo capacity and timestamp; safe trade route fixture.     | Player trades profitably without fighting; invalid quantity rejected.                       |
| 06.01 / M05          | Backgrounds, XP events and skill tree, initially selected nodes from all six branches. | XP awarded once per valid outcome; skill prerequisites checked; ownership not level-gated.  |
| 06.02 / 06.01        | Faction reputation, commercial standing and personal relationships foundation.         | Relevant actions alter appropriate reputation; unrelated factions not arbitrarily affected. |
| 06.03 / 06.02        | Forgiving/standard/hardcore recovery; optional Ironman policy; immortal player.        | Flagship loss never permanently ends campaign; recovery costs/losses follow preset.         |
| 06.04 / 06.03        | Character UI and opening tutorial tasks with skip option.                              | New player can trade, resupply and inspect skill progression without developer help.        |

### Verification gate

M05: reconcile a month of market activity. M06: execute XP, skill selection and defeat recovery fixtures; save/load both completed and pending progression.

### Scope boundary

Prices and XP values are provisional. No unlimited AI replacement funds, arbitrary rewards or mandatory career. Introduce simple AI traders before full strategic AI.

<a id="section-08"></a>

## 08 · M07–08 \| Contracts, exploration and faction AI

P \| TDD sections 08, 11–12. Close the core sandbox loop and make factions credible autonomous actors.

| Task / prerequisites | Implementation output                                                                        | Acceptance evidence                                                                         |
|----------------------|----------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------|
| 07.01 / M06          | Need registry and five contract templates; escrow, expiry and cancellation state machine.    | Destroyed fuel convoy creates funded need; contract disappears or closes if need resolved.  |
| 07.02 / 07.01        | Accept and execute delivery, escort, hunt, survey and recover-wreck contracts.               | Each success validates actual world event; payment once; escrow refunded when appropriate.  |
| 07.03 / 07.02        | Exploration observations, ancient-site and wreck fixtures; salvage choices and cargo limits. | Unknown contents not exposed before survey; another salvager can exhaust wreck.             |
| 07.04 / 07.03        | Disabled/surrendered ships, boarding abstraction and contested capture.                      | Captured hull transferred atomically; no duplicate owner or free technology.                |
| 08.01 / M07          | Budget-driven faction planners: procure, trade, patrol, construct/reinforce and settle.      | No free ships or resources; competing AI actors can complete actual contracts.              |
| 08.02 / 08.01        | Standard relations/treaties, war/peace and military objectives; AI uses observer intel.      | No attacks in protected treaties without valid breach; hidden fleet not targeted magically. |
| 08.03 / 08.02        | Faction membership, rank, duties, salary, resignation and defection.                         | Private vs government ownership preserved; contested ships follow explicit transfer rules.  |
| 08.04 / 08.03        | Seeded campaign harness and operational logs.                                                | Ten-year unattended run across at least three seeds without invariant failures.             |

### Verification gate

M07: the player can complete the opening trade/combat/salvage loop. M08: AI can trade, fight, recover and compete without player input; save and reload a membership change.

### Scope boundary

Initially use the three founding major factions plus a funded hostile minor actor. Expand to the full authored roster only after AI behaviour is stable.

<a id="section-09"></a>

## 09 · M09–10 \| Technology and private industry

P/EA \| TDD sections 09–10, 14; Content Bible technology and industry catalogues. No conventional research tree.

| Task / prerequisites | Implementation output                                                              | Acceptance evidence                                                                        |
|----------------------|------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------|
| 09.01 / M08          | Discovery records, technology fragments, analysis and blueprint ownership.         | Recovered component can be sold, installed if compatible or analysed; no automatic unlock. |
| 09.02 / 09.01        | Reverse engineering and prototype jobs with time, staff, inputs and cancellation.  | Job consumes reserved inputs once; completed blueprint enables valid manufacture.          |
| 09.03 / 09.02        | Technology transfer through purchase, capture and espionage hooks; AI knowledge.   | Factions cannot manufacture unknown designs; transfer recorded and validated.              |
| 09.04 / 09.03        | Technology screen and first playable integration gate.                             | Capture → analyse → manufacture fixture passes; full opening loop playable.                |
| 10.01 / M09          | Private business ownership separate from sovereignty; licences, taxes and budgets. | Business survives territory transfer unless explicit confiscation; balances reconcile.     |
| 10.02 / 10.01        | Stationary construction queues, recipes, supply reservations and ship launch.      | Ship exists only after job completion; cancel releases remaining reservations.             |
| 10.03 / 10.02        | Mobile mining, refining, manufacturing, repair and shipyard capabilities.          | Mobile chain consumes real inputs; loss of factory halts work; no magical production.      |
| 10.04 / 10.03        | Automated trade and industry UI, manager budgets, alerts and exceptions.           | Player can operate profitable business without owning territory or manual daily actions.   |

### Verification gate

M09: first playable technology proof. M10: a player-owned industrial chain produces a vessel with traceable resources, costs and duration; run a stationary vs mobile production fixture.

### Scope boundary

Mobile industry is limited at EA initially; additional production classes and nomadic civilisation scale follow benchmarking and balance. Technology designs remain predefined.

<a id="section-10"></a>

## 10 · M11–12 \| Colonies, politics and intelligence

EA \| TDD sections 10–12; UI/UX sections 10–12. Introduce territorial power without losing personal fleet gameplay.

| Task / prerequisites | Implementation output                                                                | Acceptance evidence                                                                             |
|----------------------|--------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------|
| 11.01 / M10          | Colony founding, outposts, building slots, population, stability and infrastructure. | No free population or construction; slots and workforce enforce capacity.                       |
| 11.02 / 11.01        | Sovereignty, claims, independence and government policies with evolving identity.    | Ownership distinct from claims; declared independence creates valid diplomatic state.           |
| 11.03 / 11.02        | Governors and admirals, budgets, patrol/defend/trade missions and player overrides.  | Delegated actions follow rights and budgets; exceptions visible and reversible.                 |
| 11.04 / 11.03        | Abstract invasions, orbital superiority, occupation and resistance.                  | Capture requires valid conditions; transfer committed once; private businesses remain distinct. |
| 12.01 / M11          | Dynamic fog, observer-scoped intelligence, last seen timestamps and decay.           | AI and UI cannot read hidden state; stale reports persist without live tracking.                |
| 12.02 / 12.01        | Agents, reconnaissance, espionage jobs, detection and consequences.                  | Operation cost/time and risk accounted; result respects observed information.                   |
| 12.03 / 12.02        | Named leaders, political groups, loyalty and policy-driven stability.                | Policy changes influence relevant groups; notifications explain consequences.                   |
| 12.04 / 12.03        | Diplomacy, colony, intelligence and government screens; accessible batch controls.   | Player can delegate colony and fleet management while commanding personal fleet.                |

### Verification gate

M11: found and develop a small colony, delegate patrols and demonstrate abstract invasion. M12: complete intelligence and political state scenarios including stale reports and a failed operation.

### Scope boundary

No district-level city building, deep treaty clauses or individual population simulation. Tactical ground battles deferred; keep strategic invasion result interface extensible.

<a id="section-11"></a>

## 11 · M13 \| Long-term simulation and automation

EA \| TDD sections 11–16. Long campaigns must remain coherent without scripted rubber-banding.

| Task / prerequisites | Implementation output                                                                                  | Acceptance evidence                                                                                |
|----------------------|--------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------|
| 13.01 / M12          | Civil war trigger model and deterministic transfer of colonies, ships, officers, contracts and claims. | Loyalists and breakaway entity own valid disjoint assets; no duplicate money or fleets.            |
| 13.02 / 13.01        | Emergent conflicts and optional crisis registry; intensity and disabled setting.                       | Disabled crises never trigger; no active living alien empire or forced victory.                    |
| 13.03 / 13.02        | History log, battle honours, officer succession and statistics; archive old events.                    | Records persist after asset destruction; player remains immortal; NPC replacement valid.           |
| 13.04 / 13.03        | Manager exception alerts, budget priorities, delegation dashboard and late-game fleet controls.        | 100-ship roster grouped/batch managed without hidden orders or ownership violations.               |
| 13.05 / 13.04        | Long-run tests: multiple seeds, economic recovery, bankruptcies and political fragmentation.           | 100-year runs complete with no invariant failure; record faction viability and causes of collapse. |
| 13.06 / 13.05        | Content mod manifests, dependency/version validation and restricted extension hooks.                   | Valid content mod loads; invalid dependency fails safely; missing save mod reported.               |
| 13.07 / 13.06        | Stress performance and retention budgets, save migration fixtures and crash recovery.                  | Measure actual reference hardware; disable or reduce unsupported sizes and caps.                   |

### Verification gate

Stable multi-seed campaign simulations; player can lose power and rebuild, use delegation and disable crises. Civil war and mod compatibility regression suites pass.

### Scope boundary

EA may contain limited crises, politics and modding. Full mechanics API, scenario editor and tactical ground warfare are later projects; maintain interfaces now, not entire implementations.

<a id="section-12"></a>

## 12 · M14–15 \| Commercial preparation and Early Access

EA \| Release candidate only after core features work. Do not treat a Steam upload as proof of commercial readiness.

| Task / prerequisites | Implementation output                                                                                | Acceptance evidence                                                                       |
|----------------------|------------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------|
| 14.01 / M13          | Replace placeholders with original/licensed 2D sprites, effects, music and UI assets.                | Asset register lists origin, licence and attribution; no copied franchise content.        |
| 14.02 / 14.01        | Tutorial, tooltips, settings, input remapping, scaling, status icons and readable UI.                | Usability tasks pass without developer coaching; settings persist.                        |
| 14.03 / 14.02        | Balance opening, mid-game and delegation; tune economy, AI and auto-resolution.                      | Playtest reports include friction and fixes; repeated exploits not left unresolved.       |
| 14.04 / 14.03        | Optimise stress scenarios, crash reporting (opt-in where relevant), saves and installer/export.      | Reference-PC benchmark report; stable clean Windows install; recovery and upgrade tested. |
| 15.01 / M14          | Verify title, rights, storefront account, current Steam requirements, build/depot setup and pricing. | Human approval of store claims, licences, supported hardware and release scope.           |
| 15.02 / 15.01        | Prepare store assets, truthful screenshots/trailer, supported languages, feedback and issue process. | Marketing reflects working build only; disclose planned vs available features.            |
| 15.03 / 15.02        | Closed playtest, release candidate tag, rollback build, save backup and changelog.                   | No open critical defects; known issues documented; full regression gate signed off.       |
| 15.04 / 15.03        | User-approved Steam submission and release, then monitor reports and prioritise fixes.               | Submission confirmed by actual platform; support and update process operational.          |

### Verification gate

Early Access acceptance: independent testers can complete the opening loop, build a fleet, use industry and faction progression, colonise, save/reload and recover from defeat. Confirm advertised galaxy sizes and caps by evidence.

### Scope boundary

No guaranteed launch date, price or content count. Steam account, submission, policies, commercial clearance of Veyrspan and commercial readiness must be verified separately before launch.

<a id="section-13"></a>

## 13 · Testing, performance and release controls

Every milestone needs automated evidence and a manual gameplay check. Proposed targets become release promises only after measurement and approval.

| Test suite / cadence        | Required checks                                                                                                                           |
|-----------------------------|-------------------------------------------------------------------------------------------------------------------------------------------|
| Every commit / PR           | Engine import, schema validation, deterministic unit tests, command/ownership/inventory invariants and basic save round-trip.             |
| Every gate                  | Relevant integration fixtures, manual playthrough, clean-clone smoke export, regression suite, design and licence review.                 |
| Nightly or milestone stress | Multiple seeds; 100-year unattended campaign when M13 ready; daily/monthly tick time, memory, entity growth and economic balance.         |
| Combat scale                | 20, 40, 60, 100 active warships per side plus fighters/projectiles; report p95/p99 frame time and CPU/memory on defined reference PC.     |
| Persistence                 | Save at travel, pending jobs, contracts, post-battle and political transfers; interrupted writes, old schema migration, missing mods.     |
| Accessibility / UX          | Keyboard and mouse, remapped controls, multiple resolutions/UI scales; no reliance on colour alone; time and cost previews; group orders. |
| Release candidate           | Clean Windows install, settings, full regression, long playtest, crash recovery and upgrade path; external playtest evidence.             |

### Provisional budgets

Aim for 60 FPS (16.7 ms average frame budget), p95 UI response under 100 ms, and stable campaign ticks at supported speed. Record worst-case and percentile values rather than averages alone. 500 systems, 10,000 persistent ships and 200 active warships are stress goals, not promises. Define CPU/GPU/RAM and measured save/load budgets before selling hardware claims.

### Gate report format

Gate ID; Git commit/tag; exact engine version; platform/hardware; test commands; pass/fail/not run counts; benchmark fixture and results; manual playtest findings; open defects; approval and rollback tag. Critical defects include data loss, broken saves, duplicated assets, unrecoverable progress and information leaks. A skipped test is not a pass.

<a id="section-14"></a>

## 14 · Risk register and first development handoff

Maintain a living risk register in the repository. Resolve high-risk assumptions with bounded experiments rather than expanding scope.

| Risk                           | Mitigation / trigger                                                                                                         |
|--------------------------------|------------------------------------------------------------------------------------------------------------------------------|
| AI/economy death spiral        | Conservation ledger and multi-seed unattended runs; investigate persistent shortages and insolvency before expanding galaxy. |
| Large combat bottleneck        | Profile 20-ship fixture early; scale by increments; stagger AI, pool effects, simplify rendering; reduce unsupported caps.   |
| Save corruption / schema drift | Versioned saves, atomic writes, backups, migrations and stable IDs from M01; preserve fixtures per release.                  |
| Cross-system bugs              | Atomic commands and event contracts; integrate civil war, capture, industry and diplomacy only after ownership tests.        |
| Scope / content overload       | Cap initial content to Bible fixture; prioritise repeatable gameplay; defer ground combat, scenario editor and extra assets. |
| Codex-generated regressions    | Small issues, inspect diffs, independent tests, no merge with unrun gates; maintain human approval and rollback.             |
| Commercial rights / platform   | Maintain provenance, verify commercial clearance of Veyrspan and applicable Steam rules, market only validated features.     |

### First work package: M01.01

Prerequisites: select GitHub repository, confirm access, choose and record exact Godot 4 stable version and target Windows development toolchain. Create only the project shell, repository folders, ignore rules, README, design baseline and minimal launch/CI smoke check. Do not implement combat, economy or content expansion in this issue. Acceptance: fresh clone imports, launches and runs smoke checks on the pinned engine; review diff and record tag or commit.

### Open decisions and handoff

Confirm repository identity, hardware, engine patch, test runner, save encoding, performance thresholds, final fixture coordinates/stockpiles, asset licences and price after relevant experiments. Existing design documents remain authoritative; all new sequencing, task IDs and gate thresholds here are proposals. Next deliverable is the initial Codex implementation instruction for M01.01, when requested. No code, repository changes or Codex prompts are created by this document.
