extends Node
## Ambient sound along the way; synthesised by source_blender/roubaix_tour/make_sounds.py.
## Real are Mies the dog, see source_blender/ardennes/make_bark.py, and the music, see SONGS: "See My Back"
## by Tim in the club in Berlin, and three songs about the Tour d'Ambiance by Niels Hurkmans: in Dutch on the yacht
## of the GO, in French at his château, and a Christmas single at his chalet.
## Off: display_settings.cfg, section [sound], tour_ambience=false.
const FOLDER := "res://assets/roubaix_tour/"
const ARDENNES := "res://assets/ardennes/"
const BERLIN := "res://assets/berlin_city/"
const EVENTS := {"truck": ["truck", -9.0], "boar": ["boars", -7.0], "bark": ["bark", -2.0], "bark_home": ["bark_home", -3.5], "hiker": ["grunt", -9.0], "bmx": ["bmx", -5.0], "roar": ["roar", -3.0], "near": ["growl", -5.0], "bear": ["grunt", -5.0], "bronze": ["bronze", -4.0]} ## What happens -> recording and level.
const SONG_IN := 16.0 ## Seconds from the first notes to the club, at the speed you have when they start ...
const SONG_OUT := 10.0 ## ... and from its last window to silence. All in all you hear it for some 26 seconds.
const SONG_HUSH := 0.88 ## So much of everything else disappears there.
## Where there is music. middle: the heart of it, in metres past the landmark itself; half: metres before and after
## that where it plays at full power. from: where in the file every visit starts, in seconds.
const SONGS := {
	"club": {"file": BERLIN + "see_my_back.ogg", "from": 0.0, "middle": 0.0, "half": 20.0}, # This file starts at 2:25 of the song.
	"yacht": {"file": FOLDER + "tour_dambiance_nl.mp3", "from": 0.0, "middle": -15.0, "half": 35.0}, # Beside the decks with the guests.
	"chateau": {"file": FOLDER + "tour_dambiance_fr.mp3", "from": 0.0, "middle": 40.0, "half": 60.0}, # From the gate, for as long as the road bends around the park.
	"chalet": {"file": ARDENNES + "tour_dambiance_omloop.mp3", "from": 40.0, "middle": 10.0, "half": 60.0}, # From the sign of the private lane until the house is behind you; you ride fast here.
}
var voices := {}
var enabled := true
var next_horn := 18.0
var ringing := false ## The bell of the level crossing.
var train_in := INF
var raced := false ## The old racing car has been heard.
var songs := {}
var song_from := 0.0 ## How far before the club, the yacht, the château or the chalet the song began; 0 = it does not play.
var song_to := 0.0 ## How far behind it the song ends; 0 = you have not passed it yet.
var song_left := 0.0 ## Seconds since the last window.
var hush := 1.0 ## What the song leaves of all other sound.
var _unheard := 0.0

func _ready() -> void:
	name = "TourSound"
	var cfg := ConfigFile.new()
	preload("res://config_paths.gd").load_user(cfg, "display_settings.cfg")
	enabled = bool(cfg.get_value("sound", "tour_ambience", true))
	for item in [["cobbles", true], ["crowd", true], ["helicopter", true], ["rain", true], ["horn", false], ["twinkle", false], ["crossing", true], ["train", false], ["wind", true], ["waterfall", true], ["racer", false], ["boars", false], ["bark", false], ["bark_home", false], ["truck", false], ["brook", true], ["grid", false], ["bmx", false], ["roar", false], ["growl", false], ["grunt", false], ["bronze", false], ["city", true]]:
		var voice := AudioStreamPlayer.new()
		voice.name = item[0]
		var stream := load((BERLIN if item[0] in ["roar", "growl", "grunt", "bronze", "city"] else ARDENNES if item[0] in ["wind", "waterfall", "racer", "boars", "bark", "bark_home", "truck", "brook", "grid", "bmx"] else FOLDER) + item[0] + ".wav") as AudioStreamWAV
		if item[1] and stream != null:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		voice.stream = stream
		voice.volume_db = -60.0
		add_child(voice)
		voices[item[0]] = voice
	for key in SONGS:
		var music := load(SONGS[key].file) as AudioStream
		if music != null: # For who stands still and listens.
			music.set("loop", true)
			music.set("loop_offset", SONGS[key].from)
		songs[key] = music
	var song := AudioStreamPlayer.new()
	song.name = "song"
	song.volume_db = -60.0
	add_child(song)
	voices["song"] = song
	var ring := AudioStreamPlayer.new()
	ring.name = "bell"
	ring.stream = load("res://assets/audio/last_lap_bell.wav")
	ring.volume_db = -6.0
	add_child(ring)
	voices["bell"] = ring

func _level(key: String, gain: float, dt: float) -> void:
	var voice: AudioStreamPlayer = voices[key]
	if key != "song": gain *= hush
	var wanted := linear_to_db(maxf(gain, 0.001))
	voice.volume_db = move_toward(voice.volume_db, wanted, dt * 34.0)
	if gain > 0.001 and not voice.playing and key != "song": voice.play() # A song starts in _song().
	elif gain <= 0.001 and voice.playing and voice.volume_db < -50.0: voice.stop()

func follow(ride: Node, dt: float) -> void:
	if not enabled or dt <= 0.0: return
	_unheard = 0.0
	voices.song.stream_paused = false
	var rough := 0.0
	var crowd := 0.0
	var rotor := 0.0
	if ride.outside:
		var here: Dictionary = ride.route.locate(ride.progress, ride.way)
		var crr: float = ride.route.crr(here.road, here.s)
		rough = clampf(crr / 0.012, 0.0, 1.0) * clampf(ride.speed / 7.0, 0.0, 1.0)
		var key: String = ride.route.roads[here.road].section(here.s).key
		crowd = {"gate": 0.5, "forecourt": 0.5, "verdun": 0.34, "schuman": 0.15, "lannoy": 0.2, "crupelandt": 0.55, "maufait": 0.55, "salengro": 0.36, "entry": 0.55, "fields": 0.10, "arbre": 0.34, "arenberg": 0.36, "tunnel": 0.12, "schuman_north": 0.3, "arrival": 0.3, "border": 0.3, "foot": 0.3, "kwaremont": 0.5, "paterberg": 0.6, "koppenberg": 0.6, "nokere": 0.5, "tiegem": 0.35, "drawbridge": 0.25, "city": 0.35, "plaza": 0.55, "ramp": 0.3,
			"river": 0.2, "redoute": 0.6, "rosier": 0.32, "stockeu": 0.55, "faucons": 0.5, "town": 0.5, "circuit": 0.24, "woods": 0.07, "fagnes": 0.07, "plateau": 0.3, "ravel": 0.1, "ambleve": 0.09, "riverside": 0.07, "ravin": 0.07, "safari": 0.02, "bridge": 0.14, "works": 0.24,
			"viaduct": 0.25, "zoo": 0.22, "juni": 0.40, "stern": 0.3, "tor": 0.62, "linden": 0.42, "alex": 0.42, "allee": 0.46, "kiez": 0.34, "berg": 0.55, "velodrom": 0.32, "gallery": 0.32, "kreuzberg": 0.32, "mitte": 0.42, "platz": 0.4}.get(key, 0.2)
		if ride.place == "ardennes": crowd = maxf(crowd, ride.wallonia.cheers(here))
		rotor = 0.10 if key not in ["tunnel", "ramp"] else 0.0
		next_horn -= dt
		if next_horn <= 0.0:
			next_horn = randf_range(35.0, 70.0)
			if ride.convoy.car.node.visible: horn(-16.0)
		voices.cobbles.pitch_scale = clampf(ride.speed / 9.0, 0.45, 1.7)
	elif ride.stadium_full: crowd = 0.55 if not ride.finale.is_empty() else 0.22
	_level("cobbles", rough * 0.42, dt)
	_level("crowd", crowd, dt)
	_level("helicopter", rotor, dt)
	_level("rain", 0.0 if ride.air.snowing else ride.air.amount * 0.30, dt)
	_ardennes(ride, dt)
	_music(ride, dt)
	_berlin(ride, dt)
	var barrier: Node3D = ride.red_light() if ride.outside else null
	if barrier == null: ringing = false
	var bell := 0.34 * clampf(1.0 - absf(barrier.middle - ride.progress) / 130.0, 0.0, 1.0) if ringing else 0.0
	if ride.outside and ride.place == "flanders" and ride.hills.bridge_rings(ride): # The same bell on the drawbridge.
		bell = 0.30 * clampf(1.15 - absf(ride.hills.drawbridge.middle - ride.progress) / 260.0, 0.0, 1.0)
	_level("crossing", bell, dt * 2.0)
	train_in -= dt
	if train_in <= 0.0:
		train_in = INF
		voices.train.volume_db = -7.0
		voices.train.play()

## Wind over the high fens, water from the rocks, and everything that crosses the road.
func _ardennes(ride: Node, dt: float) -> void:
	var there: bool = ride.outside and ride.place == "ardennes"
	var wind := 0.0
	var water := Vector2.ZERO
	if there:
		var here: Dictionary = ride.route.locate(ride.progress, ride.way)
		var key: String = ride.route.roads[here.road].section(here.s).key
		if key not in ["tunnel", "border"]: wind = {"fagnes": 0.20, "plateau": 0.13, "descent": 0.13}.get(key, 0.05) + (0.13 * ride.air.amount if ride.air.snowing else 0.0)
		water = ride.wallonia.nature.water(here)
		for item in ride.heard:
			if EVENTS.has(item): _once(EVENTS[item][0], EVENTS[item][1])
		if "grid" in ride.heard or "grid_ahead" in ride.heard: # The faster you go, the higher it sings.
			voices.grid.pitch_scale = clampf(ride.speed / 10.0, 0.45, 1.6)
			_once("grid", -3.0 if "grid" in ride.heard else -13.0)
		var gap: float = ride.wallonia.life.distance_to_racer(ride)
		if gap == INF: raced = false
		elif not raced and gap > -4.1 * maxf(4.0, ride.wallonia.life.racer.speed - ride.speed): # It passes 3.6 s into the recording.
			raced = true
			_once("racer", -5.0)
	_level("wind", wind, dt)
	_level("brook", 0.30 * water.x, dt)
	_level("waterfall", 0.42 * water.y, dt)

## When the ride stands still (a menu, a pause), so does the song.
func _process(dt: float) -> void:
	_unheard += dt
	voices.song.stream_paused = _unheard > 0.4

## Which song belongs to this road, and how far its landmark lies behind you in metres; [] = no music here.
func _party(ride: Node, here: Dictionary) -> Array:
	if ride.place == "berlin_city" and here.road == ride.BerlinCity.ROUND: return ["club", here.s - ride.capital.works.club_s]
	if ride.place == "flanders" and here.road == ride.Flanders.BACK: return ["yacht", here.s - ride.hills.yacht_s]
	if ride.place == "roubaix" and here.road == ride.Route.HELL: return ["chateau", here.s - ride.route.castle_s]
	if ride.place == "ardennes" and here.road == ride.Ardennes.OUT: return ["chalet", here.s - ride.wallonia.chalet_s]
	return []

## How loud a song is, 0..1. It starts before you get there and swells slowly, has the road to itself along
## the club, and takes its time to fade: by distance, but never in less than SONG_OUT seconds.
func _song(key: String, behind: float, speed: float, dt: float) -> float:
	var half: float = SONGS[key].half
	var past: float = behind - SONGS[key].middle # Negative: still to come.
	if song_from <= 0.0:
		var reach := half + clampf(speed * SONG_IN - 20.0, 90.0, 300.0)
		if past < -reach or past > half: return 0.0
		song_from = maxf(-past, half + 1.0)
		song_to = 0.0
		song_left = 0.0
		voices.song.stream = songs[key]
		voices.song.volume_db = -60.0
		voices.song.play(SONGS[key].from)
	if past <= half:
		var near := clampf((song_from + past) / (song_from - half), 0.0, 1.0)
		return 0.08 + 0.92 * pow(near, 1.7)
	if song_to <= 0.0: song_to = half + clampf(speed * SONG_OUT, 60.0, 190.0)
	song_left += dt
	var rest := maxf(1.0 - (past - half) / (song_to - half), 1.0 - song_left / SONG_OUT)
	if rest <= 0.0: song_from = 0.0
	return 0.0 if rest <= 0.0 else 0.03 + 0.97 * pow(rest, 1.7)

## The club in Berlin, and the GO at home: the yacht near Ghent, the château near Roubaix, the chalet in the Ardennes.
func _music(ride: Node, dt: float) -> void:
	var song := 0.0
	var party := _party(ride, ride.route.locate(ride.progress, ride.way)) if ride.outside else []
	if not party.is_empty():
		song = _song(party[0], party[1], ride.speed, dt)
		if party[0] == "club" and song > 0.0 and voices.song.playing: ride.capital.life.follow_song(voices.song.get_playback_position())
	if song <= 0.0: song_from = 0.0 # Also when you leave town halfway.
	hush = 1.0 - SONG_HUSH * song
	_level("song", song, dt)

## The hum of a city at night, Leo and the bear.
func _berlin(ride: Node, dt: float) -> void:
	var hum := 0.0
	if ride.outside and ride.place == "berlin_city":
		var here: Dictionary = ride.route.locate(ride.progress, ride.way)
		if ride.route.roads[here.road].section(here.s).key != "tunnel": hum = 0.10
		for item in ride.heard: if item in ["roar", "near", "bear", "bronze"]: _once(EVENTS[item][0], EVENTS[item][1])
	_level("city", hum, dt)

func _once(key: String, level: float) -> void:
	voices[key].volume_db = level
	voices[key].play()

func horn(level := -11.0) -> void:
	if not enabled: return
	voices.horn.volume_db = level
	voices.horn.play()

func crossing(on: bool) -> void: ringing = on

## In the recording the train reaches the rails after six seconds.
func train(seconds: float) -> void:
	if enabled: train_in = maxf(0.0, seconds - 6.0)

## Another shirt, another world.
func twinkle() -> void:
	if not enabled: return
	voices.twinkle.volume_db = -9.0
	voices.twinkle.play()

## The floor of Ghent slides open.
func rumble() -> void:
	if not enabled: return
	voices.cobbles.pitch_scale = 0.4
	voices.cobbles.volume_db = -5.0
	voices.cobbles.play()

func bell() -> void:
	if enabled: voices.bell.play()

func cheer() -> void:
	if enabled: voices.crowd.volume_db = -1.0

func silence() -> void:
	ringing = false
	train_in = INF
	song_from = 0.0
	hush = 1.0
	for key in voices: voices[key].stop()
