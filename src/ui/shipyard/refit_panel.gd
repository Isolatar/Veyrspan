extends "res://src/ui/shipyard/yard_widgets.gd"
## Hardpoint and weapon choices are drafts. Only confirmation changes stock.

signal browse(id: String, slot: String, weapon: String)
signal install(payload: Dictionary, text: String)
signal duel(id: String, rival: String)

const Portrait := preload("res://src/ui/shipyard/hull_portrait.gd")
const Duel := preload("res://src/app/haven_duel.gd")
const REASONS := {"crew_required": "Recruit a full crew in Crew & officers.",
		"flagship_required": "Make this ship flagship in Crew & officers.",
		"not_owner": "Government ship. Select a personal ship.", "ship_disabled": "Recover this ship first.",
		"weapon_required": "Fit a loaded anti-ship weapon.", "in_service": "Collect the ship in Repairs first.",
		"no_opponent": "No armed Exchange challenger available.", "out_of_stock": "No copies in stock.",
		"insufficient_funds": "Insufficient credits.", "participant_reserved": "Fleet already committed."}


func build(view: Dictionary, ids: Array, id: String, slot: String, weapon: String, preview: Callable) -> void:
	var row: Dictionary = view.ships[id]
	var index := ids.find(id)
	var slots: Array = row.refit.slots.keys()
	if slot not in slots:
		slot = slots.front()
	var stock: Dictionary = view.armoury
	var options: Array = stock.weapons.keys().filter(func(key: String) -> bool:
		return stock.weapons[key].size == row.refit.slots[slot])
	if weapon not in options:
		weapon = row.installed[slot]
	_button(self, "Previous", Rect2(34, 157, 46, 39), "‹",
			browse.emit.bind(ids[posmod(index - 1, ids.size())], "", ""))
	_button(self, "Next", Rect2(651, 157, 46, 39), "›",
			browse.emit.bind(ids[(index + 1) % ids.size()], "", ""))
	_label(self, 99, 162, "%s   /   %s" % [row.name, row.model], 20, TEXT)
	var fleet: Dictionary = view.fleets[row.fleet_id]
	var role: String = "  •  Flagship" if fleet.flagship_id == id else ""
	_label(self, 404, 165, row.fleet_id.capitalize() + role, 16, TEAL)
	_rect(self, Rect2(34, 211, 663, 162), PANEL)
	var portrait := Portrait.new()
	portrait.model = "scout" if row.hull_id == "base:frigate_scout" else row["class"]
	portrait.position = Vector2(50, 211)
	portrait.size = Vector2(302, 217)
	portrait.scale = Vector2.ONE * 0.74
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(portrait)
	_label(self, 310, 230, "Hull    %d / %d HP" % [row.hull_hp, row.hull_limit], 20, TEXT)
	_label(self, 310, 268, "Crew    %d / %d      •      Ship XP    %d" % [
			row.personnel.count, row.crew, row.condition.get("xp", 0)], 16, DIM)
	_label(self, 310, 302, "Shield    %s" % ("Directional" if row.installed.has("shield") else "None"), 16, DIM)
	_label(self, 310, 334, "Weapon exchanges    %d" % row.refit.history.size(), 15, BLUE)
	_label(self, 35, 391, "HARDPOINTS", 14, TEAL)
	for i in slots.size():
		var key: String = slots[i]
		_button(self, key, Rect2(34 + i * 95, 420, 89, 39), key.to_upper(),
				browse.emit.bind(id, key, ""), key == slot)
	var current: Dictionary = stock.weapons[row.installed[slot]]
	var ammo := "   •   %d rounds left" % row.ammo[slot] if row.ammo.has(slot) else ""
	_label(self, 35, 476, "Installed    %s   •   %d m%s" % [current.display_name, current.range_m, ammo], 16, TEXT)
	_rect(self, Rect2(34, 519, 663, 112), PANEL)
	var plan := Duel.preview(view, id)
	var ready: bool = plan.error_code == ""
	var rival: String = plan.get("rival", "")
	_label(self, 53, 538, "Delegated duel" + ("   /   vs " + rival.capitalize() if ready else ""), 19, TEXT)
	var reason: String = REASONS.get(plan.error_code, plan.error_code.capitalize())
	_label(self, 53, 580, "Damage and crew losses persist." if ready else reason, 15, GOLD)
	_button(self, "Duel", Rect2(484, 552, 193, 45), "Review duel", duel.emit.bind(id, rival), ready).disabled = not ready
	_weapons(row, id, slot, weapon, options, stock, preview)


func _weapons(row: Dictionary, id: String, slot: String, key: String, options: Array,
		stock: Dictionary, preview: Callable) -> void:
	_rect(self, Rect2(721, 105, 525, 526), PANEL)
	_label(self, 744, 122, "Weapon exchange   /   " + slot.to_upper(), 22, TEXT)
	_label(self, 745, 168, "COMPATIBLE WEAPONS", 13, DIM)
	_label(self, 986, 168, "DAMAGE", 13, DIM)
	_label(self, 1079, 168, "RANGE", 13, DIM)
	_label(self, 1165, 168, "STOCK", 13, DIM)
	for i in options.size():
		var option: String = options[i]
		var weapon: Dictionary = stock.weapons[option]
		var button := _button(self, option.get_slice(":", 1), Rect2(744, 195 + i * 42, 478, 37),
				"", browse.emit.bind(id, slot, option), key == option)
		_label(button, 12, 7, weapon.display_name, 16, TEAL if key == option else TEXT)
		_label(button, 245, 8, str(weapon.damage), 15, DIM)
		_label(button, 335, 8, "%d m" % weapon.range_m, 15, DIM)
		_label(button, 438, 8, str(stock.stock[option]), 15, GOLD)
	var payload := {"station_id": "haven", "ship_id": id, "slot_id": slot, "definition_id": key}
	var quote: Dictionary = preview.call(payload)
	var same: bool = key == row.installed[slot]
	var valid: bool = quote.error_code == ""
	var next: Dictionary = quote if quote.has("fit") else row.refit
	_label(self, 744, 416, "Fitting    %d → %d / %d" % [row.refit.fit, next.fit, next.fit_budget], 16, TEXT)
	_label(self, 985, 416, "Power    %d → %d / %d" % [row.refit.power, next.power, next.power_budget], 16, TEXT)
	var hint := "Installed. Choose a replacement."
	if not same:
		hint = "%d CR   •   Old weapon returns to stock." % stock.fee_cr if valid else (
				REASONS.get(quote.error_code, quote.get("message", quote.error_code.capitalize())))
	_label(self, 744, 458, hint, 15, TEAL if valid else GOLD)
	var choice: Dictionary = stock.weapons[key]
	var role: String = "Defence only" if choice.family == "point_defence" else choice.family.capitalize()
	_label(self, 744, 497, "%s   •   %.2f s cycle   •   Shield unchanged" % [role, choice.cycle_ms / 1000.0], 15, DIM)
	var text := "Exchange %s for %s on %s (%s)?\n" % [stock.weapons[row.installed[slot]].display_name,
			choice.display_name, row.name, slot.to_upper()]
	text += "%d CR. The removed weapon returns to Haven.\nAmmunition and hull condition stay unchanged." % stock.fee_cr
	_button(self, "Install", Rect2(744, 558, 478, 48), "Review exchange", install.emit.bind(payload, text), valid).disabled = not valid
