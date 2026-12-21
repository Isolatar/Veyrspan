# Veyrspan

Veyrspan is a single-player space sandbox RPG and tactical fleet strategy game in development. Choose **New voyage** to fly the Kestrel in the [ten-system starter scenario](docs/starter-scenario.md). The map opens paused with a free preview to Pale Orchard. Choose **Set course**, then **System → Approach station → Dock** after arrival. See the [flight guide](docs/command-map.md) for time controls, route changes, sensors and quicksaves.

On the map, press **C** for [Character](docs/character.md) to inspect skills, spend points and review faction standing. Press **F1** for **First flight**, a skippable trade and refuelling exercise with a separate wallet. **Esc** returns to the map after any open confirmation is dismissed.

Press **K** on the map for the [opening trade, combat and salvage run](docs/opening-gate.md). Deliver fuel or escort a merchant to Pale Orchard. Stay in port to keep your earnings safely or intercept a raider, survey the wreck and sell recovered electronics. This practice run leaves your voyage unchanged.

Press **E** on the map to [survey contacts at Quiet Reach and Drift](docs/expedition.md). Recover records, select cargo or tow a freighter before a rival reaches it. Each practice team has its own hold.

Press **B** on the map to [practise boarding after the battle at Cinder](docs/boarding.md). Divide twelve boarders between a disabled freighter and a surrendered scout. Each attempt commits teams and supplies. Your voyage stays unchanged.

Choose **Fleet drill** to command 20 ships against 20 in an isolated practice campaign. Select a group, right-click a destination or contact, and press **Space** to start. Your voyage and quicksave stay unchanged. See the [controls and benchmark](docs/tactical-command.md).

Choose **[Carrier drill](docs/carrier-drill.md)** for a five-on-five exercise with two fighter squadrons. Press **Q** or **W** to select a squadron, **R** to recall it and **D** to restore doctrine. **Space** starts or pauses the exercise.

Choose **Shipyard** to [buy, sell and transfer ships at Haven](docs/shipyard.md). Press **C** for [Crew & officers](docs/crew.md) to recruit, assign captains and commanders, or change flagships. Press **G** for [Fleet command](docs/fleet-command.md) to organise battle groups, store templates and check command capacity and endurance. Press **R** for [Repairs](docs/ship-repairs.md) to inspect Solace, repair its hull and book structural restoration. Press **S** for [Salvage](docs/salvage.md) to select parts or tow a surveyed wreck. Press **F** for [Refit / duel](docs/yard-gate.md) to exchange a weapon and fight with your flagship. This practice roster uses its own budget and save slot.

Choose **[Trade route](docs/trade-route.md)** to practise buying and selling cargo. Buy ten electronics at Hearth, fly to Pale Orchard, sell them and refill the tank. The opening run earns 1,848 CR after refuelling. Leaving resets practice and preserves your voyage.

Run `godot --headless --path . --script res://tests/market_example.gd` to reproduce the [commodity market example](docs/commodity-markets.md). Run `godot --headless --path . --script res://tests/economy_example.gd` for [30 days of production, consumption and accounting](docs/daily-economy.md). Run `godot --headless --path . --script res://tests/freight_example.gd` to compare [delivery, cancellation and convoy loss](docs/physical-freight.md). These examples run outside the voyage.

Run `godot --headless --path . --script res://tests/economy_gate.gd` to [reconcile 30 days across two ports and two couriers](docs/economy-gate.md). Append `-- --json` for daily balances and complete transaction journals.

Run `godot --headless --path . --script res://tests/progression_example.gd --quit-after 15` to [earn player XP at Cinder, spend a point and reload](docs/player-progression.md).

Run `godot --headless --path . --script res://tests/reputation_example.gd --quit-after 15` to [check faction standing, trade trust and officer relationships](docs/player-reputation.md) across three independent sessions.

Run `godot --headless --path . --script res://tests/recovery_example.gd --quit-after 15` to [recover after defeat](docs/defeat-recovery.md) and fly to Pale Orchard under each preset.

Run `godot --headless --path . --script res://tests/progression_gate.gd --quit-after 30` for the [M06 verification gate](docs/progression-gate.md). It checks nine temporary saves across all three recovery presets. Append `-- --json` for the checkpoint data and final campaign hashes.

Run `godot --headless --path . --script res://tests/contracts_example.gd --quit-after 15` for the [lost convoy and funded offer example](docs/contracts.md). Append `-- --json` for the original offer, stock observations and escrow journal.

Run `godot --headless --path . --script res://tests/contract_execution_example.gd --quit-after 15` to [verify all five payouts](docs/contract-execution.md#verify-all-five-jobs). Append `-- --json` for the state transitions and balances.

Run `godot --headless --path . --script res://tests/expedition_example.gd --quit-after 15` to [compare three expeditions](docs/expedition.md#verification). Append `-- --json` for the winning crew's cargo and recovered ship ID.

Run `godot --headless --path . --quit-after 15 -- --campaign-report` for [three unattended ten-year campaigns](docs/campaign-harness.md). Use `--seed=42` for a single run, `--json` for annual results or `--log` for detailed operations.

Run `godot --headless --path . --quit-after 15 -- --service-report` for the [M08.03 faction service exercise](docs/faction-service.md). Compare resignation and defection, including who keeps each ship. Append `--json` for the decision records.

Run `godot --headless --path . --quit-after 15 -- --diplomacy-report` for the [M08.02 patrol incident](docs/diplomacy.md). Track the pact, verified defence call, lost contact, interception and peace. Append `--json` for the patrol log.

Run `godot --headless --path . --quit-after 15 -- --faction-report` for the [M08.01 faction planning example](docs/faction-planners.md). Append `--json` for account balances and individual decisions. The Windows console build also supports this report.

Run `godot --headless --path . --script res://tests/opening_gate.gd --quit-after 15` to [verify the safe route and both patrols](docs/opening-gate.md#reproduce). Append `-- --json` for checkpoint balances.

Run `godot --headless --path . --script res://tests/boarding_example.gd --quit-after 15` to [compare a repelled party with two captures](docs/boarding.md#verify-from-source). Append `-- --json` for ownership, fleet membership and remaining resources.

[Design documents](docs/design/README.md) · [Development status](DEVELOPMENT_STATUS.md) · [Development rules](AGENTS.md) · [Changelog](CHANGELOG.md)

## Run locally

1. Install Git and [Godot 4.7.2 stable, standard edition](https://godotengine.org/download/archive/4.7.2-stable/). Use the official x86-64 executable for Windows or Linux. Put it on your PATH as `godot` or substitute its full path below. In PowerShell use the console executable for tests.
2. Clone the repository and enter the project directory. To review an unmerged change, switch to its branch before importing.
3. Import `project.godot` in Godot's project manager and press **F5**, or run these commands.

```sh
git clone https://github.com/Isolatar/Veyrspan.git
cd Veyrspan
godot --version
godot --headless --path . --import
godot --path .
```

The expected build is `4.7.2.stable.official.ed1daf0bf`. We pin the patch for repeatable imports and tests. The standard editor includes GDScript and the Compatibility renderer supports the 2D interface on desktop OpenGL 3.3 hardware. The design canvas is 1280×720 with proportional scaling. Windows 11 x64 with Git for Windows is the initial development target. Linux x86-64 is used for headless checks. Release platforms and minimum hardware remain open.

Running the project and tests needs no add-ons, .NET SDK, Steam SDK, export templates or paid services. Building a Windows executable also requires the matching standard export templates. Update the project, documentation, tests and CI checksums together for reviewed engine upgrades.

## Review an after-action report

After import, run `godot --path . --script res://tests/ui/review_after_action.gd` to see the [committed Cinder encounter](src/battle/RESULTS.md) in an isolated test voyage. Enter, Escape or **Return to map** closes the report. Append `-- --defeat` to try **Review rescue** after a loss. The ordinary starter voyage has no registered patrol.

## Headless checks

From the repository root on Linux or in Git Bash with Bash and GNU coreutils, run the same smoke check as CI. Set `GODOT` to the executable path if necessary.

```sh
bash tools/smoke.sh
```

The wrapper checks the exact build and five original documents, imports assets, launches for three frames, checks the faction, diplomacy, service and campaign reports, validates the cargo sample, [ship catalogue](docs/ship-catalogue.md), [commodity catalogue](docs/commodity-markets.md), [production recipes](docs/daily-economy.md), [player progression](docs/player-progression.md) and [contract templates](docs/contracts.md), and runs the GDScript suite. It fails on engine errors, a nonzero process status or missing success output. To run the engine steps directly on Windows or Linux, use the following commands in order.

```sh
godot --headless --path . --import
godot --headless --path . --quit-after 3
godot --headless --path . --quit-after 15 -- --faction-report
godot --headless --path . --quit-after 15 -- --diplomacy-report
godot --headless --path . --quit-after 15 -- --service-report
godot --headless --path . --quit-after 15 -- --campaign-report
godot --headless --path . --script res://tests/validate_content.gd --quit-after 120 -- res://tests/fixtures/content/valid.json
godot --headless --path . --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/ships.json
godot --headless --path . --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/commodities.json
godot --headless --path . --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/production.json
godot --headless --path . --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/progression.json
godot --headless --path . --script res://tests/validate_content.gd --quit-after 120 -- res://content/base/contracts.json
godot --headless --path . --script res://tests/run.gd --quit-after 240
```

The full suite runs 45 world-state checks, 55 command checks, 46 time and replay checks, 55 content checks, 96 ship catalogue and fitting checks, 69 shipyard checks, 54 personnel checks, 68 fleet command checks, 100 repair checks, 83 salvage checks, 52 yard integration checks, 114 commodity market checks, 100 daily economy checks, 104 freight checks, 60 trade route checks, 119 monthly economy checks, 65 contract offer checks, 60 contract execution checks, 76 expedition checks, 88 boarding checks, 76 opening gate checks, 68 faction planning checks, 73 diplomacy checks, 94 faction service checks, 50 campaign harness checks, 92 player progression checks, 58 reputation checks, 94 defeat recovery checks, 75 progression gate checks, 67 save checks, 25 session checks, 67 starter scenario checks, 552 generation checks, 84 navigation checks, 79 logistics checks, 99 local navigation checks, 45 observation and map checks, 107 encounter checks, 64 tactical motion checks, 87 fleet order checks, 80 tactical combat checks, 73 battle flow checks, 98 battle result checks, 31 fleet drill checks, 65 fighter checks, 25 project and menu checks, 17 campaign input checks, 12 after-action UI checks, 23 tactical input checks, 22 carrier input checks, 26 shipyard input checks, 19 fleet command input checks, 13 repair input checks, 12 salvage input checks, 9 yard integration input checks, 25 exchange input checks, 41 character and guide checks, 17 contract board checks, 15 expedition input checks and 14 boarding input checks. Expect no engine errors and a final `PASS: 4102 checks` with exit code 0.

To exercise the core, content registry, persistence and session without importing assets or loading the menu, run the following command from the project root. Save tests need write access to Godot's `user://saves` directory and use unique test slots.

```sh
godot --headless --path . --script res://tests/run.gd --quit-after 120 -- --core-only
```

Expect `PASS: 3812 checks`, including 100 seeds for each of five [internal presets](docs/galaxy-generation.md). The last frame limit guards against a stalled runner. If the SVG cannot load, verify the import completed first. Headless mode skips GPU rendering. For the visual check, follow the [first trip](docs/command-map.md#first-trip) in a normal window. Check keyboard focus, mouse selection, docking and Exit.

## Windows smoke export

1. In **Editor → Manage Export Templates**, install the standard 4.7.2 stable templates. The [official download](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable) is `Godot_v4.7.2-stable_export_templates.tpz`. The [CI workflow](.github/workflows/smoke.yml) pins the editor and template checksums. Godot and its templates use the [MIT licence](https://godotengine.org/license/). Review the bundled third-party notices before distribution.
2. From the repository root in Git Bash on Windows, set `GODOT` to the full path of `Godot_v4.7.2-stable_win64_console.exe` if needed. Linux Bash can cross-export using the pinned Linux editor.
3. Run the complete check with the [Windows Desktop preset](export_presets.cfg).

```sh
bash tools/smoke.sh --export-windows
```

The script runs the suite, exports an unsigned x86-64 release and checks for a new executable, console launcher and data pack under `build/windows.*`. Keep all three files together. On Windows the console launcher must reach the menu and exit cleanly after three headless frames. All four packaged reports must also pass. Linux reports the native launch as skipped. To repeat the launch from the output directory on Windows, run `./Veyrspan.console.exe --headless --verbose --quit-after 3` and look for `Veyrspan main menu ready`. Open `Veyrspan.exe` for a graphical check. Build outputs stay out of Git.

## Project map

| Path | Responsibility |
| --- | --- |
| [src/app](src/app/) | Application lifetime, campaign adoption and save services |
| [src/ui](src/ui/) | Title, galaxy and system maps, fleet outliner, tactical command, shipyard and input |
| [src/core](src/core/) | World state, identity, ownership, commands, hyperspace, local travel, docking, fleet logistics, sensor observations, campaign clock, scheduling and random streams |
| [src/content](src/content/) | [Content catalogue schema and validation](docs/content-schema.md) |
| [src/sim](src/sim/) | [Starter scenario](docs/starter-scenario.md) and [seeded galaxy generation](docs/galaxy-generation.md) |
| [src/battle](src/battle/) | [Encounter reservations](src/battle/README.md), [tactical motion](src/battle/MOTION.md), [fleet orders](src/battle/ORDERS.md), [tactical damage](src/battle/COMBAT.md), [battle flow](src/battle/FLOW.md) and [committed results](src/battle/RESULTS.md) |
| [src/persistence](src/persistence/) | [Versioned snapshots, verified writes and backup recovery](src/persistence/README.md) |
| [content/base](content/base/) | Authored definitions and assets |
| [tests](tests/) and [tools](tools/) | GDScript runner and shell verification |
| [docs/design](docs/design/) | Original design baseline, Markdown editions and open decisions |
