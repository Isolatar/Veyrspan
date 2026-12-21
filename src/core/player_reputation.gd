extends RefCounted
## Private standing derived from validated outcomes. Each scenario owns a
## separate instance. Scores are projections, never command or save inputs.

const LIMIT := 100
const ALLY := {"relations": 1, "military_reliability": 2}
const OPPONENT := {"relations": -3, "notoriety": 1}
const NEUTRAL := {"relations": 0, "military_reliability": 0, "trade_trust": 0,
		"notoriety": 0, "prestige": 0}
const FIRST_POST := 1
const SAFE_RETURN := 1
const LOSS := -2

var _factions := {}
var _people := {}
var _traded_ships := {}
var _deliveries := {}


func _change(id: String, changes: Dictionary) -> void:
	if not _factions.has(id):
		_factions[id] = NEUTRAL.duplicate()
	var row: Dictionary = _factions[id]
	for field in changes:
		row[field] = clampi(row[field] + changes[field], -LIMIT, LIMIT)


## The world commits each battle once. Group by operational controller,
## independent of ship count, title, reserves and territorial ownership.
func battle(player: String, result: Dictionary, organisations: Dictionary) -> void:
	var sides := {}
	for ship in result.ships.values():
		if ship.status != "reserve":
			sides[ship.controller_id] = ship.side
	if not sides.has(player):
		return
	for id in sides:
		if id == player or not organisations.has(id):
			continue
		_change(id, ALLY if sides[id] == sides[player] else OPPONENT)
		if result.winner == sides[player]:
			_change(id, {"prestige": 1})


## A seizure affects the previous title holder even when a different
## organisation operated the ship in battle.
func seizure(owner: String, disputed: bool) -> void:
	_change(owner, seizure_cost(disputed))


static func seizure_cost(disputed: bool) -> Dictionary:
	return {"relations": -8, "notoriety": 3} if disputed else {"relations": -2, "notoriety": 1}


## The first paid change of title establishes a reference for this hull.
func ship_trade(dealer: String, ship: String) -> void:
	if not _traded_ships.has(ship):
		_traded_ships[ship] = true
		_change(dealer, {"trade_trust": 1})


## A sale must improve an opening shortage. Splitting a delivery or
## buying the goods back does not create additional references.
func delivery(operator_id: String, sale: Dictionary, opening: Dictionary) -> void:
	if opening.on_hand - opening.reserved >= opening.target or sale.on_hand_after <= opening.on_hand:
		return
	if not _deliveries.has(sale.market_id):
		_deliveries[sale.market_id] = {}
	var delivered: Dictionary = _deliveries[sale.market_id]
	if not delivered.has(sale.commodity_id):
		delivered[sale.commodity_id] = true
		_change(operator_id, {"trade_trust": 1})


func appoint(officer: String) -> void:
	if not _people.has(officer):
		_people[officer] = FIRST_POST


## Capture posts before a disabled ship releases its captain. Fleet
## commanders receive one result, even when several ships were deployed.
func service(player: String, result: Dictionary, officers: Dictionary) -> void:
	var losses := {}
	for id in result.ships:
		var ship: Dictionary = result.ships[id]
		if ship.controller_id != player or ship.status == "reserve":
			continue
		losses[id] = ship.hull == 0
		losses[ship.fleet_id] = losses.get(ship.fleet_id, false) or losses[id]
	for officer in officers:
		var post: String = officers[officer].target_id
		if losses.has(post):
			var amount := LOSS if losses[post] else SAFE_RETURN
			_people[officer] = clampi(_people[officer] + amount, -LIMIT, LIMIT)


## Missing keys mean neutral. Never enumerate undiscovered parties.
func view(revision: int) -> Dictionary:
	var factions := _factions.duplicate(true)
	var people := _people.duplicate()
	factions.sort()
	people.sort()
	for row in factions.values():
		row.make_read_only()
	factions.make_read_only()
	people.make_read_only()
	var result := {"revision": revision, "factions": factions, "personal_trust": people}
	result.make_read_only()
	return result


func watch_completed(employer: String) -> void:
	_change(employer, {"military_reliability": 1})


func departure(employer: String, defected: bool) -> void:
	_change(employer, {"relations": -40, "military_reliability": -10, "notoriety": 5}
			if defected else {"relations": -2})
