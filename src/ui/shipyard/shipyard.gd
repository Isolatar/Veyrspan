extends "res://src/ui/shipyard/yard_widgets.gd"
## A separate practice session. Never adopt this world into the live voyage.

const Session := preload("res://src/app/campaign_session.gd")
const Scenario := preload("res://src/sim/shipyard_scenario.gd")
const Yard := Session.World.Yard
const P := Yard.Personnel
const Portrait := preload("res://src/ui/shipyard/hull_portrait.gd")
const SKY := preload("res://src/ui/campaign/nebula.gdshader")
const MENU := "res://src/ui/main_menu/main_menu.tscn"

const STAFF_HINT := "Command = flagship +%d, plus the skill of its captain and fleet commander." % P.BASE_BONUS
const RefitPanel := preload("res://src/ui/shipyard/refit_panel.gd")
const Report := preload("res://src/ui/battle/after_action.gd")
const SalvagePanel := preload("res://src/ui/shipyard/salvage_panel.gd")
const RepairPanel := preload("res://src/ui/shipyard/repair_panel.gd")
const PanelView := preload("res://src/ui/shipyard/fleet_panel.gd")
const NAMES := {"stock": "Yard stock", "aurora": "Aurora", "meridian": "Meridian"}
const REASONS := {"not_owner": "Government property. You have command only.",
		"dealer_funds": "The yard cannot afford this ship.", "insufficient_funds": "Insufficient credits.",
		"fleet_full": "No free berths.", "ship_disabled": "Disabled ship.", "participant_reserved": "In an encounter."}

var slot := "yard_practice"
var session := Session.new()
var view := {}
var selected := "lumen"
enum Tab { TRADE, CREW, COMMAND, REPAIRS, SALVAGE, REFIT }
var _hardpoint := ""
var _weapon := ""
var _report: Report
var _tab := Tab.TRADE
var _wreck := ""
var _fleet := "aurora"
var _rows := Control.new()
var _detail := Control.new()
var _dialog := ConfirmationDialog.new()
var _notice: Label
var _money: Label
var _pending := {}
var _order: Array = []


func _ready() -> void:
	var result := Scenario.create()
	if result.error_code != "" or session.activate(Scenario.ID, result.world) != "":
		push_error("Shipyard could not load the catalogue.")
		get_tree().change_scene_to_file.call_deferred(MENU)
		return
	_rect(self, Rect2(0, 0, 1280, 720), NAVY)
	_rect(self, Rect2(0, 0, 1280, 82), PANEL)
	var mark := TextureRect.new()
	mark.texture = load("res://src/ui/main_menu/mark.svg")
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.position = Vector2(30, 23)
	mark.size = Vector2(38, 38)
	add_child(mark)
	_label(self, 85, 27, "V E Y R S P A N", 17, TEXT)
	_label(self, 258, 19, "Shipyard", 29, TEXT)
	_label(self, 414, 30, "HAVEN   /   PRACTICE", 14, TEAL)
	_money = _label(self, 687, 23, "", 22, GOLD)
	_button(self, "Save", Rect2(906, 21, 96, 40), "Save", _prompt.bind("save"))
	_button(self, "Load", Rect2(1013, 21, 96, 40), "Load", _prompt.bind("load"))
	_button(self, "Leave", Rect2(1120, 21, 126, 40), "Main menu", _prompt.bind("leave"))

	for group in [_rows, _detail]:
		group.name = "Roster" if group == _rows else "Inspector"
		add_child(group)
	_rect(self, Rect2(0, 655, 1280, 1), LINE)
	_notice = _label(self, 35, 673, "", 16, TEAL)
	_label(self, 932, 674, "Separate save   /   Voyage unchanged", 15, DIM)
	add_child(_dialog)
	_dialog.confirmed.connect(_confirm)
	_dialog.canceled.connect(func() -> void: _pending = {})
	_refresh("Select a stock ship to buy, or a fleet ship to sell or transfer.")


static func _credits(amount: int) -> String:
	var value := str(amount)
	for i in range(value.length() - 3, 0, -3):
		value = value.insert(i, ",")
	return value + " CR"


func _refresh(message: String) -> void:
	view = session.player_yard()
	_money.text = _credits(view.credits_cr)
	_notice.text = message
	_order.clear()
	for panel in [_rows, _detail]:
		for child in panel.get_children():
			panel.remove_child(child)
			child.queue_free()
	if not view.ships.has(selected):
		selected = "sentinel"
	_button(_rows, "Trade", Rect2(34, 99, 72, 38), "Trade", _mode.bind(false), _tab == Tab.TRADE)
	_button(_rows, "Crew", Rect2(111, 99, 142, 38), "Crew & officers", _mode.bind(true), _tab == Tab.CREW)
	_button(_rows, "Fleet", Rect2(258, 99, 142, 38), "Fleet command", _show_fleet.bind(_fleet), _tab == Tab.COMMAND)
	_button(_rows, "Repairs", Rect2(405, 99, 87, 38), "Repairs", _show_service, _tab == Tab.REPAIRS)
	_button(_rows, "Salvage", Rect2(497, 99, 89, 38), "Salvage", _show_salvage.bind(_wreck, _fleet), _tab == Tab.SALVAGE)
	_button(_rows, "Refit", Rect2(591, 99, 106, 38), "Refit / duel", _refit.bind(selected), _tab == Tab.REFIT)
	if _tab == Tab.REFIT:
		for fleet in ["aurora", "meridian"]:
			_order.append_array(view.fleets[fleet].ships)
		if selected not in _order:
			selected = "wren" if "wren" in _order else _order.front()
		var bay := RefitPanel.new()
		bay.name = "Exchange"
		_rows.add_child(bay)
		bay.browse.connect(_refit)
		bay.install.connect(_install)
		bay.duel.connect(_duel)
		bay.build(view, _order, selected, _hardpoint, _weapon, session.preview_refit)
		return
	if _tab == Tab.SALVAGE:
		_order = view.salvage.wrecks.keys()
		if _wreck not in _order:
			_wreck = "" if _order.is_empty() else _order.front()
		var salvage := SalvagePanel.new()
		salvage.name = "Recovery"
		_rows.add_child(salvage)
		salvage.choose.connect(_show_salvage)
		salvage.review.connect(_review_salvage)
		salvage.build(view, _wreck, _fleet, session.preview_salvage)
		return
	if _tab == Tab.REPAIRS:
		for fleet in ["aurora", "meridian"]:
			_order.append_array(view.fleets[fleet].ships)
		if selected not in _order:
			selected = "solace" if "solace" in _order else _order.front()
		var service := RepairPanel.new()
		service.name = "Service"
		_rows.add_child(service)
		service.inspect_ship.connect(_select)
		service.proposed.connect(_review_job)
		service.build(view, selected)
		return
	if _tab == Tab.COMMAND:
		var panel := PanelView.new()
		panel.name = "Command"
		_rows.add_child(panel)
		panel.switch_fleet.connect(_show_fleet)
		panel.proposed.connect(_preview)
		panel.build(view, _fleet)
		return
	if _tab == Tab.CREW:
		_crew_rows()
		return
	var y := 143
	var compact: bool = view.ships.size() > 7
	for fleet in ["aurora", "meridian", "stock"]:
		var group: Dictionary = view.fleets[fleet]
		var count := "%d / %d berths" % [group.ships.size(), group.capacity]
		if fleet == "stock":
			count = "%d available" % group.ships.size()
		_label(_rows, 36, y, NAMES[fleet].to_upper(), 14, TEAL if fleet != "stock" else BLUE)
		_label(_rows, 592, y, count, 14, DIM)
		y += 29
		for id in group.ships:
			var row: Dictionary = view.ships[id]
			_order.append(id)
			var button := _button(_rows, id, Rect2(34, y, 663, 37 if compact else 44), "", _select.bind(id), id == selected)
			var owner := "Personal" if row.owner_id == "player" else "Government"
			if fleet == "stock":
				owner = "For sale"
			_label(button, 16, 7, row.name, 17, TEXT)
			_label(button, 164, 9, row.model, 15, DIM)
			_label(button, 328, 9, owner, 15, GOLD if row.owner_id == "government" else BLUE)
			_label(button, 521, 9, _credits(row.price_cr), 15, TEXT)
			y += 41 if compact else 49
		y += 10
	_inspect(view.ships[selected])


func _select(id: String) -> void:
	selected = id
	if _tab == Tab.REFIT:
		_refit(id)
		return
	if _tab == Tab.REPAIRS:
		_show_service()
		return
	_refresh(STAFF_HINT if _tab == Tab.CREW else "Review the destination and total before confirming.")


func _mode(crew: bool) -> void:
	_tab = Tab.CREW if crew else Tab.TRADE
	_refresh(STAFF_HINT if crew else "Choose a ship to buy, sell or transfer.")


static func _average(pool: Dictionary) -> String:
	return "%.1f" % (float(pool.xp_total) / pool.count) if pool.count > 0 else "—"


func _crew_rows() -> void:
	if not view.ships[selected].has("personnel"):
		selected = "wren" if view.ships.get("wren", {}).has("personnel") else "sentinel"
	var y := 150
	for fleet in ["aurora", "meridian"]:
		var group: Dictionary = view.fleets[fleet]
		var missing: bool = group.flagship_id == ""
		_label(_rows, 36, y, NAMES[fleet].to_upper(), 15, TEAL)
		var command := "Command  +%d" % group.command_bonus
		if missing:
			command = "Select a new flagship" if group.ships.size() else "No ships"
		_label(_rows, 494, y, command, 15, GOLD if missing else TEAL)
		y += 32
		for id in group.ships:
			var row: Dictionary = view.ships[id]
			_order.append(id)
			var button := _button(_rows, id, Rect2(34, y, 663, 43), "", _select.bind(id), id == selected)
			_label(button, 16, 8, row.name, 17, TEXT)
			_label(button, 148, 10, row.model, 15, DIM)
			if id == group.flagship_id:
				_label(button, 316, 10, "FLAGSHIP", 14, GOLD)
			elif row.condition.get("hull", 1) == 0:
				_label(button, 316, 10, "DISABLED", 14, GOLD)
			_label(button, 460, 10, "%d / %d crew" % [row.personnel.count, row.crew], 15, TEXT)
			y += 48
		y += 14
	var height := mini(217, 632 - y)
	var top := 632 - height
	var row: Dictionary = view.ships[selected]
	_rect(_rows, Rect2(34, top, 663, height), PANEL)
	var scale_factor := height / 217.0
	var art := _portrait(_rows, row, Rect2(34, top, 300, 217))
	art.scale = Vector2.ONE * scale_factor
	art.position.x += 150 * (1.0 - scale_factor)
	var mid := top + int(height * 0.5)
	_label(_rows, 352, mid - 45, "HAVEN   /   CREW RESERVE", 14, TEAL)
	_label(_rows, 352, mid - 20, "%d available" % view.reserve.count, 24, TEXT)
	_label(_rows, 352, mid + 17, "Mean experience   %s XP" % _average(view.reserve), 16, DIM)
	_crew_panel(row)


func _crew_panel(row: Dictionary) -> void:
	var fleet: Dictionary = view.fleets[row.fleet_id]
	var crew: Dictionary = row.personnel
	var flagship: bool = fleet.flagship_id == selected
	var unavailable: bool = fleet.reserved or row.condition.get("hull", 1) == 0
	_rect(_detail, Rect2(721, 106, 525, 526), PANEL)
	_label(_detail, 744, 121, row.name + "   /   " + row.model, 24, TEXT)
	_label(_detail, 744, 162, "%d / %d crew      %s XP      %d%% morale" % [
			crew.count, crew.capacity, _average(crew), crew.morale], 16, DIM)
	_rect(_detail, Rect2(744, 195, 478, 5), LINE)
	_rect(_detail, Rect2(744, 195, 478.0 * crew.count / crew.capacity, 5), TEAL)
	var amount := mini(crew.capacity - crew.count, view.reserve.count)
	var recruit := "Recruit %d" % amount if amount else ("Full crew" if crew.count == crew.capacity else "Reserve empty")
	var prompt := "Transfer %d crew from Haven reserve to %s?" % [amount, row.name]
	_button(_detail, "Recruit", Rect2(744, 219, 228, 41), recruit,
			_staff_prompt.bind(P.RECRUIT, selected, "", prompt), amount > 0).disabled = unavailable or amount == 0
	prompt = "Designate %s as flagship of %s?" % [row.name, NAMES[row.fleet_id]]
	if fleet.flagship_id != "":
		prompt += "\nThis replaces " + fleet.flagship_id.capitalize() + "."
	_button(_detail, "Flagship", Rect2(984, 219, 238, 41), "Current flagship" if flagship else "Make flagship",
			_staff_prompt.bind(P.DESIGNATE, selected, "", prompt)).disabled = unavailable or flagship
	_label(_detail, 744, 283, "Officers", 20, TEXT)
	_label(_detail, 860, 289, "Release an officer before changing posts.", 14, DIM)
	var y := 325
	for id in view.officers:
		var officer: Dictionary = view.officers[id]
		var target: String = officer.target_id
		_rect(_detail, Rect2(744, y, 478, 1), LINE)
		_label(_detail, 744, y + 9, officer.name, 17, TEXT)
		_label(_detail, 744, y + 35, "Skill %d   •   %s   •   %d%% loyal" % [
				officer.skill, officer.trait, officer.loyalty], 14, DIM)
		if target == "":
			_label(_detail, 744, y + 60, "Available", 14, TEAL)
			var captain := _button(_detail, "Captain_" + id, Rect2(1002, y + 26, 97, 39), "Captain",
					_staff_prompt.bind(P.ASSIGN, selected, id, "Appoint %s as captain of %s?" % [officer.name, row.name]))
			captain.disabled = unavailable or crew.captain_id != ""
			captain.tooltip_text = "Captain post filled" if crew.captain_id else "Captain of " + row.name
			var assign := "Give %s command of %s?" % [officer.name, NAMES[row.fleet_id]]
			var commander := _button(_detail, "Commander_" + id, Rect2(1107, y + 26, 115, 39), "Commander",
					_staff_prompt.bind(P.ASSIGN, row.fleet_id, id, assign))
			commander.disabled = fleet.reserved or fleet.commander_id != ""
			commander.tooltip_text = "Command post filled" if fleet.commander_id else "Command " + NAMES[row.fleet_id]
		else:
			var post := "Commander" if view.fleets.has(target) else "Captain"
			var posting := post + "   /   " + target.capitalize()
			_label(_detail, 744, y + 60, posting, 14, GOLD)
			var home: String = target if view.fleets.has(target) else view.ships[target].fleet_id
			_button(_detail, "Release_" + id, Rect2(1107, y + 26, 115, 39), "Release",
					_staff_prompt.bind(P.RELEASE, target, id, "Release %s from post?\n%s" % [
							officer.name, posting])).disabled = view.fleets[home].reserved
		y += 99


func _staff_prompt(kind: String, target: String, officer: String, prompt: String) -> void:
	var payload := {"target_id": target}
	if officer != "":
		payload.officer_id = officer
	_pending = {"action": "staff", "revision": view.revision, "order": {"type": kind, "payload": payload}}
	_dialog.title = "Crew & officers"
	_dialog.dialog_text = prompt
	_dialog.ok_button_text = "Confirm"
	_dialog.reset_size()
	_dialog.popup_centered()


func _portrait(parent: Control, row: Dictionary, area: Rect2) -> Control:
	var portrait := Portrait.new()
	portrait.model = "scout" if row.hull_id == "base:frigate_scout" else row["class"]
	portrait.position = area.position
	portrait.size = area.size
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(portrait)
	return portrait


func _inspect(row: Dictionary) -> void:
	_rect(_detail, Rect2(721, 106, 525, 526), PANEL)
	var stars := _rect(_detail, Rect2(721, 106, 525, 210), NAVY)
	var shader := ShaderMaterial.new()
	shader.shader = SKY
	stars.material = shader
	_portrait(_detail, row, Rect2(stars.position, stars.size))
	_label(_detail, 741, 120, row["class"].to_upper(), 14, BLUE)
	_label(_detail, 743, 326, row.name + "   /   " + row.model, 25, TEXT)
	_label(_detail, 744, 366, row.role.capitalize() + "    •    Crew required  %d    •    Cargo  %d" % [row.crew, row.cargo], 15, DIM)
	_rect(_detail, Rect2(744, 405, 477, 1), LINE)
	var owner := {"government": "Government", "exchange": "Exchange", "player": "Personal"}
	for i in 3:
		var x := 744 + 161 * i
		_label(_detail, x, 421, ["OWNER", "CONTROL", "PRICE"][i], 13, DIM)
		var values := [owner[row.owner_id], "You" if row.controller_id == "player" else "Exchange", _credits(row.price_cr)]
		_label(_detail, x, 446, values[i], 16, GOLD if i == 2 else TEXT)
	var wear := "Hull  %d / %d HP" % [row.hull_hp, row.hull_limit]
	if row.hull_limit < row.base_hp:
		wear += "    •    Structural fault    •    Base %d HP" % row.base_hp
	_label(_detail, 744, 478, wear, 14, GOLD if row.hull_hp < row.base_hp else DIM)
	var reasons := []
	var n := 0
	for dest in ["aurora", "meridian", "stock"]:
		if not row.actions.has(dest):
			continue
		var action: Dictionary = row.actions[dest]
		var title := "Sell to yard"
		if action.type != Yard.SELL:
			title = ("Buy for " if action.type == Yard.BUY else "Move to ") + NAMES[dest]
		var button := _button(_detail, "To_" + dest, Rect2(743 + n * 246, 514, 232, 47),
				title, _prompt.bind(dest), n == 0)
		n += 1
		if action.error_code != "":
			var reason: String = REASONS.get(action.error_code, action.error_code.capitalize())
			button.disabled = true
			button.tooltip_text = reason
			if reason not in reasons:
				reasons.append(reason)
	var hint := "Transfers between fleets are free."
	if row.fleet_id == "stock":
		hint = "Choose the fleet that will receive this ship."
	_label(_detail, 744, 582, hint if reasons.is_empty() else "  ".join(reasons),
			14, DIM if reasons.is_empty() else GOLD)


func _prompt(action: String) -> void:
	_pending = {"action": action, "revision": view.revision}
	_dialog.ok_button_text = "Confirm"
	match action:
		"save":
			_dialog.title = "Save the yard?"
			_dialog.dialog_text = "Replace the shipyard practice save. Your voyage stays separate."
		"load":
			_dialog.title = "Load the yard?"
			_dialog.dialog_text = "Replace this exercise with the saved yard. Unsaved changes will be lost."
		"leave":
			_dialog.title = "Return to the main menu?"
			_dialog.dialog_text = "Unsaved shipyard changes will be lost."
		_:
			var row: Dictionary = view.ships[selected]
			var option: Dictionary = row.actions[action]
			_pending.order = option
			var verb: String = {Yard.BUY: "Buy", Yard.SELL: "Sell", Yard.TRANSFER: "Move"}[option.type]
			var delta: int = 0 if option.type == Yard.TRANSFER else row.price_cr * (1 if option.type == Yard.SELL else -1)
			_dialog.title = "%s %s?" % [verb, row.name]
			_dialog.dialog_text = "%s   •   %s → %s\nBalance    %s → %s" % [row.model,
					NAMES[row.fleet_id], NAMES[action], _credits(view.credits_cr), _credits(view.credits_cr + delta)]
			if view.fleets[row.fleet_id].get("flagship_id") == selected:
				_dialog.dialog_text += "\n%s will lose its flagship and command bonus." % NAMES[row.fleet_id]
			if option.type == Yard.SELL:
				_dialog.dialog_text += "\nCrew return to reserve. Any captain is released."
	_dialog.reset_size()
	_dialog.popup_centered()


func _confirm() -> void:
	var pending := _pending
	_pending = {}
	if pending.is_empty():
		return
	var result: Dictionary
	var message := ""
	match pending.action:
		"leave":
			get_tree().change_scene_to_file(MENU)
			return
		"duel":
			result = session.fight_at_haven(pending.ship, pending.revision)
			if result.error_code == "":
				_report = Report.new()
				_report.name = "DuelReport"
				add_child(_report)
				_report.present(session.take_report(), false, true)
				_report.closed.connect(_close_report)
				_refresh("Duel recorded. Visit Repairs to inspect damage and Crew & officers to replace losses.")
				return
		"save":
			result = session.save_slot(slot)
			message = "Shipyard saved."
		"load":
			result = session.load_slot(slot, Scenario.ID)
			message = "Shipyard restored."
			if result.get("source") == "backup":
				message = "Backup restored • Recent progress may be missing • " + result.primary_error.capitalize()
		_:
			var order: Dictionary = pending.order
			result = session.yard_order(order.type, order.payload, pending.revision)
			if pending.action == "refit":
				message = "Weapon exchange complete. Recruit crew and designate a flagship to enter a duel."
			elif pending.action == "salvage":
				message = "Parts unloaded at Haven. Wreck depleted."
				if order.type == Yard.Salvage.RECOVER and result.error_code == "":
					selected = result.events[0].payload.ship_id
					message = "%s recovered. Open Repairs to inspect its hull." % selected.capitalize()
			elif pending.action == "service":
				selected = order.payload.ship_id
				message = "Work booked. Use Wait and collect to advance yard time."
				if order.type == Yard.Repairs.FINISH:
					message = "Work completed on %s. Bay released." % selected.capitalize()
			elif pending.action == "plan":
				message = "Fleet plan updated."
			elif pending.action == "staff":
				message = STAFF_HINT
			else:
				message = "%s moved to %s." % [selected.capitalize(), NAMES[pending.action]]
				if result.error_code == "" and view.fleets[view.ships[selected].fleet_id].get("flagship_id") == selected:
					message += "  Choose a replacement flagship in Crew & officers."
	if result.error_code != "":
		message = "No shipyard save found." if result.error_code == "not_found" else result.error_code.capitalize()
	_refresh(message)


func _input(event: InputEvent) -> void:
	if _report != null or _dialog.visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE: _prompt("leave")
		KEY_C: _mode(_tab != Tab.CREW)
		KEY_G: _show_fleet(_fleet)
		KEY_R: _show_service()
		KEY_F: _refit(selected)
		KEY_S: _show_salvage(_wreck, _fleet)
		KEY_UP, KEY_DOWN:
			if _order.is_empty():
				return
			var offset := 1 if event.keycode == KEY_DOWN else -1
			if _tab == Tab.SALVAGE:
				_show_salvage(_order[posmod(_order.find(_wreck) + offset, _order.size())], _fleet)
			else:
				_select(_order[posmod(_order.find(selected) + offset, _order.size())])
		_: return
	get_viewport().set_input_as_handled()


func _show_fleet(fleet: String) -> void:
	_tab = Tab.COMMAND
	_fleet = fleet
	_refresh("Select ships, then assign a group. Edit a group to change its name or doctrine.")


func _preview(kind: String, payload: Dictionary, description: String) -> void:
	var result := session.preview_fleet(kind, payload)
	if result.error_code != "":
		_notice.text = result.error_code.capitalize()
		return
	var report: Dictionary = result.report
	_pending = {"action": "plan", "order": {"type": kind, "payload": payload}, "revision": view.revision}
	if kind == Yard.Fleet.APPLY:
		for id in report.groups:
			var group: Dictionary = report.groups[id]
			var names := PackedStringArray()
			for ship in report.assignments:
				if report.assignments[ship] == id:
					names.append(view.ships[ship].name)
			names.sort()
			var members := ", ".join(names) if names.size() <= 4 else "%d ships" % names.size()
			description += "\n%s   /   %s     •     %s" % [group.name, group.stance.capitalize(),
					"Empty" if names.is_empty() else members]
	_dialog.title = "Review " + NAMES[_fleet] + " command"
	_dialog.dialog_text = description + "\nCommand load   %d / %d     •     Planning every %d ticks     •     0 CR" % [
			report.load, report.capacity, report.period]
	if report.delay:
		_dialog.dialog_text += "\nOverload slows routine planning from %d to %d ticks." % [Yard.Fleet.BASE_PERIOD, report.period]
	_dialog.ok_button_text = "Confirm"
	_dialog.reset_size()
	_dialog.popup_centered()


func _show_service() -> void:
	_tab = Tab.REPAIRS
	_refresh("Select a ship. Routine repairs stop at the hull limit. Specialist work removes faults.")


func _review_job(kind: String, payload: Dictionary, description: String) -> void:
	_pending = {"action": "service", "order": {"type": kind, "payload": payload}, "revision": view.revision}
	_dialog.title = "Haven service bay"
	_dialog.dialog_text = description
	_dialog.ok_button_text = "Collect" if kind == Yard.Repairs.FINISH else "Book work"
	_dialog.reset_size()
	_dialog.popup_centered()


func _show_salvage(key: String, fleet: String) -> void:
	_tab = Tab.SALVAGE
	_wreck = key
	_fleet = fleet
	_refresh("Choose a fleet, then tow the hull or dismantle it for parts. Each wreck can be claimed once.")


func _review_salvage(kind: String, payload: Dictionary, description: String) -> void:
	_pending = {"action": "salvage", "order": {"type": kind, "payload": payload}, "revision": view.revision}
	_dialog.title = "Confirm recovery"
	_dialog.dialog_text = description
	_dialog.ok_button_text = "Tow hull" if kind == Yard.Salvage.RECOVER else "Dismantle"
	_dialog.reset_size()
	_dialog.popup_centered()


func _refit(id: String, hardpoint: String = "", weapon: String = "") -> void:
	_tab = Tab.REFIT
	selected = id
	_hardpoint = hardpoint
	_weapon = weapon
	_refresh("Select a hardpoint and a weapon. A duel uses the installed fit and can damage both ships.")


func _install(payload: Dictionary, description: String) -> void:
	_pending = {"action": "refit", "revision": view.revision, "order": {"type": Yard.Refits.INSTALL, "payload": payload}}
	_dialog.title = "Exchange weapon"
	_dialog.dialog_text = description
	_dialog.ok_button_text = "Install"
	_dialog.reset_size()
	_dialog.popup_centered()


func _duel(id: String, rival: String) -> void:
	_pending = {"action": "duel", "revision": view.revision, "ship": id}
	_dialog.title = "Delegate a live duel?"
	_dialog.dialog_text = "%s vs %s at 200 m. Both sides attempt retreat at 40%% hull.\n" % [id.capitalize(), rival.capitalize()]
	_dialog.dialog_text += "The duel uses installed weapons. Damage, crew losses and spent ammo persist.\nShips can be disabled.\nOther ships remain in reserve. Your voyage is unchanged."
	_dialog.ok_button_text = "Fight"
	_dialog.reset_size()
	_dialog.popup_centered()


func _close_report() -> void:
	_report.queue_free()
	_report = null
