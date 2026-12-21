# M08.02 · A patrol honours a defence agreement

[Implementation plan §08](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-08) · [Master design §§08–09](design/Veyrspan_Master_Game_Design_V1.0.md#section-08) · [Technical design §§10–11](design/Veyrspan_Technical_Design_V1.0.md#section-10)

## Run the incident

Use [Godot 4.7.2](../README.md#run-locally) from the project root. Each command after import runs a fresh seven-minute exercise and exits.

```sh
godot --headless --path . --import
godot --headless --path . --quit-after 15 -- --diplomacy-report
godot --headless --no-header --path . --quit-after 15 -- --diplomacy-report --json
```

In PowerShell, from the extracted Windows build, run the console launcher.

```powershell
.\Veyrspan.console.exe --headless --quit-after 15 -- --diplomacy-report
```

Expect exit code zero, no engine errors and a line beginning with `PASS: Pact enforced`. The [text and JSON reports](../src/app/diplomacy_example.gd) use the Alliance patrol's information. The regular voyage, UI and save format are unchanged.

## What the patrol knows

The Alliance promises to defend the Consortium. A separate pact prevents a direct declaration of war on the Directorate. The Directorate then declares war on the Consortium over a trade route. This creates a call for aid. The Alliance accepts, recording the original declaration as evidence when ending its pact with the Directorate.

| Minute | Event | Last known position along the route | Patrol decision |
| ---: | --- | --- | --- |
| 0 | Pact in force | 80 km | Guard the route |
| 0 | Ally attacked | 80 km | Plan an interception |
| 3 | Sensor coverage lost | 887 km at minute 1 | Guard, reject the outdated interception |
| 5 | Scout detected again | 500 km | Track the scout |
| 6 | Scout within reach | 80 km | Intercept |
| 7 | Both parties accept peace | 80 km at minute 6 | Guard |

The [scenario](../src/sim/diplomacy_scenario.gd) moves the scout along a scripted course. It samples operational fleets each minute. The patrol cannot use a merchant's fresh sighting or learn about the reserve outside sensor range. An order to track a contact is a planning decision. Only the interception executes a battle in this example. One delegated encounter consumes 100 CR and one supply, leaving 400 CR and 11 supplies. The bilateral truce lasts until minute 1,447. The Consortium's own war continues.

## Rules to review

The design specifies standard treaties, limited intelligence and protected agreements. The following balance values and the precise breach rule are provisional for this isolated simulation.

- [Diplomacy](../src/core/diplomacy.gd) keeps one revision, negotiation and history per pair. Only the proposer may withdraw. Only the other party may accept or decline. Standing treaties last until mutual release or a valid declaration. A release proposal alone provides no permission to attack. Tribute transfers a fixed amount once, subject to available funds at acceptance.
- New agreements give 10 relation points and a declaration costs 50, bounded to −100 through 100. Peace requires consent and imposes a 1,440-minute truce. Declaring war records the aim, clears outstanding offers and ends the pair's agreements. War aims describe intent and transfer no assets.
- Non-aggression, defence, alliance and protectorate agreements prevent direct war. Intervention requires a defence agreement, alliance or protector obligation signed before the attack, even within one minute. The protectorate proposer receives protection. Only a current, unanswered offensive declaration against that ally qualifies. An intervention cannot trigger a chain of counterclaims.
- When configured with treaties, the [dispatch planner](../src/sim/faction_dispatch.gd) checks the destination controller before choosing a new foreign route. Trade permits commercial deliveries, military access permits patrols and an alliance permits both. Hostile sponsors are excluded. Local purchases and shipments already underway stay under their existing rules. M08.01 still runs independently.
- The [planner](../src/core/military_planner.gd) evaluates relations, calls for aid, observed strength, the operating floor and supply reserves. [Fleet observations](../src/core/military_front.gd) use a 1,600 km sensor radius, a 60-minute confidence half-life and 5 km of additional uncertainty per minute up to one day. Only a current hostile reading within 100 km allows an interception.
- For this exercise, [world state](../src/core/world_state.gd) requires one attacker and one defender. It checks control, war and sensor contact before drawing a battle seed or locking fleets, again before deployment and again before combat. Cancellation remains available if authority lapses. A new controller receives no previous sightings.

See the [failure and replay checks](../tests/sim/test_diplomacy.gd). Persistent diplomacy, the campaign harness, membership rules and diplomacy screens remain outside this task. The exercise cannot write a voyage save.
