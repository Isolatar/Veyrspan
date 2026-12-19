# Carrier drill

[Plan M04.07](design/Veyrspan_Development_Implementation_Plan_V1.0.md#section-06) · [Tactical design](design/Veyrspan_Master_Game_Design_V1.0.md#section-05) · [Order precedence](design/Veyrspan_Technical_Design_V1.0.md#section-05) · [Battle interface](design/Veyrspan_UI_UX_Specification_V1.0.md#section-06)

Choose **Carrier drill** on the main menu. Dawn 03 is your test carrier in a five-on-five exercise. **Kite** guards it. **Lance** attacks the closest hostile contact to the carrier. The exercise has its own general supplies. It cannot spend voyage or shipyard resources.

## First sortie

1. Press **Space** to launch both squadrons. Pause again when Lance reaches the line of red ships. Gold marks the selected formation. The left panel counts airborne fighters separately from active warships.
2. Press **W** then **R**. Resume and watch Lance return while Kite stays on duty. Once recalled, a squadron stays aboard until given a new assignment. Press **D** to restore its automatic doctrine.
3. Select **Kite** with **Q**, choose **Escort** and click a friendly ship. Use **F** to frame the squadron. Select **Carrier** to return to ship orders.
4. To test withdrawal in another run, launch both wings, select **Entire fleet** and confirm **Withdraw**. Resume. The carrier recalls both wings and waits at the exit until they return. A ship or group override can supersede a fleet order.
5. Finish the drill to see fighter losses, replacements and supplies spent alongside the ship results. Ending early discards the exercise. The separate [Fleet drill](tactical-command.md) still runs 20 warships per side.

## Squadron orders

Click a formation or its squadron button. Choose an order, then click its target. **Esc** cancels a pending target. **Space** toggles pause. Orders work while paused.

| Order | Action | Shortcut |
| --- | --- | --- |
| Auto | Release the manual override and resume guard or attack doctrine | D |
| Recall | Return to the deck and hold there | R |
| Intercept | Lead a moving hostile contact | Choose Intercept, then click a contact |
| Strike | Pursue a hostile contact directly | Right-click a contact |
| Escort | Protect a controlled ship | Right-click a friendly ship |
| Patrol | Guard a point and orbit while clear | Right-click empty space |

Losing an explicit target sends the wing home. Depletion forces a return before any further sortie. Carrier withdrawal blocks launches and new squadron assignments. Disabling the carrier records all surviving craft as lost once.

## Provisional exercise rules

- Two formations of four share a separate eight-fighter limit. The simulation moves each formation centre under acceleration at 60 Hz. Fighters take no warship or reserve slots. Automatic guard and escort cover 175 m around their anchor. Patrol covers 115 m.
- A sortie carries three volleys. Each surviving craft contributes three damage points to a beam within 78 m. Volleys have a 51-tick cooldown and use the existing tactical shield, armour and hull calculation. Each 65 ticks of cumulative exposure within 95 m of visible hostiles costs one craft on an attack or guard sortie. This abstracts defensive fire for the test. Exposure resets on docking.
- The fleet starts with five general supplies. Deck service takes 90 ticks and costs one supply for each lost craft plus one to refill spent volleys. Both wings draw from the same pool in stable ID order. The full cost must be available at completion. Otherwise the wing stays grounded and the balance is unchanged. Returning without losses or expended ammunition costs nothing.
- In the automatic exercise, leave both wings on **Auto**. The reference run recorded four losses, two replacements and four supplies spent. Lance grounded when two supplies were needed and only one remained. Manual orders can change the result.

## Simulation and review

[BattleFlow](../src/battle/battle_flow.gd) validates the shared order envelope and dispatches `squadron` requests to the [fighter simulation](../src/battle/fighter_squadrons.gd). Only the carrier controller can issue these orders. Contact and deployment checks run before accepting a revision. The interface reads frozen player observations.

The [practice session](../src/app/fleet_drill.gd) commits the ship result once and verifies a schema 8 in-memory round trip before attaching the fighter summary to the report. Fighter statistics last for this exercise only. No voyage or yard save changes, carrier catalogue entries, campaign ammunition stocks or general hangar system are included.

Run the [headless checks](../README.md#headless-checks). [Battle tests](../tests/battle/test_fighter_squadrons.gd) cover authority, contact loss, order precedence, attrition, shortages, carrier loss, withdrawal and matching outcomes at 1× and 4× speed. [Input tests](../tests/ui/test_carrier_drill.gd) exercise the menu, targeting, recall, deck state, reporting and voyage isolation.
