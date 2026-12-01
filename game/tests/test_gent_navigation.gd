extends SceneTree
var failures:=0
func check(ok:bool,message:String)->void:
	if not ok:failures+=1;push_error(message)
func _initialize()->void:call_deferred("run")
func run()->void:
	var game := preload("res://tests/arena_roof_test_game.gd").new()
	root.add_child(game)
	game.set_physics_process(false)
	await process_frame
	var menu = game.setup_panel
	menu.show_hub()
	check(menu.hub_page.find_child("GentVenuePreview", true, false) == null, "Main menu has no Gent preview shortcut")
	check(game.venue.id == "velodrome", "Race default stays Vélodrome")
	menu.show_choices()
	menu.select_mode(0)
	check(menu.venue_picker.is_visible_in_tree() and menu.venue_picker.tiles.has("gent"), "Race setup offers the Gent venue")
	if menu.venue_picker.tiles.has("gent"):
		menu.venue_picker.tiles.gent.button.pressed.emit()
		check(menu.venue_id == "gent", "The stadium picker selects Gent")
		game._confirm_start()
		check(game.venue.id == "gent", "The race starts in Gent")
	game.free()
	print("GENT_NAVIGATION_OK" if failures==0 else "GENT_NAVIGATION_FAILED")
	quit(0 if failures==0 else 1)
