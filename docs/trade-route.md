# M05.04 · Trade route

[Implementation plan §07](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-07) · [Market interface §09](design/Veyrspan_UI_UX_Specification_V1.0.md#section-09) · [Commodity pricing](commodity-markets.md)

Choose **Trade route** from the main menu. You start docked at Hearth with the Kestrel, 8,000 CR, a full tank and 25 supplies. Supplies occupy 25 of the ship's 40 cargo spaces. Practice uses its own wallet, markets and clock. Returning to the menu resets this run and preserves any active voyage.

## First run

1. Keep the opening order of ten electronics. Select **Review purchase**. Confirm **Buy** to pay 410 CR, including a 21 CR tariff.
2. Select **Fly to Pale Orchard** and confirm. The safe passage covers 5 LY in 300 minutes. The ship burns 15 fuel and carries the goods to port. No combat or automatic sale occurs.
3. Review the local quote for all ten units and confirm **Sell**. The receiving market now has 14 available electronics, up from four.
4. Choose **Refill 15 fuel** and confirm the 210 CR purchase. The Kestrel now has its opening fuel and cargo space, with **1,848 CR more cash**. Try carrying food on the return leg.

| At the end of each action | Wallet | Electronics aboard | Free space | Tank | Time on day 1 |
| --- | ---: | ---: | ---: | ---: | --- |
| Opening | 8,000 CR | 0 | 15 | 60 | 00:00 |
| Purchase | 7,590 CR | 10 | 5 | 60 | 00:00 |
| Passage | 7,590 CR | 10 | 5 | 45 | 05:00 |
| Sale | 10,058 CR | 0 | 15 | 45 | 05:00 |
| Refill | 9,848 CR | 0 | 15 | 60 | 05:00 |

## Reading the ticket

- **Free** is available market stock. **Held** is reserved. **Aboard** counts trade goods only. Buying fuel or supplies in the table loads cargo. Use the separate refill action to fill the ship's tank.
- **Buy** and **Sell** in the table quote the next unit, including tariff. The ticket reprices each unit as stock changes. Its subtotal includes the spread. The 5% tariff is added to a purchase and deducted from a sale. Rounding happens per unit.
- **Local** marks a current observation. Remote estimates use an opening bulletin or the last departure observation with its day and time. A trade elsewhere can change the actual resale price. The projected margin deducts the purchase, estimated fuel replacement and proportional supply expense from expected sale proceeds.
- The opening estimate of 1,840 CR includes 8 CR for 300 minutes of supply use. Upkeep consumes a whole supply every 1,440 minutes. Unfinished time carries into the next leg. The cash change reflects only completed payments and receipts.
- Click a commodity or use the arrow keys and **Enter**. Use **Tab** or **Shift+Tab** to move focus, then type a positive whole quantity or use **− / +**. **Enter** in the field opens review. Invalid quantities show a reason and clear the total. **Cancel** keeps balances unchanged. **Esc** from the screen asks before ending practice.

## Scope and verification

The [session](../src/sim/trade_route.gd) takes the opening identity, stores and safe neighbour from the validated starter. It uses the existing markets, travel calculations and upkeep. A confirmed uninterrupted flight resolves in one action. The [screen](../src/ui/trade/exchange.gd) reads a detached local view and submits orders against session and market revisions. Expired confirmations refresh without spending.

The stock pairs, two protected units per commodity, 30-unit targets, 100,000 CR tills, tariffs and opening bulletins are practice assumptions. These markets do not run daily production, freight AI or contracts. No voyage or save schema changes. The [M05 gate](economy-gate.md) reconciles a separate two-port scenario over 30 days.

Run [the project checks](../README.md#headless-checks) for the [simulation](../tests/sim/test_trade_route.gd) and [keyboard and mouse tests](../tests/ui/test_exchange.gd). For a visual check, repeat the first run at 1280 × 720. Try zero, fractional quantities and 16 units at departure. Confirm that the ticket blocks all three. Leave, verify that a previous voyage can resume and reopen practice to check the reset.

The [planet shader](../src/ui/trade/route_chart.gdshader) and [commodity marks](../src/ui/trade/commodity_icon.gd) are original procedural prototype artwork authored by Codex for Veyrspan. No third-party images, fonts or licences were added. The header reuses the project mark. Include these sources in the commercial asset review before release.
