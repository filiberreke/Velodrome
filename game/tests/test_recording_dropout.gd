extends SceneTree

class Game extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	func _spawn_peloton() -> void: pass

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var uploads := root.get_node("ActivityUploads")
	var original_folder: String = uploads.store.folder
	uploads.auto_upload = false
	uploads.store.folder = "user://race_dropout_" + str(Time.get_ticks_usec())
	var recordings := OS.get_user_data_dir().path_join("recordings")
	assert(DirAccess.make_dir_recursive_absolute(recordings) == OK)
	for mode in [0,1,2,3,4,5,7,8,9]:
		var game := Game.new(); root.add_child(game)
		game.race_mode = mode; game.rider_count = 8; game.race_laps = 20
		game._configure_peloton()
		game.trainer_seen = true; game.start_state = "RACING"; game.recording_active = true
		game.ride_start_unix = 1730000000; game.ride_activity_id = "dropout_%d" % mode
		game.ride_power_mask = 1
		game.ride_records.append({"time_s":0.0,"distance_m":0.0,"power_w":200.0,
			"trainer_speed_kmh":36.0,"game_speed_kmh":36.0,"cadence_rpm":85.0,"lane":1,"draft_pct":0.0})
		game.clock = 5; game.distances[0] = 50; game.speeds[0] = 10
		game._begin_dropout(game._now_s())
		assert(game.ride_records.size() == 2 and not game.ride_records[1].has("power_w"))
		# Finish while the marker is still the latest sample.
		game.clock = 10; game.distances[0] = 100; game.watts = 200; game.cadence = 85
		for i in range(game.rider_count): game.finish_times[i] = 10 + i
		var existing_csv := DirAccess.get_files_at(recordings)
		game._save_recording("elimination" if mode == 2 else "finish")
		assert(game.recording_saved and not game.recording_active and game.ride_completed)
		assert(game.ride_activity_saved == game.ride_activity_id)
		assert(not FileAccess.get_file_as_bytes(uploads.store.path(game.ride_activity_id,"fit")).is_empty())
		game._export_strava_tcx()
		assert(not game.strava_export_path.is_empty())
		DirAccess.remove_absolute(game.strava_export_path)
		for filename in DirAccess.get_files_at(recordings):
			if filename.ends_with(".csv") and filename not in existing_csv:
				DirAccess.remove_absolute(recordings.path_join(filename))
		game.free()
		print("PASS race mode %d saves CSV, FIT and TCX after a trainer dropout" % mode)
	for filename in DirAccess.get_files_at(uploads.store.folder):
		DirAccess.remove_absolute(uploads.store.folder.path_join(filename))
	DirAccess.remove_absolute(uploads.store.folder)
	uploads.store.folder = original_folder
	quit()
