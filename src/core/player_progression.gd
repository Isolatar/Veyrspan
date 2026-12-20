extends RefCounted
## Voyage-local player progression. Evidence belongs to sensors and battle history.
## Only point purchases need their own persistent journal.

const Registry := preload("res://src/content/content_registry.gd")
const FILE := "res://content/base/progression.json"
const MANIFEST := "base:progression@1"
const LEARN := "learn_skill"

var _background := {}
var _rules := {}
var _skills := {}
var _learned := {}
var _choices := []
var _awards := {}
var _xp := 0
var _level := 1
var _next := 0
var _remaining := 0
var _points := 0


## The starter stores the local portion of the base background ID.
func configure(player: Dictionary, hulls: Registry, catalogue: Registry) -> bool:
	if not _rules.is_empty() or not player.get("background") is String:
		return false
	var background := catalogue.definition("base:" + player.background)
	var rules := catalogue.definition("base:progression")
	if (background.get("kind") != "background" or not background.playable
			or background.hull_id != player.get("hull_id") or rules.get("kind") != "progression_rules"):
		return false
	var branches := {}
	var skills := {}
	for id in catalogue.ids():
		var row := catalogue.definition(id)
		if row.kind == "background" and hulls.definition(row.hull_id).get("kind") != "hull":
			return false
		if row.kind == "skill":
			if row.requires == "":
				branches[row.branch] = true
			skills[id] = row
	if not branches.has_all(Registry.Validation.BRANCHES):
		return false
	_skills = skills
	_background = background
	_rules = rules
	_next = rules.level_step_xp
	if background.starting_skill != "":
		_learned[background.starting_skill] = true
	return true


## Outcome IDs are scoped by source. Never accept XP amounts from a command.
func _award(kind: String, id: String) -> void:
	var key := kind + ":" + id
	if _awards.has(key):
		return
	var amount: int = _rules.awards[kind]
	_awards[key] = amount
	_xp += amount
	_remaining += amount
	while _remaining >= _next:
		_remaining -= _next
		_level += 1
		_points += _rules.points_per_level
		_next = _level * _rules.level_step_xp


func observe(log: Dictionary) -> void:
	for id in log.get("discovered", []):
		_award("frontier", id)
	if log.get("seen_min", -1) >= 0:
		_award("signal", log.signal_system)


## A commander earns one award per committed result, regardless of fleet size.
func battle(actor: String, result: Dictionary) -> void:
	for ship in result.ships.values():
		if ship.controller_id == actor and ship.status != "reserve":
			_award("battle", result.result_id)
			return


func _blocked(id: String) -> String:
	if not _skills.has(id):
		return "unknown_skill"
	if _learned.has(id):
		return "already_learned"
	var rule: Dictionary = _skills[id]
	if rule.requires != "" and not _learned.has(rule.requires):
		return "missing_prerequisite"
	if rule.cost > _points:
		return "insufficient_points"
	return ""


func learn(command_id: String, payload: Dictionary) -> String:
	if payload.size() != 1 or not payload.get("skill_id") is String:
		return "invalid_payload"
	var id: String = payload.skill_id
	var error := _blocked(id)
	if error != "":
		return error
	_points -= _skills[id].cost
	_learned[id] = true
	_choices.append({"command_id": command_id, "skill_id": id})
	return ""


func choices() -> Array:
	return _choices.duplicate(true)


func view(revision: int) -> Dictionary:
	var skills := {}
	var bonuses := {}
	for branch in Registry.Validation.BRANCHES:
		bonuses[branch] = 0
	for id in _skills:
		var rule: Dictionary = _skills[id]
		var learned := _learned.has(id)
		if learned:
			bonuses[rule.branch] = mini(_rules.branch_cap_bps, bonuses[rule.branch] + rule.bonus_bps)
		skills[id] = {"name": rule.display_name, "branch": rule.branch, "requires": rule.requires,
				"cost": rule.cost, "learned": learned, "bonus_bps": rule.bonus_bps, "error_code": _blocked(id)}
	return {"revision": revision, "background_id": _background.id, "background": _background.display_name,
			"level": _level, "total_xp": _xp, "level_xp": _remaining, "required_xp": _next,
			"points": _points, "award_count": _awards.size(), "skills": skills, "branch_bps": bonuses}
