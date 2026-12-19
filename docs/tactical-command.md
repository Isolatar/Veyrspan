# Fleet drill

[Plan M03.07](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-05) · [UI specification §06](design/Veyrspan_UI_UX_Specification_V1.0.md#section-06) · [Order rules](../src/battle/ORDERS.md) · [Result rules](../src/battle/RESULTS.md)

Choose **Fleet drill** on the main menu. You command Dawn, the teal ships on the left. Dusk appears as coral diamonds. Both sides start with 20 active ships. Your voyage stays in memory. The drill cannot spend its resources, overwrite its save or grant it XP.

## Try the controls

1. Start paused with Vanguard selected. Right-click an open area just ahead of the group. The dashed lines show its destinations. Short heading marks show desired facing and pale circles predict where moving ships could stop.
2. Click one ship and choose **Hold**. Select **Vanguard** again. Check for mixed orders and one ship override. Press **Space** to resume and watch the other four ships move.
3. Select the held ship and choose **Clear** to rejoin the group order. Right-click a contact to focus on it or another friendly ship to escort it. For an explicit command such as **Screen**, choose the command, then click a valid target. **Esc** cancels targeting.
4. Select **Entire fleet** and choose **Withdraw** to inspect the confirmation. Ships head for the marked exit after you resume. Group and ship orders keep priority, so clear those layers first for a full retreat. Choose **End drill** to return to the menu.

| Control | Action |
| --- | --- |
| Click or drag a box | Select friendly ships. Hold Shift to toggle membership. |
| A or a named group | Select the fleet or one fixed five-ship wing. Each wing bar tracks remaining hull against its initial total. |
| Ctrl + 1–9, then 1–9 | Save and recall a free selection for this drill. Initially 1–4 select the named wings. |
| Space, −, = | Toggle pause or change the running speed between 1×, 2× and 4×. |
| Wheel, middle drag, F, Reset | Zoom at cursor, pan, frame selection or restore the full view. |
| F1, Esc | Pause for help or request to leave. Resume explicitly after closing a dialog. |

The right panel shows average condition, the effective order layer and any blocked or interrupted guidance. A brief notice marks the end of a safety intervention. Lost targets require renewed contact or new orders. The AI handles steering and aiming throughout.

## Boundaries

The [drill session](../src/app/fleet_drill.gd) creates a separate campaign with seed 42, a reserved encounter, four fixed player groups, no reserves and full initial contact. The provisional ship profiles and 140 m approach preference are exercise data. This fixture makes no changes to the playable map or base catalogue. The [view](../src/ui/battle/tactical_command.gd) reads player observations. It sees current contact positions, headings, side and visible pulse positions. Enemy condition, commands and hidden sources remain private.

A finished battle commits once through the campaign session. The drill encodes and decodes the resulting schema 8 campaign in memory and checks its hash before showing the player report. Leaving early discards the private campaign. See [drill tests](../tests/battle/test_fleet_drill.gd) and [viewport tests](../tests/ui/test_tactical_command.gd). The existing [result tests](../tests/battle/test_battle_results.gd) separately compare controlled tactical and delegated outcomes.

## Reproduce the benchmark

After [setup and import](../README.md#run-locally), run the first command with a desktop display. The second runs the same fixture without drawing. Look for one JSON summary, a terminal outcome and exit status 0.

```sh
godot --path . --disable-vsync --audio-driver Dummy --script res://tests/benchmark_battle.gd --quit-after 4000
godot --headless --path . --script res://tests/benchmark_battle.gd --quit-after 4000
```

The [harness](../tests/benchmark_battle.gd) waits five frames, then drives one 60 Hz simulation tick per process frame without automatic physics catch-up. No player orders are issued. Frame intervals include UI work, rendering, instrumentation and host scheduling. Step times measure the synchronous simulation and HUD update, including final settlement. Headless intervals include engine pacing. The benchmark stops with an error if progress stalls or settlement exceeds 3,600 ticks.

### Reference run · 2026-12-14

Godot `4.7.2.stable.official.ed1daf0bf`, 1280×720 Compatibility renderer, Debian 13 x86-64, AMD EPYC 9V45 with three virtual CPUs and a two-CPU quota. X11 used Mesa 25.0.7 llvmpipe software rendering. The driver reported unsupported V-Sync control. All times below are milliseconds.

| Sample | Count | Mean | Median | 95th percentile | Maximum |
| --- | ---: | ---: | ---: | ---: | ---: |
| Frames starting at 20 vs 20 | 268 | 22.882 | 22.017 | 29.224 | 47.939 |
| All frames through report | 1,097 | 20.161 | 19.506 | 29.084 | 138.392 |
| Synchronous step and HUD | 1,097 | 2.347 | 2.002 | 4.137 | 75.458 |

Both runs first showed a pulse at tick 151 and ended in a Dawn victory at tick 1,097 with five active ships. Dawn changed between distinct targets 86 times. Across all Dawn ships, 1,905 ship-ticks reported avoidance and 90 reported no visible target. A ship-tick counts one ship reporting that reason on one tick.

The software renderer exceeded a 16.7 ms frame budget at full strength. Measure on target hardware and profile the end-of-battle spike before setting performance targets. This benchmark covers the 20-per-side exercise only. The [Carrier drill](carrier-drill.md) uses a separate five-on-five fixture. Larger deployments and final effects remain outside this measurement.
