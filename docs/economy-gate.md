# M05 · One month of market activity

The [implementation plan](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) calls for one reconciled month. The [technical design](design/Veyrspan_Technical_Design_V1.0.md#section-08) specifies 30 days covering production, trade, shortages, upkeep and losses. This headless scenario runs the same two markets, two Kestrels and local merchant for 43,200 campaign minutes.

## Reproduce

From the project root with [Godot 4.7.2](../README.md#run-locally), run

```sh
godot --headless --path . --script res://tests/economy_gate.gd
godot --headless --path . --script res://tests/economy_gate.gd -- --json
```

The first command prints daily balances, month-end totals and `PASS: 30 daily closes reconciled`. The second emits one JSON object after the engine banner. It includes opening balances, daily closes, both market journals, courier events and final fleet views. Daily stock flows, delivery counts and unmet demand are cumulative. Each day's `shipment` shows its status at that close. The later delivery of `leg_12` appears in `events`.

Run the [full checks](../README.md#headless-checks) for the same scenario, a first-day comparison with no loss, deliberate accounting errors and a replay with advances capped at 37 minutes.

## Schedule

The [fixture](../tests/sim/economy_month.gd) uses the [industrial site](../tests/core/production_fixture.gd) and [farm](../tests/sim/freight_fixture.gd). Stock, demand, route timing and budgets are test inputs. The industrial port starts with 800 fuel, 160 supplies and 40 food. The farm starts with ten fuel, two reserved. Each day both ports reserve production inputs, then the merchant buys and immediately resells one available unit at the industrial port. The merchant never earns credits on this round trip.

- **Day 1** — The second courier buys 16 fuel and departs. A trusted loss event destroys the ship 120 minutes later. Its tank has burned six units. The remaining 54 tank units, 16 cargo units and four supplies are lost. The buyer releases the order without paying. With no loss the receiving market closes with 14 free fuel at 42 CR. With the loss it closes with zero free fuel at 120 CR and two units of unmet demand.
- **Days 2–30** — The surviving courier carries 18 fuel on even days and buys eight food for each return. From day 4 it buys 30 fuel and two supplies before each outbound leg. Each 5 LY flight normally arrives just before settlement at the same minute. Both markets then settle production and consume available stock.
- **Day 9** — The cancelled return sale leaves eight purchased food aboard, including at month end. The carrier receives no refund or payout.
- **Days 12–13** — A later departure leaves 18 fuel in transit at midnight. The order holds cash and space without adding available stock. Delivery occurs 180 minutes into day 13, followed by the return shipment that evening.

## Month-end accounting

For each commodity, **opening + production − recipe inputs − demand met − fleet upkeep − losses = closing inventory**. Closing inventory includes port stocks, cargo and operating stores. Internal transfers cancel across the network. Unmet demand consumes nothing. Extraction enters production once and must match the decrease in finite deposits.

| Commodity | Open | Produced | Inputs | Demand met | Upkeep | Lost | Ports | Cargo | Stores | Close |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Components | 162 | 120 | 0 | 120 | 0 | 0 | 162 | 0 | 0 | 162 |
| Electronics | 162 | 24 | 98 | 0 | 0 | 0 | 88 | 0 | 0 | 88 |
| Food | 122 | 1,440 | 0 | 1,320 | 0 | 0 | 234 | 8 | 0 | 242 |
| Fuel | 930 | 240 | 16 | 480 | 441 | 70 | 118 | 0 | 45 | 163 |
| Refined metals | 162 | 180 | 252 | 0 | 0 | 0 | 90 | 0 | 0 | 90 |
| Ore | 162 | 400 | 300 | 0 | 0 | 0 | 262 | 0 | 0 | 262 |
| Supplies | 250 | 64 | 0 | 180 | 30 | 4 | 98 | 0 | 2 | 100 |
| Volatiles | 162 | 540 | 316 | 0 | 0 | 0 | 386 | 0 | 0 | 386 |

The buyer received 270 fuel against demand of 300. It used eight opening units and finished with eight available, leaving 30 units of demand unmet over the month. The journals contain 298 market postings and 75 courier events. Of 30 dispatches, 28 settled, one was cancelled and one was destroyed. No orders remain open.

| Credits | Opening CR | Closing CR |
| --- | ---: | ---: |
| Market tills | 100,000 | 83,573 |
| Operating payments | 0 | 7,164 |
| Tariff receipts | 0 | 2,354 |
| Courier accounts | 16,000 | 23,325 |
| Local merchant | 8,000 | 7,584 |
| **Total** | **124,000** | **124,000** |

## Review boundary

The [audit](../tests/sim/month_audit.gd) reconciles both local ledgers daily, matches settled payments to shipment IDs and checks each courier wallet. The [regressions](../tests/sim/test_economy_month.gd) inject phantom inventory, an extra credit, offsetting wallet errors, an incomplete loss and a duplicate arrival into detached evidence.

The exercise uses scripted orders and the existing loss notification. The [battle regression](../tests/sim/test_freight.gd) separately checks a committed defeat. The [playable trade route](trade-route.md) remains independent. This gate adds no campaign data or new gameplay. TDD §08 also describes funded contracts. The [implementation plan](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08) assigns that work to M07. M06 awaits human acceptance of M05.
