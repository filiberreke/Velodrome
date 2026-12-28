extends SceneTree
## Saved track trainings open in the shared history, limited to the track.
var failures := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	root.size = Vector2i(1920, 1080)
	var menu = preload("res://race_menu.gd").new()
	root.add_child(menu)
	var store = root.get_node("ActivityUploads").store
	store.folder = "user://test_piste_history_%d" % Time.get_ticks_usec()
	var kinds := ["derny", "madison", "free_ride", "flying_start", "take_lap"]
	for kind in kinds+["ftp_test", "erg_workout"]:
		var activity := {"version":1, "id":"history-"+kind, "kind":kind, "title":kind, "started_unix":1794800000+kinds.find(kind)*1000, "duration_s":120.0, "distance_m":1000.0, "final":true, "samples":[]}
		for i in range(120): activity.samples.append({"time_s":float(i), "distance_m":i*8.0, "power_w":150.0})
		if kind == "madison": activity.exchanges = [{"number":1, "player_role":"giver", "success":true, "score":88, "reason":""}, {"number":2, "player_role":"receiver", "success":false, "score":0, "reason":"Te laat"}]
		check(menu.training_store.save(activity), "Save "+kind)
	menu.show_piste_training()
	menu.show_training_history()
	var page = menu.performance_page
	check(menu.page == 20 and page.entries.size() == kinds.size() and page.entries.all(func(entry): return entry.kind in kinds), "Only the trainings on the track")
	check(page.back_button.text == "TRAINING_HISTORY_TRACK_TRAINING", "Back leads to the track trainings")
	for kind in kinds:
		page.show_detail(store.load_activity("history-"+kind), null, true)
		check(page.dashboard != null and page.dashboard.is_visible_in_tree(), kind+" opens its analysis")
		page.dashboard._open_tab(3)
		if kind == "madison":
			var table = page.dashboard.tabs[3].find_children("*", "VBoxContainer", true, false).filter(func(node): return node.has_method("show_exchanges"))[0]
			check(table.get_child_count() == 4 and table.get_child(3).get_child(4).text == "Te laat", "Every exchange keeps its result and reason")
		menu.bridge_action("B")
		check(page.listing.visible and menu.page == 20, kind+" returns to the list")
	menu.bridge_action("B")
	check(menu.page == 11, "The list returns to the track trainings")
	for kind in kinds:
		if kind == "derny": menu.show_derny()
		elif kind == "madison": menu.show_madison_training()
		else: menu.show_piste_exercise(kind)
		menu.show_piste_help()
		check(menu.piste_help_page.topic == kind, "Help of "+kind)
		for part in ["GOAL", "HOW", "TIPS"]:
			var key: String = menu.piste_help_page._key_for(part, kind)
			check(TranslationServer.translate(key) != key, "Text for "+key)
		menu.bridge_action("B")
		check(not menu.piste_help_page.visible, "Back from the help of "+kind)
	menu.show_piste_training()
	menu.show_piste_help()
	check(menu.piste_help_page.topic.is_empty(), "From the menu: all trainings")
	menu.bridge_action("B")
	var strava: String = preload("res://training_activity_metadata.gd").build({"kind":"madison", "successes":7, "attempts":10, "mean_power_w":210.0}).description
	check(strava.contains("7") and strava.contains("10") and not strava.contains("Peloton"), "Strava tells the exchanges: "+strava)
	menu.show_erg_history()
	check(page.entries.size() == 2 and page.scope == "erg", "ERG keeps its own list")
	menu.show_activity_history("rides")
	check(page.entries.size() == kinds.size()+2 and page.scope.is_empty(), "My Activities still shows every ride")
	menu.free()
	print("PISTE_HISTORY failures=", failures)
	quit(0 if failures == 0 else 1)
