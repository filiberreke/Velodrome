extends Node
## The hall during races and tournaments: a public that lives with the race, a speaker in the language of the town,
## music from the loudspeakers, and a loud song as soon as the winner is over the line.
## It only looks and listens: nothing here ever changes a race. Files: assets/stadium, made by
## source_blender/stadium/ (make_crowd.py, make_speaker.py, make_music.py).
## Volume: display_settings.cfg, section [sound], stadium = 0..1; in the game under Settings, Display.
const FOLDER := "res://assets/stadium/"
const Lines := preload("res://stadium_speaker.gd") ## What the speaker can say; written by make_speaker.py.
const LapCues := preload("res://race_lap_cues.gd")
## The language of the place ("" = the one of the game, Dutch or English: this is home), its music, how long the hall
## rings on (room 0..1), and how much of it you hear.
const HALLS := {
	"gent": {"language": "nl", "music": "nl", "room": 0.62, "wet": 0.20},
	"velodrome": {"language": "", "music": "fr", "room": 0.78, "wet": 0.24},
	"berlin": {"language": "de", "music": "de", "room": 0.86, "wet": 0.27},
	"roubaix": {"language": "fr", "music": "fr", "room": 0.35, "wet": 0.09}, # No roof.
}
## The song after the finish, in order of preference: the first file that exists. from = seconds into the file, on the beat.
## To add another song or another version: put it in front, or behind for a bit of both (see _celebrate).
const FINISH_SONGS := [
	{"file": "res://assets/berlin_city/see_my_back.ogg", "from": 6.1}, # "See My Back", the Vélodrome song by Tim; on the drop.
]
const CELEBRATE_S := 24.0 ## The song at full power; after that it stays on, but softer, under the results.
const RESULTS_DB := -10.0
const HEAT_SONG_S := 20.0 ## Between two heats it makes way for the next one.
const SWELL_S := 14.0 ## So long before a sprint line the public starts to rise.
const SWELL_LAP := 0.8 ## But never more than this part of a lap.
const CHASE_FROM := 0.5 ## This much of a lap in front of the bunch: somebody is out for a lap.
const CATCH_FROM := 0.84 ## And now it is really going to happen.
const MUSIC_DB := {"waiting": -11.0, "race": -14.0, "off": -60.0}
const TALK_DUCK_DB := -3.0 ## The music steps back while the speaker talks ...
const CROWD_DUCK_DB := -1.0 ## ... and the public a little ...
const SONG_DUCK_DB := -9.0 ## ... and the song after the finish a lot.
## How loud each recording is by itself (K-weighted dB, see loudness() in make_speaker.py). With these numbers the
## speaker knows how much noise he has to talk over.
const LOUD_DB := {"murmur": -22.4, "cheer": -17.6, "roar": -12.1, "music": -11.8, "song": -12.0,
	"burst": -12.2, "out": -18.0, "applause": -15.4, "clapping": -14.4}
const VOICE_LOUD_DB := -17.0 ## Every line is made equally loud; LOUD_DB in make_speaker.py.
## Tim's ear: in an ordinary moment (ROOM_DB of public and music) VOICE_OVER_DB is right. He goes along with the noise for
## the part VOICE_FOLLOWS: clearly on top when it is quiet, and nearly drowned in the roar of a finale.
const ROOM_DB := -18.7
const VOICE_OVER_DB := -1.0
const VOICE_FOLLOWS := 0.5
const VOICE_UNDER_DB := -3.5 ## But never further under the noise than this.
const VOICE_RANGE := Vector2(-23.0, -10.0)
const TAIL_S := 1.0 ## The echo at the end of every line; the speaker himself is silent by then.
const CALM := 0.30 ## Excitement while nothing special happens in a race.
const STUDIO_DB := -12.0 ## EuroMax is on the air: the hall stays outside the door.
const RADIO_DB := -12.0 ## Whoever listens to a podcast, wants to hear that.
const CHEER_EVERY := Vector2(13.0, 25.0) ## Seconds between two encouragements of the speaker.
const CLOCK_MODES := [4, 5, 7, 9, 12] ## Against the clock: over when you are.
const STANDSTILL_MODES := [4, 5, 7] ## Silence before the start.
const POINT_MODES := [1, 8]
## Moment -> who goes first when two things happen at once.
const SPEECH := {"finish": 9, "win": 9, "record": 9, "last_lap": 8, "lap_gain": 7, "duel": 6, "out": 5, "sprint": 5, "start": 5, "sprint_soon": 4, "laps_3": 4, "laps_5": 3, "laps_10": 3, "chase": 3, "catch": 5, "quiet": 3, "welcome": 2, "cheer": 1}

var game: Node
var volume := 0.8
var mood := "off" ## off, waiting, race, replay, after
var excitement := 0.0 ## 0 = everybody is talking, 1 = the roof comes off.
var surge := 0.0 ## What just happened; ebbs away.
var song_left := 0.0
var language := ""
var tunes := "fr" ## Which music belongs to this hall.
var said: Array[String] = [] ## Every line so far, for the tests.
var log_moments: Array[String] = []
var loops := {} ## murmur, cheer, roar
var shouts: Array[AudioStreamPlayer] = []
var voice: AudioStreamPlayer
var music: AudioStreamPlayer
var song: AudioStreamPlayer
var _book := {}
var _last := {}
var _priority := 0
var _talk_in := 0.0
var _talk_left := 0.0 ## Seconds until the speaker is silent again.
var _clock := 0.0
var _later: Array[Dictionary] = [] ## Shouts that are still to come.
var _pending := ""
var _pending_in := 0.0
var _track := 0
var _seen := {}
var _look_in := 0.0
var _wanted := 0.0
var _output_db := -60.0
var _radio_hold := 0.0
var _venue := ""
var _arrived := false
var _own_heat := false ## You are riding for a tournament.
var _greeted := false ## The name of the town once per race is enough.
var _previous_mood := "off"
var _rng := RandomNumberGenerator.new()
var _roof: AudioEffectReverb
var _hall_reverb: AudioEffectReverb

func _ready() -> void:
	name = "StadiumAtmosphere"
	game = get_parent()
	_rng.randomize()
	load_volume()
	var limiter := AudioEffectHardLimiter.new() # Everybody at once, and never a crackle.
	limiter.ceiling_db = -1.0
	_hall_reverb = _bus(&"Stadium", &"Master", [AudioEffectReverb.new(), limiter])[0]
	var speakers := _bus(&"StadiumSpeakers", &"Stadium", [AudioEffectHighPassFilter.new(), AudioEffectLowPassFilter.new(), AudioEffectReverb.new()])
	speakers[0].cutoff_hz = 130.0
	speakers[1].cutoff_hz = 5200.0
	_roof = speakers[2]
	for key in ["murmur", "cheer", "roar"]: loops[key] = _player(&"Stadium", key, _stream(key, true))
	for i in 3: shouts.append(_player(&"Stadium", "shout%d" % i))
	_bus(&"StadiumVoice", &"Stadium", []) # The megaphones and their echo are in the recordings.
	voice = _player(&"StadiumVoice", "speaker")
	music = _player(&"StadiumSpeakers", "music")
	song = _player(&"Stadium", "song")
	music.finished.connect(_next_track)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Stadium"), -60.0)

## Finds the bus or makes it; returns its effects.
func _bus(title: StringName, send: StringName, effects: Array) -> Array:
	var index := AudioServer.get_bus_index(title)
	if index < 0:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, title)
		AudioServer.set_bus_send(index, send)
		for effect in effects: AudioServer.add_bus_effect(index, effect)
	return range(AudioServer.get_bus_effect_count(index)).map(func(i: int) -> AudioEffect: return AudioServer.get_bus_effect(index, i))

func _player(bus: StringName, title: String, stream: AudioStream = null) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = title
	player.bus = bus
	player.stream = stream
	player.volume_db = -60.0
	add_child(player)
	return player

func _stream(path: String, looping := false) -> AudioStream:
	var file := path if path.begins_with("res://") else FOLDER + path + ".ogg"
	if not ResourceLoader.exists(file): return null
	var stream := load(file) as AudioStream
	if stream != null and looping: stream.set("loop", true)
	return stream

func load_volume() -> void:
	var cfg := ConfigFile.new()
	cfg.load(preload("res://player_storage.gd").shared_path("config/display_settings.cfg"))
	volume = clampf(float(cfg.get_value("sound", "stadium", 0.8)), 0.0, 1.0)

func _tongue() -> String:
	var local: String = HALLS.get(String(game.venue.id), HALLS.velodrome).language
	return local if not local.is_empty() else "nl" if TranslationServer.get_locale().begins_with("nl") else "en"

## Also when the language of the game changes halfway.
func _learn() -> void:
	language = _tongue()
	_book = Lines.BOOK[language]

## Another stadium: another language, another echo.
func _enter_hall() -> void:
	_venue = String(game.venue.id)
	var hall: Dictionary = HALLS.get(_venue, HALLS.velodrome)
	tunes = hall.music
	_roof.room_size = hall.room
	_roof.wet = hall.wet
	_roof.dry = 1.0
	_roof.damping = 0.45
	_roof.predelay_msec = 45.0
	_hall_reverb.room_size = hall.room
	_hall_reverb.wet = hall.wet * 0.35
	_hall_reverb.dry = 1.0
	_hall_reverb.damping = 0.6
	_track = _rng.randi_range(0, 1)
	music.stop()

func _process(dt: float) -> void:
	if game == null or game.get("venue") == null or game.get("setup_panel") == null: return
	# A heat of a tournament jumps to the rollers in the very frame of the finish.
	var heats = game.sprint_controller
	if _own_heat and mood == "race" and not _arrived and heats.enabled() and heats.state not in ["qualification", "own"]: _celebrate()
	_own_heat = heats.enabled() and heats.state in ["qualification", "own"] and game.start_state == "RACING"
	var now := _mood()
	if now != "off" and _venue != String(game.venue.id): _enter_hall()
	if now != "off" and language != _tongue(): _learn()
	if now != mood: _change(now)
	if game.race_paused: dt = minf(dt, 0.05)
	else:
		_clock += dt
		_talk_left = maxf(0.0, _talk_left - dt)
		for item in _later.duplicate():
			item.wait -= dt
			if item.wait <= 0.0:
				_later.erase(item)
				_shout(item.what, item.level)
	_look_in -= dt
	if mood == "race":
		if not _arrived and _has_arrived(): _celebrate()
		if _look_in <= 0.0: _watch()
	if _look_in <= 0.0: _look_in = 0.1
	_feel(dt)
	_mix(dt)
	_speak(dt)

# --- what is going on ---------------------------------------------------------------------------------------------

## Races that the computer finishes on its own in the background do not count: nobody sees them.
func _mood() -> String:
	if volume <= 0.0 or game.setup_panel.visible: return "off"
	if (game.piste_training != null and game.piste_training.active) or (game.training_environment != null and game.training_environment.active): return "off"
	if game.highlight_player.active: return "replay"
	var heats = game.sprint_controller
	if heats.enabled() and heats.state not in ["qualification", "own"]:
		if not heats.playback.is_empty(): return "replay"
		var on_tv: bool = heats.state in ["ai", "coast"] and not heats.skip and not heats.start_requested
		if on_tv: return "after" if _arrived and song_left > 0.0 else "race"
		return "after" if song_left > 0.0 else "waiting"
	if game.start_state in ["INTRO", "WAIT_STOP", "COUNTDOWN"]: return "waiting"
	if game.start_state in ["NEUTRAL", "RUN_UP", "RACING"]: return "after" if _arrived else "race"
	return "after" if song_left > 0.0 else "off"

func _on_air() -> bool:
	if game.omnium_studio.running(): return true
	var screen = game.sprint_controller.display
	return is_instance_valid(screen) and bool(screen.get("studio_busy"))

func _change(now: String) -> void:
	_previous_mood = mood
	mood = now
	match now:
		"waiting":
			_arrived = false
			_forget()
			song_left = 0.0
			if _previous_mood == "off":
				excitement = 0.0
				surge = 0.0
				_say("welcome", 1.6)
			_talk_in = _rng.randf_range(CHEER_EVERY.x, CHEER_EVERY.y)
		"race":
			if _previous_mood != "after": _arrived = false
			_forget()
			_moment("start")
			surge = maxf(surge, 0.45)
			_shout("burst", -7.0)
			_say("start", 0.5)
			_talk_in = _rng.randf_range(CHEER_EVERY.x, CHEER_EVERY.y)
			song_left = 0.0
		"off":
			_arrived = false
			_greeted = false
			_later.clear()
			_pending = ""
			song_left = 0.0
			_forget()

func _forget() -> void:
	_seen = {"sprints": 0, "events": 0, "out": 0, "warned": {}, "laps": 9999, "bell": false, "chase": "", "duel": false}
	_wanted = 0.0

func _riders() -> Array: return range(game.finish_times.size())

## The first over the line, or you, when it is you against the clock.
func _has_arrived() -> bool:
	if game.start_state != "RACING": return false
	if game.race_mode in CLOCK_MODES: return game.finished
	if game.race_mode == 2: return game.elimination_rules.initialized and game.elimination_rules.remaining_count() <= 2 and game._winner_index() >= 0
	return game.finish_times.any(func(at: float) -> bool: return at >= 0.0)

## Ten times per second: what has the public seen since the last look?
func _watch() -> void:
	_wanted = CALM if game.start_state == "RACING" else 0.24
	if game.start_state != "RACING" or _arrived: return
	if game.results_completion.active or (game.finish_overlay != null and game.finish_overlay.visible): return # Calculated, not ridden.
	var lap: float = game.LAP
	var length: float = game._race_length()
	var lead: float = LapCues.progress(game)
	var done := clampf(lead / maxf(length, 1.0), 0.0, 1.0)
	var speed := 6.0
	for i in _riders(): if game.finish_times[i] < 0.0: speed = maxf(speed, game.speeds[i])
	_wanted += 0.14 * done * done
	_laps(lead, length, lap, speed)
	if game.race_mode in POINT_MODES: _sprints(game.tempo_rules if game.race_mode == 8 else game.points_rules, lead, lap, speed)
	if game.race_mode in [0, 1, 8]: _lapping(lap)
	if game.race_mode == 2: _eliminations(lap, speed)
	# The stand along the finish is the loudest one.
	_wanted += 0.05 * cos(TAU * fposmod(lead, lap) / lap)

func _rise(metres: float, lap: float, speed: float) -> float:
	var from := minf(speed * SWELL_S, lap * SWELL_LAP)
	return pow(clampf(1.0 - metres / from, 0.0, 1.0), 1.3) if metres >= 0.0 else 0.0

func _laps(lead: float, length: float, lap: float, speed: float) -> void:
	var left := length - lead
	if length > lap * 1.5:
		var to_go: int = LapCues.laps_to_go(game)
		if to_go < _seen.laps:
			for mark in [10, 5, 3]: if to_go == mark and _seen.laps < 9999 and game.race_laps > mark + 2: _say("laps_%d" % mark, 0.2)
			if to_go == 1 and not _seen.bell:
				_seen.bell = true
				_moment("last_lap")
				surge = maxf(surge, 0.35)
				_say("last_lap", 0.7)
			_seen.laps = to_go
	if left < lap: _wanted = maxf(_wanted, lerpf(0.72, 1.0, 1.0 - left / lap))
	elif left < lap * 3.0: _wanted += 0.08
	_wanted = lerpf(_wanted, 1.0, _rise(left, lap, speed))

func _sprints(jury, lead: float, lap: float, speed: float) -> void:
	if jury.finish_clock >= 0.0: return
	var tempo: bool = game.race_mode == 8 # A point every lap: the public cannot jump up every time as if it were the last.
	var next: int = jury.next_sprint_lap()
	for sprint in jury.sprints: if sprint.lap >= next and sprint.lap < jury.laps: next = sprint.lap + jury.INTERVAL
	if next > 0 and next < jury.laps:
		var metres := next * lap - lead
		_wanted = maxf(_wanted, lerpf(_wanted, 0.66 if tempo else 0.94, _rise(metres, lap, speed)))
		if not tempo and metres > 0.0 and metres < minf(lap * 0.9, speed * 15.0) and not _seen.warned.has(next):
			_seen.warned[next] = true
			_moment("sprint_soon")
			_say("sprint_soon", 0.0)
			_shout("clapping", -5.0, maxf(0.0, metres / speed - 8.0))
	if jury.sprints.size() > _seen.sprints:
		_seen.sprints = jury.sprints.size()
		var mine: bool = not jury.sprints[-1].order.is_empty() and int(jury.sprints[-1].order[0]) == 0
		_moment("sprint")
		surge = maxf(surge, 0.24 if tempo else 0.62 if mine else 0.52)
		_shout("applause" if tempo else "burst", (-9.0 if tempo else -4.0) + (3.0 if mine else 0.0))
		if not tempo: _say("sprint", 0.9)

func _lapping(lap: float) -> void:
	var events: Array = (game.tempo_rules if game.race_mode == 8 else game.points_rules if game.race_mode == 1 else game.scratch_rules).events
	var gains := 0
	for i in range(_seen.events, events.size()):
		var gained: bool = int(events[i].get("delta", 1 if events[i].get("kind", "") == "gain" else -1)) > 0
		if not gained: continue
		_moment("lap_gain")
		surge = maxf(surge, 0.75 if int(events[i].rider) == 0 else 0.62)
		if gains == 0: _shout("burst", 0.0 if int(events[i].rider) == 0 else -2.5) # Two riders together: still one public.
		gains += 1
		_say("lap_gain", 0.5)
		_seen.chase = ""
	_seen.events = events.size()
	# Somebody rides alone towards the tail of the bunch: the closer, the louder.
	var bunch: Dictionary = game.peloton_info
	if bunch.is_empty(): return
	var positions: Array[float] = game._race_positions()
	var best := 0.0
	for i in _riders():
		if game.finish_times[i] >= 0.0 or bunch.ids.has(i): continue
		best = maxf(best, (positions[i] - float(bunch.tail)) / lap)
	if best < CHASE_FROM * 0.6: _seen.chase = "" # Caught again, or given up.
	if best < CHASE_FROM or best > 1.02: return
	# An attack can take minutes. Nobody shouts that long: it swells when the tail of the bunch is there.
	_wanted = maxf(_wanted, 0.42 + 0.53 * smoothstep(CATCH_FROM - 0.06, 0.98, best))
	var now := "catch" if best > CATCH_FROM else "chase"
	if now == _seen.chase or _seen.chase == "catch": return
	_seen.chase = now
	surge = maxf(surge, 0.18)
	_moment(now)
	_say(now)

func _eliminations(lap: float, speed: float) -> void:
	var jury = game.elimination_rules
	if not jury.initialized: return
	if jury.remaining_count() > 2:
		var last := INF # The public watches the back of the bunch.
		for i in _riders(): if not jury.eliminated.has(i): last = minf(last, game.distances[i])
		_wanted = maxf(_wanted, CALM + 0.50 * _rise(float(jury.next_line_m) - last, lap, speed))
	if jury.eliminated.size() > _seen.out:
		_seen.out = jury.eliminated.size()
		_moment("out")
		surge = maxf(surge, 0.30)
		_shout("out", 1.0 if int(jury.eliminated[-1]) == 0 else -2.0)
		_say("out", 0.8)
		if jury.remaining_count() == 2 and not _seen.duel:
			_seen.duel = true
			_say("duel", 4.5)

## The winner is in: the roof comes off, and the song starts at once.
func _celebrate() -> void:
	_arrived = true
	var won: bool = game._player_won() if game.race_mode not in CLOCK_MODES or game.race_mode in [4, 5] else false
	_moment("win" if won else "finish")
	surge = 1.0
	_shout("burst", 0.0 if won else -2.0)
	_shout("burst", -6.0, 1.1)
	_shout("applause", -3.0, 5.0)
	_say("record" if bool(game.get("flying_lap_new_record")) else "win" if won else "finish", 1.7)
	music.stop()
	var songs := FINISH_SONGS.filter(func(item: Dictionary) -> bool: return ResourceLoader.exists(item.file))
	var tune: Dictionary = {"file": FOLDER + "music/%s_%d.ogg" % [tunes, _rng.randi_range(1, 2)], "from": 0.0}
	if not songs.is_empty(): tune = songs[_rng.randi_range(0, songs.size() - 1)]
	song.stream = _stream(tune.file, false)
	song.volume_db = -1.0
	song_left = HEAT_SONG_S if game.sprint_controller.enabled() else INF
	_seen["since"] = 0.0
	if song.stream == null: return
	# Without a song of its own: the last part of a hall track, with everything on.
	var from: float = tune.from
	if songs.is_empty(): from = song.stream.get_length() * 0.75
	song.play(from)
	mood = "after"

func _moment(what: String) -> void: log_moments.append(what)

# --- how it sounds ------------------------------------------------------------------------------------------------

func _feel(dt: float) -> void:
	match mood:
		"off": _wanted = 0.0
		"waiting":
			_wanted = 0.14
			if game.start_state == "COUNTDOWN": _wanted = 0.03 if game.race_mode in STANDSTILL_MODES else 0.24
		"replay": _wanted = 0.45
		"after": _wanted = 0.34 if float(_seen.get("since", 0.0)) < CELEBRATE_S else 0.16
	if mood == "after": _seen["since"] = float(_seen.get("since", 0.0)) + dt
	surge = maxf(0.0, surge - dt * (0.055 + 0.10 * surge))
	var goal := clampf(_wanted + surge * (1.0 - 0.45 * _wanted), 0.0, 1.0)
	excitement = move_toward(excitement, goal, dt * (1.5 if goal > excitement else 0.22))

func _mix(dt: float) -> void:
	# The whole hall: on, off, behind a door, or under a podcast.
	_radio_hold = maxf(0.0, _radio_hold - dt)
	var radio := AudioServer.get_bus_index(&"VelodromeRadio")
	if radio >= 0 and AudioServer.get_bus_peak_volume_left_db(radio, 0) > -48.0: _radio_hold = 3.0
	var silent: bool = mood == "off" or game.race_paused
	var wanted_db := -60.0 if silent else linear_to_db(maxf(volume, 0.001)) + (STUDIO_DB if _on_air() else 0.0) + (RADIO_DB if _radio_hold > 0.0 else 0.0)
	_output_db = move_toward(_output_db, wanted_db, dt * (90.0 if silent else 60.0))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(&"Stadium"), _output_db)
	var heard := _output_db > -55.0
	for player in [music, song, voice]: player.stream_paused = game.race_paused
	# Three rings of public over each other.
	var room := db_to_linear(CROWD_DUCK_DB) if _talk_left > 0.0 else 1.0
	_loop("murmur", lerpf(1.0, 0.25, excitement) if heard else 0.0, dt)
	_loop("cheer", smoothstep(0.10, 0.62, excitement) * room if heard else 0.0, dt)
	_loop("roar", pow(smoothstep(0.52, 1.0, excitement), 1.2) * 0.85 * room if heard else 0.0, dt)
	# Music, softer while the speaker talks; gone during the last seconds before a start.
	var playing: bool = heard and mood in ["waiting", "race"] and _radio_hold <= 0.0 and not _on_air() and game.start_state != "COUNTDOWN"
	if playing and not music.playing and not music.stream_paused: _next_track()
	var level: float = MUSIC_DB["waiting" if mood == "waiting" else "race"] if playing else MUSIC_DB.off
	music.volume_db = move_toward(music.volume_db, level + (TALK_DUCK_DB if _talk_left > 0.0 else 0.0), dt * (40.0 if level > -50.0 else 75.0))
	if song_left > 0.0: # It only steps back for the winner, not for a line from before the finish.
		song_left -= dt
		var full := float(_seen.get("since", 0.0)) < CELEBRATE_S
		var ends := song_left < 2.5
		song.volume_db = move_toward(song.volume_db, -60.0 if ends else (-1.0 if full else RESULTS_DB) + (SONG_DUCK_DB if _talk_left > 0.0 and _priority >= SPEECH.finish else 0.0), dt * (26.0 if ends else 30.0))
		if not song.playing and not song.stream_paused: song_left = 0.0
	elif song.playing:
		song.volume_db = move_toward(song.volume_db, -60.0, dt * 45.0)
		if song.volume_db <= -58.0: song.stop()

	_raise_voice(dt)

## The speaker hears the hall too.
func _raise_voice(dt: float) -> void:
	if not voice.playing: return
	var wanted := _voice_db()
	voice.volume_db = move_toward(voice.volume_db, wanted, dt * 15.0)

func _voice_db() -> float:
	var noise := 0.0
	for key in loops: if loops[key].playing: noise += db_to_linear(2.0 * (LOUD_DB[key] + loops[key].volume_db))
	if music.playing: noise += db_to_linear(2.0 * (LOUD_DB.music + music.volume_db))
	if song.playing: noise += db_to_linear(2.0 * (LOUD_DB.song + song.volume_db))
	for player in shouts:
		if not player.playing or player.stream == null: continue
		var what: String = player.stream.resource_path.get_file().get_slice(".", 0).get_slice("_", 0)
		var ebbed := 12.0 * player.get_playback_position() / maxf(0.1, player.stream.get_length()) # They start at their loudest.
		noise += db_to_linear(2.0 * (float(LOUD_DB.get(what, -15.0)) + 4.5 + player.volume_db - ebbed))
	var hall_db := linear_to_db(maxf(noise, 0.000001)) * 0.5
	var wanted := maxf(ROOM_DB + VOICE_OVER_DB + VOICE_FOLLOWS * (hall_db - ROOM_DB), hall_db + VOICE_UNDER_DB)
	return clampf(wanted, VOICE_RANGE.x, VOICE_RANGE.y) - VOICE_LOUD_DB

func _loop(key: String, gain: float, dt: float) -> void:
	var player: AudioStreamPlayer = loops[key]
	player.volume_db = move_toward(player.volume_db, linear_to_db(maxf(gain, 0.001)), dt * 48.0)
	if gain > 0.001 and not player.playing: player.play(_rng.randf_range(0.0, 8.0))
	elif gain <= 0.001 and player.playing and player.volume_db < -56.0: player.stop()

func _next_track() -> void:
	if mood not in ["waiting", "race"]: return
	_track = 1 - _track
	music.stream = _stream("music/%s_%d" % [tunes, _track + 1])
	if music.stream != null: music.play()

## One of the recordings with this name, right away or a little later.
func _shout(what: String, level: float, later := 0.0) -> void:
	if later > 0.0:
		_later.append({"what": what, "level": level, "wait": later})
		return
	var count: int = {"burst": 3, "out": 2}.get(what, 0)
	var player: AudioStreamPlayer = shouts[0]
	for other in shouts: if not other.playing: player = other
	player.stream = _stream("%s_%d" % [what, _rng.randi_range(1, count)] if count > 0 else what)
	player.volume_db = level
	if player.stream != null: player.play()

# --- the speaker ----------------------------------------------------------------------------------------------------

func _say(moment: String, later := 0.0) -> void:
	if not _pending.is_empty() and SPEECH[moment] < SPEECH[_pending]: return
	_pending = moment
	_pending_in = later

func _speak(dt: float) -> void:
	if mood in ["off", "replay"] or game.race_paused or _on_air() or _radio_hold > 0.0:
		if voice.playing and not game.race_paused:
			voice.stop()
			_talk_left = 0.0
		_pending = ""
		return
	if mood == "waiting" and game.start_state == "WAIT_STOP" and game.race_mode in STANDSTILL_MODES and not _seen.has("quiet") and _talk_left <= 0.0 and _pending in ["", "welcome"]:
		_seen["quiet"] = true
		_say("quiet", 0.4)
	_talk_in -= dt
	if _pending.is_empty() and _talk_in <= 0.0 and mood in ["race", "waiting"] and _talk_left <= 0.0 and game.start_state != "COUNTDOWN":
		_say("cheer" if mood == "race" else "welcome")
	if _pending.is_empty(): return
	_pending_in -= dt
	if _pending_in > 0.0: return
	if _talk_left > 0.0 and SPEECH[_pending] <= _priority:
		if _pending_in < -2.5: _pending = "" # Too late, the moment is gone.
		return
	_read(_pending)
	_pending = ""

func _read(moment: String) -> void:
	var lines: Array = _book.get(moment, []).filter(func(line: Dictionary) -> bool: return String(line.venue) in ["", _venue])
	# What is not recorded yet stays silent, but first choice is what you can hear.
	var recorded := lines.filter(func(line: Dictionary) -> bool: return ResourceLoader.exists(FOLDER + "speaker/%s/%s.ogg" % [language, line.file]))
	if not recorded.is_empty(): lines = recorded
	if moment == "welcome":
		var town := lines.filter(func(line: Dictionary) -> bool: return (line.venue == _venue) != _greeted)
		if not town.is_empty(): lines = town
		_greeted = true
	if lines.size() > 1: lines = lines.filter(func(line: Dictionary) -> bool: return line.file != _last.get(moment, ""))
	_talk_in = _rng.randf_range(CHEER_EVERY.x, CHEER_EVERY.y)
	if lines.is_empty(): return
	var line: Dictionary = lines[_rng.randi_range(0, lines.size() - 1)]
	_last[moment] = line.file
	_priority = SPEECH[moment]
	said.append("%s/%s" % [language, line.file])
	voice.stream = _stream("speaker/%s/%s" % [language, line.file])
	voice.volume_db = _voice_db()
	if voice.stream == null: return
	_talk_left = maxf(0.3, voice.stream.get_length() - TAIL_S)
	voice.play()
