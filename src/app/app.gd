extends Node
## The only autoload. Scene changes replace the view while the session stays alive.

const Session := preload("res://src/app/campaign_session.gd")

var session := Session.new()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--faction-report" in args:
		var example := preload("res://src/app/faction_example.gd")
		get_tree().quit(example.run("--json" in args))
	elif "--diplomacy-report" in args:
		var incident := preload("res://src/app/diplomacy_example.gd")
		get_tree().quit(incident.run("--json" in args))
	elif "--service-report" in args:
		var career := preload("res://src/app/service_example.gd")
		get_tree().quit(career.run("--json" in args))
	elif "--campaign-report" in args:
		var campaigns := preload("res://src/app/campaign_example.gd")
		get_tree().quit(campaigns.run(args))
