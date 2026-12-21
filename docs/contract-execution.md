# M07.02 · Executing and settling contracts

[Master design §07](design/Veyrspan_Master_Game_Design_V1.0.md#section-07) · [Technical design §08](design/Veyrspan_Technical_Design_V1.0.md#section-08) · [Content Bible §11](design/Veyrspan_Game_Content_Bible_V1.0.md#section-11) · [Interface §09](design/Veyrspan_UI_UX_Specification_V1.0.md#section-09) · [Plan §08](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08)

## Try a job at Hearth

Choose **New voyage → Contracts** or press **K** on the map. One exercise covers one outbound job. The voyage clock stops while the board is open. **Tab** moves focus and **Enter** activates the focused button. You can also click the offer and action buttons.

- **Deliver fuel** — Accept delivery, buy ten units for 140 CR and depart. Fly twice for 2 h 30 min each. The market pays 347 CR for the goods. Your practice wallet goes from 8,000 to 7,860 to 8,207 CR. Fees earned increase separately by 250 CR.
- **Escort the convoy** — Select the second offer and accept to depart immediately with the merchant. Fly twice. At hour five, the merchant delivers electronics and the Kestrel arrives with 45 fuel left. Fees earned increase by 600 CR. Your practice wallet stays at 8,000 CR.

After payment you can [intercept a raider and sell salvage](opening-gate.md) or stay safely in port.

**Decline** hides an offer locally. **Abandon** asks for confirmation before releasing the fee. Cancelling the job cannot undo a purchase or turn back a ship already in transit. **Esc** dismisses the confirmation or returns to the map. **New exercise** and leaving the board discard practice progress. Neither changes the voyage, its route preview or its save.

## Verify all five jobs

Run the [example](../tests/contract_execution_example.gd) from the project root with [Godot 4.7.2](../README.md#run-locally). Each row uses an independent scenario with its own accounts and clock. The JSON includes the sequence of states. `available_cr` is the sponsor's remaining spendable budget.

```sh
godot --headless --path . --script res://tests/contract_execution_example.gd --quit-after 15
godot --headless --no-header --path . --script res://tests/contract_execution_example.gd --quit-after 15 -- --json
```

| Job | Evidence after acceptance | Minute | Fee | Sponsor balance |
| --- | --- | ---: | ---: | ---: |
| Delivery | The assigned courier loads fuel and the destination accepts ten units. | 300 | 250 CR | 750 CR |
| Escort | Both ships leave together, spend their own stores and arrive with a successful delivery. | 300 | 600 CR | 400 CR |
| Hunt | The assigned fleet wins a committed fight at Cinder that disables the identified patrol. | 890 | 1,200 CR | 800 CR |
| Survey | The assigned fleet discovers the previously unknown frontier target through its sensors. | 120 | 400 CR | 600 CR |
| Wreck recovery | Aurora strips the requested reactor from `haven_01` into the sponsoring station's equipment inventory at Haven. | 0 | 800 CR | 200 CR |

## Settlement rules

1. Configure the [book](../src/core/contract_book.gd) with [funded offers](contracts.md). Bind the [service](../src/sim/contract_service.gd) to a single world. Freight scenarios use that world's freight scheduler and clock. The other scenarios use campaign time.
2. Submit `accept_contract` with the authenticated actor, contract ID, controlled fleet, revision and expected minute. The service checks the live target, fixes terms and records the evidence already present. A pending fee cannot be spent. An escort must join at the shipment's departure port and minute.
3. Call `sync()` after each committed event or observation and at deadlines, before reassessing the complete set of needs. Campaign battle and sensor checks use the current simulation minute. The scheduler must stop at those boundaries. Freight events carry their own timestamps. A verified arrival at the deadline settles first. Remaining due jobs expire.
4. Only the simulation can post progress. The book consumes each evidence ID once. A successful job records `open → accepted → in_progress → completed → paid`. The sponsor's escrow moves to the claimant's commission account once the entire agreed quantity arrives. Market receipts remain separate. Partial delivery alone earns no fee.
5. Loss, expiry, confirmed abandonment or independent resolution of an outstanding need release unused escrow. Sponsor withdrawal applies to open offers only. The claimant and sponsor can inspect the closed contract by ID after the live need clears.

## Review boundary

Fees and deadlines come from the [provisional catalogue](../content/base/contracts.json). The [Hearth exercise](../src/sim/hearth_contracts.gd) supplies the threat flag. Hunt, survey and recovery use [headless fixtures](../tests/sim/test_contract_execution.gd). Review the frontier discovery and station deposit as interim evidence for those two objectives. The [M07.03 expedition](expedition.md) adds a survey contract check against a local observation and a competing salvager. Boarding remains separate.

The book lives in memory. No campaign persistence, spendable voyage commissions or save migration is included. The [opening gate](opening-gate.md) verifies the funded escort and affordable delivery at Hearth.

[Simulation tests](../tests/sim/test_contract_execution.gd) · [Keyboard and mouse tests](../tests/ui/test_contract_board.gd)
