# Campaign simulation

The [seeded generator](../../docs/galaxy-generation.md) uses independent streams and bounded placement. The [starter scenario](../../docs/starter-scenario.md) builds an isolated world and checks the opening market before returning it.

The [freight service](../../docs/physical-freight.md) schedules physical shipments between registered markets and tracks courier stores, losses and settlement.

The [contract needs adapter](contract_needs.gd) gathers shortage, convoy, threat, site and wreck observations for one [funded offer assessment](../../docs/contracts.md).

The [contract service](contract_service.gd) verifies outcomes and [settles fees](../../docs/contract-execution.md). Call `sync()` at each event and deadline before reassessing needs. [Hearth practice](hearth_contracts.gd) owns its world and freight clock.

The [expedition](expedition.gd) places local teams, sensor contacts and a one-turn competitor. Use [field observations](../../docs/expedition.md) from the assigned crew for survey evidence.

The [boarding exercise](boarding_exercise.gd) configures two hostile ships at Cinder and commits a delegated battle. The [boarding guide](../../docs/boarding.md) describes party costs, title changes and replay checks.

[Faction operations](../../docs/faction-planners.md) rank local opportunities, submit freight and escort orders and reserve depot resources. The report runs outside the player voyage.

Domain services validate commands against core state and publish committed events. Keep these services executable without a window or any UI scene. Views and AI should receive only information available to their observer.
