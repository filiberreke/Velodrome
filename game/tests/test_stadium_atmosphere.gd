extends SceneTree
## The hall during races: who is heard when, in which language, and how the public rises for sprints, gained laps,
## eliminations and the finish. Real races, ridden faster than real time. With `-- listen` a points race in Ghent is
## ridden in real time and the sound is saved as user://stadium.wav.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
	func _register_performance() -> void: pass
	func _capture_demo_fit_sample() -> void: pass
	func _record_ai_performances() -> void: pass
	func _archive_completed_ride() -> void: pass
const Lines := preload("res://stadium_speaker.gd")
const DT := 1.0 / 30.0
var failures := 0
var game: Node3D
var hall: Node
var curve: Array[Dictionary] = []

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("FAILED: " + message)
	print("FAILED: ", message)

func _initialize() -> void: call_deferred("run")

func settle() -> void: for i in 3: await process_frame

func step(power := 330.0) -> void:
	game.watts = power
	game._physics_process(DT)
	hall._process(DT)
	curve.append({"t": curve.size() * DT, "e": hall.excitement, "mood": hall.mood, "moments": hall.log_moments.size(), "state": game.start_state})

func ride(done: Callable, limit := 900.0, power := 330.0) -> bool:
	for i in ceili(limit / DT):
		if done.call(): return true
		step(power)
		if i % 90 == 0: await process_frame
	return false

func start(venue: String, tile: int, laps := 0, riders := 0) -> void:
	game._reset()
	hall._process(1.0)
	curve.clear()
	hall.said.clear()
	hall.log_moments.clear()
	var menu = game.setup_panel
	menu.select_venue(venue)
	menu.select_mode(tile)
	if riders > 0: menu.count_input.value = riders
	if laps > 0: menu.laps_input.value = laps
	menu.start_button.pressed.emit()
	await settle()
	if menu.visible and menu.startlist_page.visible: menu.startlist_page.start_button.pressed.emit()
	await settle()
	check(game.venue.id == venue and not menu.visible, "The race starts in %s" % venue)
	for i in 60: step(0.0)
	check(hall.mood == "waiting" and (hall.excitement > 0.05 or game.start_state == "COUNTDOWN") and hall.excitement < 0.3, "Before the start the hall is talking (%s, %.2f)" % [hall.mood, hall.excitement])
	game.broadcast_intro.finish()

## Highest excitement between two moments in the log, and the lowest just before.
func at(index: int) -> float:
	for point in curve: if point.moments > index: return point.t
	return -1.0
func peak(from: float, to: float) -> float: return curve.filter(func(p: Dictionary) -> bool: return p.t >= from and p.t <= to).map(func(p: Dictionary) -> float: return p.e).reduce(func(a: float, b: float) -> float: return maxf(a, b), 0.0)
func low(from: float, to: float) -> float: return curve.filter(func(p: Dictionary) -> bool: return p.t >= from and p.t <= to).map(func(p: Dictionary) -> float: return p.e).reduce(func(a: float, b: float) -> float: return minf(a, b), 1.0)
func moment(what: String) -> Array: return range(hall.log_moments.size()).filter(func(i: int) -> bool: return hall.log_moments[i] == what).map(at)

func _spoken(language: String, venue: String) -> void:
	check(hall.said.size() >= 4, "The speaker has something to say (%s)" % str(hall.said))
	for line in hall.said:
		var file: String = line.get_slice("/", 1)
		var key: String = file.rsplit("_", true, 1)[0]
		var found: Array = Lines.BOOK[language].get(key, []).filter(func(item: Dictionary) -> bool: return item.file == file)
		check(line.begins_with(language + "/") and found.size() == 1 and found[0].venue in ["", venue], "%s speaks %s: %s" % [venue, language, line])

func run() -> void:
	_files()
	root.size = Vector2i(1920, 1080)
	game = Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	await settle()
	hall = game.get_node("StadiumAtmosphere")
	hall.set_process(false)
	hall.volume = 0.8
	hall._process(DT)
	check(hall.mood == "off" and hall.excitement == 0.0, "The menu is quiet")
	if OS.get_cmdline_user_args().has("listen"):
		await _listen()
		return
	await _points()
	await _elimination()
	await _against_the_clock()
	await _keirin()
	await _tournament()
	hall.volume = 0.8
	game.free()
	print("STADIUM_ATMOSPHERE failures=", failures)
	quit(0 if failures == 0 else 1)

func _files() -> void:
	var missing: Array[String] = []
	for language in Lines.BOOK:
		for key in Lines.BOOK[language]:
			check(preload("res://stadium_atmosphere.gd").SPEECH.has(key), "The moment %s exists" % key)
			for line in Lines.BOOK[language][key]:
				if not ResourceLoader.exists("res://assets/stadium/speaker/%s/%s.ogg" % [language, line.file]): missing.append("%s/%s" % [language, line.file])
	if not missing.is_empty(): print("STILL SILENT: %d lines without a recording: %s" % [missing.size(), ", ".join(missing)])
	for hall_id in preload("res://stadium_atmosphere.gd").HALLS:
		var tunes: String = preload("res://stadium_atmosphere.gd").HALLS[hall_id].music
		for i in 2: check(ResourceLoader.exists("res://assets/stadium/music/%s_%d.ogg" % [tunes, i + 1]), "Music %s %d" % [tunes, i + 1])
	for file in ["murmur", "cheer", "roar", "burst_1", "burst_2", "burst_3", "out_1", "out_2", "applause", "clapping"]: check(ResourceLoader.exists("res://assets/stadium/%s.ogg" % file), "Sound " + file)

func _points() -> void:
	await start("gent", 3, 30, 16)
	check(await ride(func(): return game.start_state == "NEUTRAL", 20.0, 0.0), "Away")
	check(await ride(func(): return game.start_state == "RACING", 120.0), "After the neutral lap")
	check(hall.language == "nl" and hall.music.stream != null and hall.music.stream.resource_path.contains("/nl_"), "Ghent: Dutch, and its own music")
	check(hall.music.volume_db < -10.0 and hall.music.volume_db > -24.0, "The music stays in the background (%.0f dB)" % hall.music.volume_db)
	check(await ride(func(): return game.points_rules.sprints.size() == 1, 300.0), "First sprint")
	await ride(func(): return false, 12.0)
	# A rider takes a lap; the jury says so.
	var quiet: float = hall.excitement
	game.points_rules._award_lap(3, 1, game.clock)
	await ride(func(): return false, 1.6)
	check(hall.log_moments.has("lap_gain") and hall.excitement > minf(quiet + 0.25, 0.95), "A lap gained: everybody is on their feet (%.2f -> %.2f)" % [quiet, hall.excitement])
	game.race_paused = true
	for i in 60: hall._process(DT)
	check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Stadium")) <= -59.0 and hall.music.stream_paused, "A paused race is silent")
	game.race_paused = false
	check(await ride(func(): return hall._arrived, 600.0), "The finish")
	check(hall.song.playing and hall.song.volume_db > -2.0 and not hall.music.playing, "The song starts in the same frame, and the background music is gone (%s, %.2f dB, talk %.2f, music %s)" % [hall.song.playing, hall.song.volume_db, hall._talk_left, hall.music.playing])
	check(game.finish_times.any(func(t: float) -> bool: return t >= 0.0), "With the first rider over the line")
	await ride(func(): return false, 20.0)
	check(hall.mood == "after" and hall.song_left > 0.0, "The song goes on")
	var sprints := moment("sprint")
	check(sprints.size() == 2 and moment("sprint_soon").size() == 2 and moment("last_lap").size() == 1, "Two sprints, one bell (%s)" % str(hall.log_moments))
	for t in sprints:
		var before := low(t - 32.0, t - 16.0)
		if (moment("chase") + moment("catch")).any(func(c: float) -> bool: return absf(c - t) < 60.0): continue # Somebody is out for a lap: they were on their feet already.
		check(peak(t - 0.5, t + 4.0) > before + 0.35, "The public rises for a sprint (%.2f -> %.2f)" % [before, peak(t - 0.5, t + 4.0)])
		check(peak(t - 3.0, t - 0.5) > before + 0.12, "And starts before the line (%.2f)" % peak(t - 3.0, t - 0.5))
		check(low(t + 8.0, t + 20.0) < peak(t, t + 4.0) - 0.2, "And sits down again")
	check(peak(moment("finish")[0] if not moment("finish").is_empty() else moment("win")[0], INF) > 0.97, "Nothing is louder than the finish")
	_spoken("nl", "gent")
	for needed in ["start", "sprint_soon", "lap_gain", "last_lap"]: check(hall.said.any(func(line: String) -> bool: return line.contains("/" + needed)), "The speaker calls: %s (%s)" % [needed, str(hall.said)])
	game._reset()
	for i in 90: hall._process(DT)
	check(hall.mood == "off" and hall.song_left <= 0.0 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Stadium")) <= -59.0, "Back in the menu it is quiet again")

## At home the speaker follows the language of the game, also when that changes during the race.
func _elimination() -> void:
	var before := TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	await start("velodrome", 5, 0, 6)
	check(await ride(func(): return game.start_state == "RACING", 160.0), "Elimination under way")
	check(hall.language == "en" and hall.said.all(func(line: String) -> bool: return line.begins_with("en/")), "English in the Vélodrome when the game is in English")
	hall.said.clear()
	var tune = hall.music.stream
	TranslationServer.set_locale("nl")
	step()
	check(hall.language == "nl" and hall.music.playing and hall.music.stream == tune, "And Dutch in Dutch, without a hitch in the music")
	check(await ride(func(): return hall._arrived or game.finished, 900.0, 700.0), "To the end")
	if not hall._arrived: await ride(func(): return hall._arrived, 300.0)
	check(moment("out").size() >= 2, "The public lives with every rider who is out (%s)" % str(hall.log_moments))
	_spoken("nl", "velodrome")
	TranslationServer.set_locale(before)

func _against_the_clock() -> void:
	await start("roubaix", 7)
	check(game.race_mode == 7, "A time trial")
	check(await ride(func(): return game.start_state == "COUNTDOWN", 30.0, 0.0), "On the line")
	await ride(func(): return game.start_state == "RACING", 10.0, 0.0)
	check(low(curve[-1].t - 1.0, curve[-1].t - 0.2) < 0.08, "Silence before a standing start (%.2f)" % low(curve[-1].t - 1.0, curve[-1].t - 0.2))
	check(hall.said.any(func(line: String) -> bool: return line.contains("quiet")), "The speaker asks for it (%s)" % str(hall.said))
	check(await ride(func(): return game.finished, 300.0, 500.0) and hall.mood == "after", "Over when you are over the line")
	check(hall.song.playing, "And the song is for you")

func _keirin() -> void:
	await start("gent", 6)
	check(await ride(func(): return game.start_state == "RACING", 30.0, 0.0), "The derny is away")
	check(await ride(func(): return hall._arrived, 400.0, 420.0), "A keirin")
	check(hall.song.playing and hall.excitement > 0.6, "The roof comes off")

## A heat of the sprint tournament: the game jumps to the rollers as soon as both are in, the hall does not.
func _tournament() -> void:
	game._reset()
	hall._process(1.0)
	var menu = game.setup_panel
	menu.select_venue("gent")
	menu.show_sprint_tournament()
	var page = menu.sprint_tournament_page
	page.manager.store.folder = "user://test_atmosphere/" + Crypto.new().generate_random_bytes(6).hex_encode()
	page.view = "new"
	page.refresh()
	page.settings.count = 8
	page.settings.preset = "short"
	page.settings.wins = page.Bracket.formats("short")
	page.settings.ai_mode = "fast"
	page._generate()
	page._start()
	await settle()
	var heats = game.sprint_controller
	for i in 120:
		if heats.state == "qualification": break
		await process_frame
	check(heats.state == "qualification", "Qualification")
	for i in 30: step(0.0)
	check(hall.mood == "waiting", "The hall is waiting for your 200 metres")
	check(await ride(func(): return heats.state not in ["qualification"], 400.0, 500.0), "Ridden")
	check(hall._arrived and hall.mood == "after" and hall.song_left > 0.0, "On the rollers the song goes on (%s)" % hall.mood)
	await ride(func(): return false, 24.0, 0.0)
	check(hall.mood == "waiting" and hall.song_left <= 0.0, "And then the hall waits for the next heat (%s)" % hall.mood)
	check(hall.music.stream != null, "With music")
	heats.leave(game)
	await settle()
	hall._process(1.0)
	check(hall.mood == "off", "Out of the tournament, out of the hall")

func _listen() -> void:
	var record := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, record)
	# The speaker alone, and everything together before the limiter: together they show the balance.
	var apart := {}
	for bus in ["StadiumVoice", "Stadium"]:
		apart[bus] = AudioEffectRecord.new()
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), apart[bus], 0)
	await start("gent", 3, 20, 16)
	hall.set_process(true)
	record.set_recording_active(true)
	for bus in apart: apart[bus].set_recording_active(true)
	var last := Time.get_ticks_usec()
	var ended := 0.0
	var ahead := 0.0
	var notes := []
	var count := 0
	var began := Time.get_ticks_msec()
	while ended < 22.0 and Time.get_ticks_msec() - began < 560000:
		await process_frame
		var now := Time.get_ticks_usec()
		ahead += (now - last) / 1000000.0
		last = now
		while ahead >= DT:
			ahead -= DT
			game.watts = 340.0 if game.start_state in ["NEUTRAL", "RACING"] else 0.0
			game._physics_process(DT)
			if hall._arrived: ended += DT
		if hall.log_moments.size() + hall.said.size() > count:
			count = hall.log_moments.size() + hall.said.size()
			notes.append([snappedf((Time.get_ticks_msec() - began) / 1000.0, 0.1), hall.log_moments.back() if not hall.log_moments.is_empty() else "", hall.said.back() if not hall.said.is_empty() else "", snappedf(hall.excitement, 0.01), snappedf(hall.voice.volume_db, 0.1)])
	record.set_recording_active(false)
	for bus in apart:
		apart[bus].set_recording_active(false)
		apart[bus].get_recording().save_to_wav("user://bus_%s.wav" % bus) # Not stadium.wav: Windows does not see the difference.
	record.get_recording().save_to_wav("user://stadium.wav")
	for note in notes: print("NOTE ", note)
	print("LISTEN ", ProjectSettings.globalize_path("user://stadium.wav"))
	quit()
