extends Node
## Ambient sound along the way; synthesised by source_blender/roubaix_tour/make_sounds.py.
## Off: display_settings.cfg, section [sound], tour_ambience=false.
const FOLDER := "res://assets/roubaix_tour/"
var voices := {}
var enabled := true
var next_horn := 18.0

func _ready() -> void:
	name = "TourSound"
	var cfg := ConfigFile.new()
	preload("res://config_paths.gd").load_user(cfg, "display_settings.cfg")
	enabled = bool(cfg.get_value("sound", "tour_ambience", true))
	for item in [["cobbles", true], ["crowd", true], ["helicopter", true], ["rain", true], ["horn", false]]:
		var voice := AudioStreamPlayer.new()
		voice.name = item[0]
		var stream := load(FOLDER + item[0] + ".wav") as AudioStreamWAV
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
		var here: Dictionary = ride.route.locate(ride.progress, ride.hell)
		var crr: float = ride.route.crr(here.road, here.s)
		rough = clampf(crr / 0.012, 0.0, 1.0) * clampf(ride.speed / 7.0, 0.0, 1.0)
		var key: String = ride.route.roads[here.road].section(here.s).key
		crowd = {"gate": 0.5, "forecourt": 0.5, "verdun": 0.34, "schuman": 0.15, "lannoy": 0.2, "crupelandt": 0.55, "maufait": 0.55, "salengro": 0.36, "entry": 0.55, "fields": 0.10, "arbre": 0.34, "arenberg": 0.36}.get(key, 0.2)
		rotor = 0.10
		next_horn -= dt
		if next_horn <= 0.0:
			next_horn = randf_range(35.0, 70.0)
			if ride.convoy.car.node.visible: horn(-16.0)
		voices.cobbles.pitch_scale = clampf(ride.speed / 9.0, 0.45, 1.7)
	elif ride.stadium_full: crowd = 0.55 if not ride.finale.is_empty() else 0.22
	_level("cobbles", rough * 0.42, dt)
	_level("crowd", crowd, dt)
	_level("helicopter", rotor, dt)
	_level("rain", ride.air.amount * 0.30, dt)

func horn(level := -11.0) -> void:
	if not enabled: return
	voices.horn.volume_db = level
	voices.horn.play()

func bell() -> void:
	if enabled: voices.bell.play()

func cheer() -> void:
	if enabled: voices.crowd.volume_db = -1.0

func silence() -> void:
	for key in voices: voices[key].stop()
