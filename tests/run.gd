extends SceneTree

const WorldStateTests := preload("res://tests/core/test_world_state.gd")
const CommandTests := preload("res://tests/core/test_commands.gd")
const CampaignTimeTests := preload("res://tests/core/test_campaign_time.gd")
const ContentTests := preload("res://tests/content/test_content_registry.gd")
const ShipTests := preload("res://tests/content/test_ship_fitting.gd")
const YardTests := preload("res://tests/core/test_shipyard.gd")
const PersonnelTests := preload("res://tests/core/test_personnel.gd")
const FleetCommandTests := preload("res://tests/core/test_fleet_command.gd")
const RepairTests := preload("res://tests/core/test_ship_repairs.gd")
const SalvageTests := preload("res://tests/core/test_salvage.gd")
const GateTests := preload("res://tests/core/test_yard_gate.gd")
const MarketTests := preload("res://tests/core/test_commodity_market.gd")
const ProductionTests := preload("res://tests/core/test_daily_production.gd")
const FreightTests := preload("res://tests/sim/test_freight.gd")
const RouteTests := preload("res://tests/sim/test_trade_route.gd")
const MonthTests := preload("res://tests/sim/test_economy_month.gd")
const ContractTests := preload("res://tests/sim/test_contracts.gd")
const ExecutionTests := preload("res://tests/sim/test_contract_execution.gd")
const ExpeditionTests := preload("res://tests/sim/test_expedition.gd")
const BoardingTests := preload("res://tests/sim/test_boarding.gd")
const FactionTests := preload("res://tests/sim/test_faction_planners.gd")
const DiplomacyTests := preload("res://tests/sim/test_diplomacy.gd")
const ServiceTests := preload("res://tests/sim/test_faction_service.gd")
const CampaignRunTests := preload("res://tests/sim/test_campaign_run.gd")
const OpeningTests := preload("res://tests/sim/test_opening_run.gd")
const ProgressionTests := preload("res://tests/core/test_player_progression.gd")
const ReputationTests := preload("res://tests/core/test_player_reputation.gd")
const RecoveryTests := preload("res://tests/core/test_defeat_recovery.gd")
const ProgressionGate := preload("res://tests/core/test_progression_gate.gd")
const CharacterTests := preload("res://tests/ui/test_character.gd")
const BoardTests := preload("res://tests/ui/test_contract_board.gd")
const ExpeditionPanelTests := preload("res://tests/ui/test_expedition_panel.gd")
const BoardingPanelTests := preload("res://tests/ui/test_boarding_panel.gd")
const ExchangeTests := preload("res://tests/ui/test_exchange.gd")
const YardInputTests := preload("res://tests/ui/test_shipyard.gd")
const FleetPanelTests := preload("res://tests/ui/test_fleet_panel.gd")
const RepairPanelTests := preload("res://tests/ui/test_repair_panel.gd")
const SalvagePanelTests := preload("res://tests/ui/test_salvage_panel.gd")
const GatePanelTests := preload("res://tests/ui/test_yard_gate.gd")
const SaveTests := preload("res://tests/persistence/test_saves.gd")
const SessionTests := preload("res://tests/app/test_session.gd")
const StarterTests := preload("res://tests/sim/test_starter_scenario.gd")
const GenerationTests := preload("res://tests/sim/test_galaxy_generation.gd")
const ObservationTests := preload("res://tests/sim/test_observations.gd")
const LocalTests := preload("res://tests/sim/test_local_navigation.gd")
const LogisticsTests := preload("res://tests/sim/test_fleet_logistics.gd")
const TravelTests := preload("res://tests/sim/test_hyperspace.gd")
const EncounterTests := preload("res://tests/battle/test_encounters.gd")
const MotionTests := preload("res://tests/battle/test_tactical_motion.gd")
const OrderTests := preload("res://tests/battle/test_fleet_orders.gd")
const CombatTests := preload("res://tests/battle/test_tactical_combat.gd")
const FlowTests := preload("res://tests/battle/test_battle_flow.gd")
const ResultTests := preload("res://tests/battle/test_battle_results.gd")
const MapTests := preload("res://tests/ui/test_command_map.gd")
const ReportTests := preload("res://tests/ui/test_after_action.gd")
const DrillTests := preload("res://tests/battle/test_fleet_drill.gd")
const FighterTests := preload("res://tests/battle/test_fighter_squadrons.gd")
const CarrierTests := preload("res://tests/ui/test_carrier_drill.gd")
const TacticalTests := preload("res://tests/ui/test_tactical_command.gd")
const AppRoot := preload("res://src/app/app.gd")

var failures := 0
var checks := 0


func _initialize() -> void:
	# Wait until the root can accept children and grant keyboard focus.
	_run.call_deferred()


func _run() -> void:
	WorldStateTests.run(_check)
	CommandTests.run(_check)
	CampaignTimeTests.run(_check)
	ContentTests.run(_check)
	ShipTests.run(_check)
	YardTests.run(_check)
	PersonnelTests.run(_check)
	FleetCommandTests.run(_check)
	RepairTests.run(_check)
	SalvageTests.run(_check)
	GateTests.run(_check)
	MarketTests.run(_check)
	ProductionTests.run(_check)
	FreightTests.run(_check)
	RouteTests.run(_check)
	MonthTests.run(_check)
	ContractTests.run(_check)
	ExecutionTests.run(_check)
	ExpeditionTests.run(_check)
	BoardingTests.run(_check)
	OpeningTests.run(_check)
	FactionTests.run(_check)
	DiplomacyTests.run(_check)
	ServiceTests.run(_check)
	CampaignRunTests.run(_check)
	ProgressionTests.run(_check)
	ReputationTests.run(_check)
	RecoveryTests.run(_check)
	ProgressionGate.run(_check)
	SaveTests.run(_check)
	SessionTests.run(_check)
	StarterTests.run(_check)
	GenerationTests.run(_check)
	TravelTests.run(_check)
	LogisticsTests.run(_check)
	LocalTests.run(_check)
	ObservationTests.run(_check)
	EncounterTests.run(_check)
	MotionTests.run(_check)
	OrderTests.run(_check)
	CombatTests.run(_check)
	FlowTests.run(_check)
	ResultTests.run(_check)
	DrillTests.run(_check)
	FighterTests.run(_check)
	if not OS.get_cmdline_user_args().has("--core-only"):
		await _check_project()
		await MapTests.run(self, _check)
		await ReportTests.run(self, _check)
		await TacticalTests.run(self, _check)
		await CarrierTests.run(self, _check)
		await YardInputTests.run(self, _check)
		await FleetPanelTests.run(self, _check)
		await RepairPanelTests.run(self, _check)
		await SalvagePanelTests.run(self, _check)
		await GatePanelTests.run(self, _check)
		await ExchangeTests.run(self, _check)
		await CharacterTests.run(self, _check)
		await BoardTests.run(self, _check)
		await ExpeditionPanelTests.run(self, _check)
		await BoardingPanelTests.run(self, _check)

	if failures > 0:
		printerr("FAILED: %d of %d checks" % [failures, checks])
		quit(1)
		return
	print("PASS: %d checks" % checks)
	quit(0)


func _check_project() -> void:
	_check(ProjectSettings.get_setting("application/config/name") == "Veyrspan", "Project name")
	var path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	var scene := load(path) as PackedScene
	_check(scene != null, "Configured main scene loads")
	var app := root.get_node_or_null("App") as AppRoot
	_check(app != null, "Composition root is installed")
	if app == null or scene == null:
		return
	var session := app.session
	_check(session.campaign_id().is_empty(), "Application starts without a fabricated campaign")
	var world := SessionTests.fixture()
	_check(session.activate("live", world).is_empty(), "Activate before opening the menu")
	_check(session.submit("captain", SessionTests.ORDER).accepted, "Commit before scene changes")
	var before := world.campaign_hash()
	for cycle in range(2):
		var status := change_scene_to_packed(scene)
		_check(status == OK, "Open menu %d" % cycle)
		if status != OK:
			return
		await scene_changed
		var menu := current_scene
		_check(menu is Control, "Main menu is a Control")
		_check_menu(menu, cycle == 0)
		_check(app.session == session and app.session.campaign_hash() == before,
				"Opening a view preserves the session")
		unload_current_scene()
		await process_frame
		_check(not is_instance_valid(menu) and current_scene == null, "Menu freed")
		_check(root.get_node_or_null("App") == app and app.session == session
				and app.session.campaign_id() == "live" and app.session.campaign_hash() == before,
				"Unloading a view preserves the application, session and campaign")
	_check(session.submit("captain", SessionTests.ORDER).error_code == "duplicate_command",
			"Closing and reopening the menu never reapplies an order")


func _check_menu(menu: Node, keyboard: bool) -> void:
	var title := menu.get_node_or_null("%Title") as Label
	var exit_button := menu.get_node_or_null("%ExitButton") as Button
	_check(title != null and title.is_visible_in_tree() and title.text == "Veyrspan",
			"Visible Veyrspan title")
	_check(exit_button != null and exit_button.is_visible_in_tree()
			and exit_button.text == "Exit" and not exit_button.disabled and menu.get_node("%NewButton").has_focus(),
			"Exit is available and New voyage has keyboard focus")
	_check(exit_button != null and exit_button.pressed.is_connected(quit),
			"Exit closes the application")
	if exit_button == null or not exit_button.pressed.is_connected(quit):
		return

	# Intercept quit only after checking the real connection. Exercise viewport input.
	exit_button.grab_focus()
	exit_button.pressed.disconnect(quit)
	var activations := []
	exit_button.pressed.connect(func() -> void: activations.append(true))
	for down in [true, false]:
		if keyboard:
			var key := InputEventKey.new()
			key.keycode = KEY_ENTER
			key.pressed = down
			root.push_input(key, true)
		else:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = exit_button.get_global_rect().get_center()
			click.pressed = down
			root.push_input(click, true)
	_check(activations.size() == 1, "Exit activates once via " + ("Enter" if keyboard else "click"))


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
