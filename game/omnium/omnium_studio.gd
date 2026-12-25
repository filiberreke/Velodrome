extends RefCounted
## EuroMax-studio rond de onderdelen van het omnium: vooraf een inleiding, achteraf uitslag, stand en hoogtepunten.
const Film := preload("res://euromax/euromax_film.gd")
const Lines := preload("res://omnium/omnium_lines.gd")
const Player := preload("res://omnium/omnium_highlight_player.gd")
## In het verloop enkel de laatste beslissende momenten; een temporace telt er tientallen. Het tv-icoon toont ze allemaal.
const AUTOMATIC_CLIPS := 4

var film: Film

func running() -> bool:
	return is_instance_valid(film) and film.running

func skip() -> void:
	if running(): film.skip()

func abort() -> void:
	if running(): film.abort()

func _film(game: Node3D) -> Film:
	if not is_instance_valid(film):
		film = Film.new()
		game.add_child(film)
	return film

func before(game: Node3D, discipline: String, on_done: Callable) -> bool:
	var lines: Array[String] = [Lines.before(discipline)]
	return Film.possible(game) and _film(game).play(game, lines, on_done)

## Na een bewaard onderdeel. `leave` sluit de wedstrijd af en toont het omnium; bij false moet de oproeper dat zelf doen.
func after(game: Node3D, tournament: Dictionary, discipline: String, leave: Callable) -> bool:
	if not Film.possible(game) or tournament.is_empty() or tournament.get("results", []).is_empty(): return false
	var key := "%s_%s" % [tournament.id, discipline]
	var clips := Player.available(key)
	var last := discipline == "points"
	var archive: Dictionary = tournament if last else {}
	if last and not clips: return _film(game).play(game, Lines.final(tournament), leave, leave)
	var replay := func() -> void:
		var back := func() -> void:
			var menu = game.setup_panel
			var show := func() -> void:
				if last: menu.show_omnium_archive(archive)
				else: menu.show_omnium_details()
			if not last or game.highlight_player.interrupted: show.call()
			elif not _film(game).play(game, Lines.final(tournament), show, show, true): show.call()
		if not game.highlight_player.start(game, key, archive, back, AUTOMATIC_CLIPS): leave.call()
	var lines: Array[String] = Lines.after(tournament, clips)
	if last: lines = [Lines.say("HIGHLIGHTS")]
	return _film(game).play(game, lines, replay if clips else leave, leave)
