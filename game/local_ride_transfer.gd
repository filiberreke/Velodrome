extends RefCounted
## Explicitly copy a local player's trainer rides into one private account.
## Publish metadata last so an interrupted copy can be retried safely.

const Storage := preload("res://player_storage.gd")
const Store := preload("res://activity_store.gd")
const Ride := preload("res://atproto_ride.gd")

static func candidates(source_id: String, account: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not Storage.profiles().has(source_id) or not account.begins_with("did:"): return result
	var source := Store.new()
	source.folder = Storage.profile_root("local", source_id).path_join("activities")
	var directory := DirAccess.open(source.folder)
	if directory == null: return result
	for filename in directory.get_files():
		if not filename.ends_with(".json"): continue
		var entry := source.load_activity(filename.get_basename())
		var owner := str(entry.get("sync_owner", ""))
		if not owner.is_empty() and owner != account: continue
		if Ride.eligible(entry) and FileAccess.file_exists(source.path(str(entry.id), "samples")):
			result.append(entry)
	return result

static func copy_rides(source_id: String, account: String) -> Dictionary:
	var result := {"copied":0, "existing":0, "failed":0}
	var source := Store.new()
	source.folder = Storage.profile_root("local", source_id).path_join("activities")
	var target := Store.new()
	target.folder = Storage.profile_root("atproto", account).path_join("activities")
	target.synced_folder = Storage.shared_path("atproto-imports").path_join(account.sha256_text())
	for original in candidates(source_id, account):
		var id := str(original.id)
		if not target.load_activity("atproto-" + Ride.ride_id(id)).is_empty():
			result.existing += 1
			continue
		if FileAccess.file_exists(target.path(id)) or FileAccess.file_exists(target.path(id) + ".bak"):
			var existing := target.load_activity(id)
			# An ID collision must never overwrite another recording.
			if existing.get("sync_owner") == account and JSON.stringify(Ride.encode(original)) == JSON.stringify(Ride.encode(existing)) \
					and _same_file(source.path(id, "samples"), target.path(id, "samples")):
				result.existing += 1
			else:
				result.failed += 1
			continue
		var copied := true
		for extension in ["samples", "fit"]:
			var from := source.path(id, extension)
			if not FileAccess.file_exists(from): continue
			var to := target.path(id, extension)
			if FileAccess.file_exists(to):
				copied = _same_file(from, to)
			else:
				copied = DirAccess.make_dir_recursive_absolute(to.get_base_dir()) == OK \
					and DirAccess.copy_absolute(from, to + ".transferring") == OK \
					and DirAccess.rename_absolute(to + ".transferring", to) == OK
			if not copied: break
		if not copied:
			result.failed += 1
			continue
		var entry := original.duplicate(true)
		entry.sync_owner = account
		entry["local_transfer_source"] = source_id
		entry["private_sync_requested"] = true
		# Keep ATProto eligibility but do not upload the copied ride to Strava again.
		entry["local_transfer"] = true
		entry.status = "unavailable"
		for key in ["ride_completion_proof", "manual_upload", "needs_auth", "upload_id", "activity_id"]:
			entry.erase(key)
		if target.save(entry): result.copied += 1
		else: result.failed += 1
	return result

static func _same_file(first: String, second: String) -> bool:
	return FileAccess.file_exists(first) and FileAccess.file_exists(second) \
		and FileAccess.get_sha256(first) == FileAccess.get_sha256(second)
