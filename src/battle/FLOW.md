# Battle flow

[Plan M03.05](../../docs/design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-05) · [Master design §05](../../docs/design/Veyrspan_Master_Game_Design_V1.0.md#section-05) · [Technical design §06](../../docs/design/Veyrspan_Technical_Design_V1.0.md#section-06) · [UI contract §06](../../docs/design/Veyrspan_UI_UX_Specification_V1.0.md#section-06) · [Tests](../../tests/battle/test_battle_flow.gd)

The trusted session owns one [battle driver](battle_flow.gd) per active [encounter](README.md). Use this driver for a complete headless engagement. It coordinates [orders](ORDERS.md), [motion](MOTION.md) and [damage](COMBAT.md) without replacing the campaign snapshot.

## Exercise a change of ships

Run the [core checks](../../README.md#headless-checks). The following example uses the local helpers in the linked test file. Blue starts with one active slot, one ship in that slot and a reserve. Red holds position.

```gdscript
var f := _fixture()
var sim: Flow = f.sim
var error := _start(f)
assert(error == "")
error = _send(sim, "blue", "c", ENTER)
assert(error == "")
error = _send(sim, "blue", "a", EXIT)
assert(error == "")
sim.set_speed(1)
for tick in 211:
    error = sim.advance(tick)
    assert(error == "")
var view := sim.observe("blue")
assert(view.participation.a == "retreated" and view.participation.c == "active")
assert(view.active_count == 1 and view.cap == 1)
```

## Setup and permissions

Pass `start` an active snapshot, placements for every participant, the arena, a region per side, the effect catalogue and all ship fits. Optional groups cover initial participants. Fleet doctrines also apply to reinforcements. Positions and rectangles use metres. Regions must be disjoint, enclosed by the arena and touch its perimeter. Each reserve has a predefined berth entirely inside its side's region.

Only trusted code supplies the actor, contacts, regions and placements. `observe(actor)` exposes that controller's live ships, conditions, participation and side region, plus the shared active count, cap, tactical tick, speed and outcome. An ally whose whole fleet starts in reserve can request entry. An unknown controller gets an empty view.

Use the [existing order envelope](ORDERS.md) with the current tick, controller revision and a fresh ID. Rejected requests consume neither revision nor ID. The driver accepts orders while paused.

| Request | Effect |
| --- | --- |
| `reinforce` on a reserve ship | Queue the named ship. An occupied slot or berth leaves it queued. No player-supplied spawn coordinates. |
| `stand_down` on a reserve or queued ship | With separate confirmation, remove the ship from consideration for this battle. It never entered combat. |
| `withdraw` with `point_m` | Move the ship, group or fleet under ordinary AI guidance. Fleet withdrawal requires separate confirmation. Each formation destination must fit inside the side region with radius and arrival tolerance to spare. |

For a `withdraw` order without a point, the battle driver supplies the home region. Each deployed ship aims at the nearest point inside the region after allowing for its radius and arrival tolerance. An empty interior rejects the entire batch. A free selection covering a deployed fleet requires the same confirmation as the fleet button.

The session passes `confirmed = true` to `submit` after confirmation. Existing ship overrides still outrank group and fleet orders. Fleet withdrawal applies to deployed members. A controller can explicitly stand down remaining reserves.

## Timing and resolution

The session calls `advance(expected_tick)` once per 1/60-second driver interval. A battle starts paused. `set_speed` selects 0, 1, 2 or 4 fixed simulation ticks per interval. Pause accumulates no work. Accelerated intervals stop on the exact terminal tick.

1. Advance combat. Disablement takes priority over withdrawal on the same tick.
2. Retire a withdrawing ship only when its entire disc lies inside its own region. Passing through on a different order has no effect. Remove the ship from contacts and motion while retaining its condition.
3. Consider queued entrants in the campaign's interleaved allied order. Never exceed the shared side cap. Wait while an opposing disc touches the region or the berth lacks physical clearance. A blocked ship consumes no slot. A new entrant follows doctrine until a new order includes it. Prior formation orders retain their original members.
4. Count sides with active, queued or uncommitted ships. Wait for effects in flight. With one remaining side, it wins and all others lose. With none, the battle is a draw. No further commands or steps are accepted.

Any active encounter freezes [campaign time](../core/world_state.gd), including the requested horizon and due events. Unpausing the map cannot bypass this freeze. The underlying map pause preference remains separate. The local conclusion holds locks until a trusted [result commit](RESULTS.md) closes the encounter. Tactical victory never ends the campaign.

## Provisional choices for review

The edge rectangles, speed presets, contested entry rule and reserve decisions are fixture policies. A side with reserves but no active ships can still enter or decline. The session must request one of those decisions, including for AI controllers. No timeout silently discards waiting ships. Tactical UI, input bindings and the after-action flow are separate tasks.
