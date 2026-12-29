extends RefCounted
## EuroMax-studio rond de onderdelen van het omnium: vooraf een inleiding, achteraf de stand-up van de reporter met
## uitslag en stand, en dan de studio met de hoogtepunten. De studio is hier van de rechter presentator.
const Film := preload("res://euromax/euromax_film.gd")
const PresenterSet := preload("res://euromax/presenters/presenter_set.gd")
const Lines := preload("res://omnium/omnium_lines.gd")
const Player := preload("res://omnium/omnium_highlight_player.gd")
const Banter := preload("res://euromax/euromax_banter.gd")
## In het verloop enkel de laatste beslissende momenten; een temporace telt er tientallen. Het tv-icoon toont ze allemaal.
const AUTOMATIC_CLIPS := 4
const STUDIO := 1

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
	var lines := Lines.before(discipline)
	return Film.possible(game) and _film(game).play(game, lines, on_done, Callable(), false, _studio(lines))

## Na een bewaard onderdeel. `leave` sluit de wedstrijd af en toont het omnium; bij false moet de oproeper dat zelf doen.
func after(game: Node3D, tournament: Dictionary, discipline: String, leave: Callable) -> bool:
	if not Film.possible(game) or tournament.is_empty() or tournament.get("results", []).is_empty(): return false
	var key := "%s_%s" % [tournament.id, discipline]
	var clips := Player.available(key)
	var last := discipline == "points"
	var archive: Dictionary = tournament if last else {}
	var closing := Lines.final(tournament)
	if last and not clips: return _film(game).play(game, closing, leave, leave, false, _closing(closing))
	var replay := func() -> void:
		var back := func() -> void:
			var menu = game.setup_panel
			var show := func() -> void:
				if last: menu.show_omnium_archive(archive)
				else: menu.show_omnium_details()
			if not last or game.highlight_player.interrupted: show.call()
			elif not _film(game).play(game, closing, show, show, true, _closing(closing)): show.call()
		if not game.highlight_player.start(game, key, archive, back, AUTOMATIC_CLIPS): leave.call()
	var lines: Array[String] = Lines.after(tournament, clips)
	# De uitslag is voor de reporter, de stand en de laatste zin (hoogtepunten of rust) voor de studio.
	var speakers: Array = []
	for line in lines: speakers.append(PresenterSet.REPORTER if line == Lines.result(tournament) else STUDIO)
	# De uitslag is soms een gesprekje: Emile geeft door aan de reporter, bedankt haar en gaat verder met de stand.
	var cuts: Array = []
	if not last and not speakers.is_empty() and speakers[0] == PresenterSet.REPORTER:
		var turns := Banter.exchange(lines[0], true)
		lines.remove_at(0)
		speakers.remove_at(0)
		for index in turns.size():
			lines.insert(index, turns[index][0])
			speakers.insert(index, turns[index][1])
			if index > 0: cuts.append(index)
	if last:
		lines = [Lines.say("HIGHLIGHTS")]
		speakers = [STUDIO]
	return _film(game).play(game, lines, replay if clips else leave, leave, false, speakers, cuts)

## Het eindklassement is voor de linker presentator, de groet daarna weer voor de rechter.
static func _closing(lines: Array[String]) -> Array:
	return lines.map(func(line: String) -> int: return STUDIO if line == Lines.say("GOODBYE") else 0)

static func _studio(lines: Array[String]) -> Array:
	return lines.map(func(_line: String) -> int: return STUDIO)
