extends SceneTree
const Delta := preload("res://rider_catalog_delta.gd")
const Catalog := preload("res://rider_catalog.gd")
const Store := preload("res://rider_catalog_store.gd")
const Storage := preload("res://player_storage.gd")

func _initialize() -> void: run.call_deferred()

func config(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	assert(cfg.load(path) == OK)
	return cfg

func device(label: String, base: String) -> RefCounted:
	var service := Delta.new()
	service.base_path = base
	service.config_path = "user://catalog-test/%s/riders.cfg" % label
	service.state_path = "user://catalog-test/%s/state.json" % label
	return service

func run() -> void:
	var folder := "user://catalog-test"
	assert(not DirAccess.dir_exists_absolute(folder), "Use an isolated Godot data directory")
	assert(DirAccess.make_dir_recursive_absolute(folder) == OK)
	var base := ConfigFile.new()
	for i in [1, 2]:
		var section := "rider_%02d" % i
		for key in {"id":section,"name":"Standard %d" % i,"profile":"tt","country":"belgium","category":"men","cp_factor":1.0,"skin_color":"#998877"}:
			base.set_value(section, key, {"id":section,"name":"Standard %d" % i,"profile":"tt","country":"belgium","category":"men","cp_factor":1.0,"skin_color":"#998877"}[key])
	var base_path := folder.path_join("base.cfg")
	assert(base.save(base_path) == OK)
	var first = device("first", base_path)
	var second = device("second", base_path)
	assert(first.snapshot().is_empty() and second.snapshot().is_empty(), "Untouched catalogues send zero riders")
	var local := config(first.config_path)
	local.set_value("rider_01", "name", "My rider")
	local.set_value("rider_01", "cp_factor", 1.15)
	local.set_value("rider_01", "portrait_path", "/private/local/portrait.png")
	local.set_value("rider_01", "skinsuit_png", "/private/local/skinsuit.png")
	assert(local.save(first.config_path) == OK)
	var changes: Dictionary = first.snapshot()
	assert(changes.size() == 1 and not changes.has("error"))
	var patch: Dictionary = changes[Delta.FIELD + "rider_01"]
	assert(patch["values"].size() == 2 and patch.kind == "standard", "Only the two changed fields travel")
	assert(not JSON.stringify(changes).contains("/private") and not JSON.stringify(changes).contains("skin_color"), "No paths or unchanged fields")
	assert(second.apply(patch) and second.apply(patch), "Repeat delivery is idempotent")
	var replica := config(second.config_path)
	assert(replica.get_value("rider_01", "name") == "My rider" and replica.get_value("rider_01", "cp_factor") == 1.15)
	assert(not replica.has_section_key("rider_01", "portrait_path") and not replica.has_section_key("rider_01", "skinsuit_png"))
	assert(config(first.config_path).get_value("rider_01", "skinsuit_png") == "/private/local/skinsuit.png", "Nonportable assets stay intact locally")
	# A custom rider is the only full row; it gets a reserved slot and permanent ID.
	local = config(first.config_path)
	local.set_value("rider_03", "id", "ai_fixture")
	local.set_value("rider_03", "name", "Custom rider")
	local.set_value("rider_03", "profile", "sprinter")
	local.set_value("rider_03", "country", "netherlands")
	assert(local.save(first.config_path) == OK)
	changes = first.snapshot()
	var custom: Dictionary = changes[Delta.FIELD + "ai_fixture"]
	assert(custom.kind == "custom" and second.apply(custom))
	assert(config(first.config_path).get_value("rider_201", "id") == "ai_fixture")
	assert(config(second.config_path).get_value("rider_201", "id") == "ai_fixture", "Custom slots start above 200")
	# Deletion and returning to default travel as small explicit operations.
	local = config(first.config_path)
	local.erase_section("rider_02")
	local.set_value("rider_01", "name", "Standard 1")
	local.set_value("rider_01", "cp_factor", 1.0)
	assert(local.save(first.config_path) == OK)
	changes = first.snapshot()
	var reset: Dictionary = changes[Delta.FIELD + "rider_01"]
	assert(reset["values"].is_empty() and reset.cleared.is_empty(), "Reset sends no bundled values")
	assert(second.apply(reset) and second.apply(changes[Delta.FIELD + "rider_02"]))
	assert(not config(second.config_path).has_section("rider_02"))
	assert("rider_02" in config(second.config_path).get_value("catalog", "retired_rider_ids"))
	# New standard riders and updated defaults need no upload and cannot take custom slots.
	base.set_value("rider_01", "name", "Updated standard")
	base.set_value("rider_200", "id", "rider_200")
	base.set_value("rider_200", "name", "New standard")
	base.set_value("rider_200", "profile", "tt")
	assert(base.save(base_path) == OK)
	changes = first.snapshot()
	assert(not changes.has(Delta.FIELD + "rider_200"))
	assert(config(first.config_path).get_value("rider_200", "name") == "New standard")
	assert(config(first.config_path).get_value("rider_01", "name") == "Updated standard", "Unmodified fields follow newer bundled defaults")
	assert(second.snapshot() == changes, "Different devices settle on the same override set")
	assert(config(first.config_path).get_value("rider_201", "id") == "ai_fixture")
	# Recover the two-file commit if interrupted between journal and configuration writes.
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(second.state_path))
	state.pending = config(second.config_path).encode_to_text()
	assert(second._write(second.state_path, JSON.stringify(state)))
	assert(DirAccess.remove_absolute(second.config_path) == OK)
	assert(not second.snapshot().has("error") and config(second.config_path).has_section("rider_201"))
	# Reject data outside the portable schema.
	var bad := Delta.empty_delta("rider_01")
	bad["values"] = [{"key":"portrait_path", "text":"/private/secret"}]
	assert(not second.apply(bad))
	bad["values"] = [{"key":"skinsuit_png", "text":"../../private/secret"}]
	assert(not second.apply(bad))
	bad["values"] = [{"key":"name", "text":"A"}, {"key":"name", "text":"B"}]
	assert(not second.apply(bad))
	# Existing low-numbered custom slots move without changing IDs or appearance defaults.
	var legacy := ConfigFile.new()
	legacy.set_value("rider_50", "id", "ai_legacy")
	legacy.set_value("rider_50", "name", "Legacy")
	assert(Delta.relocate_custom(legacy))
	assert(not legacy.has_section("rider_50") and legacy.get_value("rider_201", "id") == "ai_legacy")
	assert(legacy.get_value("rider_201", "profile") == "sprinter")
	assert(not Delta.relocate_custom(legacy), "Slot migration is idempotent")
	var old_standard := ConfigFile.new()
	old_standard.set_value("rider_200", "id", "omnium_gbr_200")
	old_standard.set_value("rider_200", "name", "My retained standard edit")
	assert(Delta.relocate_custom(old_standard))
	assert(not old_standard.has_section("rider_200") and old_standard.get_value("rider_130", "id") == "omnium_gbr_200")
	assert(old_standard.get_value("rider_130", "name") == "My retained standard edit", "Existing standard IDs and user changes survive slot relocation")
	# Separate ATProto accounts have independent catalogue files.
	assert(Storage.activate("atproto", "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"))
	var store := Store.new()
	store.reload()
	var added := store.add_rider(store.config, {"name":"New custom", "profile":"tt", "country":"belgium"})
	assert(added.error.is_empty())
	var own := Catalog.entries(store.config).filter(func(row): return row.id == added.id)
	assert(own.size() == 1 and own[0].slot >= 201)
	assert(Storage.activate("atproto", "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb"))
	store.reload()
	assert(not Catalog.entries(store.config).any(func(row): return row.id == added.id), "Other DID sees its own catalogue")
	var client := preload("res://account_sync.gd").new()
	client.config_path = Storage.shared_path("catalog-client.cfg")
	client.active_profile_did = "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb"
	var published := Delta.empty_delta("rider_01")
	published["values"] = [{"key":"name", "text":"From another device"}]
	var another := Delta.empty_delta("rider_02")
	another["values"] = [{"key":"name", "text":"Second remote rider"}]
	client.status = {"paused":false, "spaceReady":true, "syncing":false, "configuration":{
		Delta.FIELD + "rider_01":{"value":published, "basis":["11111111-1111-4111-8111-111111111111"]},
		Delta.FIELD + "rider_02":{"value":another, "basis":["22222222-2222-4222-8222-222222222222"]}}}
	client._sync_configuration(client.did(), [])
	assert(not FileAccess.file_exists("user://config/riders_config.cfg"), "Catalogue sync requires its own opt-in")
	client.enable_catalog()
	client._sync_configuration(client.did(), [])
	store.reload()
	assert(store.config.get_value("rider_01", "name") == "From another device", "New device discovers remote catalogue groups")
	assert(client.local.get_value("outbox", client.did(), []).is_empty(), "Receiving overrides does not echo them back")
	assert(store.save_rider(store.config, 1, "rider_01", {"name":"Edited one"}).is_empty())
	assert(store.save_rider(store.config, 2, "rider_02", {"name":"Edited two"}).is_empty())
	client._sync_configuration(client.did(), [])
	var pending: Array = client.local.get_value("outbox", client.did(), [])
	assert(pending.size() == 2, "Separate riders can enter the persistent outbox together")
	client._sync_configuration(client.did(), pending)
	assert(client.local.get_value("outbox", client.did(), []).size() == 2, "A pending change blocks only its own rider")
	assert(not client.configuration_enabled(), "Catalogue consent does not enable unrelated profile settings")
	client.active_profile_did = "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa"
	assert(not client.catalog_enabled(), "Catalogue consent belongs to the selected DID")
	client.free()
	var output := OS.get_environment("VELODROME_TEST_CATALOG_MANIFEST")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		assert(file != null)
		file.store_string(JSON.stringify(changes))
		file.close()
	Storage.clear_selection()
	print("PASS catalogue deltas, defaults update, custom slots, deletions, reset, journal recovery, assets and account isolation")
	quit()
