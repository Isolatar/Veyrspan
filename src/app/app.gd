extends Node
## The only autoload. Scene changes replace the view while the session stays alive.

const Session := preload("res://src/app/campaign_session.gd")

var session := Session.new()
