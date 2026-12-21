# M07 · Hearth to Pale Orchard

The [M07 gate](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08) asks whether one captain can trade, fight and salvage in a single run. The [opening fixture](design/Veyrspan_Game_Content_Bible_V1.0.md#section-14) also requires a funded escort and affordable trade without combat.

## Play the route

Choose **New voyage → Contracts** or press **K** on the map. The board pauses the voyage and runs a separate opening exercise. Click the buttons or use **Tab** and **Enter**.

1. **Deliver fuel** starts selected. Check that the escort is also available with 600 CR in escrow. Accept delivery and buy ten units of fuel as cargo for 140 CR.
2. Fly twice for 2 hours 30 minutes each. The Kestrel burns 15 tank fuel over 5 LY. Pale Orchard buys the cargo for 347 CR. The sponsor releases a further 250 CR in commission.
3. Choose **Stay in port** to finish safely. For the full run, choose **Review intercept** instead. **Esc** cancels the confirmation without spending time or losing the fee. **Confirm intercept** delegates combat against Thorn outside the safe lane. The Kestrel attempts to withdraw at 25% hull.
4. **Survey wreck** spends one supply and 20 minutes to reveal eight electronics. **Recover cargo** spends two more supplies and 30 minutes. Only one extraction is possible.
5. Review the bid of 272 CR less 16 CR tariff. Sell the eight electronics for 256 CR. The wallet now holds 8,463 CR and the commission account holds 250 CR. Total receipts less the fuel purchase come to 713 CR. This figure excludes replacement stores and repairs.
6. **Return to voyage** closes practice. The voyage clock, wallet and route preview remain unchanged. **New exercise** starts over. Try the escort for an alternative passage without a player cargo purchase.

| Route | Minute | Wallet | Commission | Hull HP | Fuel | Supplies |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Delivery, stay in port | 300 | 8,207 | 250 | 1,000 | 45 | 25 |
| Delivery, patrol and sale | 351 | 8,463 | 250 | 624 | 45 | 22 |
| Escort, patrol and sale | 351 | 8,256 | 600 | 624 | 45 | 22 |

## What the gate verifies

The [Hearth board](../src/sim/hearth_contracts.gd) takes the starting identity, balances and coordinates from the validated starter. Its two practice markets and funded merchant are local to the exercise. The [opening run](../src/sim/opening_run.gd) synchronises campaign time with the freight scheduler during passage. Only paid arrivals unlock the patrol. After the fight the scheduler releases the docked courier once, handing its actual trading account, upkeep and stores to local operations.

The delegated battle uses catalogue fits and records a single result. Only a surviving Kestrel and disabled scout create a surveyable contact, keyed by the committed wreck ID. The [field rules](expedition.md) check observation, capacity, expiry and costs. Recovery moves the sealed cases into the Kestrel's hold. The destination market checks its revision and debits its own till on sale. Both market ledgers must reconcile.

The patrol, its 120-minute wreck lifetime and the scout's eight cases are provisional scenario data. The flight is safe and the encounter is optional. The result is delegated, with no live manoeuvring. [Boarding](boarding.md) remains a separate exercise. Leaving discards the run. No campaign save changes, faction planners or additional dependencies are included.

## Reproduce

From the project root with [Godot 4.7.2](../README.md#headless-checks), run the following commands.

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/opening_gate.gd --quit-after 15
godot --headless --no-header --path . --script res://tests/opening_gate.gd --quit-after 15 -- --json
bash tools/smoke.sh
```

The [gate runner](../tests/opening_gate.gd) prints the three routes and ends with `PASS: M07 opening gate (76 checks)`. JSON mode emits balances at each decision. Require zero exit status, expected output and no engine errors. Both suites include the [simulation checks](../tests/sim/test_opening_run.gd). The full suite also runs the [keyboard and mouse checks](../tests/ui/test_contract_board.gd).
