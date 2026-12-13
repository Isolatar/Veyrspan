# VEYRSPAN — Master Game Design Document

PRODUCT DESIGN / VERSION 1.0

Start with a single ship. Build a fleet. Forge a nation. Shape the future of an entire galaxy.

## Purpose and status

This document consolidates the V0.1–V0.5 design discussions into a single product baseline for an original, single-player space sandbox RPG and strategy game. It records approved design directions, specifies how the systems should interact, and establishes a phased route to Steam Early Access and full release.

Confirmed = explicitly selected by the player or established in the brief. Proposed = recommended implementation or provisional balancing, subject to approval and testing. Deferred = part of the long-term vision, not required for the first playable build.

## Contents

| Section                                      | Page |
|---|---|
| [01 Product identity & confirmed requirements](#section-01) | 2 |
| [02 World, factions & campaign creation](#section-02) | 3 |
| [03 Player progression, careers & recovery](#section-03) | 4 |
| [04 Navigation, intelligence & exploration](#section-04) | 5 |
| [05 Tactical space combat](#section-05) | 6 |
| [06 Ships, crew, logistics & salvage](#section-06) | 7 |
| [07 Economy, contracts & industry](#section-07) | 8 |
| [08 Colonies, sovereignty & politics](#section-08) | 9 |
| [09 Technology, warfare & crises](#section-09) | 10 |
| [10 Interface, art & accessibility](#section-10) | 11 |
| [11 Architecture, persistence & modding](#section-11) | 12 |
| [12 Delivery roadmap & release gates](#section-12) | 13 |
| [13 Risks, open decisions & acceptance](#section-13) | 14 |

Veyrspan is the approved project name; commercial title clearance remains pending. No game build, market research or performance validation has been completed. This is not a Codex prompt.

<a id="section-01"></a>

## 01 · Product identity & requirements

The player lives inside a changing galaxy. Personal fleet gameplay remains relevant even when commanding an empire. The 70/30 inspiration split is a design emphasis, not a mandatory allocation of playtime.

| Area      | Confirmed baseline                                                                                                                                                                                                                                                                                           |
|-----------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Product   | Original single-player PC sandbox; 70% Starsector / 30% Stellaris influence; accessible but deep; dark, grounded sci-fi; detailed 2D sprites; Godot 4; Steam Early Access then full release.                                                                                                                 |
| World     | New frontier with emerging empires; human factions and ancient alien ruins; procedural galaxy with configurable size; fixed starting factions with established lore; free hyperspace travel; days, months and years.                                                                                         |
| Player    | One starting ship, no territory; immortal character; traditional XP and skill tree; configurable defeat consequences; join, leave, defect from or found factions; no formal victory condition.                                                                                                               |
| Combat    | Real-time fleet orders only; balanced tactical realism; momentum and inertia; target fleet size 30–100; command limits governed by officers and logistics; configurable deployment; flagship command bonuses; fighters automated or manually ordered.                                                        |
| Ships     | Predefined hulls with extensive customisation; shield types vary by hull and technology; abstract crew numbers and experience; permanent damage with specialist restoration; automated or detailed salvage; purchase, construct, salvage and capture.                                                        |
| Economy   | Detailed supply and demand; fuel and general supplies for fleet logistics; private businesses alongside governments; shipyards and fully mobile industrial fleets; contracts primarily generated from actual faction needs.                                                                                  |
| Strategy  | Technology through discovery and reverse engineering; colony building slots and population stats; standard treaties and relations; evolving government through player choices; internal leaders, politics and civil wars; detailed espionage and reconnaissance; dynamic fog of war with intelligence decay. |
| Long-term | Emergent conflicts plus configurable crises; separate tactical ground combat eventually; custom scenario editor eventually; modding for content, factions, events and mechanics; progressive core development towards Early Access.                                                                          |

### Design pillars

Freedom of career; persistent ships and consequences; autonomous factions; economy-led opportunities; discovery-led technology; scalable delegation. No direct ship piloting, compulsory empire ownership or mandatory campaign ending.

Status: confirmed directions above take precedence over illustrative values and earlier alternatives. Single-player and PC-first remain the established project baseline; exact OS support is pending.

<a id="section-02"></a>

## 02 · World, factions & campaign creation

The frontier is a newly accessible region where human expeditions compete for resources, settlement opportunities and the remains of a vanished civilisation. The mystery can unfold through recoverable records rather than a compulsory plot.

### Starting factions: provisional lore

| Faction               | Identity and gameplay                                                                             |
|-----------------------|---------------------------------------------------------------------------------------------------|
| Terran Directorate    | Centralised military state; heavy ships and industry; costly bureaucracy and political tension.   |
| Meridian Consortium   | Corporate alliance; commerce, advanced equipment and industrial capacity; internal rivalry.       |
| Free Systems Alliance | Federation of settlements; defensive warfare and local support; weak central authority.           |
| Vanguard Expedition   | Isolated military expedition; veteran officers and mobile forces; scarce population and industry. |
| Outer Syndicates      | Criminal confederations; piracy, smuggling and covert networks; unstable cohesion.                |
| Helix Institute       | Scientific organisation; sensors, exploration and experimental technology; reliant on protection. |

Starting faction identities are handcrafted; geography, resources and initial conditions can vary by seed. Political splinter states and player-founded states can emerge during play. No active living alien faction is planned; dormant automated systems remain possible.

### Campaign settings

Proposed sizes: 30, 75, 150, 300 and 500 systems, with a fixed lore roster or compatible subset chosen for smaller maps. Additional settings include seed, galaxy shape, resource and habitable-world abundance, aggression, pirates, ruins, starting difficulty, deployment limits and crisis intensity. The default starting date is provisionally 1 January 2180.

Each system may contain planets, moons, belts, stations, shipyards, deposits, settlements, wrecks and anomalies. The generator must ensure a viable starting market, accessible fuel, and at least one reachable opportunity. A future scenario editor can override geography, starting ownership, fleets, diplomacy and events without changing core code.

Proposed sizes and faction roster require balance and performance validation; names, history and visual identity require original content development and clearance.

<a id="section-03"></a>

## 03 · Player progression, careers & recovery

The opening experience must be rewarding with one ship. The player earns credits, assets, skills and relationships through meaningful activity, not through mandatory story chapters.

### Core loop

Explore or obtain intelligence → identify an opportunity → travel and prepare → trade, fight, investigate or negotiate → receive rewards and consequences → refit, expand or invest → pursue new opportunities. The same loop continues at fleet, business and state scale.

### Character progression

Character creation offers a background, such as naval officer, merchant, explorer, pirate, engineer, mercenary or scientist. Each begins with one ship, no territory and different skills or contacts. XP comes from contracts, battles, commerce, exploration, technology and political achievements. Suggested branches: warfare, leadership, engineering, commerce, exploration and statecraft. Skills unlock options and modest bonuses; ship ownership is not level-gated. A soft progression plateau around level 50 is proposed to avoid unlimited power stacking.

| Career                          | Long-term opportunity                                                                                     |
|---------------------------------|-----------------------------------------------------------------------------------------------------------|
| Independent captain / mercenary | Trade, escort, bounty hunting, salvage, exploration or privateering; remain independent indefinitely.     |
| Faction officer                 | Enlist, earn salary and rank, receive assignments and access to faction assets; advance to fleet command. |
| Industrialist / nomad           | Operate private facilities or self-sufficient industrial fleets without claiming planets.                 |
| Pirate / intelligence operator  | Raid, smuggle, collect intelligence and cultivate clandestine contacts.                                   |
| Governor / sovereign            | Administer colonies, declare independence, delegate fleets and shape a government.                        |

### Membership and defeat

Separate personal property from faction-assigned property. Resignation or defection changes standing; government assets may be recalled or disputed. Reputation covers faction relations, military reliability, trade trust, notoriety, prestige and individual loyalty. Officers may age, retire, die or defect; the player does not age or permanently die.

Forgiving, standard and hardcore presets alter ship/cargo loss, rescue costs and officer casualties, but never remove the immortal character. Recovery must remain possible, including after loss of an entire fleet; proposed options include rescue, debt or a basic replacement ship. No required victory or campaign expiry.

<a id="section-04"></a>

## 04 · Navigation, intelligence & exploration

The campaign has three connected views: continuous hyperspace map, local star system map and tactical battle. The calendar tracks days, months and years; pause and speed controls are available.

### Free hyperspace navigation

Fleets travel between arbitrary reachable destinations rather than fixed hyperlanes. Route planning accounts for fuel, travel time, slowest ships, hazards, detected threats and known resupply points. Orders may be manual waypoints or automated navigation. Hyperspace storms, nebulae and sensor interference create route trade-offs; transit gates may be rare optional discoveries, never mandatory lanes.

Control is asset-centred: colonies, stations, patrols and sensors create influence around a system. Crossing an asserted border is possible, but may provoke detection, interception or diplomatic consequences. Factions must protect infrastructure and supply routes rather than rely on chokepoints alone.

### Fog of war and intelligence

| Information                  | Behaviour                                                                        |
|------------------------------|----------------------------------------------------------------------------------|
| Geography                    | Exploration reveals systems and lasting geographic discoveries.                  |
| Live contact                 | Current sensor coverage provides position and estimated composition.             |
| Last-known report            | Timestamped contact with uncertain position, strength and confidence.            |
| Market and political reports | Stale prices and production estimates remain visible with age/source indicators. |
| Reconnaissance and networks  | Scouts, stations, allies, traders and agents refresh relevant information.       |

Intel decays by information type, source reliability and time. The AI obeys comparable knowledge limits; decisions use observed or estimated information rather than hidden current state. Map overlays reveal political influence, trade, sensors, shortages, threats and discoveries as known to the player.

### Exploration and espionage

Investigate distress signals, wrecks, derelict facilities, resource deposits and ancient ruins. Reconnaissance, technology theft, political infiltration, sabotage, disinformation, counterintelligence and covert support are proposed operations with agents, cost, preparation time and detection risk. Results affect the actual simulation, not merely a dialogue message. Detailed operations are staged after basic scouting and intelligence.

UI must distinguish unknown, estimated and confirmed information. Avoid exact enemy locations or market values when reports are stale.

<a id="section-05"></a>

## 05 · Tactical space combat

Real-time, pausable top-down engagements. The player commands fleets, never pilots ships or manually aims individual weapons. Ship AI executes orders with readable intent and safe navigation.

### Battle flow and control

Detection and engagement → select deployment and formation → issue orders → commit reserves or withdraw → resolve casualties, capture, retreat and salvage. Orders include move, attack, focus fire, escort, hold, screen, flank, maintain range, intercept and retreat. Control groups, formation templates and doctrines allow commands at fleet, group, ship and squadron level.

Momentum and inertia determine acceleration, braking and turning; thrusters and engine damage affect handling. Flight assistance compensates for drift and avoids collisions. A bounded combat space and practical speed caps are proposed for readability. Use directional firing arcs, range, tracking, hull, armour, subsystem damage, power and shields. Armour and shields should differ meaningfully by hull and configuration.

| System          | Proposed behaviour                                                                                                         |
|-----------------|----------------------------------------------------------------------------------------------------------------------------|
| Weapons         | Ballistic, beam, missile, torpedo, point defence and electronic warfare roles; no universally superior weapon.             |
| Shields         | Directional, omnidirectional, adaptive or segmented types; power and coverage trade-offs.                                  |
| Fighters        | Carrier-controlled automated squadrons or manual intercept, escort, strike and recall orders.                              |
| Flagships       | Designate one per fleet; command systems and officers provide bonuses. Losing it removes bonuses without automatic defeat. |
| Deployment      | Proposed presets of 20, 40, 60 or 100 active ships per side; reserves reinforce; AI follows equivalent limits.             |
| Auto-resolution | Uses fleet capabilities, doctrine, readiness and estimated enemy strength; returns persistent losses and salvage.          |

### Scale and fairness

Large fleets should normally contain 30–100 ships, constrained by officers and logistics, not a universal hard count. Command load is proposed to depend on hull complexity, battle groups and leadership. Fleet logistics and ship readiness are separate limits from active battle deployment. The first build targets small battles; larger ones require profiling before release.

Acceptance: a player can command a mixed fleet using group orders, understand why ships act as they do, and recover the same individual ships and damage after battle. No manual flight control is required.

<a id="section-06"></a>

## 06 · Ships, crew, logistics & salvage

Ships are persistent possessions rather than disposable unit counters. Hull design, history, fitting, crew experience and damage are retained across battles, transfers and saves.

### Hull and fitting design

Predefined hull classes include corvettes, frigates, destroyers, cruisers, battlecruisers, battleships, carriers and rare dreadnoughts. Civilian vessels include freighters, tankers, miners, salvage craft, repair tenders and construction ships. Hulls have weapon hardpoints, module slots, power, mass, crew, cargo and fitting constraints. Customise weapons, engines, armour, reactors, shields, sensors, hangars and specialist modules; save loadout templates for repeated refits.

| Acquisition  | Requirements and trade-offs                                                          |
|--------------|--------------------------------------------------------------------------------------|
| Purchase     | Credits, availability and any local restrictions; immediate transfer.                |
| Construction | Blueprint, compatible shipyard, materials, budget and time.                          |
| Salvage      | Recoverable wreck, capacity, supplies and restoration costs.                         |
| Capture      | Disabled or surrendered target, boarding capability, success and legal consequences. |

### Crew, condition and logistics

Track crew totals, experience and morale, not individual crew inventories. Named officers and commanders remain separate persistent characters. Casualties and recruitment alter experience. Flagship, officer capacity and logistics determine sustainable fleet size.

Fuel and general supplies are the only routine fleet consumables. Supplies abstract upkeep, repairs and battle replenishment. Tactical ammunition and squadron losses may be modelled inside engagements, but must not create separate campaign consumable ledgers. Civilian commodities remain distinct for trade and industry.

Normal battle damage is repairable. Permanent degradation, such as structural fatigue or reactor faults, reduces performance until specialist restoration. Ship history records ownership, names, battles, kills, refits, damage and honours. Restoration costs and repair durations should encourage meaningful choices without making veteran ships unusable.

### Salvage and surrender

Automated recovery chooses valuable materials and equipment within available capacity; detailed mode lets players inspect wrecks, select components and recover hulls. Wrecks persist temporarily and may be claimed by other actors. Recovery consumes time or resources. Captured ships may expose unfamiliar technology; prisoners or surrender outcomes are abstracted.

Proposed hull subclasses, permanent-damage probabilities and restoration rates require balancing. The game must explain permanent versus temporary damage clearly.

<a id="section-07"></a>

## 07 · Economy, contracts & industry

The economy should produce player opportunities and meaningful faction constraints. Stockpiles, production, consumption and trade shipments connect the civilian and military simulation.

### Market model

Proposed commodities: food, water, medical goods, ore, rare minerals, metals, fuel, machinery, electronics, components, military goods, consumer goods and advanced materials. Start with eight broad commodities; expand only when distinct functions justify them. Market prices reflect stock, target reserves, demand, production forecasts, transport cost and tariffs. Trade routes move goods between actual markets; accounting records inventory, cash and transfers.

### Need-driven contracts

A faction identifies an unmet need, budgets a reward, publishes a contract, assigns an eligible actor, and updates the underlying state when fulfilled. Contracts expire or cancel when the need disappears. NPC contractors compete for work; duplicate contracts must not pay twice for the same resolved problem.

| Simulation event          | Resulting contract or opportunity                                             |
|---------------------------|-------------------------------------------------------------------------------|
| Fuel convoy lost          | Fuel delivery, escort or pirate suppression; shortages affect fleet activity. |
| Shipyard lacks components | Transport goods; construction queues resume after delivery.                   |
| Hostile fleet sighted     | Reconnaissance, intercept or defensive reinforcement.                         |
| Ruins discovered          | Survey, retrieve technology or escort researchers.                            |
| Political unrest          | Support allies, evacuation or logistical assistance.                          |

### Private business and mobile industry

Players and NPC enterprises may own facilities inside another faction’s territory, subject to taxation, licensing, sanctions and confiscation risk. Separate legal ownership from territorial control. Managers, budgets and automated trade routes reduce micromanagement.

Mobile industry supports mining → refining → component production → ship construction and repair. Tankers, factory ships, mobile yards, construction vessels and research ships share cargo and production capacity. Mobile production trades efficiency and capital cost for mobility and independence. It must consume resources, time and operating supplies just like fixed industry.

Acceptance: shortages generate observable price changes and valid contracts; fulfilled deliveries change stock; construction consumes inputs; recovery mechanisms prevent accidental economic deadlocks without granting unlimited AI resources.

<a id="section-08"></a>

## 08 · Colonies, sovereignty & politics

Owning a private facility is not the same as controlling a planet or founding a state. The player may stay independent, govern under another faction, or declare sovereignty when able to sustain it.

### Colony development

Colonisation requires a suitable site, settlers, equipment, resources and logistical support. Aggregate population, growth, employment, habitability, stability, loyalty, education, prosperity and recruitment determine performance. Population and infrastructure unlock building slots; buildings include mines, farms, refineries, factories, power, research, defences, hospitals, administration and shipyards. Specialisation creates trade dependence and meaningful constraints.

### Government evolution

Policy decisions gradually shift political identity along proposed axes of centralisation, civilian versus military authority, private versus state ownership, openness and autonomy. Changes influence taxes, recruitment, relations and internal groups. Government labels emerge from sustained choices rather than a permanent class selection. Factions have leaders, officers, governors and interest groups with loyalty, ambition and influence.

| Political system  | Design behaviour                                                                                                                                            |
|-------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Diplomacy         | Standard relations, trade, non-aggression, defence, military access, tribute, protectorates, war and peace; no complex treaty-clause editor.                |
| Recognition       | Independence may trigger acceptance, sanctions or military opposition; sovereignty is separate from private asset ownership.                                |
| Civil war         | Instability, defeats, rival leaders and separatism can cause a split. Assets, officers and territories choose sides according to loyalty and legal control. |
| Delegation        | Governors, admirals and managers follow player-set budgets, restrictions and priorities; player can intervene.                                              |
| Historical record | Record leadership changes, treaties, wars, territorial changes, faction collapses and major battles.                                                        |

A civil war must create coherent successor states with valid ownership of colonies, fleets, businesses, treasury and technology. The player may support either side, remain neutral, mediate or defect. Internal politics affects the player’s empire as well as AI states.

Acceptance: a player can own a business in another state, found an independent colony, delegate management and continue travelling with a personal fleet. No empire micromanagement is compulsory.

<a id="section-09"></a>

## 09 · Technology, warfare & crises

Technology progresses by acquiring knowledge and developing manufacturing capability, rather than purchasing arbitrary unlocks from a conventional research tree.

### Discovery and reverse engineering

Recover a component, blueprint or vessel through exploration, salvage, trade, capture or espionage. Analyse it, allocate research capacity and materials, build a prototype if required, then unlock production at compatible facilities. The player can install, sell or dismantle a unique item without learning to manufacture it. AI factions discover and exchange technology too.

Suggested technology families include civilian, military, advanced, experimental and ancient equipment. Rare designs may require scarce inputs, specialised infrastructure or high upkeep. Avoid strictly linear superiority. Ancient ruins have an underlying authored history; automated defences are compatible with the absence of living alien factions.

### Strategic warfare

War aims can include systems, infrastructure, trade routes, independence, tribute or regime change. Fleets receive patrol, escort, raid, blockade, intercept, reinforce and invasion orders. Factions finance operations and replace losses through industry. Free movement makes sensor coverage, supply depots and defended assets strategically important.

Ground warfare initially resolves through orbital superiority, forces, planetary defences, supply, duration and occupation resistance. A future separate tactical ground layer uses command orders, terrain, infantry, armour and support units. Keep the strategic outcome model independent of the later tactical scene so automated invasions remain available.

### Long-term threats

Natural events include coalitions, political fragmentation, economic recession, resource competition and military rebellion. Optional crises may include reactivated ancient machines, rogue human automation, hyperspace disruption or industrial collapse. Presets range from disabled to catastrophic; optional crises must not suppress ordinary emergent conflicts or force a formal campaign ending.

The galaxy chronicle tracks faction growth, notable ships, commanders, battles, discoveries and player lifetime statistics. A collapsed empire can be rebuilt. The player’s power should not automatically trigger artificial enemy scaling.

Ground tactical combat is explicitly deferred. Crisis types, probabilities, discovery recipes and planetary combat formulas remain proposed.

<a id="section-10"></a>

## 10 · Interface, art & accessibility

The UI must make complex interactions readable at both one-ship and empire scale. Complexity should emerge from decisions, not from navigation or repetitive orders.

| View                    | Required information and actions                                                                             |
|-------------------------|--------------------------------------------------------------------------------------------------------------|
| Campaign / galaxy       | Free travel, routes, fuel range, calendar, political influence, sensor and economic overlays, notifications. |
| Local system            | Planets, stations, fleets, hazards, interaction and interception.                                            |
| Fleet / officers        | Roster, roles, condition, crew, readiness, logistics, group assignment, flagships.                           |
| Refit / shipyard        | Hardpoints, equipment, constraints, templates, comparison and construction queues.                           |
| Tactical battle         | Selection, groups, orders, formations, reserves, fighter controls, time speed, damage and retreat.           |
| Market / contracts      | Buy/sell, inventory, price freshness, shortages, contract objectives, deadlines and rewards.                 |
| Industry / colonies     | Ownership, slots, population, input/output, queues, budgets, automation.                                     |
| Politics / intelligence | Relations, leaders, treaties, loyalty, intel sources and timestamps, operations.                             |
| Research / chronicle    | Recovered technology, analysis queues, blueprints, manufacturing availability, history and statistics.       |

### Visual and audio direction

Detailed original top-down 2D ship sprites, strong faction silhouettes, visible turrets, engine trails, shield effects, damage, debris and industrial environments. Dark palette with high-contrast information; effects must not obscure tactical state. Ambient electronic and industrial audio, distinct weapons and clear alerts. All shipped assets must be original or appropriately licensed.

### Accessibility and usability

Proposed requirements: scalable UI, remappable controls, readable fonts, tooltips, colour-independent icons, adjustable effects, pause and speed controls, searchable encyclopaedia, recommended fits, clear transaction previews and automation that can be overridden. Onboarding introduces navigation, trade and combat through optional tasks; no tutorial locks the sandbox.

The earlier visual mockups were conceptual, not production assets or functioning interfaces. Original art direction and a dedicated UI/UX specification are still required.

<a id="section-11"></a>

## 11 · Architecture, persistence & modding

Godot 4 is confirmed. This is a design-level technical baseline; the separate technical design document will specify actual interfaces, schemas, algorithms and benchmarks.

### Separation of responsibilities

Use a canonical world-state model with stable IDs for ships, fleets, factions, colonies, businesses, characters and contracts. A simulation scheduler advances the campaign clock. Domain services apply validated commands and emit events. Presentation scenes read state and render the active view, rather than owning permanent economic or political data. Tactical battles operate on explicit snapshots and commit validated outcomes exactly once.

| Layer           | Proposed implementation                                                                                                                                 |
|-----------------|---------------------------------------------------------------------------------------------------------------------------------------------------------|
| Engine and code | Godot 4, 2D renderer, GDScript initially; profile before choosing native or C# optimisation.                                                            |
| Simulation      | Fixed-step tactical physics; scheduled economy, strategic AI and political updates. Distant fleets are data records, not live scene nodes.              |
| Persistence     | Versioned saves, atomic writes, stable references, deterministic random streams and migration tests. Preserve player and AI knowledge independently.    |
| Content         | Data-driven hulls, equipment, factions, recipes, events and scenarios; schema validation and stable content IDs.                                        |
| Modding         | Content, faction and event definitions plus a documented, bounded mechanics extension API. Validate dependencies, version compatibility and load order. |
| Testing         | Headless simulation tests, seeded fixtures, state invariants, reproducible battle cases and save/load round trips.                                      |

### Performance and longevity

Provisional stress targets: 500 systems, 10,000 persistent ships, 100 ships per fleet and up to 200 active tactical warships total, with 60 FPS as an aspiration on a future reference PC. Use scheduled AI, spatial indexing, projectile/effect pooling and reduced-detail distant simulation; calibrate auto-resolution against tactical outcomes. Campaign time behaviour during battles must be defined consistently.

Save the generation seed, actual state, IDs, RNG state, pending events, mod manifest, historic records and intelligence timestamps. Limit unbounded log growth using summaries while preserving meaningful history. GitHub and Codex are proposed development workflow tools; no implementation has begun.

No performance figures are verified. Mod mechanics support requires a defined API; unrestricted execution of untrusted scripts is not assumed.

<a id="section-12"></a>

## 12 · Delivery roadmap & release gates

Develop progressively, with each milestone independently testable and preferably playable. No feature moves into a commercial build solely because it appears in the long-term vision.

| Stage                      | Deliverables / exit condition                                                                                                 |
|----------------------------|-------------------------------------------------------------------------------------------------------------------------------|
| 1\. Foundation             | Godot project, version control, stable IDs, clock, command/event flow, test harness and save skeleton.                        |
| 2\. Navigation             | Seeded systems, free travel, fuel, local interaction and reproducible save/load.                                              |
| 3\. Combat                 | Inertia, orders, targeting, shields, AI, group controls, deployment and battle-state integration.                             |
| 4\. Fleet progression      | Refit, acquisitions, crew, officers, damage, logistics, salvage and capture.                                                  |
| 5\. Economy & contracts    | Production, stockpiles, prices, transport, faction needs and meaningful mission outcomes.                                     |
| 6\. Progression & factions | XP, careers, membership, budgets, diplomacy, exploration and reverse engineering.                                             |
| 7\. Industry & colonies    | Private business, automated trade, basic mobile industry, settlement and governance.                                          |
| 8\. Strategic depth        | Intelligence, basic politics, abstract invasions, limited crises and historical records.                                      |
| 9\. Early Access readiness | Playtesting, stable performance tier, tutorials, original assets, audio, save compatibility and store preparation.            |
| 10\. Full release & beyond | Expanded politics, civil wars, espionage, industry and crises; scenario editor, mod API and eventual tactical ground battles. |

### First playable build: proposed bounded scope

10 systems; three authored faction identities; eight hulls; 12 weapons; eight commodities; up to 20 ships per fleet; five need-driven contract types. Player starts in one ship and can travel, trade, fight, salvage, refit, earn credits and save/reload. Placeholder art must be original or licensed. Basic colonisation may follow once the personal loop is proven.

### Commercial gates

Early Access must already provide a satisfying repeatable sandbox with autonomous factions, meaningful economy, fleet progression, basic colonies, faction careers and stable saves. Full release expands systems and content after validation. Proposed one-time price: £14.99–£19.99 Early Access; £24.99–£29.99 full release. No microtransactions or multiplayer planned. Windows first is proposed; other platforms and Workshop integration are conditional.

Price, timing, final content quantities and store requirements require separate commercial research. Tactical ground battles are not an Early Access gate.

<a id="section-13"></a>

## 13 · Risks, open decisions & acceptance

This document is the baseline for the technical design, content bible, UI/UX specification and implementation plan. Changes should be logged rather than silently overriding confirmed decisions.

| Risk / open decision         | Mitigation or validation                                                                                                                                             |
|------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Simulation stability         | Run seeded 100-year unattended campaigns; inspect budgets, stockpiles, population, wars, ownership and recovery.                                                     |
| Combat scale                 | Profile 20, 40, 60 and 100 ships per side; benchmark projectiles, fighters and AI; publish only verified presets.                                                    |
| Ownership and saves          | Test capture, defection, civil war, bankruptcy, simultaneous contracts and save migration; prevent duplicate assets or rewards.                                      |
| Economic balance             | Validate prices, cargo accounting, AI funding and material conservation; distinguish intentional scarcity from deadlocks.                                            |
| Player experience            | Playtest single-ship opening, career variety, fleet orders, UI clarity, delegation and defeat recovery.                                                              |
| Art and commercial readiness | Confirm commercial clearance of Veyrspan, original faction identity, asset rights, hardware targets, Steam requirements and pricing.                                 |
| Specification gaps           | Choose battle/campaign clock interaction, exact command-load formula, surrender/capture rules, XP curve, faction roster, data schemas and default difficulty values. |
| Scope                        | Keep mobile industry, politics, crises and espionage incremental; separate ground combat and scenario editor from core release gates.                                |

### Product acceptance principles

A new campaign begins with one ship and no territory. The player can advance through combat, commerce or exploration without forced empire building. Battles use orders and momentum. AI actors participate in the same underlying economy and information rules. Contracts address real needs. Persistent assets, ownership and damage survive saving and loading. Defeat permits recovery. Factions can expand and fragment independently. Campaigns continue without mandatory victory.

### Document handoff

Next deliverable: Technical Design Document V1.0, translating the approved baseline into engine modules, data contracts, algorithms, simulation rules, save schemas, tests and milestone acceptance criteria. Follow with the content bible, UI/UX specification and implementation plan before writing Codex instructions.

V1.0 consolidates the prior conversation, not a completed technical specification. All unapproved numbers, names and mechanisms are illustrative; no Codex prompt has been created.
