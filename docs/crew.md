# Crew and officers at Haven

[Plan M04.03](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-06) · [Fleet design](design/Veyrspan_Master_Game_Design_V1.0.md#section-06) · [Technical design §07](design/Veyrspan_Technical_Design_V1.0.md#section-07) · [Fleet workspace](design/Veyrspan_UI_UX_Specification_V1.0.md#section-07)

Open **Shipyard → Crew & officers** or press **C** to switch between trade and staffing. Click a ship or press Up and Down. Tab and Enter operate the buttons. Confirm each order or cancel to leave the yard unchanged. Only the [practice yard](shipyard.md) uses this roster. Its save slot is separate from your voyage.

## Try a change of command

1. Select **Wren**. Its 32 crew average 60 XP. **Recruit 8** brings it to 40 crew at 50 XP and leaves 52 in reserve. The total experience aboard is now 32 × 60 + 8 × 10 = 2,000.
2. Appoint **Mara Venn** as captain and **Ivo Rell** as commander. Aurora's command bonus rises from +2 to +6 to +9. Each ship has one captain post and each fleet has one command post. Choose **Release** before reassigning an officer.
3. **Save**. Select **Sentinel** and choose **Make flagship**. Aurora keeps Ivo and loses Mara's flagship contribution, leaving +5. The government still owns Sentinel.
4. **Load**. Wren is flagship again. In **Trade**, move Wren to Meridian. Aurora loses its bonus. Wren keeps its captain, crew and experience. Meridian retains Solace as flagship. Return to **Crew & officers** and designate Sentinel to restore Aurora's +5.

## Practice assumptions for review

The design requires aggregate experience, single assignments and removal of the bonus when the flagship is lost. The following balance values and consequences are provisional for [this exercise](../src/sim/shipyard_scenario.gd).

- Haven opens with 60 recruits averaging 10 XP and three available officers. Recruitment takes the smaller of vacancies and available crew. It costs no credits. New purchases start empty. Selling returns the ship's crew and all their XP to reserve, releases the captain and clears any designation.
- Each pool stores headcount and total XP. Transfers from a mixed reserve take the integer part of its proportional XP share. The remainder stays in reserve. The displayed mean rounds to one decimal place.
- A live flagship contributes two command points plus the skill of its captain and fleet commander. Other captains, loyalty and traits have no numerical effect here. The encounter snapshot carries these inputs. See [Fleet command](fleet-command.md) for load, penalties and groups.
- For a deployed ship the fraction of starting hull lost determines the fraction of crew lost, rounded down to whole people. Remove their proportional XP and award each survivor one XP. Morale starts at 90 for existing crews and 80 for new complements. Each casualty costs one morale point down to zero. Empty ships have zero morale. Undeployed reserves remain unchanged.
- A disabled flagship loses its designation immediately when the result commits. Its captain becomes available and the fleet commander stays assigned. Loss alone does not decide the battle. A replacement requires a live member of the same fleet. Permanent officer outcomes and recovery rules remain open for later milestones.

## Simulation and saves

[Personnel](../src/core/fleet_personnel.gd) uses persistent ship and fleet IDs as post keys. The player receives frozen projections. `recruit_crew` and `designate_flagship` accept only `target_id`. `assign_officer` and `release_officer` also require `officer_id`. The simulation checks control, encounter reservations, target condition, occupancy and the common command guards before mutation. Authority to appoint a captain does not confer sale rights.

[Schema 10](../src/persistence/README.md#schema-and-migration-log) replays personnel orders alongside trades and settled battles. The [simulation tests](../tests/core/test_personnel.gd) cover casualties, surviving a flagship loss, reassignment, saved history and invalid orders. Haven has no battle launcher yet. [Viewport tests](../tests/ui/test_shipyard.gd) cover the playable steps.
