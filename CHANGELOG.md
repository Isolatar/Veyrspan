# Changelog

## Unreleased

### M08.04 · Unattended campaign harness

- Added [three ten-year campaigns](docs/campaign-harness.md) with persistent markets, competing carriers, finite patrol reserves, daily audits and reproducible operational logs.
- Fixed delegated combat rejecting a returning ship by using its committed hull condition for the next battle.
- Added 50 checks and exercised the three default seeds in source and packaged Windows smoke checks. Voyage saves are unchanged.

### M08.03 · Faction service

- Added a [service exercise](docs/faction-service.md) with three employers, funded watches, contractor status and all six commissioned ranks.
- Separated private ownership from government command during promotion, resignation and defection. Only the previous government can recall or cede disputed ships.
- Added save schema 17 for the exercise, a disputed posting fixture, 94 checks and a packaged service report. Existing voyage and yard formats stay unchanged.

### M08.02 · Diplomacy and military objectives

- Added [a patrol incident](docs/diplomacy.md) with bilateral agreements, tribute, a documented defence call, a delegated interception and a negotiated truce.
- Added trade and patrol permissions to faction planning when diplomacy is enabled. Protected agreements, hidden fleets and stale sightings block combat in the exercise.
- Added 73 regression checks and a console report for source and Windows builds. Voyage saves and normal play are unchanged.

### M08.01 · Budget-driven faction planning

- Added a [headless faction report](docs/faction-planners.md) for three organisations buying supplies, competing for deliveries and protecting a real convoy.
- Added shipment quotes and combined delivery acceptance and dispatch. Failed purchases leave offers open.
- Assigned an existing reserve ship to a garrison and earmarked finite stores, labour and funds for construction and settlement plans. Added 68 checks and a packaged report check. Voyage saves are unchanged.

### M07 · Opening loop

- Connected both Hearth jobs to an [optional patrol at Pale Orchard](docs/opening-gate.md). Stay in port or delegate combat, survey the disabled scout and sell recovered cargo to the same market.
- The contract board tracks the Kestrel’s damage, stores, trading wallet and separate commission. Leaving ends practice without changing the voyage.
- Added a three-route report, 76 simulation checks and seven keyboard and mouse checks.

### M07.04 · Boarding and contested capture

- Added the [Cinder boarding drill](docs/boarding.md) to the voyage map (**B**). Choose a party, check the owner's claim and review the risk of boarding a disabled or surrendered ship.
- A successful seizure transfers the original hull and fit, preserves damage and affects standing with the former owner. Each target allows one attempt. Captures grant no manufacturing knowledge.
- Added 88 simulation checks, 14 input checks and a repeatable boarding report. The drill runs separately from voyage saves.

### M07.03 · Surveys and salvage

- Added [Explore](docs/expedition.md) on the map (**E**). Survey the Silent relay, Hollow vessel and Drift freighter with separate practice teams.
- Added private observations, survey contract evidence, cargo checks and a competing salvager. Towing preserves the freighter's identity and equipment.
- Added 76 simulation checks, 15 input checks and a three-route report. The voyage and its save format are unchanged.

### M07.02 · Contract execution

- Added [five contract scenarios](docs/contract-execution.md) that verify outcomes before paying a fee. Abandonment, expiry and failure release unused escrow.
- Added **Contracts** on the voyage map (**K**). Practise a delivery or escort from Hearth to Pale Orchard with a separate wallet. The save format is unchanged.
- Added 60 simulation checks, ten input checks and a repeatable settlement report with optional JSON output.

### M07.01 · Funded contract offers

- Added [five contract templates and a need registry](docs/contracts.md). Sponsors reserve the reward before publication. Expiry, withdrawal and independent resolution release unused funds.
- Added 65 checks and a headless example comparing a successful fuel shipment with a lost convoy and a replacement delivery. The playable voyage remains unchanged.

### M06 · Progression and recovery verification

- Added a [repeatable Cinder defeat and recovery test](docs/progression-gate.md) with nine save and load checkpoints across three difficulty presets. Each voyage must match an uninterrupted flight to Pale Orchard.
- Added 75 checks to the core and full suites and a standalone report with optional JSON output. Gameplay and save formats are unchanged.

### M06.04 · Character and First flight

- Press **C** on the voyage map for [skills, standing and rescue](docs/character.md). Review prerequisites, confirm permanent skill purchases and see the recovery quote after defeat.
- Press **F1** to practise buying, flying, selling and refuelling. Skip or restart without spending voyage funds. Preview a course to Cinder for your first skill point.
- Added 41 viewport checks and an optional defeat scenario for the after-action review. Extended the full suite's frame limit to 240.

### M06.03 · Defeat recovery

- Added [Forgiving, Standard and Hardcore rescue](docs/defeat-recovery.md) through campaign commands. The captain keeps the same ship, XP and reputation. A shortfall becomes debt and never blocks recovery.
- Added optional single-slot Ironman battle and rescue checkpoints and [save version 16](src/persistence/README.md#schema-and-migration-log). Keep an older save for rollback.
- Added 94 checks and a headless flight after total loss for all three presets.

### M06.02 · Reputation and relationships

- Added [player standing](docs/player-reputation.md) with participating factions, dealers, station operators and named officers. Practice sessions stay independent of the voyage.
- Rebuild standing from validated battle and shipyard history without changing the save format. Added 61 checks and a headless example for Cinder, Pale Orchard and Haven.

### M06.01 · Player progression

- Added [player XP](docs/player-progression.md) for first discoveries and committed battles, a mercenary starting skill and twelve skills across six branches. Skill selection is available through campaign commands. The character screen is planned for M06.04.
- Added [save version 15](src/persistence/README.md#schema-and-migration-log) for skill purchases. Unspent points are derived from voyage history. Keep an earlier slot for rollback.
- Added 92 checks and a headless Cinder example covering duplicate awards, prerequisites and save restoration.

### M05 verification · Monthly market reconciliation

- Added a [30-day audit](docs/economy-gate.md) covering two ports, eight commodities, production, local trades, refuelling, shortages, cancelled cargo, convoy loss and a delivery crossing midnight.
- Added 119 checks and a headless report with optional JSON journals. The playable build and saves are unchanged.

### M05.04 · Playable trade route

- Added [Trade route](docs/trade-route.md) to the main menu. Trade eight commodities between Hearth and Pale Orchard with local stock, timestamps, fees, cargo previews, remote estimates and a separate tank refill.
- Added 60 simulation checks and 25 interface checks for affordability, valid quantities, manual delivery, stale quotes, confirmation and voyage isolation. Practice resets when the player leaves.

### M05.03 · Physical freight and resupply

- Added [courier shipments](docs/physical-freight.md) with paid loading, protected buyer funds and storage, timed delivery, cancellation and convoy loss. Committed battle defeats prevent delivery.
- Added budgeted fuel and supply purchases, a headless comparison of three shipment outcomes and 104 checks including stock and credit conservation. Voyage screens and save files are unchanged.

### M05.02 · Daily production and accounting

- Added [eight production recipes](content/base/production.json), finite deposits, input reservations, daily operating budgets and consumption with unmet demand.
- Added a private transaction ledger that reconciles stock, deposits, operating payments, trade and tariffs. The [30-day example](docs/daily-economy.md) and 100 new checks run without changing the voyage, saves or menus.

### M05.01 · Commodity markets

- Added [eight commodities and a local market simulation](docs/commodity-markets.md) with stock targets, protected reserves, trade restrictions, quantity-sensitive quotes, spreads and tariffs.
- Added a headless shortage example and 114 checks covering pricing, conservation, insufficient funds, stale requests and round trips. Existing saves and game screens are unchanged.

### M04 verification · Haven flagship

- Connected purchase, weapon exchange, crew assignment, delegated combat, repair and reload in [one shipyard session](docs/yard-gate.md). Press **F** to review fitting costs, stock and available duels.
- Added [schema 14](src/persistence/README.md#schema-and-migration-log) for refitted ships and 61 checks, including upgrades from yard versions 9–13 and repeat combat after loading.

### M04.07 · Fighter squadrons

- Added a [Carrier drill](docs/carrier-drill.md) with five warships per side, two automatic fighter squadrons and manual intercept, strike, patrol, escort and recall.
- Added a shared supply pool for deck service, fighter attrition and a separate after-action tally. Withdrawing carriers wait for returning squadrons.
- Added 87 checks for simulation and controls. The existing Fleet drill, base ship catalogue and campaign save formats are unchanged.

### M04.06 · Salvage and ship recovery

- Added [Salvage](docs/salvage.md) to Haven. Inspect surveyed wrecks, prioritise value or components, edit the haul and confirm the costs before claiming a wreck.
- Dismantle for equipment and specialist components or tow the original fitted ship into a fleet. Eligible personal battle losses create time-limited claims.
- Added [schema 13](src/persistence/README.md#schema-and-migration-log) and 95 checks. Existing saves gain no retroactive wrecks.

### M04.05 · Hull repair and specialist restoration

- Added the [Haven service bay](docs/ship-repairs.md) and a damaged Solace in new exercises. Inspect current hull, effective limit, base capacity, fault source and service costs.
- Added structural fatigue and fractured bracing to severe battle outcomes. Routine work consumes fleet supplies up to the effective limit. Specialist work consumes credits, components and yard time to remove one fault.
- Added [schema 12](src/persistence/README.md#schema-and-migration-log) for active and completed jobs and 113 checks. Older yard saves retain their existing hull condition and battle history.

### M04.04 · Fleet command and endurance

- Added [Fleet command](docs/fleet-command.md) at Haven. Filter the roster, assign batches, rename groups, choose default stances and preview compatible fleet templates.
- Show weighted command load, officer and flagship contributions, a capped planning delay, clear-space range and days of supplies. Carry group assignments and stances into tactical orders.
- Added [schema 11](src/persistence/README.md#schema-and-migration-log) and 87 regression checks. Existing yard saves start with ungrouped fleets and empty template slots.

### M04.03 · Crew, officers and flagship bonuses

- Added [Crew & officers](docs/crew.md) to Haven. Recruit from a shared reserve, compare officers, fill captain and fleet command posts and change flagships.
- Retained crew experience and captain assignments across fleet transfers. A departed or disabled flagship removes its bonus and leaves the fleet free to choose a replacement.
- Added [schema 10](src/persistence/README.md#schema-and-migration-log) for personnel orders and 64 regression checks. Existing yard saves rebuild staffing from their history. Voyage saves are unchanged.

### M04.02 · Ship ownership and roster

- Added [Haven Shipyard](docs/shipyard.md) to the main menu. Buy, sell and transfer ships between two fleets in an isolated practice session with its own save slot.
- Added atomic checks for stock, account balances, capacity, legal title, control and encounter locks. Government assignments remain under their original ownership.
- Added [schema 9](src/persistence/README.md#schema-and-migration-log) for yard history and 82 regression checks. Existing voyage formats and starting funds are unchanged.

### M04.01 · Ship catalogue and fitting

- Imported eight prototype hulls, twelve weapons and three core systems from the Content Bible. The [catalogue guide](docs/ship-catalogue.md) lists default costs and compatibility assumptions.
- Added detached previews and rejection of incompatible slots, duplicate assignments, missing references and fitting or power overruns. Failed imports preserve the previous catalogue.
- Applied the Kestrel default fit to starter and generated campaigns, restored it from existing hull IDs and included its slot map in encounter snapshots. Added 97 checks and included the catalogue in Windows exports. Save formats remain unchanged.

### M03.07 · Tactical command

- Added [Fleet drill](docs/tactical-command.md) to the main menu. Command 20 ships against 20, pause to issue orders and inspect the after-action report without changing your voyage.
- Added box selection, control groups, contextual orders, withdrawal confirmation and feedback for movement, condition, overrides and safety interruptions.
- Added a [frame-time benchmark](tests/benchmark_battle.gd) and 54 checks covering order batches, visibility, input, retirement, result reload and voyage isolation. Save schema 8 is unchanged.

### M03.06 · Battle results and after-action reports

- Added a [shared result](src/battle/RESULTS.md) for completed tactical and delegated battles. The campaign records damage, ammunition, ship XP and wreck IDs once and processes due events over a bounded duration.
- Added a player-only report on the command map with keyboard and mouse dismissal. The [review scenario](tests/ui/review_after_action.gd) supplies a test patrol at Cinder.
- Added [save schema 8](src/persistence/README.md#schema-and-migration-log) and 110 checks. Earlier saves keep their original encoding until they need battle data.

### M03.05 · Battle flow and time controls

- Added [reserve entry and withdrawal](src/battle/FLOW.md) to headless battles. Allies share a deployment cap. Blocked entrants wait, and a retreat completes only when the whole ship reaches its own exit region.
- Added pause and fixed-step speed controls, local victory, defeat and draws. Active battles freeze the campaign clock and preserve queued events.
- Added 73 checks. Campaign result commits and the playable battle interface remain future work.

### M03.04 · Tactical damage

- Added [order-driven combat](src/battle/COMBAT.md) to headless encounters. Ships check slot arcs, range, cooldown, ammo and power before emitting a beam or pulse.
- Added directional, full, adaptive and segmented shield fixtures. Damage passes through shield, armour and hull. A disabled ship leaves active orders and motion while existing pulses continue.
- Added 80 checks covering damage, resource limits, replay and controller privacy. No playable loadouts, campaign losses or save changes.

### M03.03 · Fleet orders and movement AI

- Added [fleet, group and individual orders](src/battle/ORDERS.md). Clearing an override restores the latest broader instruction. Safety interruptions retain the underlying order and report why it paused and when it resumed.
- Added controller-specific contact lists, target selection, formation movement, escort and range keeping. A ship brakes when its explicit target disappears.
- Added 87 checks, including a 20-ship replay. The campaign, save format and playable interface are unchanged.

### M03.02 · Tactical motion

- Added [60 Hz movement](src/battle/MOTION.md) for deployed ships. Thrust, mass, speed limits and explicit braking govern drift. Facing turns independently.
- Added predictive avoidance, boundary braking and swept contact stops for ships that cannot manoeuvre clear.
- Added 64 checks for motion, initial placement, invalid inputs, determinism and campaign isolation. The playable voyage and saves are unchanged.

### M03.01 · Encounter reservations

- Added [exclusive reservations](src/battle/README.md) and frozen participant snapshots. Reject conflicting orders and campaign replacement while fleets are locked.
- Apply one configurable deployment limit per side across allied fleets. Keep every remaining ship in reserve. Allow cancellation before activation.
- Added 106 headless checks for participation, deployment, replay, save boundaries and the Cinder stop. The playable voyage and save formats are unchanged.

### M02.06 · Command map and sensors

- Start, resume or load a [voyage](docs/command-map.md). Preview waypoints and fuel, change speed, cancel travel, approach a station and dock from the maps.
- Show the Kestrel, charted storms and sensor reports through a read-only player view. Keep discovered stars and age the last observation when coverage ends.
- Added optional schema 7 observations, a paused Cinder fixture and 62 new checks. Existing save fixtures remain intact.

### M02.05 · Local movement and docking

- Added [local orders](docs/local-navigation.md) for movement, station approach, cancellation, docking and departure. Station resupply requires a valid berth and current access.
- Check the entire movement segment for encounters. Stop on first entry even when the fleet would cross the region between ticks.
- Added schema 6, a mid-approach fixture and 99 regression checks. The menu and the five earlier save fixtures are unchanged.

### M02.04 · Fleet logistics

- Charge one supply per campaign day, preserving partial use through travel, stops, clock changes and saves.
- Added [current and projected reserves](docs/fleet-logistics.md), low fuel and supply warnings, a stranded state and a trusted transfer from finite stock.
- Added schema 5 and 79 logistics checks. Existing galaxy saves begin upkeep on their next advance without retroactive consumption.

### M02.03 · Hyperspace routes

- Preview and commit [direct courses or manual waypoints](docs/hyperspace.md) for the starter Kestrel. Known storm crossings affect estimated fuel.
- Advance on the campaign clock, replace or cancel a course without refunding spent fuel, and arrive once at the scheduled minute.
- Added schema 4 for campaigns that have travelled, a mid-storm save fixture and 84 checks. The title screen is unchanged.

### M02.02 · Seeded galaxy generation

- Added five [internal generation presets](docs/galaxy-generation.md) from 30 to 500 systems. The ten-system fixture remains available.
- Place stars and bodies deterministically, preserve authored faction identities and ensure a safe neighbouring fuel market before activating a campaign.
- Added schema 3 for generated worlds and 552 automated checks, including 100 seeds per preset. Existing schema 1 and 2 saves remain compatible.

### M02.01 · Ten-system starter scenario

- Added a [deterministic headless start](docs/starter-scenario.md) at Hearth with one Kestrel, ten bodies, six stations, three founding factions and a non-sovereign hostile organisation.
- Validate the opening inventory and a safe neighbouring market within 8 LY before replacing a campaign.
- Added save schema 2 for worlds with geography. Kept schema 1 and its original fixture intact. Added 67 regression checks.

### M01.07 · Campaign session and Windows export

- Added an application-owned session that survives menu changes. Failed loads and backups for a different campaign leave the current world intact.
- Expanded the headless suite to 318 checks, including two menu lifecycles with keyboard and mouse input.
- Added an unsigned Windows x86-64 export preset and a CI job that runs the tests, builds a release and launches the packaged menu on Windows.

### M01.06 · Versioned campaign saves

- Added [schema 1](src/persistence/README.md) for campaign state, pending events, command replay protection and the exact positions of all five random streams.
- Added verified same-directory writes and a previous-generation backup. Loading builds a separate world and reports when recovery used the backup.
- Added a reference save and 67 automated checks covering round trips, continued simulation, damaged files, incompatible saves and interrupted writes.

### M01.05 · Content registry and validation

- Added a separate registry for trusted placeholder definitions with versioned schemas, namespaced IDs and cross-record reference checks.
- Added a headless JSON validator that reports source files, field paths and error codes. Invalid catalogues leave the last valid definitions intact.
- Added two sample catalogues, 55 automated checks and a [schema reference](docs/content-schema.md).

### M01.04 · Campaign time and reproducible simulation

- Added an integer-minute clock, Gregorian calendar and pause support. Commands now record the campaign minute at commit.
- Ordered scheduled events by minute, priority and insertion sequence. Bounded dispatch retains unfinished work.
- Added five independent seeded random streams, a campaign SHA-256 comparison and 46 headless checks.

### M01.03 · Commands and atomic changes

- Added command validation, per-world revisions and duplicate command protection. Trusted setup closes before commands are allowed.
- Added an all-or-nothing ship assignment command with actor, control, ownership and availability checks. Each committed batch produces one detached event.
- Added 55 headless command checks for successful commits, rejected inputs, stale previews, replay attempts and event isolation.

### M01.02 · World state and entity identity

- Added a campaign-local registry that assigns stable IDs and rejects duplicate IDs and invalid references.
- Separated legal ownership, operational control and territorial sovereignty. A ship can belong to at most one fleet.
- Added 45 headless checks to the existing suite and a `--core-only` option that skips the menu.

### M01.01 · Project scaffold

- Added a Godot 4.7.2 standard project, a keyboard-accessible title menu and an Exit action.
- Established module boundaries, development rules, setup instructions and milestone tracking.
- Added a GDScript smoke suite, a headless verification command and a GitHub Actions workflow.
- Moved the five unchanged V1.0 documents into `docs/design/originals/`. Added checksums, linked Markdown editions, four reference diagrams and a review log.
- Updated Git exclusions and line endings. Excluded documentation and tooling from editor import.
