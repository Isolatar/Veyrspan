# VEYRSPAN — UI and UX Specification

INTERFACE DESIGN / VERSION 1.0

Screen architecture, player interaction flows, tactical command controls and accessibility requirements for the Godot 4 space sandbox.

## Purpose and authority

Companion to Master Game Design Document V1.0, Technical Design Document V1.0 and Game Content Bible V1.0. All confirmed gameplay choices remain intact. Layouts, keybindings, information priorities and interaction patterns are proposed UX decisions. No game code, asset pack or Codex prompt is included.

## Contents

| Section                                               | Page |
|---|---|
| [01 Experience principles and design system](#section-01) | 2 |
| [02 Global navigation and input](#section-02) | 3 |
| [03 Main menu, campaign creation and loading](#section-03) | 4 |
| [04 Galaxy map and strategic movement](#section-04) | 5 |
| [05 Local systems, docking and exploration](#section-05) | 6 |
| [06 Tactical deployment and battle command](#section-06) | 7 |
| [07 Fleet roster, logistics and officers](#section-07) | 8 |
| [08 Ship refitting, damage and salvage](#section-08) | 9 |
| [09 Markets, contracts and character progression](#section-09) | 10 |
| [10 Private industry, mobile construction and colonies](#section-10) | 11 |
| [11 Diplomacy, politics, intelligence and technology](#section-11) | 12 |
| [12 Notifications, delegation and campaign history](#section-12) | 13 |
| [13 Accessibility, settings and UI implementation](#section-13) | 14 |
| [14 Usability tests, release gates and handoff](#section-14) | 15 |

P = first playable; EA = Early Access target; Later = staged expansion. Veyrspan is the approved project name; commercial title clearance remains pending. Every layout and usability target requires implementation and player testing.

<a id="section-01"></a>

## 01 · Experience principles and design system

A captain should understand the immediate decision within seconds, yet be able to inspect the deeper simulation when needed. Preserve the personal-fleet perspective at every scale.

### Interaction principles

| Principle                | UI rule                                                                                                       |
|--------------------------|---------------------------------------------------------------------------------------------------------------|
| Accessible but deep      | Show the default action and outcome first; reveal formulas, modifiers and history on demand.                  |
| Player agency            | Never auto-spend, auto-declare war or auto-salvage valuable hulls without explicit rules or consent.          |
| Persistent identity      | Ships, people and property retain names and histories across screens.                                         |
| Knowledge integrity      | Separate confirmed observations, estimates, unknown values and expired reports. Never expose hidden AI state. |
| Scalable command         | Selection groups, batch orders, filters and delegation replace repetitive per-ship tasks.                     |
| Predictable consequences | Show cost, time, capacity, authority and risk before committing meaningful changes.                           |

### Visual tokens (proposed)

| Token              | Use / initial value                                                                            |
|--------------------|------------------------------------------------------------------------------------------------|
| Background / panel | Deep navy \#0C1521; raised panel \#172637; border \#34495C.                                    |
| Text               | Primary \#DCE6F1; secondary \#9DB4CA; disabled grey with reason tooltip.                       |
| Action / selection | Muted blue \#86B2D9; clear outline and selected-state text.                                    |
| Semantic status    | Teal for positive, amber for caution, muted coral for danger; always add icon/text.            |
| Typography         | Readable sans serif; 16 px body at 1080p, 20–24 px headings; scale adjustable.                 |
| Density            | 8 px spacing unit; 32 px minimum primary control height; expanded touch-like targets optional. |

Use original industrial 2D artwork and consistent iconography. Keep decorative noise outside controls. Faction colours are identity cues, not the sole indication of allegiance. Validate contrast before committing palette.

### Verification gate

A new player can identify active fleet, available credits, game time, current objective and selected entity without opening a second screen.

<a id="section-02"></a>

## 02 · Global navigation and input

One persistent campaign shell provides navigation, context and alerts. Screen changes preserve camera, selection and filters where valid.

### Shell and screen hierarchy

| Area            | Responsibility                                                                                                                                                  |
|-----------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Top bar         | Campaign date, pause/speed, credits, active fleet fuel/supplies, warnings.                                                                                      |
| Navigation rail | Galaxy, system, fleet, refit, market, contracts, character, industry, diplomacy, intel, technology, history. Context disables unavailable screens with reasons. |
| Workspace       | Map, table or inspector; one primary task at a time.                                                                                                            |
| Outliner        | Owned/controlled fleets, businesses, colonies, contracts and alert groups; click to focus, double-click to open.                                                |
| Context panel   | Selected object, known facts, actions, costs and requirements.                                                                                                  |
| Overlay/modal   | Confirmation, transaction, help, pause or settings. Escape closes topmost layer first.                                                                          |

### Proposed keyboard and mouse defaults

| Input               | Campaign / tactical action                                                                 |
|---------------------|--------------------------------------------------------------------------------------------|
| Left click / drag   | Select entity or box-select ships in battle; Shift adds/removes selection.                 |
| Right click         | Context-sensitive destination/target; issue only if an order is armed or unambiguous.      |
| Middle drag / wheel | Pan / zoom; optional WASD camera pan, not ship movement.                                   |
| Space / 1–4         | Pause or resume; speed presets, context-dependent (campaign or battle).                    |
| Ctrl+1–9 / 1–9      | Save/recall battle control groups; tactical speed uses alternate keys while groups active. |
| F / Tab / Esc       | Focus selection / cycle panels / back or pause menu.                                       |
| F1 / F5             | Context help / quicksave when eligible. Rebind all gameplay shortcuts.                     |

Resolve binding overlap by context: proposed tactical speed keys are minus/equals while numeric group recall is active. Text fields consume typing and suppress global hotkeys. Show actual bindings in tooltips; no direct ship piloting.

### Verification gate

Navigation and key remapping work without triggering unintended fleet orders or time acceleration.

<a id="section-03"></a>

## 03 · Main menu, campaign creation and loading

The first session should get the player into the frontier quickly, while advanced configuration remains available.

### Main menu and campaign setup

| Screen / stage | Controls and behaviour                                                                                                                          |
|----------------|-------------------------------------------------------------------------------------------------------------------------------------------------|
| Main menu      | Continue latest valid save, New Campaign, Load, Settings, Mods (when supported), Exit. Disable Continue if no valid save.                       |
| Basic setup    | Name, background, galaxy size, defeat preset, seed (random by default), crisis intensity; preview starting ship and difficulty.                 |
| Advanced setup | Resource abundance, faction aggression, pirates, ruins, deployment cap, starting faction roster drawn from authored identities; reset defaults. |
| Confirmation   | Summarise settings, single starting ship and no territory. Show experimental presets and hardware caveats; validate seed and content manifest.  |
| Generation     | Progress by generation stage; permit cancellation before session commit. If generation fails, retain setup and display recoverable error.       |
| Load campaign  | Save name, date, player assets, seed, build/schema, mods, timestamp; incompatibility reason, backup recovery and confirm deletion.              |

### Recommended defaults (proposed)

Medium 150 systems, normal resources/aggression/piracy, standard defeat and crises, 40 active warships per side if validated. P fixture uses ten systems and three major factions; expose only tested sizes/caps in shipping builds. All modes retain player immortality and no mandatory victory.

### Onboarding

Start at Hearth with a single Kestrel in the Content Bible fixture. Offer optional guided tasks: inspect ship, plot safe route, refuel, review a funded contract, trade, issue battle orders, salvage. Tutorial rewards must not create unaccounted resources. Skip, restart and context help are available.

### Save states

Autosave before battle and after committed outcome; show unobtrusive progress and failure notification. TDD proposes no active-battle saves initially. Do not promise quicksave during locked encounters. Confirm leaving a campaign with unsaved progress.

### Verification gate

A player can start or resume a valid campaign, skip onboarding and recover from an invalid save without losing an existing save.

<a id="section-04"></a>

## 04 · Galaxy map and strategic movement

The galaxy map is the default strategic workspace. Free hyperspace movement is represented as routes through continuous space, never compulsory hyperlanes.

![Conceptual Galaxy map layout showing major panels and controls.](media/image1.png)

Figure: low-fidelity layout, illustrative values and labels; not a functioning interface or final artwork.

### Interaction contract

| Action             | Response                                                                                                                                                     |
|--------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Select destination | Show course, distance in LY, estimated travel time, fuel/supplies, hazards, known stops and projected reserve. No claim of certainty for unexplored regions. |
| Confirm route      | Submit move order; preserve previous course if rejected. Offer queue/replace and cancel.                                                                     |
| Select contact     | Show known affiliation, last observed date, confidence and estimated composition, not hidden exact fleet strength.                                           |
| Change overlay     | Political influence, resources, trade, threats, sensors, diplomatic relations or ruins. Legend explains symbols and stale data.                              |
| Zoom / filter      | Cluster dense contacts at low zoom, expand at high zoom. Search only discovered or public entities; outliner can focus owned fleets.                         |

Separate sovereign ownership from claimed influence; use dashed boundaries for contested areas. Fuel shortfall is a blocking or explicit risk state depending on route rules. Route previews do not consume resources.

### Verification gate

Plot and cancel a route, identify its hazards, and distinguish a stale contact from a live one.

<a id="section-05"></a>

## 05 · Local systems, docking and exploration

Local system view is a navigational map rather than a cockpit. The personal fleet remains the primary selectable entity.

### System screen

| Region           | Content and interaction                                                                                                     |
|------------------|-----------------------------------------------------------------------------------------------------------------------------|
| Central map      | Star, planets, stations, asteroid deposits, fleets, wrecks and discovered anomalies; scale appropriate to local navigation. |
| Object inspector | Name, owner/sovereign, distance, legal access, observed state and interaction range.                                        |
| Fleet panel      | Readiness, course, travel ETA, fuel, supplies and relevant orders.                                                          |
| Interaction bar  | Approach, dock, hail, survey, salvage, trade, repair, resupply or intercept depending on entity and access.                 |
| Encounter banner | Known opposing force estimate, relationship, context and choices: avoid, negotiate where available, engage or delegate.     |

### Docking and exploration flows

Select station → inspect access and services → approach → dock when in range → open market/refit/contract panel. While travelling, show progress and allow cancellation. If access changes or the target disappears, stop at safe location and explain why.

Select anomaly → view observed facts, hazard and equipment requirements → choose survey/recovery/leave → confirm time and resource commitment → receive findings and world-state effects. Unknown information stays unknown until discovered. Ancient discoveries may unlock a research project or recoverable component.

### Empty and failure states

| State                        | Feedback                                                                                     |
|------------------------------|----------------------------------------------------------------------------------------------|
| No services                  | List available services and nearest known alternatives; do not reveal undiscovered stations. |
| Insufficient fuel / supplies | Show shortfall and accessible refuelling or rescue options.                                  |
| Hostile access               | Explain restrictions; offer valid alternatives, not automatic hostility.                     |
| Unreachable target           | Show last known position or route failure; clear obsolete order only after notifying player. |

### Verification gate

Player can navigate, dock, buy fuel, survey a site and return to the galaxy view with selection and route intact.

<a id="section-06"></a>

## 06 · Tactical deployment and battle command

Combat is pausable real-time fleet command. Ship AI executes movement, braking, aiming and routine defence; no direct piloting.

![Conceptual Tactical battle layout showing major panels and controls.](media/image2.png)

Figure: low-fidelity layout, illustrative values and labels; not a functioning interface or final artwork.

### Battle flow

Encounter estimate → choose tactical or delegated resolution → deployment groups and reserves → active battle → committed result → salvage/capture/repair decisions. Show active ships per side versus configured cap; reserves and fighters use separate counts. Strategic time freezes during active tactical combat as proposed in the TDD; advance bounded duration on commit.

### Command controls

| Action                  | Interaction / feedback                                                                                                        |
|-------------------------|-------------------------------------------------------------------------------------------------------------------------------|
| Deploy                  | Select eligible hulls, assign group and flagship, preview formation, readiness and cap; confirm start.                        |
| Move / hold / engage    | Select group/ship then point or target. Show order line, desired facing, predicted braking footprint and queued/active state. |
| Escort / screen / focus | Select command, then target; distinguish group order from individual override. Show safety interruption and reason.           |
| Fighters                | Select carrier or squadron; automatic doctrine or manual intercept, escort, strike, patrol, recall.                           |
| Reinforce / withdraw    | Choose reserves, safe entry or retreat region; show capacity, ETA and risk. Confirm fleet-wide retreat.                       |
| After-action            | Losses, damage, crew, XP and recoveries; show committed outcome once, then open salvage.                                      |

### Verification gate

Command a 20-ship fixture using groups and individual overrides; no mandatory manual piloting. Test 100-ship scale before enabling it.

<a id="section-07"></a>

## 07 · Fleet roster, logistics and officers

Fleet management must work for one ship, a 100-ship fleet and multiple delegated fleets. Avoid a screen consisting of 100 separate management tasks.

### Fleet workspace

| Panel              | Information / actions                                                                                                                   |
|--------------------|-----------------------------------------------------------------------------------------------------------------------------------------|
| Fleet list         | Name, commander, owner/controller, ships, readiness, mission, location, supplies and warning state.                                     |
| Roster             | Sortable rows: hull/name, class, role, health, permanent faults, crew, officer, owner, refit and order. Virtualise long lists.          |
| Group editor       | Drag or move selected hulls into battle groups; rename and assign doctrine, flagship and commander.                                     |
| Command capacity   | Show weighted load, officer/flagship/skill contributions and overload penalties. Distinguish from operational range and deployment cap. |
| Logistics          | Fuel and supplies, daily use, range, projected repair costs and automated resupply rules; crew aggregate only.                          |
| Officer assignment | Named officers, skill/traits/loyalty and current post; compare and reassign with conflict warning.                                      |
| Ownership          | Personal vs government assets explicitly labelled; restrict sale, transfer or defection actions by rights.                              |

### Batch operations

Multi-select by class, condition, group or template. Offer repair, assign group, refit template, transfer, resupply and eligible sale. Preview cost, destination, exclusions and reasons. Commit eligible subset only when explicitly accepted; otherwise use atomic all-or-nothing action.

### Delegation

Assign patrol, escort, trade, explore, defend or resupply with budget, area, retreat threshold and rules of engagement. Show objective, next action, progress and exceptions; allow pause, amend or cancel. No automatic declarations of war. Flagship loss removes bonus; prompt reassignment without a forced fleet collapse.

### Verification gate

Assign 100 ships to groups with filters and batch actions; verify ownership restrictions and command load warnings.

<a id="section-08"></a>

## 08 · Ship refitting, damage and salvage

Refitting modifies persistent hulls, not ship identity. Preview all changes before committing.

![Conceptual Ship refit layout showing major panels and controls.](media/image3.png)

Figure: low-fidelity layout, illustrative values and labels; not a functioning interface or final artwork.

### Refit and recovery workflows

| Workflow             | Required interaction                                                                                                                                                        |
|----------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Refit                | Select hull/hardpoint → filter compatible items → preview power, fitting, mass, range, shield, cost and availability → confirm. Keep draft separate from committed loadout. |
| Templates            | Save slot mapping by content ID; apply to compatible hulls; show substitutions, missing stock and exclusions.                                                               |
| Repair / restoration | Separate current hull from effective max and permanent faults. Routine repair uses supplies; specialist restoration requires yard, resources, fee and duration.             |
| Salvage              | Choose auto priorities or inspect wrecks. Show cargo capacity, remaining wreck contents, hull condition and expiry. Confirm selected recoveries.                            |
| Capture              | Display eligible disabled/surrendered target, boarding capability, estimated risk and owner implications; transfer only on resolved success.                                |
| History              | Persistent ship name, service events, battles, refits, transfers and faults. Renaming does not change ID.                                                                   |

### Verification gate

Reject incompatible equipment and duplicate salvage; reload the same ship identity and persistent faults.

<a id="section-09"></a>

## 09 · Markets, contracts and character progression

A living economy should present actionable opportunities and their evidence, not a spreadsheet that players must constantly maintain.

![Conceptual Market and trade layout showing major panels and controls.](media/image4.png)

Figure: low-fidelity layout, illustrative values and labels; not a functioning interface or final artwork.

### Trade and missions

| Screen           | Required information / action                                                                                                                      |
|------------------|----------------------------------------------------------------------------------------------------------------------------------------------------|
| Local market     | Commodity, available/reserved stock, buy/sell quote, legality, cargo and cash. Preview total fees and updated inventory; refresh if quote expires. |
| Remote market    | Last observed prices, source/date/confidence and estimated margin including travel costs; no guaranteed live quotes.                               |
| Contract board   | Sponsor, actual need, objective, location, reward escrow, deadline, prerequisites and competing availability. Accept, decline, track or abandon.   |
| Contract details | Progress from committed world events, cancellation reason, expiry and reward settlement. No duplicate payout.                                      |
| Character        | Background, level, XP, six skill branches, prerequisites, points, unlock preview and reputation by faction/career.                                 |
| Faction career   | Rank, obligations, salary/commission, assigned vs personal ships, promotion criteria, resignation or defection consequences.                       |

### Verification gate

A shortage generates a funded contract; player delivers real cargo, sees changed market stock and receives one reward.

<a id="section-10"></a>

## 10 · Private industry, mobile construction and colonies

Industrial and colonial screens should make the most important bottleneck obvious. Private ownership is separate from territorial sovereignty.

### Industry and colonies

| Screen            | Information and actions                                                                                                                                           |
|-------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Business overview | Owner, host sovereign, cash, output, costs, profitability, permits and alerts. Filter by type, region or status.                                                  |
| Production detail | Recipe inputs/outputs, inventory, capacity, queued jobs, missing materials and next completion. Change priorities/budget.                                         |
| Trade routes      | Origin/destination, cargo policy, assigned fleet, route risk, stock thresholds, realised income. Create, pause or revise.                                         |
| Shipyard          | Blueprints, eligible hulls, available yard capacity, materials, price and estimated duration; queue/cancel with refund preview.                                   |
| Mobile industry   | Industrial fleet capabilities, current location, extraction/production state, storage, power/capacity and build limits; show deployed vs travelling restrictions. |
| Colony            | Population, stability, growth, loyalty, habitability, workforce and income; grid of occupied/empty building slots; build, upgrade or dismantle.                   |
| Colony founding   | Eligible body, colony vessel/resources, political claim, projected costs and ownership consequences; confirm deployment.                                          |

### Scale and delegation

Use templates for common production and colony specialisations. Governors receive budget, construction priorities, reserve levels and risk settings; player can inspect decisions and override. A warning explains each blocked project, with links to inputs and possible suppliers. Building slots and population remain aggregate, not city simulation.

### Strategic invasion (EA)

Show known defender estimate, orbital control, troop allocation, supplies, objective, predicted range of outcomes and occupation costs. Resolve abstractly first; future ground battle interface consumes the same invasion result contract. Provide delegate and autoresolve choices.

### Verification gate

Queue a hull at a mobile or fixed yard, diagnose missing inputs, then manage a colony without repeated manual resupply.

<a id="section-11"></a>

## 11 · Diplomacy, politics, intelligence and technology

Strategic screens expand as the player gains authority. A captain sees relations and offers; a faction leader gains governance and diplomacy actions.

### Screen catalogue

| Screen            | View / interaction                                                                                                                                                                   |
|-------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Diplomacy         | Faction cards with known leaders, relation, treaties and history. Offer standard treaties; preview obligations, eligibility and consequences. No detailed clause negotiation.        |
| Internal politics | Interest groups, influence, loyalty, grievances, leaders and stability. Show drivers, policy options and possible risks, not guaranteed future rebellion.                            |
| Government        | Current policy profile and evolving identity; compare proposed changes, affected groups and projected effects. Confirm policies.                                                     |
| Civil war         | Known sides, territorial claims, leaders and observed assets. Choose support, neutrality or eligible mediation; distinguish estimates from confirmed transfers.                      |
| Intel map         | Source, observation date, confidence and known fields. Stale contacts use last-seen marker; confidence decreases by data type/source.                                                |
| Espionage         | Agents, target, preparation, cost, requirements, security estimate and success range. Review, launch, monitor or cancel; uncertainty explicit.                                       |
| Technology        | Discovered, analysing, reverse engineering, prototype, manufacture states; show sample ownership, material requirements, lab capacity and completion. No conventional research tree. |
| Crises            | Optional crisis alert, observed scope, affected systems and actions; no forced end screen.                                                                                           |

AI-visible and player-visible views use observer-scoped data. Unknown fields remain unknown even in sorting, map overlays, notification summaries and cached lists. A successful operation refreshes only the relevant observations.

### Verification gate

Test all screens with deliberately stale and incomplete intelligence; hidden fleet composition never leaks into UI.

<a id="section-12"></a>

## 12 · Notifications, delegation and campaign history

The simulation may generate hundreds of events. Alerts must preserve attention and make automation trustworthy.

### Notification taxonomy

| Severity        | Example / behaviour                                                                                                |
|-----------------|--------------------------------------------------------------------------------------------------------------------|
| Critical        | Player fleet attacked, imminent defeat, major save failure. Prominent alert; optional auto-pause if configured.    |
| Action required | Contract near deadline, fleet low on fuel, construction blocked. Outliner badge, persistent inbox until addressed. |
| Information     | Trade completed, officer promotion, research progress. Collapsible toast; grouped by source.                       |
| History         | Battles, treaties, faction births/collapse, important ship events. Searchable chronology; no repeated toast spam.  |

### Delegation dashboard

List agents and automated fleets by assignment, objective, remaining budget, current decision, last success and blockers. Show why an AI action was selected using plain-language reasons. Scope spending caps and permitted tasks; disallow authority escalation. Batch pause or stop. Resume after player approval if an exception requires a new budget or treaty.

### Campaign chronicle

Filters: date range, faction, system, ship, officer, event type. Link to surviving entity or historical record if destroyed. Annual snapshots display territorial, economic and military trends only to the extent the player knows them. Personal lifetime statistics use committed events and avoid double counts.

### Pause and alert policy

Offer per-category settings for auto-pause, sound, toast and inbox. Avoid auto-unpause when dismissing an alert; restore earlier speed only if the player explicitly resumes. While a modal is open, preserve state and require a fresh preview if strategic changes invalidate a pending transaction.

### Verification gate

During accelerated time, multiple alerts consolidate cleanly; clicking an alert opens its exact relevant screen without leaking hidden intel.

<a id="section-13"></a>

## 13 · Accessibility, settings and UI implementation

Support desktop keyboard and mouse first. Accessibility is part of core interface development, not a late visual polish pass.

### Settings and accessibility

| Area         | Requirement                                                                                                                                     |
|--------------|-------------------------------------------------------------------------------------------------------------------------------------------------|
| Display      | Windowed/fullscreen, resolution, UI scale 80–150% proposed, safe-area layout and readable 1280×720 minimum target; test ultrawide and 4K.       |
| Text         | Adjustable font size, scalable tooltips, no essential information conveyed only in graphics; text wrap and scroll.                              |
| Colour       | Text/icon/shape redundancy for friendly/hostile/unknown and shield states; colour-blind palette options, contrast target 4.5:1 for normal text. |
| Motion       | Reduce flashes, screen shake, particles, animated transitions; keep tactical cues visible.                                                      |
| Audio        | Independent music/effects/UI/alert controls; visual equivalent for gameplay-relevant sounds.                                                    |
| Input        | Rebind gameplay shortcuts, conflict detection, keyboard focus order, clear focus indicators and hold/toggle options where useful.               |
| Help         | Contextual explanations, searchable encyclopaedia, replayable tutorials and readable error messages.                                            |
| Localisation | Localisation keys, plural forms, numeric/date formatting and expansion-safe layouts; avoid text baked into sprites.                             |

### Godot UI implementation guidance

Use reusable Control scenes, containers and a shared theme; anchors and minimum size rules support rescaling. Read-only observer-scoped view models subscribe to committed events; submit validated commands with expected revision. Disable repeated submit while pending; show rejection reason and refresh stale previews. UI may never directly edit authoritative world state.

Use filtered/virtualised lists, event coalescing, incremental updates and cached icons. Preserve selections by stable IDs. Profile p95 interaction latency against the TDD provisional 100 ms target; reduce decorative effects before gameplay data. All accessibility targets require empirical validation.

### Verification gate

Check keyboard navigation, remaps, text enlargement, reduced motion and colour-independent state recognition at minimum and reference resolutions.

<a id="section-14"></a>

## 14 · Usability tests, release gates and handoff

Treat the UI as part of each playable milestone, not a separate final development phase. These are proposed acceptance tests and release gates.

### Task-based usability checks

| Task                          | Proposed success criterion                                                                                                                        |
|-------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| New campaign (P)              | Start/load fixture, identify current resources and plot a safe route with optional help.                                                          |
| Trade and contract (P)        | Preview and complete a purchase and funded delivery; player understands actual cost and reward.                                                   |
| Battle command (P/EA)         | Select groups, issue movement/attack/retreat and distinguish queued orders. No direct piloting. Test 20 ships first, then larger supported sizes. |
| Refit and salvage (P/EA)      | Compare legal equipment, reject invalid fit, distinguish routine repair from restoration, salvage once.                                           |
| Delegated fleet (EA)          | Set objective, budget and constraints; diagnose a blocker and override safely.                                                                    |
| Colony and industry (EA)      | Identify resource shortage, queue building and ship production, distinguish private ownership from sovereignty.                                   |
| Information integrity (EA)    | Recognise stale intelligence and unknown values across maps, tables and alerts.                                                                   |
| Save and accessibility (P/EA) | Recover failed save; use keyboard and scaling without clipping or accidental actions.                                                             |

### Release scope

P: main menu, setup fixture, galaxy/system maps, battle deployment and orders, fleet/refit, market/contract board, salvage, basic character and save/settings. EA: expanded screens, full campaign setup, faction membership, business/colony, delegation, technology, diplomacy, intelligence and basic politics/crises. Later: scenario editor, expanded mod manager/mechanics UI, tactical ground command and deeper political tools.

### Open decisions and handoff

Validate exact input defaults, layout at target resolutions, icon set, UI scale, palette, frame-time budget, controller support (not committed), accessibility coverage and final tutorial content. Wireframes are intentionally low fidelity. Source references: Master Game Design Document V1.0, Technical Design Document V1.0 and Game Content Bible V1.0 (13 December 2026). Next: Development Implementation Plan V1.0. No implementation, playtesting or Codex prompts have been completed.
