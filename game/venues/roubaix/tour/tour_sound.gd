extends Node
## Ambient sound along the way; synthesised by source_blender/roubaix_tour/make_sounds.py.
## Only the dog is real: Mies, see source_blender/ardennes/make_bark.py.
## Off: display_settings.cfg, section [sound], tour_ambience=false.
const FOLDER := "res://assets/roubaix_tour/"
const ARDENNES := "res://assets/ardennes/"
const EVENTS := {"truck": ["truck", -9.0], "boar": ["boars", -7.0], "bark": ["bark", -2.0], "bark_home": ["bark_home", -3.5]} ## What happens -> recording and level.
var voices := {}
var enabled := true
var next_horn := 18.0
var ringing := false ## The bell of the level crossing.
var train_in := INF
var raced := false ## The old racing car has been heard.

func _ready() -> void:
	name = "TourSound"
	var cfg := ConfigFile.new()
	preload("res://config_paths.gd").load_user(cfg, "display_settings.cfg")
	enabled = bool(cfg.get_value("sound", "tour_ambience", true))
	for item in [["cobbles", true], ["crowd", true], ["helicopter", true], ["rain", true], ["horn", false], ["twinkle", false], ["crossing", true], ["train", false], ["wind", true], ["waterfall", true], ["racer", false], ["boars", false], ["bark", false], ["bark_home", false], ["truck", false]]:
		var voice := AudioStreamPlayer.new()
		voice.name = item[0]
		var stream := load((ARDENNES if item[0] in ["wind", "waterfall", "racer", "boars", "bark", "bark_home", "truck"] else FOLDER) + item[0] + ".wav") as AudioStreamWAV
		if item[1] and stream != null:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			stream.loop_begin = 0
			stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
		voice.stream = stream
		voice.volume_db = -60.0
		add_child(voice)
		voices[item[0]] = voice
	var ring := AudioStreamPlayer.new()
	ring.name = "bell"
	ring.stream = load("res://assets/audio/last_lap_bell.wav")
	ring.volume_db = -6.0
	add_child(ring)
	voices["bell"] = ring

func _level(key: String, gain: float, dt: float) -> void:
	var voice: AudioStreamPlayer = voices[key]
	var wanted := linear_to_db(maxf(gain, 0.001))
	voice.volume_db = move_toward(voice.volume_db, wanted, dt * 34.0)
	if gain > 0.001 and not voice.playing: voice.play()
	elif gain <= 0.001 and voice.playing and voice.volume_db < -50.0: voice.stop()

func follow(ride: Node, dt: float) -> void:
	if not enabled or dt <= 0.0: return
	var rough := 0.0
	var crowd := 0.0
	var rotor := 0.0
	if ride.outside:
		var here: Dictionary = ride.route.locate(ride.progress, ride.way)
		var crr: float = ride.route.crr(here.road, here.s)
		rough = clampf(crr / 0.012, 0.0, 1.0) * clampf(ride.speed / 7.0, 0.0, 1.0)
		var key: String = ride.route.roads[here.road].section(here.s).key
		crowd = {"gate": 0.5, "forecourt": 0.5, "verdun": 0.34, "schuman": 0.15, "lannoy": 0.2, "crupelandt": 0.55, "maufait": 0.55, "salengro": 0.36, "entry": 0.55, "fields": 0.10, "arbre": 0.34, "arenberg": 0.36, "tunnel": 0.12, "schuman_north": 0.3, "arrival": 0.3, "border": 0.3, "foot": 0.3, "kwaremont": 0.5, "paterberg": 0.6, "koppenberg": 0.6, "nokere": 0.5, "tiegem": 0.35, "drawbridge": 0.25, "city": 0.35, "plaza": 0.55, "ramp": 0.3,
			"river": 0.2, "redoute": 0.6, "rosier": 0.32, "stockeu": 0.55, "faucons": 0.5, "town": 0.5, "circuit": 0.24, "woods": 0.07, "fagnes": 0.07, "plateau": 0.3, "ravel": 0.1, "ambleve": 0.09, "riverside": 0.07, "ravin": 0.07, "bridge": 0.14, "works": 0.24}.get(key, 0.2)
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
	var water := 0.0
	if there:
		var here: Dictionary = ride.route.locate(ride.progress, ride.way)
		var key: String = ride.route.roads[here.road].section(here.s).key
		if key not in ["tunnel", "border"]: wind = {"fagnes": 0.20, "plateau": 0.13, "descent": 0.13}.get(key, 0.05) + (0.13 * ride.air.amount if ride.air.snowing else 0.0)
		if here.road == 0: water = 0.42 * pow(clampf(1.0 - absf(here.s - ride.wallonia.hills.data.marks.fall) / 110.0, 0.0, 1.0), 2.0)
		water = maxf(water, 0.10 * ride.wallonia.nature.murmur(here))
		for item in ride.heard:
			if EVENTS.has(item): _once(EVENTS[item][0], EVENTS[item][1])
		var gap: float = ride.wallonia.life.distance_to_racer(ride)
		if gap == INF: raced = false
		elif not raced and gap > -4.1 * maxf(4.0, ride.wallonia.life.racer.speed - ride.speed): # It passes 3.6 s into the recording.
			raced = true
			_once("racer", -5.0)
	_level("wind", wind, dt)
	_level("waterfall", water, dt)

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
	for key in voices: voices[key].stop()
