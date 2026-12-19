extends SceneTree
const Manager := preload("res://omnium/omnium_manager.gd")
const Tempo := preload("res://omnium/omnium_tempo_controller.gd")
class Race extends "res://main.gd":
	func _ready() -> void: set_physics_process(false)
	func _spawn_peloton() -> void: pass
	func _take_finish_photo(_winner: int) -> void: pass
	func _record_ai_performances() -> void: pass
	func _capture_demo_fit_sample() -> void: pass
	func _capture_player_demo_fit_sample(_force: bool = false) -> void: pass
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var uploads := root.get_node("ActivityUploads")
	var original_folder: String = uploads.store.folder
	uploads.auto_upload = false
	uploads.store.folder = "user://omnium_tempo_dropout_" + str(Time.get_ticks_usec())
	var manager := Manager.new(); manager.store.folder = "user://omnium_tempo_completion_" + str(Time.get_ticks_usec())
	var riders: Array = []; var ids: Array = []
	for i in range(8):
		var id := "rider_" + str(i); ids.append(id)
		riders.append({"id":id,"name":id,"country":str(i),"profile":0 if i == 0 else 1,"is_player":i == 0})
	var now := int(Time.get_unix_time_from_system())
	assert(manager.create(riders,"short",80,now))
	var attempt := manager.begin_attempt(now)
	assert(manager.finish_attempt(attempt.id,{"discipline":"scratch","order":ids},{},now))
	var game := Race.new(); root.add_child(game)
	game.omnium_race = Tempo.new(); game.omnium_race.manager = manager
	game.omnium_race.attempt = manager.begin_attempt(now)
	game.omnium_race.context = manager.state.active.duplicate(true)
	game.race_mode = 8; game.rider_count = 8; game.race_laps = 20
	game._configure_peloton(); game._finish_neutral_start()
	# A short trainer outage leaves a sparse marker even after recovery.
	game.trainer_seen = true; game.recording_active = true; game.ride_power_mask = 1
	game.ride_start_unix = now - 100; game.ride_activity_id = "tempo_dropout"
	game.ride_records.append({"time_s":0.0,"distance_m":0.0,"power_w":0.0,
		"trainer_speed_kmh":0.0,"game_speed_kmh":0.0,"cadence_rpm":0.0,"lane":1,"draft_pct":0.0})
	game.clock = 90; game.distances[0] = 4500; game.speeds[0] = 12
	game._begin_dropout(game._now_s())
	var gap_distance: String = "%.3f" % game._training_distance()
	assert(game.ride_records.size() == 2 and game.ride_records[1].power_held)
	assert(not game.ride_records[1].has("power_w") and not game.ride_records[1].has("cadence_rpm"))
	game.dropout_since = -1.0; game.watts = 275; game.cadence = 85; game.trainer_speed_kmh = 40
	game.ride_records.append({"time_s":95.0,"distance_m":4750.0,"power_w":275.0,
		"trainer_speed_kmh":40.0,"game_speed_kmh":43.2,"cadence_rpm":85.0,"lane":2,"draft_pct":10.0,"heart_rate_bpm":144})
	game.clock = 100; game.finished = true; game.finish_times[0] = 99; game.distances[0] = 5000
	var recordings := OS.get_user_data_dir().path_join("recordings")
	assert(DirAccess.make_dir_recursive_absolute(recordings) == OK)
	var existing_csv := DirAccess.get_files_at(recordings)
	game._save_recording("finish")
	assert(game.recording_saved and not game.recording_active and game.ride_completed)
	assert(game.ride_activity_saved == game.ride_activity_id)
	var saved_fit := FileAccess.get_file_as_bytes(uploads.store.path(game.ride_activity_id, "fit"))
	assert(not saved_fit.is_empty())
	var csv_path := ""
	for filename in DirAccess.get_files_at(recordings):
		if filename.ends_with(".csv") and filename not in existing_csv: csv_path = recordings.path_join(filename)
	assert(not csv_path.is_empty())
	var csv := FileAccess.open(csv_path, FileAccess.READ)
	assert(csv.get_csv_line().size() == 9)
	var measured := csv.get_csv_line()
	assert(measured[2] == "0.0" and measured[5] == "0.0") # Real zeros stay zeros.
	var gap := csv.get_csv_line()
	assert(gap.size() == 9 and gap[0] == "90.000" and gap[1] == gap_distance and gap[4] == "43.20")
	for column in [2,3,5,6,7,8]: assert(gap[column].is_empty())
	measured = csv.get_csv_line()
	assert(measured[2] == "275.0" and measured[3] == "40.00" and measured[5] == "85.0")
	assert(measured[6] == "2" and measured[7] == "10.00" and measured[8] == "144")
	assert(csv.get_csv_line()[0] == "99.000")
	csv.close()
	game._export_strava_tcx()
	assert(not game.strava_export_path.is_empty())
	var trackpoints := FileAccess.get_file_as_string(game.strava_export_path).split("<Trackpoint>")
	assert(trackpoints.size() == 5)
	assert(trackpoints[1].contains("<ns3:Watts>0</ns3:Watts>") and trackpoints[1].contains("<Cadence>0</Cadence>"))
	assert(not trackpoints[2].contains("<ns3:Watts>") and not trackpoints[2].contains("<Cadence>"))
	assert(trackpoints[2].contains("<ns3:Speed>12.000</ns3:Speed>"))
	assert(trackpoints[3].contains("<ns3:Watts>275</ns3:Watts>") and trackpoints[3].contains("<Cadence>85</Cadence>"))
	var ordering: Array = []
	for i in range(8): ordering.append(i)
	for lap in range(5,20):
		game.tempo_rules.sprints.append({"lap":lap,"seconds":float(lap),"order":ordering.duplicate(),"times":[1,2,3,4,5,6,7,8],"awards":[1,0,0,0,0,0,0,0]})
	game.tempo_rules.points[0] = 16
	game.tempo_rules.sprints.append({"lap":20,"seconds":99.0,"order":[0],"times":[99.0],"awards":[1]})
	game.tempo_rules.finish_clock = 99; game.tempo_rules.last_sprint_clock = 99
	for i in range(1,8):
		game.distances[i] = 4760 + i; game.speeds[i] = 12; game.tempo_rules.credits[i] = -1
	game.finish_overlay = ColorRect.new(); game.add_child(game.finish_overlay)
	game._refresh_fullscreen_results()
	assert(game.results_completion.active)
	for frame in range(5000):
		await process_frame
		if not game.results_completion.active: break
	assert(game._all_riders_finished() and game.tempo_rules.complete())
	assert(game.omnium_race.committed and manager.state.active.results.size() == 2)
	assert(manager.state.active.results[1].sprints.size() == 16)
	assert(manager.state.active.results[1].sprints[-1].order.size() == 8)
	assert(manager.state.active.results[1].activity_id == game.ride_activity_id)
	assert(FileAccess.get_file_as_bytes(uploads.store.path(game.ride_activity_id,"fit")) == saved_fit)
	assert(not game.ride_records[1].has("power_w")) # Export must preserve the marker.
	assert(manager.state.active.energy.size() == 7)
	assert(game.finish_times[0] == 99 and game.distances[0] == 5000 and game.tempo_rules.points[0] == 16)
	DirAccess.remove_absolute(csv_path)
	DirAccess.remove_absolute(game.strava_export_path)
	game.omnium_race.clear(); game.free()
	for filename in DirAccess.get_files_at(uploads.store.folder):
		DirAccess.remove_absolute(uploads.store.folder.path_join(filename))
	DirAccess.remove_absolute(uploads.store.folder)
	uploads.store.folder = original_folder
	for suffix in ["state.json", "state.json.bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(manager.store.folder.path_join(suffix)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(manager.store.folder))
	print("PASS Omnium Tempo dropout exports CSV/TCX without fabricated readings; CPU completion preserves FIT and commits full results once")
	quit()
