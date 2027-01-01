extends Node
## One persistent queue for races, training and manual uploads from saved results.
signal changed(id: String)
signal status_changed(message: String)
const Store := preload("res://activity_store.gd")
const InputMode := preload("res://ride_input.gd")
var store := Store.new()
var client: Node
var auto_upload := false
var busy := false
var manual: Array[String] = []
var settings := ConfigFile.new()
var settings_path := "user://activity_settings.cfg"
var elapsed := 0.0

func _ready() -> void:
	client = preload("res://strava_client.gd").new()
	add_child(client)
	client.status_changed.connect(func(message: String): status_changed.emit(message))
	load_player_profile()

func suspend_player_profile() -> void:
	set_process(false)
	manual.clear()
	settings.clear()
	auto_upload = false
	store = Store.new()
	client.tokens.clear()
	client.upload_path = ""
	if is_instance_valid(client.pending_dialog): client.pending_dialog.queue_free()

func load_player_profile() -> void:
	store = Store.new()
	settings.clear()
	settings.load(settings_path)
	auto_upload = bool(settings.get_value("strava", "auto_upload", false))
	manual.clear()
	client.load_profile_tokens()
	migrate_training()
	migrate_omniums(preload("res://omnium/omnium_store.gd").new().load_state())
	for entry in store.all():
		if entry.get("status") == "submitting":
			entry.status = "uncertain"
			store.save(entry)
		elif entry.get("status") == "unavailable" and not entry.get("partial", false) and entry.get("final", true) \
				and not entry.get("synced_activity", false) and not entry.get("local_transfer", false) and InputMode.trainer(entry) \
				and FileAccess.file_exists(store.path(str(entry.id), "fit")):
			entry.status = "pending"
			store.save(entry)
	store.prepare_power_records.call_deferred()

func set_auto_upload(enabled: bool) -> void:
	settings.set_value("strava", "auto_upload", enabled)
	if settings.save(settings_path) != OK:
		status_changed.emit(tr("ACTIVITY_SAVE_FAILED")); return
	auto_upload = enabled
	elapsed = 60.0

func capture(metadata: Dictionary, samples: Array[Dictionary], gps: bool = true, historical: bool = false) -> String:
	if metadata.get("demo", false): return ""
	var sync_client := get_node_or_null("/root/AccountSync")
	if sync_client != null and not sync_client.did().is_empty():
		var existing := store.load_activity(str(metadata.id))
		if existing.is_empty(): metadata["sync_owner"] = sync_client.did()
		var first_finish: bool = existing.is_empty() or not existing.get("final", true)
		if not historical and metadata.get("final", true) and first_finish:
			if not existing.has("sync_owner"): metadata["sync_owner"] = sync_client.did()
			var proof: String = sync_client.ride_completion_proof()
			if not proof.is_empty(): metadata["ride_completion_proof"] = proof
	var entry := store.capture(metadata, samples, gps)
	if entry.is_empty():
		status_changed.emit(tr("ACTIVITY_SAVE_FAILED")); return ""
	changed.emit(str(entry.id))
	elapsed = 60.0
	return str(entry.id)

func capture_training(activity: Dictionary, virtual: bool = false, final: bool = true, keep_training: bool = false, historical: bool = false) -> String:
	if activity.get("demo", false) and not historical: return ""
	var id := str(activity.get("id", ""))
	if store.path(id).is_empty(): return ""
	var existing := store.load_activity(id)
	if existing.get("training_history", false) and (historical or existing.get("final", true)): return id
	var samples: Array[Dictionary] = []
	for sample in activity.get("samples", []):
		if sample is Dictionary and sample.has("time_s"): samples.append(sample)
	var metadata := activity.duplicate()
	metadata.erase("samples")
	metadata["kind"] = str(activity.get("kind", "derny"))
	metadata["training_title"] = str(activity.get("title", ""))
	metadata["training_history"] = true
	metadata["trainer_virtual"] = bool(activity.get("trainer_virtual", false)) or virtual
	metadata["final"] = final
	metadata["power_source"] = str(activity.get("power_source", "manual" if metadata.trainer_virtual else "unknown"))
	if not historical:
		if existing.has("analysis_references"):
			metadata["analysis_references"] = existing.analysis_references
		elif not metadata.has("analysis_references"):
			metadata["analysis_references"] = preload("res://player_profile.gd").new().analysis_references()
	metadata["export_only"] = final and not historical
	metadata["fit_eligible"] = final and InputMode.trainer(metadata) and not historical and not activity.get("partial", false)
	var venues := preload("res://venues/venue_catalog.gd")
	if not historical and not str(activity.get("venue_id", "")).is_empty(): metadata["location"] = venues.location(str(activity.get("venue_id", "")))
	metadata.merge(preload("res://training_activity_metadata.gd").build(activity), true)
	if keep_training and not samples.is_empty() and not existing.is_empty() and (historical or existing.status != "unavailable"):
		if not store.save_samples(id, samples): return ""
		existing.erase("best_power_w_version")
	if not existing.is_empty():
		existing.merge(metadata)
		if existing.status == "unavailable" and not historical:
			metadata.merge(store.Metrics.summary(samples))
			existing.merge(metadata, true)
		elif historical:
			existing.merge(store.Metrics.summary(samples))
		if not store.save(existing): return ""
		if historical:
			changed.emit(id)
			return id
	return capture(metadata, samples, true, historical)

func migrate_training(source_folder: String = "user://training_sessions") -> void:
	var directory := DirAccess.open(source_folder)
	if directory == null: return
	var legacy := preload("res://training_store.gd").new()
	legacy.folder = source_folder
	for filename in directory.get_files():
		if not filename.ends_with(".json"): continue
		var id := filename.get_basename()
		if store.indexed_folder == store.folder and store.index.get(id, {}).get("training_history", false): continue
		var activity := legacy.load_legacy(id)
		if activity.is_empty(): continue
		activity["id"] = id
		capture_training(activity, false, bool(activity.get("final", true)), true, true)

func migrate_omniums(state: Dictionary) -> void:
	var catalog := preload("res://performance_catalog.gd")
	var records := preload("res://activity_records.gd")
	var tournaments: Array = state.get("archive", []).duplicate()
	if not state.get("active", {}).is_empty(): tournaments.append(state.active)
	var refs := {}
	for activity in store.all():
		if activity.get("kind") != "race" or str(activity.get("attempt_id", "")).is_empty(): continue
		refs[str(activity.get("omnium_id", "")) + "/" + str(activity.attempt_id)] = str(activity.id)
	for tournament in tournaments:
		var player := ""
		for rider in tournament.get("riders", []):
			if rider.get("is_player", false): player = str(rider.id)
		if player.is_empty(): continue
		for i in range(tournament.get("results", []).size()):
			var result: Dictionary = tournament.results[i]
			var mode: int = catalog.OMNIUM_MODES.get(result.get("discipline"), -1)
			var rank: int = result.get("order", []).find(player) + 1
			if mode < 0 or rank <= 0: continue
			var id := records.omnium_activity_id(tournament, result, i)
			id = refs.get(str(tournament.id) + "/" + str(result.get("attempt_id", "")), id)
			var entry := store.load_activity(id)
			if entry.get("result_final", false): continue
			var details := {"rank":rank}
			if mode != 2 and result.get("finish_times", {}).has(player):
				details.finish_seconds = result.finish_times[player]
			if mode in [0, 1, 8] and result.get("lap_credits", {}).has(player):
				details.lap_credit = result.lap_credits[player]
			if mode in [1, 8] and result.get("points", {}).has(player):
				details.points = result.points[player]
			var metadata := {"id":id, "kind":"race", "race_mode":mode, "discipline":result.discipline,
				"omnium_id":str(tournament.id), "attempt_id":str(result.get("attempt_id", "")),
				"format":str(tournament.get("format", "")), "difficulty":tournament.get("strength"),
				"venue_id":result.get("venue_id", tournament.get("venue_id", "")), "geometry_version":result.get("geometry_version", 1),
				"participants":tournament.riders.size(), "ended_unix":result.get("finished_unix", 0),
				"result":details, "result_final":true}
			if metadata.difficulty == null: metadata.erase("difficulty")
			if entry.is_empty():
				metadata.fit_eligible = false
				store.capture(metadata, [], false)
			else:
				entry.merge(metadata)
				entry.result = details
				entry.result_final = true
				store.save(entry)

func finish_race(id: String, result: Dictionary, description: String) -> bool:
	var entry := store.load_activity(id)
	if entry.is_empty(): return false
	if entry.get("result_final", false): return true
	if entry.get("result", {}).has("eliminated_at_s"):
		result["eliminated_at_s"] = entry.result.eliminated_at_s
	entry.result = result
	entry.result_final = true
	entry.description = description
	return _checkpoint(entry)

## A copy from another computer never goes by itself, but the rider may ask for it: that computer
## may not have had Strava. Strava recognises the same FIT if it did get there after all.
func can_upload(entry: Dictionary) -> bool:
	return not entry.is_empty() and not entry.get("demo", false) and not entry.get("synced_test_activity", false) and not entry.get("local_transfer", false) and entry.get("final", true) and entry.get("status") != "uploaded" and FileAccess.file_exists(store.path(str(entry.get("id", "")), "fit"))

## Without an account the wish is saved with the ride; it goes as soon as Strava is connected.
## `connect_now` = false: only save it, for instance on leaving a tournament.
func request_upload(id: String, connect_now: bool = true) -> void:
	var entry := store.load_activity(id)
	if entry.get("status") == "uploaded":
		status_changed.emit(tr("ACTIVITY_UPLOADED")); return
	if not can_upload(entry):
		status_changed.emit(tr("ACTIVITY_NO_DATA") if entry.is_empty() or not FileAccess.file_exists(store.path(id, "fit")) else tr("ACTIVITY_UNAVAILABLE")); return
	var account: bool = client.has_account()
	var able: bool = account and not entry.get("needs_auth", false)
	if manual.has(id) and able:
		status_changed.emit(tr("ACTIVITY_UPLOAD_QUEUED")); return
	if busy and client.upload_path == store.path(id, "fit"):
		status_changed.emit(tr("ACTIVITY_UPLOADING")); return
	# A saved FIT can be uploaded explicitly even when excluded from auto-upload.
	if entry.status == "unavailable" or not account and entry.status == "failed": entry.status = "pending"
	entry["manual_upload"] = true
	if not store.save(entry):
		status_changed.emit(tr("ACTIVITY_SAVE_FAILED")); return
	if account and not manual.has(id): manual.append(id)
	changed.emit(id)
	status_changed.emit(tr("ACTIVITY_UPLOAD_QUEUED" if account else "ACTIVITY_WAITS_FOR_ACCOUNT"))
	if not able and connect_now: client.reconnect()
	elapsed = 60.0

func _process(delta: float) -> void:
	elapsed += delta
	if busy or elapsed < 30.0: return
	elapsed = 0.0
	_run_next()

func _checkpoint(entry: Dictionary) -> bool:
	var latest := store.load_activity(str(entry.id))
	if latest.get("result_final", false) and not entry.get("result_final", false):
		for key in ["result", "result_final", "description"]: entry[key] = latest[key]
	var saved := store.save(entry)
	if saved: changed.emit(str(entry.id))
	else: status_changed.emit(tr("ACTIVITY_SAVE_FAILED"))
	return saved

func _run_next() -> void:
	if busy or client.working or is_instance_valid(client.pending_dialog): return
	if not client.has_account(): return
	var entry := {}
	while not manual.is_empty() and entry.is_empty(): entry = store.load_activity(manual.pop_front())
	if entry.is_empty():
		for snapshot in store.all():
			if not auto_upload and not snapshot.get("manual_upload", false): continue
			if snapshot.status not in ["pending", "processing", "uncertain", "retry"]: continue
			var candidate := store.load_activity(snapshot.id)
			if candidate.get("status") in ["pending", "processing", "uncertain", "retry"] and float(candidate.get("retry_at", 0)) <= Time.get_unix_time_from_system():
				if entry.is_empty() or float(candidate.get("retry_at", 0)) < float(entry.get("retry_at", 0)):
					entry = candidate
	if entry.is_empty() or entry.status == "uploaded": return
	busy = true
	status_changed.emit(tr("ACTIVITY_UPLOADING"))
	await client.archive_step(entry, store.path(str(entry.id), "fit"), _checkpoint)
	busy = false
	status_changed.emit(tr("ACTIVITY_RECONNECT") if entry.get("needs_auth", false) else tr("ACTIVITY_" + str(entry.status).to_upper()))
