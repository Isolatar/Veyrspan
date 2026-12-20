# M05.02 · Daily production and consumption

[Plan §07](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) · [Content Bible §07](design/Veyrspan_Game_Content_Bible_V1.0.md#section-07) · [Technical design §08](design/Veyrspan_Technical_Design_V1.0.md#section-08) · [Local trade](commodity-markets.md)

## Reproduce the accounting check

Run the [30-day example](../tests/economy_example.gd) from the repository root with [Godot 4.7.2](../README.md#run-locally).

```sh
godot --headless --path . --script res://tests/economy_example.gd
```

The [test station](../tests/core/production_fixture.gd) opens with 80 units of each commodity, including two reserved units. A merchant buys 15 fuel on day one and sells three on day two. Each day the market reconciles its stock and cash against the journal. There are 30 reservations, 30 settlements and two trades.

| Commodity | Open | Made | In | Inputs | Used | Out | Close | Unmet |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Ship components | 80 | 120 | 0 | 0 | 120 | 0 | 80 | 0 |
| Electronics | 80 | 24 | 0 | 98 | 0 | 0 | 6 | 0 |
| Food | 80 | 720 | 0 | 0 | 750 | 0 | 50 | 0 |
| Fuel | 80 | 240 | 3 | 16 | 210 | 15 | 82 | 0 |
| Refined metals | 80 | 180 | 0 | 252 | 0 | 0 | 8 | 0 |
| Ore | 80 | 400 | 0 | 300 | 0 | 0 | 180 | 0 |
| Supplies | 80 | 64 | 0 | 0 | 142 | 0 | 2 | 38 |
| Volatiles | 80 | 540 | 0 | 316 | 0 | 0 | 304 | 0 |

For each row, **Close = Open + Made + In − Inputs − Used − Out**. In and Out record trades from the station's perspective. Made includes extraction and renewable production. Inputs feed other recipes. Used counts demand actually met. The 38 unfilled supply units never leave stock. The two unrelated reserves remain intact.

The ore and volatile deposits fall from 400 and 540 to zero. The merchant retains 12 fuel. Closing balances total 58,000 CR across the market (43,988), merchant (7,532), operating payments (6,444) and tariffs (36).

## Daily sequence

1. The simulation opens a [market](../src/core/commodity_market.gd) with a separate [recipe registry](../content/base/production.json) and site configuration. Each facility has a stable instance ID, recipe ID, daily batch capacity, allocated workers, suitability flag and daily spending limit. Deposit and demand quantities use commodity IDs. A market without a production configuration retains the original trade-only behaviour.
2. The trusted scheduler calls `reserve_day(minute, expected_revision)` once per cycle. The [planner](../src/core/daily_production.gd) visits facilities in sorted ID order. It accepts the largest whole batch count supported by site suitability, workers, capacity, funds, budget, deposits, inputs and storage. The result identifies the limiting constraint. Blocked batches consume nothing.
3. The market holds the inputs, operating costs, deposit shares and space for output. A trader can still trade free goods using uncommitted cash and space. Every successful action increments the revision. The market rejects stale quotes, repeated holds and trades at or beyond an unsettled boundary.
4. Call `settle_day(minute, expected_revision)` exactly 1,440 campaign minutes after opening and at each following daily boundary. Settlement consumes the held inputs, decreases finite deposits, adds output and transfers operating costs from the till to the operating payment account. A farm is a declared renewable food source. Today's output can satisfy today's demand and enters the next production cycle as available stock.
5. Demand consumes only unreserved stock. The settlement records unmet units separately. Subsequent quotes use the updated availability and timestamp. A second settlement cannot repeat the effects.

## Accounting and limits

The private [market ledger](../src/core/market_ledger.gd) records revisions, campaign minutes, per-facility batches, holds, sources, sinks, trade counterparties and credit movements. `ledger()` returns a detached copy. `reconcile()` replays the postings from opening balances and compares the result with actual stock, reservations, deposits, till, operating payments and tariffs. It tracks the merchant's net change. The [regression suite](../tests/core/test_daily_production.gd) also compares the external wallet and cargo directly and injects accounting discrepancies to test detection.

The [batch quantities](design/Veyrspan_Game_Content_Bible_V1.0.md#section-07) follow the eight proposed recipes. Worker requirements, costs, daily limits, site suitability, ID priority, initial stocks and demand are provisional. This test deliberately exposes a shortage. Daily spending limits reset without replenishing cash. Workers are allocated per facility. The operating payment account aggregates recipients.

This simulation stays in memory. The scheduler uses explicit campaign minutes and has no menu, wall clock, voyage or save dependency. Keep journal inspection off the player view. Long-term history retention and versioned persistence need design before campaign integration. [Physical freight](physical-freight.md) reserves receiving space and payment before local jobs can spend them. Arrivals precede settlement at the same minute. [M05.04](trade-route.md) covers the trade screen. The [M05 gate](economy-gate.md) reconciles a separate two-port scenario over 30 days.
