# M07.01 · Funded contract offers

[Master design §07](design/Veyrspan_Master_Game_Design_V1.0.md#section-07) · [Technical design §08](design/Veyrspan_Technical_Design_V1.0.md#section-08) · [Content Bible §11](design/Veyrspan_Game_Content_Bible_V1.0.md#section-11) · [Plan §08](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08)

## Reproduce a lost fuel convoy

Run the [scenario](../tests/contracts_example.gd) from the repository root with [Godot 4.7.2](../README.md#run-locally).

```sh
godot --headless --path . --script res://tests/contracts_example.gd --quit-after 15
godot --headless --path . --script res://tests/contracts_example.gd --quit-after 15 -- --json
```

The receiver starts with 22 fuel, two reserved and a target of 20 available. At minute 720 the first courier departs with 15 fuel as cargo. The [freight service](physical-freight.md) runs the same day twice. In one run the courier arrives before consumption. In the other it is destroyed at minute 1,080. The receiver consumes ten units in each run.

| Scenario | Minute | Available fuel | Reference price | Sponsor cash | Offer escrow |
| --- | ---: | ---: | ---: | ---: | ---: |
| Intact convoy after demand | 1,440 | 25 | 24 CR | 1,000 CR | 0 CR |
| Lost convoy after demand | 1,440 | 10 | 57 CR | 750 CR | 250 CR |
| Independent replacement arrives | 2,160 | 20 | 30 CR | 1,000 CR | 0 CR |

The delivery offer requests the **ten missing units**. The lost cargo was 15. The station operator reserves 25 CR per missing unit from its own 1,000 CR commissioning budget. A second courier buys and carries ten fuel in a separate market transaction. Its booking leaves the offer open. Arrival restores the target, cancels the unclaimed offer and returns all 250 CR. The courier receives the market bid for the goods. Nobody earns a contract fee.

The JSON output contains the three market observations, original offer and escrow journal. The [tests](../tests/sim/test_contracts.gd) also check rejected inputs, competing sponsors, terminal transitions, missing targets and order-independent allocation.

## Templates under review

The [catalogue](../content/base/contracts.json) uses the five prototype IDs from the Content Bible. Fees and lifetimes are provisional fixture inputs. Delivery uses a per-unit fee. The other four use a flat fee for a single objective until risk, distance and value pricing can be reviewed.

| Template | Required evidence to publish | Fee | Maximum lifetime |
| --- | --- | ---: | ---: |
| `base:deliver_shortage` | Legal commodity below the holding's free-stock target | 25 CR per unit | 48 h |
| `base:escort_convoy` | Threatened shipment in transit under the sponsor's ownership | 600 CR | 24 h or arrival |
| `base:hunt_raider` | Identified trade threat with a live fleet under another controller | 1,200 CR | 72 h |
| `base:survey_site` | Known contact of interest awaiting survey | 400 CR | 96 h |
| `base:recover_wreck` | Component on a visible, unclaimed wreck | 800 CR | 48 h or wreck expiry |

## Simulation rules

1. Load the catalogue through `ContentRegistry`. Configure one [contract book](../src/core/contract_book.gd) with the finite budgets of all participating sponsors. These opening accounts are separate from market tills, freight reservations and the player wallet. A second configuration cannot replenish them.
2. After arrivals, losses and due market settlements, build a **complete** [need assessment](../src/sim/contract_needs.gd) for the book. Include still-active needs from every source. Submit it with the campaign minute and current revision. An omitted problem means it has cleared. Assess again at deadlines. Only the simulation supplies these observations.
3. Identify a problem by sponsor, template, target and subject. For a shortage these are the station controller, delivery template, holding and commodity. Reject conflicting duplicates before mutation. Collapse identical observations. Allocate in stable key order after releasing prior holds. A waiting need is private until the sponsor can cover the requested fee. Inbound shipments reduce new requests but cannot count as stock.
4. Each funded offer has a distinct instance ID. Reassessment keeps its ID and original deadline. A smaller physical gap releases excess funds. Growth requires sufficient additional cash. Each sponsor's available balance plus escrow and fees already paid equals its initial budget. Only the public terms leave the simulation.
5. At the deadline expiry takes priority over simultaneous resolution. Otherwise, resolution or a revision-checked sponsor withdrawal cancels the offer. Each terminal transition releases the remaining escrow once. An expired or withdrawn offer stays closed while the same problem persists. Clearing the problem and observing a later recurrence permits a new ID.

## Scope

The registry runs in memory alongside the headless freight scenarios. Site knowledge and threat identification are trusted scenario inputs. The example uses real market transactions and the existing convoy-loss notification. It introduces no campaign save changes, mission screen or automatic faction planner. The ordinary voyage is unchanged.

[M07.02](contract-execution.md) adds a separate practice board and covers claiming contracts, verifying completion events and paying contractors. The [opening escort](design/README.md#differences-requiring-review) remains an integration requirement. A standalone offer is insufficient to pass the M07 gameplay gate.
