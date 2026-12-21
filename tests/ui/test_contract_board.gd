extends RefCounted

const Events := preload("res://tests/ui/test_command_map.gd")
const PAGE := "ContractsBoard/Page/"


static func run(tree: SceneTree, check: Callable) -> void:
	var session: Events.Session = tree.root.get_node("App").session
	var embed := tree.root.gui_embed_subwindows
	tree.root.gui_embed_subwindows = true
	session.start_fixture(Events.Session.VOYAGE)
	session.pause_campaign(true)
	tree.change_scene_to_file("res://src/ui/campaign/command_map.tscn")
	await tree.scene_changed
	await tree.process_frame
	var map := tree.current_scene as Events.Screen
	map.set_process(false)
	var before := session.campaign_hash()
	var draft := map.atlas.draft.duplicate()
	Events._key(tree, KEY_K)
	var board := map._overlay as Events.Screen.Contracts
	check.call(map.get_node(PAGE + "Accept").has_focus() and board._view.offers.size() == 2,
			"K opens both funded jobs with keyboard focus")
	Events._button(tree, map, PAGE + "Decline")
	check.call(not map.has_node(PAGE + "Delivery") and board._view.pending_cr == 0, "Decline only hides an offer")
	Events._key(tree, KEY_ENTER)
	check.call(board._view.in_transit and board._view.pending_cr == 600, "Escort departs on acceptance")
	Events._button(tree, map, PAGE + "Abandon")
	Events._key(tree, KEY_ESCAPE)
	check.call(not board._confirm and board._view.pending_cr == 600, "Escape cancels abandonment")
	Events._key(tree, KEY_ENTER)
	check.call(board._view.minute == 150 and board._view.fee_cr == 0, "Track an unpaid escort in transit")
	Events._key(tree, KEY_ENTER)
	check.call(board._view.fee_cr == 600 and map.get_node(PAGE + "Status").text == "Paid",
			"Keyboard completes the escort")
	Events._button(tree, map, PAGE + "Safe")
	check.call(board._view.stage == "complete" and board._view.minute == 300 and board._view.fee_cr == 600,
			"Decline combat after the escort")
	Events._button(tree, map, PAGE + "Restart")
	Events._button(tree, map, PAGE + "Accept")
	Events._button(tree, map, PAGE + "Abandon")
	Events._button(tree, map, PAGE + "Action")
	check.call(board._view.contract.state == "cancelled" and board._view.pending_cr == 0,
			"Confirm abandonment and release escrow")
	Events._button(tree, map, PAGE + "Restart")
	Events._button(tree, map, PAGE + "Accept")
	for step in 3:
		Events._button(tree, map, PAGE + "Action")
	check.call(board._view.fee_cr == 250 and board._view.credits_cr == 8207, "Mouse completes the fuel delivery")
	check.call(map.get_node(PAGE + "Action").has_focus(), "Review intercept is the next keyboard action")
	Events._key(tree, KEY_ENTER)
	Events._key(tree, KEY_ESCAPE)
	check.call(not board._confirm and board._view.minute == 300 and board._view.stage == "intercept",
			"Escape returns to the port without a battle")
	Events._key(tree, KEY_ENTER)
	Events._key(tree, KEY_ENTER)
	check.call(board._view.hull == 624 and not board._view.contact.has("lots"),
			"Confirm by keyboard, no early spoiler")
	Events._button(tree, map, PAGE + "Action")
	check.call(board._view.supplies == 24 and board._view.contact.lots.cases.quantity == 8,
			"Click to survey before recovery")
	Events._key(tree, KEY_ENTER)
	check.call(board._view.recovered == 8 and board._view.quote.total_cr == 256,
			"Recovery leaves a sale to confirm")
	Events._button(tree, map, PAGE + "Action")
	check.call(board._view.credits_cr == 8463 and board._view.fee_cr == 250 and board._view.recovered == 0
			and map.get_node(PAGE + "Finish").has_focus(), "Review the final receipt")
	Events._key(tree, KEY_ENTER)
	await tree.process_frame
	check.call(map._overlay == null and map.get_node("Contracts").has_focus(), "Return focus to Contracts")
	Events._button(tree, map, "Contracts")
	Events._button(tree, map, PAGE + "Back")
	await tree.process_frame
	check.call(map._overlay == null and session.campaign_hash() == before and map.atlas.draft == draft,
			"Exercise leaves the voyage and route preview unchanged")
	tree.unload_current_scene()
	await tree.process_frame
	tree.root.gui_embed_subwindows = embed
