# Physical freight

[M05.03](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) connects [commodity markets](commodity-markets.md), [daily demand](daily-economy.md) and fleet logistics. Run this example from the project root with Godot 4.7.2 after [import](../README.md#headless-checks).

```sh
godot --headless --path . --script res://tests/freight_example.gd
```

## Follow one shipment

The [fixture](../tests/sim/freight_fixture.gd) starts the receiver with 12 fuel, including two reserved units. At minute 720 a Kestrel spends 210 CR to load 15 fuel. It carries those goods separately from its 60-unit tank. At minute 1,080 the example either continues, cancels the sale or destroys the convoy. At minute 1,440 any arrival settles before the receiver consumes ten fuel.

| Outcome | Imported | Available after demand | Reference price | Courier wallet | Cargo still aboard |
| --- | ---: | ---: | ---: | ---: | ---: |
| Delivered | 15 | 15 | 39 CR | 8,248 CR | 0 |
| Cancelled | 0 | 0 | 120 CR | 7,790 CR | 15 |
| Destroyed | 0 | 0 | 120 CR | 7,790 CR | 0 |

The reference price describes scarcity. The actual delivery pays the 458 CR bid locked at dispatch. After the successful run the courier spends 276 CR on five fuel and one supply, leaving 7,972 CR, 29 fuel and four supplies. The other two runs have no unreserved fuel for sale.

The [tests](../tests/sim/test_freight.gd) account for 154 fuel units across both ports and the participating courier, including consumption, travel and losses. At the halfway point the courier has burned 18 fuel. Destruction removes 42 tank fuel, 15 cargo fuel and four supplies. A surviving courier burns 36 fuel and uses one supply over the full day, including docked time. The two tills, operating payments, tariffs and participating wallet always sum to 108,000 CR.

## Simulation contract

- The [freight service](../src/sim/freight_service.gd) registers world holding, fleet and ship IDs. Commands require an authenticated owner in control, the current service revision and campaign minute. Dispatch also checks both market revisions, route endurance, capacity and the two quotes. The dispatch command ID identifies the shipment. Only one shipment may travel on a fleet at a time.
- The source sells existing stock. The receiving [order book](../src/core/freight_book.gd) protects cash, tariff limits and storage against competing purchases and production. Later bids account for earlier inbound orders. Only physically received units become available. The market ledger tracks booking, release and settlement.
- Advance the service to the next daily boundary, settle due markets, then reserve the next cycle. The clock processes simultaneous arrivals in dispatch order. A successful delivery consumes its hold and transfers cargo and credits once. An unresolved encounter pauses travel. A trusted loss report or a committed disabling result cancels the arrival and records the loss.
- A docked courier can buy fuel and supplies together. The service checks the requested budget and minimum remaining credits, available stock, legality, tank space and cargo space before either line commits. The owner can inspect detached views. Full journals and market accounts stay inside the simulation.

## Assumptions for review

The [economy specification](design/Veyrspan_Technical_Design_V1.0.md#section-08) requires physical cargo and release of outstanding reservations. Here cancellation ends the sale. The ship completes the leg with its purchase aboard, without a refund or automatic resale. Retained goods occupy capacity and this service has no separate sale command. A disabled single-ship convoy counts as a total freight loss in this exercise. This rule leaves the wider battle and salvage systems unchanged.

This headless simulation uses its own campaign clock, independent courier wallets and direct clear-space routes between registered ports. The caller coordinates world encounters and market days. Freight remains in memory. The voyage, save format and screens are unchanged. [M05.04](trade-route.md) covers the trade screen and safe route. The [M05 gate](economy-gate.md) reconciles a separate two-port scenario over 30 days. [M07.01](contracts.md) starts the receiver at target and compares funded demand after a loss with an intact delivery.
