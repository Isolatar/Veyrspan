# Campaign saves

[Technical design §12](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-12) · [Reference save](../../tests/fixtures/saves/v1.json) · [Tests](../../tests/persistence/test_saves.gd)

## API and ownership

Use [SaveRepository](save_repository.gd) from a trusted simulation boundary. A
single writer owns each slot. Both calls are synchronous and return a dictionary
with an empty `error_code` on success. The caller owns campaign identity.

- `save_slot(slot, world, campaign_id)` accepts an ASCII identifier such as
  `manual_1` and a nonblank campaign ID without surrounding whitespace.
  Save after setup, between commands and outside event dispatch. A paused
  clock or an unfinished time advance can be saved. Save before reserving
  [encounter participants](../battle/README.md). Open encounters block
  save and session replacement until a valid boundary.
- `load_slot(slot)` returns a fresh `world`, its `campaign_id` and a `source`
  of `primary` or `backup`. Check the result and campaign ID before adopting
  it. Loading never changes a running world or writes to the slot.

The [command map](../../docs/command-map.md) uses the navigation quicksave. Optional Ironman checkpoints use a separate campaign slot.
Active tactical runtime and mod loading remain outside this format.

## Storage and recovery

A slot lives at `user://saves/slot_<slot>.json`. Each file is limited to
16 MiB of UTF-8 JSON. To locate it on disk, use Godot's **Project → Open
User Data Folder** and open `saves`.

1. Validate any existing primary. Refuse to overwrite an unreadable, damaged
   or incompatible primary.
2. Write beside it with the `.tmp` suffix, flush, close and reopen. Compare
   the exact text and validate the checksum, schema and reconstructed world.
3. If a valid primary exists, copy its bytes through the same checks to
   `.bak.tmp` and rename that file to `.bak`.
4. Rename the verified `.tmp` to the primary path. Check both rename results.
   A staging file left by an interruption is ignored on load and discarded
   before reuse.

The primary stays in place until the last rename. On failure after backup
installation, the backup holds the last valid primary. Replacement depends
on filesystem and platform semantics. The Linux tests cover failed staging
and recovery. Power-loss durability and Windows replacement still need testing.

| Result | Caller action |
| --- | --- |
| `source == "backup"` | Report `primary_error` and the possible loss of recent progress. Keep both originals and save recovered progress to a new slot. |
| `not_found`, checksum, parse or validation error | Inspect `backup_error` if present. Keep the running campaign and preserve damaged files for diagnosis. |
| `unsupported_schema`, `unsupported_preset`, `incompatible_build`, `missing_content`, `too_large` | Use a compatible build with the required content and capacity. Loading stops before fallback to avoid silently reverting progress. |
| `existing_save_invalid` | Inspect `primary_error`. Use a fresh slot. |
| `not_at_boundary` | Finish setup or dispatch, or return to a boundary with no open encounters. |
| Directory, staging, write, verification, backup or replacement failure | Keep the running world. Check space and permissions, then retry or use a new slot. |

## Schema and migration log

**Version 17 · [Faction service](../../docs/faction-service.md)** uses
`base:faction_service@1` for the standalone posting exercise. The history
contains battles and a service journal. Each order has a command ID, actor,
type, payload with the expected minute, and a count of preceding battles.
Time and counts use decimal strings. Rebuild the opening roster and funded
accounts, replay the orders between battles and settle any watch due by
the saved minute. Verify the reconstructed entities and the digest of the
posting, payroll and reputation before adopting the world.

The [reference save](../../tests/fixtures/saves/v17.json) preserves an
unresolved claim. Earlier formats remain unchanged. Existing worlds do not
gain a commission or payroll account on load. Older builds cannot read
version 17. Use a separate exercise slot and retain older backups for rollback.

**Version 16 · [Defeat recovery](../../docs/defeat-recovery.md)** appends
`base:defeat_recovery@1` for nonstandard presets, Ironman or the first completed
rescue. The history wraps a voyage from versions 2–8 or 15 in `previous_schema`
and `previous`. The `recovery` record contains `preset`, `ironman` and ordered
`claims`. Each claim has a committed command ID, a disabling result ID and
`credits_before_cr`. Reconstruct repairs between results before validating
later battle inputs. Rebuild debt and check the closing balance against the
voyage wallet. The current voyage has no other cash movements. Adding other
transactions will require a versioned ledger. Navigation and stores remain
in the existing world records.

Default voyages retain their prior format until rescue. An unrecovered loss
in old battle history becomes a pending Standard rescue. The [reference
save](../../tests/fixtures/saves/v16.json) records a 2,000 CR rescue at Hearth.
Older clients cannot read this version. Keep a pre-rescue copy for rollback.

**M06.02 · [Player reputation](../../docs/player-reputation.md)** uses the existing
battle and yard journals. Rebuild faction standing once per committed result.
Replay appointments and paid title changes in order, assessing officer trust
before clearing posts on disabled ships. The projections are derived and add
no fields or version bump. Trade route practice has no save slot.

**Version 15 · M06.01** adds `base:progression@1` after the first skill
purchase. `history.previous_schema` identifies observation history (`"7"`)
or battle history (`"8"`), preserved in `history.previous`. The nonempty
`history.choices` array stores only `command_id` and `skill_id` in purchase
order. The loader validates the underlying records, derives XP from unique
discoveries and battle results and replays purchases against the catalogue.
Each command must be committed, unique and unused by battle history.
Invalid prerequisites, insufficient points or extra balances fail the load.

The [reference save](../../tests/fixtures/saves/v15.json) records Market
literacy and leaves one point unspent. Unspent v7 and v8 saves round-trip
unchanged. Versions 9–14 describe separate yard sessions. Retain a copy
before spending a point if you need to return to an older build.

**Version 14 · M04 gate** appends `base:ship_refits@1` to the existing yard
manifest on the first weapon exchange. The validated prefix identifies the
earlier yard schema (9–13). Refitting alone adds no intake faults or wrecks.
Existing yards keep their catalogue fits until a swap. Voyages are unchanged.

`history.yard.loadouts` maps each refitted ship ID to its current slots, even
after trade. A dismantled hull keeps an empty map. Replay processes each
`exchange_weapon` at its original battle count, validates the full fit and
recomputes price, credits, stock and history. The rebuilt journal and current
assignments must match the save. The [reference save](../../tests/fixtures/saves/v14.json)
contains Lumen after [the verification route](../../docs/yard-gate.md).
For rollback preserve the previous yard file and backup outside the save
directory before overwriting them. Older builds reject version 14.

**Version 13 · M04.06** adds `base:salvage@1` after the version 12 manifest.
Fresh exercises include the [two surveyed wrecks](../../docs/salvage.md).
`history.yard.salvage` records the opening flag, the pre-salvage battle count,
settlement minutes and a digest of wrecks, recovered equipment and timestamps.
The [reference save](../../tests/fixtures/saves/v13.json) dismantles Moth
and recovers Relay. The bay digest includes replenished components.

Replay interleaves orders and battles using `after_battles` and the clock.
Settlement timestamps include any earlier waits so expiry is reproducible.
Claims record the campaign minute and requested IDs. Replay recomputes each
quote and rejects expired, unaffordable, oversized or repeated claims.
It compares the rebuilt ledger and world with the save before adoption.

Versions 9–12 receive no opening wrecks or claims for historical losses.
The first new yard battle on those saves enables the ledger. Versions 1–8
are unaffected. Keep an older yard slot for rollback.

**Version 12 · M04.05** adds `base:ship_repairs@1` after the version 11
manifest. A fresh Haven exercise includes the [intake damage](../../docs/ship-repairs.md).
`history.yard.service` records the opening flag, the count of pre-service battles
and a digest of the bay, materials, faults, completed work and fleet stores.
The [reference save](../../tests/fixtures/saves/v12.json) has a completed
routine job and a paid restoration in progress.

Service orders add the canonical decimal `minute` to their journal entries.
Replay validates timestamps against preceding battles, the saved clock and
job deadlines. It recalculates costs and results, then checks the digest,
balances, roster and journal before adoption. Completed work updates a copy
of the current condition, leaving the archived battle result intact.

Versions 9–11 keep their old opening and encoding until service is booked
or a new battle settles. Earlier battles retain their original hull outcomes
and do not acquire retroactive faults. Versions 1–8 remain unchanged.

**Version 11 · M04.04** adds `base:fleet_command@1` to the two version 10
manifest entries on the first accepted [fleet plan](../../docs/fleet-command.md)
order. Versions 9 and 10 start with empty group assignments and template
slots and retain their encoding until a new plan order commits. Earlier
schemas reject plan commands. The [reference save](../../tests/fixtures/saves/v11.json)
edits a group, assigns two ships, stores Alpha, removes one ship and applies Alpha.

Replay validates each `assign_group`, `edit_group`, `store_fleet_template`
and `apply_fleet_template` against the fleet at that point in the journal.
Trade and battle results remove departed or disabled members. The loader
compares both the personnel digest and `history.yard.command_hash`, a SHA-256
of sorted JSON for fleet assignments, group definitions and template slots.
Capacity, planning intervals and endurance are recomputed on demand.

**Version 10 · M04.03** adds `base:personnel@1` after `base:shipyard@1`
on the first accepted [personnel order](../../docs/crew.md). The
[reference save](../../tests/fixtures/saves/v10.json) includes recruitment,
two appointments, a transfer and a designation. Staffing entries use
`id`, `type`, `payload` and decimal `after_battles` in the existing journal.
The loader rebuilds all posts, crew, reserve and flagships in chronological
order. It requires the SHA-256 of the sorted JSON personnel state to match
`history.yard.personnel_hash`. A mismatch rejects the candidate before adoption.

A version 9 yard receives the same opening personnel in memory and replays
existing trades and battles, including any departed or disabled flagship.
Until the first personnel order the encoding remains version 9. Version 9
rejects staffing entries. Preserve the versioned opening and settlement
rules when changing balance. Versions 1–8 are unaffected.

**Version 9 · M04.02** is used only by the [Haven exercise](../../docs/shipyard.md)
with `base:shipyard@1`. It uses the foundation entity layout, `history.battles`
and `history.yard`. The [reference save](../../tests/fixtures/saves/v9.json)
contains one purchase, one transfer and one sale. A yard has no voyage navigation
or galaxy data. Versions 1–8 retain their existing encodings.

The yard journal records movement type, ship, source and destination, station,
command ID, hull definition, settled price and the number of preceding battles.
Load reconstructs the versioned opening in a private candidate and checks
each transaction against the ownership, condition and funds then in effect.
It validates battles against their contemporary rosters. The rebuilt journal,
balances and final entities must match the saved records before adoption.
Preserve the opening roster and prices for this manifest when introducing
future market rules. The exercise uses `slot_yard_practice.json`.

**Version 8 · M03.06** appends `base:battles@1` to the existing manifest when
a galaxy includes registered patrols or a world has committed [battle results](../battle/RESULTS.md).
The [reference fixture](../../tests/fixtures/saves/v8.json) resumes at Cinder at minute 890.
`history.base_schema` is the decimal string for the underlying schema (1–7).
Decode that layout using the existing world rules. Additional galaxy records
must be non-player fleets with member ships. A pre-battle patrol save has an
empty `history.battles` array.

Each battle entry links an accepted `command_id` to the result and its
original encounter ID. Integer fields, including per-slot ammo counts, use
canonical decimal strings. Recheck ownership, status, resources, duration,
IDs and continuity against preceding results before adopting a world.
Rebuild the latest ship conditions and replay protection from the ordered
history, without reapplying XP, clock changes or notifications. Earlier
saves without these additions retain their existing schema and manifest.
Keep a separate pre-battle slot for rollback to older builds.

**Version 7 · M02.06** appends `base:sensors@1` after navigation,
logistics and any local record when a frontier discovery or contact exists.
`world.observations` contains sorted unique frontier IDs in `discovered`,
the last `seen_min` as a decimal string and `signal_system`. A report must
refer to the activity system and cannot be dated in the future. A survey
alone uses −1 and an empty system ID. Derive age, confidence and live status
from the clock and fleet position. The [fixture](../../tests/fixtures/saves/v7.json)
is paused at Cinder at minute 889. Earlier schemas begin with empty observations.
Preserve an older slot before advancing if rollback is required.

**Version 6 · M02.05** begins on a successful local order or a change to
docking policy. Append `base:local_navigation@1` after the navigation and
logistics entries. Retain the galactic anchor and fuel remainder even when
docked. The [reference save](../../tests/fixtures/saves/v6.json) captures the
Pale Orchard approach at minute 302.

`world.local` stores the departure and target in integer kilometres, departure
minute (−1 for idle), optional approach ID and sorted hostile controller IDs.
Derive the system from the galactic anchor. Validate the berth or approach
against that system and rebuild the [movement deadline](../../docs/local-navigation.md#encounter-checks).
Reject simultaneous hyperspace and local travel, invalid references and
missing, extra or inconsistent deadlines. Older slots remain byte-compatible
until their state changes. Keep a separate older slot for rollback.

**Version 5 · M02.04** records [supply upkeep](../../docs/fleet-logistics.md)
after the first positive time advance or successful transfer in a galaxy.
Append `base:logistics@1` after the starter, optional generation and optional
navigation entries. A docked fleet has a valid station ID and no navigation
record. A fleet in space retains the schema 4 navigation contract.
`world.supply_debt_min` is a canonical decimal string from 0 through 1,439.
It cannot exceed the current minute and must be zero for an empty hold.
The [reference flight](../../tests/fixtures/saves/v5.json) has used 91 minutes
of its current supply. The command replay guard includes deliveries.

Loading schemas 2–4 starts upkeep with zero elapsed minutes on the current
item. Do not bill historical time. Opening or immediately re-saving an
old slot leaves its encoding unchanged. Use a new slot after advancing if
an older build must still be able to read the original. Schema 1 contains
no galaxy and receives no upkeep.

**Version 4 · M02.03** stores the first [course](../../docs/hyperspace.md) if upkeep has yet to start.
Append `base:navigation@1` to the fixed or generated manifest. An undocked
player has an empty station ID. Store the departure coordinates, fractional
fuel owed at departure, start minute, waypoint pairs and intersected known
storm cells in `world.navigation`. The tank already reflects whole units
spent. Rebuild the legs, check capacity, effective balance and the one
matching arrival deadline before adoption. The [mid-flight fixture](../../tests/fixtures/saves/v4.json)
shows a turn still ahead. After cancellation or arrival the anchor becomes
the current position, the start minute is −1 and both lists are empty.
The remainder persists. Older builds cannot read schema 4. Keep a pre-flight slot if
you need to return to them.

**Version 3 · M02.02** adds `world.galaxy.preset_id` and a `star_class`
on each system. The manifest is `["base:starter@1", "base:generation@1"]`.
Load the saved coordinates and bodies directly. Validate the profile, count,
radius, spacing, classes and references. An unknown preset blocks automatic
backup fallback. See the [reference save](../../tests/fixtures/saves/v3.json)
for 30 systems with seed 42. Schema 1 and 2 saves retain their existing
encodings and require no conversion or generated content.

**Version 2 · M02.01** adds `world.galaxy` for the [starter scenario](../../docs/starter-scenario.md).
The manifest must equal `["base:starter@1"]`. Restore saved coordinates, bodies,
stations, faction definitions, minor resources and player state alongside
the existing identity records. Validate links before adopting the world.
See the [schema 2 fixture](../../tests/fixtures/saves/v2.json).

**Version 1 · M01.06** still reads and writes worlds without galaxy components
with an empty manifest. [The original fixture](../../tests/fixtures/saves/v1.json)
remains byte-compatible. No automatic migration adds a starter galaxy to
an existing campaign. A manifest mismatch returns `missing_content`.

[SaveCodec](save_codec.gd) checks `format` (`veyrspan`), numeric schema, exact
Godot build ID, campaign ID and checksum. For versions 1–7 the history object is empty.

[World records](world_records.gd) maps primitive values and stable IDs to a new world.
Entities use kind names and sort by ID. The loader resolves references in
dependency order and rebuilds fleet rosters from ships. The allocator, sorted
committed command IDs and revision continue without reapplying commands.
The scheduler retains its pause flag, current and target minutes, ordered queue
and next sequence. The seed and all five generator states resume exactly.

Godot reads JSON numbers as doubles. All signed 64-bit integers use canonical
decimal strings, including priorities and random states. The schema tag is
the only numeric field. For the SHA-256 checksum, normalise that tag to an
integer, omit `checksum` and hash the UTF-8 bytes of
`JSON.stringify(data, "", true, true)` with sorted object keys and preserved
array order. The file itself uses tab indentation. The checksum detects
corruption. The loader also checks types, references and invariants and
never deserialises executable objects.

Reject unknown versions, including 0 and 17.
For each future version, retain its predecessor's fixture, document the
change here and migrate one version at a time in memory. Validate the final
candidate before adoption and leave the original file intact.
