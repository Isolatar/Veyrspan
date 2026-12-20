extends RefCounted

const Screen := preload("res://src/ui/trade/exchange.gd")
const Yard := preload("res://tests/ui/test_shipyard.gd")
const Events := Yard.Events
const ITEM := "base:electronics"


static func _type(screen: Screen, value: String) -> void:
	screen.quantity.grab_focus()
	screen.quantity.clear()
	screen.quantity.insert_text_at_caret(value)


static func _close(tree: SceneTree, screen: Screen, confirm: bool) -> void:
	await tree.process_frame
	var dialog := screen._dialog
	if confirm:
		dialog.get_ok_button().pressed.emit()
	else:
		dialog.get_cancel_button().pressed.emit()
	await tree.process_frame
	await tree.process_frame


static func run(tree: SceneTree, check: Callable) -> void:
	var voyage: Events.Session = tree.root.get_node("App").session
	voyage.start_fixture(Events.Session.VOYAGE)
	var before := voyage.campaign_hash()
	var embed := tree.root.gui_embed_subwindows
	tree.root.gui_embed_subwindows = true
	tree.change_scene_to_file(Screen.MENU)
	await tree.scene_changed
	await tree.process_frame
	var menu := tree.current_scene
	check.call(menu.get_node("%ResumeButton").visible and menu.get_node("%ExitButton").get_global_rect().end.x <= 1280
			and menu.get_node("%ResumeButton").global_position.x >= 0, "All eight menu actions fit with a live voyage")
	Yard._click(tree, "%TradeButton")
	await tree.scene_changed
	await tree.process_frame
	var screen := tree.current_scene as Screen
	check.call(screen != null and screen.state.port == "Hearth" and screen.get_node("Local/electronics").has_focus(),
			"Open practice exchange with keyboard focus")
	if screen == null:
		tree.root.gui_embed_subwindows = embed
		return
	check.call(screen._labels.Total.text.contains("410 CR") and screen._labels.Margin.text.contains("+1840")
			and screen._labels.Aboardafter.text.contains("5 free") and screen._labels.Report.text.contains("Bulletin"),
			"Opening ticket quotes all ten units and labels the estimate")
	Events._key(tree, KEY_DOWN)
	Events._key(tree, KEY_ENTER)
	check.call(screen.selected == "base:food" and screen.quantity.text == "1", "Arrow keys and Enter select food")
	Yard._click(tree, "Ticket/More")
	check.call(screen.quantity.text == "2", "Increment draft with mouse")
	Yard._click(tree, "Ticket/Less")
	check.call(screen.quantity.text == "1" and screen.state.revision == 0, "No money spent on quantity changes")
	Yard._click(tree, "Local/electronics")
	Yard._click(tree, "Ticket/Sell")
	check.call(screen._buttons.Review.disabled, "Cannot sell nonexistent stock")
	Yard._click(tree, "Ticket/Buy")
	for value in ["0", "-2", "1.2", "x", "16", "999999999999999999999999999"]:
		_type(screen, value)
		Events._key(tree, KEY_ENTER)
		check.call(screen._buttons.Review.disabled and not screen._dialog.visible
				and screen._labels.Total.text == "—" and screen._labels.Estimate.text != ""
				and screen.state.revision == 0, "Reject invalid ticket via keyboard: " + value)
	_type(screen, "10")
	Events._key(tree, KEY_ENTER)
	check.call(screen._dialog.visible and screen._dialog.dialog_text.contains("410 CR")
			and screen._dialog.dialog_text.contains("7590 CR"), "Confirm total and remaining cash before purchase")
	await _close(tree, screen, false)
	check.call(screen.state.revision == 0 and screen._pending.is_empty(), "Cancel purchase without side effects")
	Yard._click(tree, "Ticket/Review")
	await _close(tree, screen, true)
	check.call(screen.state.credits_cr == 7590 and screen.state.cargo[ITEM] == 10
			and screen._labels.electronicsFree.text == "70", "Refresh after purchase")
	Yard._click(tree, "Route/Fly")
	check.call(screen._dialog.dialog_text.contains("Fuel used: 15") and screen._dialog.dialog_text.contains("300 minutes"),
			"Review travel costs before flying")
	await _close(tree, screen, false)
	check.call(screen.state.fuel == 60 and screen.state.minute == 0, "Cancel passage without burning fuel")
	Yard._click(tree, "Route/Fly")
	await _close(tree, screen, true)
	check.call(screen.state.port == "Pale Orchard" and screen._labels.Live.text.contains("05:00")
			and screen.side == Screen.Market.SELL and screen._labels.Total.text.contains("2468 CR"),
			"Arrive with a local sale preview for the actual cargo")
	Yard._click(tree, "Ticket/Review")
	await _close(tree, screen, true)
	check.call(screen.state.credits_cr == 10058 and screen.state.free == 15, "Complete profitable sale")
	Yard._click(tree, "Route/Refuel")
	await _close(tree, screen, true)
	check.call(screen.state.fuel == 60 and screen.state.credits_cr == 9848
			and screen._labels.Mode.text.contains("+1848"), "Refill from actual stock and show net cash")
	Yard._click(tree, "Ticket/Review")
	var stale := screen._pending.duplicate(true)
	stale.id = "intervening"
	check.call(screen.route.submit("player", stale).accepted, "Simulate an intervening purchase")
	await _close(tree, screen, true)
	check.call(screen._labels.Status.text.contains("expired") and screen.state.revision == 5
			and screen.state.cargo[ITEM] == 1, "Expired confirmation refreshes without a second charge")
	Events._key(tree, KEY_ESCAPE)
	check.call(screen._dialog.visible and screen._dialog.title == "End practice", "Escape reviews reset")
	await _close(tree, screen, true)
	check.call(tree.current_scene.has_node("%TradeButton") and voyage.campaign_hash() == before,
			"Leaving practice preserves the active voyage")
	tree.root.gui_embed_subwindows = embed
	tree.unload_current_scene()
	await tree.process_frame
