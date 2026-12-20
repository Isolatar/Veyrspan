# M05.01 · Commodity markets

[Plan §07](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) · [Content Bible §07](design/Veyrspan_Game_Content_Bible_V1.0.md#section-07) · [Technical design §08](design/Veyrspan_Technical_Design_V1.0.md#section-08) · [Market interface §09](design/Veyrspan_UI_UX_Specification_V1.0.md#section-09)

This step supplies an in-memory market for the simulation. Run the [example](../tests/market_example.gd) from the repository root with [Godot 4.7.2](../README.md#run-locally).

```sh
godot --headless --path . --script res://tests/market_example.gd
```

The [test station](../tests/core/market_fixture.gd) has 22 units of each good. Two are reserved, leaving 20 available against a target of 20. The merchant starts with an empty hold and 8,000 CR. The market starts with 50,000 CR. It charges a 5% tariff on each side of the trade.

| Fuel transaction | Available | Reference CR | Merchant CR | Market CR | Tariffs held CR |
| --- | ---: | ---: | ---: | ---: | ---: |
| Opening | 20 | 30 | 8,000 | 50,000 | 0 |
| Buy 15 | 5 | 105 | 7,157 | 50,797 | 46 |
| Sell 15 | 20 | 30 | 7,824 | 50,088 | 88 |

The high price after the purchase applies to the depleted stock. The merchant cannot sell all 15 units at that price. Each unit returned lowers the shortage. Across the round trip the merchant spends 176 CR, the market gains 88 CR and the tariff account gains 88 CR. All 58,000 CR and 22 fuel units are accounted for.

## Pricing rules for review

The [catalogue](../content/base/commodities.json) uses the eight proposed reference values in the Content Bible. These are prices at target stock before the spread and tariff.

| Stable ID | Commodity | Base CR per unit |
| --- | --- | ---: |
| `base:fuel` | Fuel | 30 |
| `base:supplies` | Supplies | 45 |
| `base:food` | Food | 18 |
| `base:ore` | Ore | 12 |
| `base:metals` | Refined metals | 35 |
| `base:volatiles` | Volatiles | 20 |
| `base:electronics` | Electronics | 90 |
| `base:components` | Ship components | 120 |

The [price calculation](../src/core/market_prices.gd) uses the technical design's illustrative formula with epsilon, elasticity and immediate repricing each set to one. It uses integer arithmetic throughout.

1. Subtract reserved units from on-hand stock. Multiply base CR by `(target + 1) / (available + 1)`, clamping the ratio to 0.4–4. Round to the nearest credit, rounding halves up.
2. For a purchase from N to N−1 units, use the reference price at N. For a sale back from N−1 to N, use that same price. Each stock change therefore has the same starting value in either direction. Even a large immediate resale cannot turn scarcity created by the purchase into profit.
3. Add the half-spread for a purchase or subtract it for a sale. Apply the local tariff to that gross amount. The merchant pays the tariff on either side. Round each charge up per unit so splitting a trade preserves the total. Whole-credit rounding makes the effective rate higher for cheap goods.
4. Sum the units before settlement. The provisional half-spread is 500 basis points (5%). The tariff is a separate station setting. Neither changes the reference price.

## Simulation boundary

- Open one [market](../src/core/commodity_market.gd) with stable market and site IDs, a validated catalogue, local stock, cash, tariff and campaign minute. Each stock line has a positive target, a legal trade flag and `0 ≤ reserved ≤ on_hand ≤ 1,000,000`. Stock is copied at opening. Opening twice fails.
- The trusted caller resolves the actor's local account, including `owner_id`, `site_id`, `credits_cr`, `capacity` and mutable `cargo` keyed by commodity ID. Use the same authoritative account for quotes and settlement. Only trusted simulation code may supply this account or the campaign minute. The fixture counts each unit as one cargo space.
- `local_view` exposes frozen local offers, quantities, prices and timestamps. The private till, collected tariffs and accepted IDs stay hidden. A one-unit indication is subject to funds and capacity checks. `quote` previews the entire order without reserving anything.
- `submit` accepts the [command envelope](../src/core/command.gd) with `buy_commodity` or `sell_commodity` and exactly `market_id`, `commodity_id` and `quantity` in the payload. An order contains 1–10,000 whole units. Both parties must be able to settle and each balance must remain within 0–2⁵³−1 CR. The market rechecks access, legality, revision, time, funds, availability and capacity before any mutation.
- An accepted command transfers the goods and credits, sets the update minute, increments the market revision and emits one receipt. An invalid or repeated order moves nothing. The [tests](../tests/core/test_commodity_market.gd) compare bulk and split batches, both trade directions, boundaries, restrictions and invalid orders.

## Integration boundary

This fixture runs independently of the voyage and Haven. It adds no campaign save fields or screens. The inspection snapshot is for trusted simulation tests. Campaign integration will need versioned state for stock, accounts and replay guards. The existing Haven salvage item `base:ship_components` keeps its earlier ID and save semantics. It cannot yet be exchanged for `base:components`. Fuel and supplies retain their existing fleet roles.

[M05.02](daily-economy.md) adds optional daily production, consumption, reservations, budgets and the ledger. [M05.03](physical-freight.md) adds physical shipments and protects buyer commitments. [M05.04](trade-route.md) connects the trade interface and safe route. The [M05 gate](economy-gate.md) reconciles a separate two-port scenario over 30 days.
