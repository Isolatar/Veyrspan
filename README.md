# Veyrspan

Veyrspan is a single-player space sandbox RPG and tactical fleet strategy game in development. The project opens a title screen. Click **Exit** or press **Enter** to close it. Campaign state and save recovery run in headless tests. The menu has no campaign or save controls yet.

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

The expected build is `4.7.2.stable.official.ed1daf0bf`. We pin the patch for repeatable imports and tests. The standard editor includes GDScript and the Compatibility renderer supports the 2D menu on desktop OpenGL 3.3 hardware. The design canvas is 1280×720 with proportional scaling. Windows 11 x64 with Git for Windows is the initial development target. Linux x86-64 is used for headless checks. Release platforms and minimum hardware remain open.

No add-ons, .NET SDK, Steam SDK, export templates or paid services are needed. Match export templates to the engine when export work begins. Update the project, documentation, test version and CI checksum together for reviewed engine upgrades.

## Headless checks

From the repository root on Linux or in Git Bash with Bash and GNU coreutils, run the same smoke check as CI. Set `GODOT` to the executable path if necessary.

```sh
bash tools/smoke.sh
```

The wrapper checks the exact build and five original documents, imports assets, launches for three frames, validates the sample catalogue, and runs the GDScript suite. It fails on engine errors, a nonzero process status or missing success output. To run the engine steps directly on Windows or Linux, use the following commands in order.

```sh
godot --headless --path . --import
godot --headless --path . --quit-after 3
godot --headless --path . --script res://tests/validate_content.gd --quit-after 120 -- res://tests/fixtures/content/valid.json
godot --headless --path . --script res://tests/run.gd --quit-after 120
```

The full suite runs 45 world-state checks, 55 command checks, 46 time and replay checks, 55 content checks, 67 save checks and six project and menu checks. Expect no engine errors and a final `PASS: 274 checks` with exit code 0.

To exercise the core, content registry and persistence without importing assets or loading the menu, run the following command from the project root. Save tests need write access to Godot's `user://saves` directory and use a unique test slot.

```sh
godot --headless --path . --script res://tests/run.gd --quit-after 120 -- --core-only
```

Expect `PASS: 268 checks`. The last frame limit guards against a stalled runner. If the SVG cannot load, verify the import completed first. Headless mode skips GPU rendering. For the visual check, confirm the title, visible keyboard focus and Exit behaviour in a normal window.

## Project map

| Path | Responsibility |
| --- | --- |
| [src/ui](src/ui/) | Replaceable scenes and input. Only the main menu is active. |
| [src/core](src/core/) | World state, identity, ownership, commands, campaign clock, scheduling and random streams |
| [src/content](src/content/) | [Content catalogue schema and validation](docs/content-schema.md) |
| [src/sim](src/sim/) | Future campaign services |
| [src/battle](src/battle/) | Future isolated tactical runtime |
| [src/persistence](src/persistence/) | [Versioned snapshots, verified writes and backup recovery](src/persistence/README.md) |
| [content/base](content/base/) | Authored definitions and assets |
| [tests](tests/) and [tools](tools/) | GDScript runner and shell verification |
| [docs/design](docs/design/) | Original design baseline, Markdown editions and open decisions |
