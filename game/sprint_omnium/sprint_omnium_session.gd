extends "res://sprint_tournament/sprint_session.gd"
## Eén doorlopende Strava-activiteit per sessie (koers + rollen), met een eigen tussenbestand en titel.

func _init() -> void:
	path = "user://sprint_omnium/session.json"

func begin(tournament: Dictionary, game: Node) -> void:
	var fresh := metadata.is_empty()
	super.begin(tournament, game)
	if not fresh: return
	metadata.erase("sprint_tournament_id")
	metadata["sprint_omnium_id"] = tournament.id
	metadata["title"] = String(TranslationServer.translate("SPRINT_OMNIUM"))
