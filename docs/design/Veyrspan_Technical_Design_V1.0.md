# VEYRSPAN — Technical Design Document

ENGINEERING DESIGN / VERSION 1.0

Architecture, simulation contracts and engineering acceptance criteria for a persistent space sandbox built in Godot 4.

## Purpose and authority

Companion to Veyrspan Master Game Design Document V1.0 (GDD). The GDD governs product requirements. This TDD proposes the implementation decisions needed to make those requirements coherent and testable. It is not source code or a Codex prompt.

Confirmed: Godot 4, 2D, fleet orders only, momentum-based combat, free hyperspace, living economy, persistent ships, player immortality and the remaining GDD decisions. Proposed: every implementation choice, equation, schema and benchmark in this document unless explicitly described as a confirmed requirement. Deferred: future ground combat, scenario editor and expanded mod API.

## Contents

| Section                                      | Page |
|---|---|
| [01 Architecture and project structure](#section-01) | 2 |
| [02 World state and domain contracts](#section-02) | 3 |
| [03 Simulation clock, events and randomness](#section-03) | 4 |
| [04 Galaxy generation and navigation](#section-04) | 5 |
| [05 Tactical battle engine](#section-05) | 6 |
| [06 Battle lifecycle and resolution](#section-06) | 7 |
| [07 Ships, personnel and progression](#section-07) | 8 |
| [08 Economy, logistics and contracts](#section-08) | 9 |
| [09 Industry, colonies and technology](#section-09) | 10 |
| [10 Faction AI and governance](#section-10) | 11 |
| [11 Intelligence, espionage and crises](#section-11) | 12 |
| [12 Persistence and save migration](#section-12) | 13 |
| [13 Content pipeline and modding](#section-13) | 14 |
| [14 Presentation, performance and diagnostics](#section-14) | 15 |
| [15 Tests, build pipeline and milestones](#section-15) | 16 |
| [16 Open decisions and reference material](#section-16) | 17 |

Veyrspan is the approved project name; commercial title clearance remains pending. Engineering specifications are unimplemented and unbenchmarked; numbers are starting values for experimentation, not release guarantees.

<a id="section-01"></a>

## 01 · Architecture and project structure

Design objective: build a data-oriented simulation with replaceable visual scenes. Start with a pinned, supported Godot 4 stable release and typed GDScript. Choose an exact version at repository creation; do not auto-upgrade the engine.

### Layer boundaries

| Layer          | Responsibility                                                                                                                                       |
|----------------|------------------------------------------------------------------------------------------------------------------------------------------------------|
| Domain model   | WorldState and entity records. No dependency on scenes, textures or input. Stable IDs and explicit ownership; expose read-only projections.          |
| Simulation     | Clock, command queue, scheduler and domain services. Sole authority for changing campaign state. Services validate inputs and emit committed events. |
| Battle runtime | Isolated active encounter state, fixed-step movement, weapons, ship AI and deployment. Returns a BattleResult to the campaign.                       |
| Presentation   | Godot scenes for campaign, system, battle and menus. Reads snapshots and submits commands; never alters inventories or ownership directly.           |
| Infrastructure | Content registry, save repository, migrations, settings, logging, test harness and platform adapters.                                                |

### Repository layout (proposed)

project.godot<br>
src/core/ state, clock, IDs, commands, RNG<br>
src/sim/ galaxy, economy, fleets, AI, politics<br>
src/battle/ movement, orders, weapons, resolution<br>
src/persistence/ codecs, migrations, save repository<br>
src/ui/ scenes, view models, controls<br>
content/base/ definitions, locales, original assets<br>
tests/ unit, integration, scenarios, stress<br>
tools/ validators, benchmarks, build scripts<br>
docs/ GDD, TDD, schemas, decision records

### Engine and dependency policy

Use a lightweight composition root (autoload App or equivalent) to own the campaign session and service wiring; do not make every system a global singleton. Use Resource definitions only for trusted authored content, not mutable campaign state. Initial simulation runs on the main thread; optimise measured bottlenecks before adding native code or concurrency. Keep external dependencies pinned and licensed.

### Verification gate

A headless test can create a world, advance time, apply commands and save it without instantiating any graphical scene. Replacing a campaign view must not reset or mutate the world.

<a id="section-02"></a>

## 02 · World state and domain contracts

All persistent entities use opaque string IDs, never array indices or scene paths. Definitions are immutable content; instances hold mutable state and refer to content IDs. Values are stored in explicit units and validated at boundaries.

| Record                 | Minimum fields (illustrative)                                                                                                    |
|------------------------|----------------------------------------------------------------------------------------------------------------------------------|
| WorldState             | schema_version, seed, now_min, id_counter, config, entity registries, RNG streams, scheduler, pending encounter, history         |
| System / body          | id, name, galactic_position_ly, parent_id, orbit_position, deposits, hazard, known discovery IDs                                 |
| Faction / organisation | id, definition_id, treasury_cr, leader_id, policies, relationships, tech_ids, AI agenda                                          |
| Fleet                  | id, legal_owner_id, controller_id, commander_id, flagship_id, ship_ids, position, destination, orders, fuel, supplies            |
| Ship                   | id, hull_def_id, owner_id, fleet_id, name, loadout, hull_current, permanent_faults, crew_count, crew_xp, officer_id, service_log |
| Colony / business      | id, body_id, owner_id, sovereign_id (derived for business), population, slots, buildings, stockpile, cash account, queue         |
| Market / shipment      | id, site_id, inventory by commodity, reserved quantity, price, shipment owner, cargo, origin, destination, status                |
| Character / player     | id, faction_id, role, age (NPC), skills, XP, loyalty, relationships, assignments, personal account                               |
| Contract / project     | id, sponsor_id, need_key, objectives, escrow, claimant_id, deadline, progress, state                                             |
| Knowledge / battle     | observer_id, target_id, observed_at, data, source, confidence; encounter_id, participants, snapshot, result status               |

### Ownership and units

Legal ownership, operational control, fleet membership and territorial sovereignty are distinct. A government ship may be controlled by a player officer; a private factory remains privately owned after a system changes sovereign. Use one authoritative membership relation and derived indexes, not two independently editable lists. Money is integer credits; commodities use integer base units; campaign time uses integer minutes; positions use light-years in hyperspace and metres in tactical space. Display conversions must not change state.

### Command and event interface

Command { id, actor_id, type, payload, expected_revision }<br>
Result { accepted, error_code, revision, events\[\] }<br>
Event { id, tick, type, entity_ids\[\], payload }

Validate actor permissions, state revision, funds, capacity and availability before applying. Commit all related changes together; reject without partial mutation. Events are outputs for history, notifications and follow-up scheduling, not a second source of truth.

### Verification gate

Every ship belongs to at most one fleet; all live references resolve; no negative balances unless an explicit debt account permits it; duplicated command IDs cannot duplicate assets or rewards.

<a id="section-03"></a>

## 03 · Simulation clock, events and randomness

Use a single authoritative campaign clock separate from the physics clock. Campaign speed changes the rate at which simulated minutes advance, not the meaning or order of scheduled events.

### Calendar and update schedule

Proposed start: 1 January 2180, 00:00. Store elapsed minutes as an integer and derive Gregorian display dates. Process all due events when advancing time; pause advances neither clock. Cap per-frame work and carry backlog forward rather than silently dropping simulation ticks.

| Frequency     | Processing rule                                                                                                                                           |
|---------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------|
| Campaign hour | Move fleets, consume travel fuel, update encounters and local sensor observations. Use swept segment checks so fast fleets cannot pass targets unnoticed. |
| Daily         | Resolve arrivals and production, apply consumption, update stock and prices, assess faction needs and expire contracts.                                   |
| Weekly        | Review strategic AI objectives, procurement, fleet assignments, diplomacy and logistics plans.                                                            |
| Monthly       | Population, salaries/upkeep, fiscal reporting, loyalty and political pressure. Update budgets and officer ageing.                                         |
| Event-driven  | Battle outcomes, ownership transfers, shipment losses, contract completion, tech unlocks, crisis triggers.                                                |
| Yearly        | Aggregate historical statistics and prune replaceable low-value telemetry.                                                                                |

### Ordering and reproducibility

At equal timestamps use explicit priority, then sequence ID. Recommended daily order: arrivals, production, consumption, market repricing, needs, contract creation, AI planning. Process newly generated events after the current transaction, with a recursion/work limit. Stable iteration order for entities and named random streams (generation, economy, AI, battles, events) prevent unrelated changes from perturbing the entire simulation. Persist each stream state; seed alone is insufficient.

### Battle clock decision

Proposed for first release: freeze campaign advancement during a player-controlled tactical battle. At resolution, apply one bounded campaign duration derived from battle duration and handle resulting scheduled events in chronological order. Reserve participants and block conflicting actions until results commit. AI-only encounters resolve at campaign time without loading scenes. Do not allow campaign-time advances inside the tactical scene. This avoids simultaneous destruction of the same ship in two encounters.

### Performance tiering

Every fleet retains its identity, travel route, cargo and exact ownership regardless of distance. Only representation and decision frequency change. Distant simulation must not create free ships, teleport goods or bypass fuel costs. Background updates use the same accounting and encounter contracts as visible entities.

### Verification gate

Identical initial state, same engine build and commands produce the same campaign state hash under headless tests. Cross-platform bit-identical tactical physics is not promised; outcomes must still preserve invariants.

<a id="section-04"></a>

## 04 · Galaxy generation and navigation

Generate a seeded, navigable frontier with fixed lore faction definitions and variable starting circumstances. No mandatory hyperlane graph: fleets can move freely between coordinates, subject to fuel and hazards.

### Generation pipeline

1\. Validate campaign preset and seed. 2. Place stars using bounded minimum separation and chosen density profile. 3. Generate bodies, deposits, stations, hazards and ruins from independent streams. 4. Place selected authored factions, ensuring viable economic starting assets. 5. Generate initial markets, fleets, commanders and relationships. 6. Place the player at a safe starting market with one ship, no territory, sufficient fuel/supplies and at least one viable contract or trade opportunity. 7. Validate reachability, references and supply access; retry a bounded number of times or report an actionable error.

### Travel and detection

Store galactic positions in LY and heading vectors. Each travel leg records start, destination, departure, speed, expected arrival and route hazard exposure. Plan routes across a coarse hazard-cost grid with arbitrary start/end points, optionally smoothing segments; no graph of required star-to-star connections. Direct travel is valid if safe and affordable. Estimate detours and resupply with the known map, never hidden world truth.

speed = min(ready ship cruise speeds) × readiness_factor<br>
fuel_used = sum(ship fuel_per_LY) × distance × hazard_factor<br>
supplies_used = sum(ship supply_per_day) × elapsed_days

These equations are provisional. Accumulate fractional consumption internally with fixed-point remainders, deduct integer quantities only when due, and do not reset remainders at route changes. Stop or reduce movement when fuel runs out; allow rescue or emergency refuelling. Display projected range and reserve warnings before departure.

### Local systems and encounters

Enter a system by reaching its arrival region. Local movement uses system coordinates and travel costs; locations are linked to the persistent galactic record. Sensor sweeps use spatial partitions, range, signature and interference; contact confidence reflects observations. Interception requires a reachable target and valid pursuit order, not merely clicking a stale marker. Encounter creation reserves fleets and snapshots participants.

### Verification gate

For at least 100 test seeds per supported size, start conditions are reachable, no duplicate IDs exist, and navigation respects fuel and hazards. A fleet can navigate between arbitrary coordinates without using a fixed lane.

<a id="section-05"></a>

## 05 · Tactical battle engine

Confirmed: pausable real-time 2D combat, fleet orders only, momentum/inertia and balanced tactical realism. Proposed: custom fixed-step kinematic simulation with explicit acceleration, bounded turning and predictable collision handling; avoid full orbital physics.

### Motion and ship AI

a = clamp_length(requested_thrust / mass, max_accel)<br>
v_next = clamp_length(v + a \* dt, speed_cap)<br>
x_next = x + v_next \* dt<br>
heading_next = rotate_toward(heading, desired, turn_rate \* dt)

Initial physics target: 60 Hz; AI planning at 5–10 Hz staggered by ship, with safety checks every physics step. Apply braking thrust explicitly (stopping distance approximately v² / 2a). Separate facing from travel direction. Engine faults modify available thrust and turn rate. Ship controllers seek formation slots, avoid collisions, maintain preferred range and respect retreat orders. Use spatial hashing to avoid all-pairs queries; avoid relying on perfect formation geometry.

### Order hierarchy and precedence

| Order layer      | Rules                                                                                                                                          |
|------------------|------------------------------------------------------------------------------------------------------------------------------------------------|
| Fleet / group    | Move, engage, hold, escort, screen, flank, focus fire, withdraw. Group orders apply to members unless superseded by a ship override.           |
| Individual ship  | Explicit order overrides group; survival/collision safety can interrupt, then resume. Display reason when an order cannot be executed.         |
| Doctrine         | Default preferred range, aggression, target selection, formation tolerance and retreat thresholds; applies when no more specific order exists. |
| Fighter squadron | Automatic carrier doctrine or manual intercept, escort, strike, patrol and recall; return when depleted or carrier withdrawn.                  |

### Weapons and damage pipeline

Weapons validate range, firing arc, cooldown, power and remaining tactical ammunition. Projectiles use swept collision; beams resolve along their path. Apply shield coverage and energy absorption, armour mitigation, hull damage, then subsystem faults; clamp all values. Shield modes (directional, full, adaptive, segmented) share an interface with distinct coverage and recharge rules. Do not create permanent damage on every hit; evaluate critical damage at defined thresholds using the battle RNG. Damage types and coefficients live in content data.

### Verification gate

Mixed ships execute move, escort, focus fire and retreat using AI only. A heavier ship brakes more slowly under equivalent thrust; a flank can bypass a directional shield. No manual steering or aiming is necessary.

<a id="section-06"></a>

## 06 · Battle lifecycle and resolution

A battle is a transaction with its own runtime state. Strategic fleets and individual ships remain canonical campaign entities; the battle scene renders a working snapshot and cannot directly remove or transfer them.

### Encounter state machine

DETECTED → RESERVED → DEPLOYMENT → ACTIVE<br>
→ RESOLVED → COMMITTED → CLOSED<br>
→ CANCELLED (before active only)

Encounter includes participant IDs, allegiance, initial ship records, location, seed, deployment configuration and reserves. At start, lock participants and allocate active slots fairly by side. Presets of 20/40/60/100 active warships per side are proposals; reinforcement enters from defined safe regions when slots become free. A multi-faction alliance shares its side allocation. Fighters and projectiles have separate budget limits, not warship slots.

### Result contract

| BattleResult field       | Meaning                                                                                                      |
|--------------------------|--------------------------------------------------------------------------------------------------------------|
| encounter_id / result_id | Stable idempotency key and link to locked snapshot                                                           |
| ship_outcomes            | Per-ship ID, surviving/destroyed/disabled/retreated status, final hull, faults, crew loss, ammunition and XP |
| capture_candidates       | Disabled or surrendered enemy hulls eligible for boarding, not yet granted to any owner                      |
| wrecks                   | Unique wreck IDs tied to original hull; recoverable components, cargo and expiry                             |
| fleet_outcomes           | Retreat destinations, regrouping, costs, remaining command capability                                        |
| duration / history       | Elapsed tactical time, campaign time adjustment, notable events and summary                                  |

Validate result against participants, conservation constraints and already-committed IDs. In one transaction apply losses, ownership changes, crew, rewards and wreck creation, then release locks. If a ship is recovered, it retains its original identity; a wreck cannot be salvaged twice. Battle destruction and ship restoration are distinct states.

### Automatic resolution

Use a seeded coarse engagement model that estimates effective damage, defence, range compatibility, readiness, doctrines, retreat thresholds and numerical superiority over several phases. Resolve individual hull outcomes, not just a winner. Use true participant data only inside the encounter resolver; pre-battle estimates use observer knowledge. Compare results against benchmark tactical battles to tune systematic bias. Player may delegate an encounter rather than command it.

### Verification gate

Save/load before and after combat, retreat, simultaneous losses, reserve entry, boarding and duplicated result submission. A ship cannot be present in two battles or receive the same reward twice. All resolution modes use the same campaign result contract.

<a id="section-07"></a>

## 07 · Ships, personnel and progression

Ships are persistent named assets. Separate content hull specifications, installed equipment, current damage, structural faults, personnel and operational readiness. Refit changes equipment, never the identity of a vessel.

### Ship fitting and damage

Hull definitions contain class, mass, thrust, crew range, cargo, hull and armour, hardpoint geometry and compatible module slots. Equipment defines type, size, mass, power, price, tech prerequisite and effects. Validate slot compatibility, total power and fitting limits before committing purchase or refit. Templates store definition IDs and slot mappings, not references to owned equipment. Preview availability and total cost before execution.

Routine repair restores current hull up to effective maximum. Permanent faults are typed records with severity, source and restoration recipe. Effective maximum = base hull × product of applicable fault multipliers, clamped to a safe minimum. Restoration consumes funds/materials and reserved yard time; ordinary supplies cannot silently remove faults. Record major repairs, transfers and battles in ship history.

### Fleet command and personnel

load = sum(hull_command_weight) + group_coordination_cost<br>
capacity = base + officer_bonus + flagship_bonus + skill_bonus<br>
overload = max(0, load - capacity) / max(1, capacity)

Apply capped coordination penalties to overload, not an arbitrary universal 100-ship ownership cap. Fuel, supplies, crew availability and deployment limits remain separate. Flagship must be a live member of its fleet; if lost, remove bonuses and allow reassignment. Crew counts and aggregate XP are tracked; reinforcement uses weighted average experience. Named officers have exactly one active assignment and can be retired, captured or killed.

### Acquisition, salvage and progression

Purchase, construction, salvage and capture all use a common ownership transaction. Boarding requires a disabled/surrendered target, available boarding capability and a resolved contest. Automated salvage ranks recoveries by value, utility and cargo cost; detailed mode permits selecting components or hulls. Recovering a hull consumes the corresponding wreck record. XP awards reference unique completed events; level thresholds and skill prerequisites are data-driven. Use capped or diminishing bonuses to preserve the immortal campaign. Defeat presets change losses and recovery costs but cannot end the character permanently.

### Verification gate

Reject incompatible fits, double-selling, duplicate salvage and over-assigned officers. Verify flagship loss removes bonuses; restoring permanent damage does not create a new ship. Every defeat preset offers a viable recovery path.

<a id="section-08"></a>

## 08 · Economy, logistics and contracts

Model detailed stock-based markets without requiring every crew consumable to be managed. Fuel and supplies are the only fleet operating consumables; other commodities support industrial and colony production.

### Commodity accounting and prices

Each market stores on-hand quantity, reserved quantity, target stock, base price, last update and legal trade restrictions. Production consumes inputs and adds outputs atomically. Consumption removes goods; shipments transfer existing inventory into cargo and later into destination inventory. Sources/sinks such as extraction, upkeep, spoilage and battle loss must be explicitly logged for conservation tests.

available = on_hand - reserved<br>
ratio = (target_stock + epsilon) / (available + epsilon)<br>
raw_price = base_price \* clamp(ratio ^ elasticity, 0.4, 4.0)<br>
price_next = round(lerp(price_now, raw_price, smoothing))

Illustrative initial pricing: epsilon prevents division by zero, elasticity and smoothing are commodity-level tunables. Tariffs, fees and bid/ask spread affect transaction price, not base stock signal. Requote large orders by quantity or price bands and prohibit negative inventory. Use exact integer credit settlement. AI and player both transact against real stock and available funds.

### Trade and logistics

AI trade selects source/destination from its knowledge, estimates profit after fuel, supplies, fees and threat exposure, reserves cargo and funds, then assigns a real fleet. Arrival transfers cargo, releases reservations and settles payment. Cancelled or destroyed shipments release outstanding reservations but do not recreate lost cargo. Routine resupply uses accessible markets or mobile industry; fleets may request automated purchase up to a budget and reserve floor.

### Need-driven contract state machine

OPEN → ACCEPTED → IN_PROGRESS → COMPLETED → PAID<br>
→ FAILED / EXPIRED / CANCELLED

Needs are keyed by sponsor, target and problem type (e.g., fuel deficit at a colony). Allocate an escrowed budget, deduplicate outstanding contracts, set quantity/deadline and issue a mission. Objective completion must be verified from world events, not UI clicks. AI contractors compete for the same needs. If the underlying need disappears, apply disclosed cancellation or partial-completion terms; release unused escrow.

### Verification gate

A lost fuel convoy reduces stock and raises price; funded delivery contracts appear; successful delivery raises stock and pays once. Test 30-day conservation across production, trade, shortages, upkeep and losses. No infinite arbitrage from a buy/sell round trip.

<a id="section-09"></a>

## 09 · Industry, colonies and technology

Private businesses, colonies, fixed shipyards and mobile industrial fleets share production rules. Sovereignty, legal ownership and operational control remain distinct.

### Industry and construction

A facility exposes production recipes, input/output capacity, workforce demand, owner account, power requirements and operating condition. Daily production batches use the minimum of available inputs, workforce, output storage and capacity. Reserve required materials for queued projects and consume them at agreed milestones. Each project has a unique ID, recipe, required work, progress, funding and completion action; no output is created until work is complete.

| Facility                     | Specialisation                                                                                                                                |
|------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------|
| Planetary / orbital industry | Building slots, workforce, infrastructure, stationary capacity and local market access.                                                       |
| Mining / mobile refinery     | Extract from a tracked deposit; convert raw resources into fuel, metals and other outputs.                                                    |
| Mobile factory / shipyard    | Use fleet cargo, eligible modules and station-keeping state; pause construction during travel or combat. Limit hull sizes by yard capability. |
| Ship construction            | Known blueprint, compatible yard, material reservation, paid work and launch destination. Create ship ID only once at completion.             |
| Restoration / research       | Specialist recipes; projects can pause for missing materials or personnel without losing all progress.                                        |

### Colonies and population

Settlement requires a valid site, colonists, initial supplies and infrastructure. Building slots are derived from population bands and infrastructure level, with upgrades and occupied-slot checks. Monthly aggregate population growth and migration depend on habitability, food access, employment, stability and housing; bound changes and conserve migrants across origins/destinations. Taxes transfer credits from applicable incomes to treasury. Private facilities maintain separate cash accounts and can change owners independently of the colony.

### Discovery and manufacturing knowledge

Technology records progress from unknown to recovered, analysed, reverse-engineered and manufacturable. A unique item can be installed without its blueprint. Research projects require artefacts, lab capacity, time and materials; prototype stage may consume equipment according to the recipe. Knowledge is held by an organisation or player and transferred explicitly through sale, espionage, defection rules or discovery. No passive conventional research tree unlocks equipment.

### Verification gate

A mobile fleet mines, refines and constructs a permitted hull without owning territory. A colony cannot exceed available slots; production halts with missing inputs. Blueprint ownership alone cannot bypass material or facility requirements.

<a id="section-10"></a>

## 10 · Faction AI and governance

AI organisations act on limited observations, budgets and authored doctrine. They compete with the player using shared commands, not privileged resource spawning. Design a simple explainable utility-based planner before attempting deeper political simulation.

### Strategic decision cycle

Each planning period builds a belief snapshot from its knowledge, evaluates needs (survival, supplies, security, profit, expansion, research, politics), and scores candidate actions. A proposed utility score combines urgency × expected benefit × success estimate minus cost and risk, with faction-specific weights. Filter actions for affordability and prerequisites. Reserve resources when issuing orders; apply cooldowns and commitment windows to prevent oscillation. Tactical AI is separate and sees only battle-local information.

| Planner     | Examples                                                                                                                    |
|-------------|-----------------------------------------------------------------------------------------------------------------------------|
| Economic    | Maintain reserve stock, purchase missing inputs, commission contracts, invest in profitable or critical production.         |
| Military    | Assign patrols, protect convoys, replace losses through shipyards, retreat from unsustainable wars.                         |
| Diplomatic  | Standard trade, access, alliance, non-aggression, war and peace; evaluate relations, military balance and unmet objectives. |
| Territorial | Survey viable sites, secure routes, establish colonies and defend assets rather than claim empty map polygons.              |
| Political   | Manage interest groups, policy changes, leaders, loyalty and succession; initiate a split only after sustained instability. |
| Delegation  | Player governors, admirals and business managers use the same planners within assigned budgets, areas and restrictions.     |

### Faction membership and evolving government

Military service record links character, rank, salary, assignments and government-controlled fleets. Membership transitions validate conditions and recall or contest assigned assets. Personal property remains separate. Policy changes adjust government axes over time, update interest-group support and determine descriptive government labels. Standard diplomatic agreements are typed records with parties, duration, obligations and termination state.

### Civil war and sovereignty transfer

A split creates a successor organisation with a new instance ID and inherited lore lineage. Determine allegiance for officers, fleets and settlements using loyalty, local interests and legal authority; produce a validated transfer plan. Transfer assets, reserved funds, queues, contracts, technology rights and relationships according to explicit rules; preserve private ownership unless a confiscation event applies. Commit atomically. Recompute indexes and border influence; publish one coherent political event.

### Verification gate

Headless faction scenario demonstrates funded procurement, formation of a patrol, war-related logistics, a controlled defection and a civil war with no orphaned assets or duplicate balances.

<a id="section-11"></a>

## 11 · Intelligence, espionage and crises

Knowledge is observer-specific, time-stamped and distinct from the true world state. The UI and AI must not derive secret information by directly querying canonical enemy entities.

### Intelligence representation

| Observation type       | Proposed treatment                                                                                                                          |
|------------------------|---------------------------------------------------------------------------------------------------------------------------------------------|
| Geography              | Persistent revealed location and surveyed attributes; no automatic loss of discovered star coordinates.                                     |
| Fleet contact          | Last observed position, heading, estimated size/class, timestamp, source and confidence. Increasing position uncertainty with elapsed time. |
| Market / colony report | Last known stock, approximate prices, production and ownership; mark stale or unknown.                                                      |
| Political report       | Last confirmed leaders, relations, treaties, loyalty estimates and classified observations as permitted.                                    |
| Recon / agent network  | Observation capability, collection interval, reliability, cost and exposure risk.                                                           |

confidence(t) = initial_confidence \* 2 ^ (-age / half_life)

Half-life varies by observation type and source. It is not a universal probability of correctness. New observations supersede or reconcile older data; confidence cannot grow merely from the passage of time. Expired contacts remain as dated historical records or are archived. Fog overlays show knowledge, not ground truth. Use separate observer registries and access-controlled projection methods.

### Espionage

Operations are data-defined projects: type, sponsor, target, agent, funding, preparation, prerequisites and risk. An operation resolves against actual target security using a seeded roll; sponsor sees estimates derived from known intelligence. Outcomes generate validated effects (new observations, stolen blueprint, bounded disruption, diplomatic incident). Counterintelligence can detect agents; cooldowns, costs and limited effects prevent effortless faction destruction.

### Crises and world history

Natural instability, shortages and coalitions are ordinary simulation outcomes. Optional crisis definitions declare eligibility, triggers, intensity, cooldown, scope and termination. Disabled crisis mode suppresses optional crisis scheduling only. Ancient automated defences do not imply active living alien factions. History events carry IDs and timestamps; preserve notable ships, wars, discoveries, political changes and aggregate yearly statistics. Never trigger a mandatory victory/end state.

### Verification gate

A hidden enemy moves after a report; neither player nor AI sees the new location without an observation. Disabling crises preserves normal warfare. Replay an espionage/crisis scenario and verify only intended assets and records change.

<a id="section-12"></a>

## 12 · Persistence and save migration

Saves are versioned snapshots of canonical state, not a collection of scene nodes. Serialize explicit primitive fields and stable IDs. Start with readable JSON for debugging; benchmark compression and chunking before changing format.

### Save envelope and compatibility

{ "format": "veyrspan", "schema_version": 1,<br>
"build_id": "\<pinned build\>", "content_manifest": \[\],<br>
"campaign_id": "...", "world": {}, "rng": {},<br>
"scheduler": {}, "history": {}, "checksum": "..." }

Use a documented canonical encoding for checksums and test hashes (stable key order, explicit number conversion). Encode large integer counters or IDs as strings where necessary to prevent precision loss through JSON. Save actual generated geography, all records, clocks, reservations, transactions, player and AI knowledge, config and content manifest. Do not regenerate changed world state from seed on load.

### Crash-safe save sequence

At a committed command boundary, capture a consistent snapshot. Write a temporary file in the same directory under user://, flush and close, then verify checksum and schema by reopening. Preserve the previous valid save as a backup and replace the main slot using checked filesystem operations. On failure retain the last good copy and report the error. Platform-specific rename/replace behaviour must be tested; do not assume guaranteed atomic replacement on every filesystem.

### Load and migration sequence

Read bounded data, validate envelope, compare engine/content versions, verify checksum, and migrate one schema version at a time in memory. Resolve IDs and rebuild derived indexes. Validate inventories, ownership, clocks and pending operations before switching the active session. Refuse unknown future schemas and missing required mods with actionable diagnostics; retain original save. Never execute objects or scripts deserialised from untrusted files.

Initial recommendation: disable saving during active tactical combat, permit pre-battle autosave and post-result save. Later mid-battle saves require serialising full battle runtime, locks and RNG without reapplying outcomes. Support several manual slots and rotating autosaves; Ironman remains a configurable future option. Summarise repetitive history instead of growing logs indefinitely.

### Verification gate

Round-trip state hashes before and after key transactions. Test interrupted write, corrupted file, stale temp, older schema, missing mod, duplicate battle result, and loading when another campaign is active. Original save survives failed migration.

<a id="section-13"></a>

## 13 · Content pipeline and modding

Keep base content and future mods data-driven. Build stable content identifiers and schema validation before adding large amounts of artwork or gameplay content. Mod support includes content, factions, events and mechanics, with the full extension API staged after the core game.

### Content definitions

{ "id": "base:frigate_patrol", "schema": 1,<br>
"name_key": "hull.frigate_patrol.name", "class": "frigate",<br>
"mass_kg": 180000, "hull_hp": 1000, "crew_max": 40,<br>
"fuel_per_ly": 3, "slots": \[{"id":"fore","size":"small"}\],<br>
"sprite": "base:frigate_patrol_sprite" }

Illustrative record only. Actual schema and balancing are owned by the content bible and validated against this TDD.

| Content domain        | Validation                                                                                                              |
|-----------------------|-------------------------------------------------------------------------------------------------------------------------|
| Hulls / equipment     | Unique IDs, positive physical stats, compatible slots, valid tech and asset references.                                 |
| Economy / industry    | Known commodities, nonnegative recipes, valid capacity, no free recursive production loops unless deliberately defined. |
| Factions / characters | Authored lore and doctrine, compatible starting assets, valid policy and relation definitions.                          |
| Events / contracts    | Known triggers, conditions, actions, effect caps and unique mission keys.                                               |
| Scenarios             | Valid geography, ownership, starting resources, fleet composition and diplomacy; editor uses same validation.           |

### Mod packaging and mechanics

Manifest includes namespaced mod ID, version, supported game/API versions, dependencies, content paths, overrides and checksum. Resolve dependencies with a deterministic topological order; reject cycles, collisions without declared override and malformed entries. Save active manifest and content hashes. Use a declarative event/condition/action API first, with whitelisted effects and quotas. Extend via documented hooks and schema versions; unrestricted third-party GDScript or native code is not part of the initial design.

Load untrusted assets/data from allowed directories only, reject path traversal, archive bombs, excessive sizes and executable content. All base sprites, audio, fonts and content require provenance and commercial rights. A future scenario editor writes validated scenario data; Workshop integration must not bypass validation.

### Verification gate

Load a test mod adding a hull, faction and event; reject missing dependencies, cyclic load order, invalid values, traversal paths and broken references. Save/reload with an identical manifest.

<a id="section-14"></a>

## 14 · Presentation, performance and diagnostics

Keep the presentation responsive during large-scale simulation. Do not expose hidden state in view models. Original 2D assets must remain separate from simulation data and use consistent units, sprite pivots and hardpoint coordinates.

### Presentation interfaces

Campaign, system, battle, fleet, refit, market, contract, industry, colony, diplomacy, intelligence, research and history scenes consume read-only view models. UI actions submit validated commands; display acceptance or reason for rejection. Use virtualised large lists, filtered views, selection groups, tooltips, visible timestamps, colour-independent status cues, remappable input and accessible scaling. Preserve selection and camera when refreshing views. Audio and effects are subscribers, not authoritative gameplay actions.

### Performance targets and instrumentation

| Benchmark         | Proposed acceptance target                                                                                                                               |
|-------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------|
| First playable    | 10 systems, 3 factions, 8 hulls, up to 20 ships per fleet; stable continuous play and save/load.                                                         |
| Tactical scale    | 20, 40, 60, 100 ships per side, plus fighters and projectiles. Aim for 60 FPS (16.7 ms/frame) on a defined reference PC; measure p95 and p99 frame time. |
| Campaign scale    | 30–500 systems and up to 10,000 persistent ships as stress goals. Benchmark daily and monthly ticks, memory and long-run stability.                      |
| UI responsiveness | No long main-thread stalls from daily ticks, large rosters or autosave. Provisional p95 UI response below 100 ms; measure on reference hardware.         |
| Persistence       | Record save size, write/load duration and peak memory. Set budgets after representative late-game fixtures.                                              |

Instrument per-domain tick time, entity count, spatial queries, projectile/fighter counts, memory, save size, AI plans, market shortages and error counts. Run release-export benchmarks, not editor-only measurements. Keep rendering lightweight using pooled projectiles/effects, culling, batched visuals where useful, staggered AI and data-only distant fleets. Lower optional effects before reducing simulation correctness.

If profiling identifies a true bottleneck, evaluate tighter data layouts, Godot server APIs or isolated worker calculations. Workers receive immutable snapshots and return proposals; the simulation commits in stable order. Keep scene-tree mutation on the main thread. Consider GDExtension or C# only after measured evidence and compatibility review.

### Verification gate

Publish supported galaxy/deployment presets only after benchmark runs with documented hardware, engine build, scene complexity and reproducible seeds. No 500-system or 200-warship guarantee exists yet.

<a id="section-15"></a>

## 15 · Tests, build pipeline and milestones

Test each milestone before extending the feature set. Run the same domain code in interactive scenes and the headless test harness. CI should check content, tests and exports using the exact pinned engine version.

### Test matrix

| Test family       | Required evidence                                                                                                                       |
|-------------------|-----------------------------------------------------------------------------------------------------------------------------------------|
| Unit / invariant  | IDs, references, pricing, fuel, damage, fitting, calendar, skill thresholds, ownership and transaction atomicity.                       |
| Integration       | Trade shortage → contract → delivery; capture → salvage → reverse engineering; defeat → recovery; civil war → ownership transfer.       |
| Seeded scenarios  | Reproducible galaxy and AI outcomes, no hidden intel, diplomacy obligations, optional crisis toggles, valid mod loading.                |
| Combat fixtures   | Momentum, shields, order precedence, collision avoidance, reserves, retreat, fighter orders and autoresolve calibration.                |
| Persistence       | State round-trip, crash recovery, migration, duplicate event handling, missing content and corrupted files.                             |
| Stress / playtest | 100-year unattended runs over several seeds, 200-warship stress, economy diagnostics, opening-loop usability and delegated empire play. |

### Delivery gates

| Milestone               | Exit condition                                                                                         |
|-------------------------|--------------------------------------------------------------------------------------------------------|
| M1 Foundation           | Pinned engine, Git repo, state, clock, ID generator, validation, headless tests, initial save format.  |
| M2 Navigation           | Seeded map, travel, local interactions, sensors and save/load.                                         |
| M3 Combat               | Tactical orders, movement, damage, deployment and committed battle result.                             |
| M4 Fleet progression    | Refit, acquisition, crew, officers, flagship, logistics, salvage and recovery.                         |
| M5 Economy / missions   | Conserved resources, prices, funded contracts, traders and player progression.                         |
| M6 Faction / technology | Autonomous budgets, fleets, diplomacy, membership, discoveries and reverse engineering.                |
| M7 Industry / state     | Businesses, mobile production, colonies, delegation and abstract invasion.                             |
| M8 Strategic / release  | Intel, basic politics/crises, original assets, tutorials, profiling, tested saves, Early Access build. |

CI proposed: validate data and run headless tests on every pull request; run heavier seeded simulations and release builds separately. Maintain reproducible fixtures, changelog, migration log and third-party licence register. Tag playable milestones; no untested feature is promoted solely because it appears in the GDD.

Later: expanded civil wars, espionage, mobile industry, mechanics API, scenario editor, tactical ground combat and Workshop. Ground combat uses the strategic invasion result interface rather than replacing it.

<a id="section-16"></a>

## 16 · Open decisions and reference material

The following decisions are engineering proposals, not confirmed product changes. Resolve them through small experiments and record approved outcomes in architecture decision records before production depends on them.

| Decision / risk     | Proposed resolution or experiment                                                                                                                  |
|---------------------|----------------------------------------------------------------------------------------------------------------------------------------------------|
| Exact Godot release | Pin a stable 4.x release and matching export templates; verify test runner and target OS. Renderer selection based on compatibility and profiling. |
| Combat time         | Freeze strategic time during player battle, then advance a bounded duration. Prototype event ordering and participant locks.                       |
| Command scale       | Tune hull weights and leadership/flagship bonuses. Test a 100-ship mixed fleet without forcing micromanagement.                                    |
| Combat model        | Prototype custom kinematics, shield modes and collision handling; compare against alternative Godot physics approach if needed.                    |
| Economy recovery    | Test 100-year runs, supply shocks, escrow, bankruptcy and AI recovery; tune extraction, sinks, reserves and import sources.                        |
| Ownership           | Specify boarding contest, government asset recall, civil-war treasury allocation and technology transfer in dedicated fixtures.                    |
| Persistence         | Test JSON size, large integers, backup/rename semantics, migrations and mod manifests before Early Access.                                         |
| Scope and balance   | Validate the opening loop first. Exact XP curve, faction roster, content numbers, price, hardware and launch schedule remain open.                 |

### Reference baseline

Internal: Veyrspan Master Game Design Document V1.0, 13 December 2026, especially sections 01, 05–09 and 11–13. This TDD retains the confirmed product requirements and refines the implementation guidance.

Godot documentation (stable branch; checked 13 December 2026):

Command line tutorial (headless execution and exports)<br>
https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html

Thread-safe APIs (threading boundaries)<br>
https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html

Optimization using Servers (profiling-driven lower-level APIs)<br>
https://docs.godotengine.org/en/stable/tutorials/performance/using_servers.html

Runtime file loading and saving (asset and archive loading)<br>
https://docs.godotengine.org/en/stable/tutorials/io/runtime_file_loading_and_saving.html

### Document handoff

Next: Game Content Bible V1.0, then UI/UX Specification and Development Implementation Plan. No Codex development prompt, source repository, game code or verified benchmark has been produced by this document.
