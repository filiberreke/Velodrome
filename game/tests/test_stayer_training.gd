extends SceneTree
## Heavy stayer motorbike in the derny training, and the pacer's national kit.
class Game extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)
	func _save_recording(_reason: String) -> void: pass
const StayerVisual := preload("res://stayer_visual.gd")
const DernyVisual := preload("res://derny_visual.gd")
const Session := preload("res://derny_session.gd")
var failures := 0
func _initialize() -> void: call_deferred("run_test")
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func settle() -> void:
	for i in range(5): await process_frame
func shot(filename: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	var folder := ProjectSettings.globalize_path("res://").path_join("../.test-user/stayer-captures").simplify_path()
	DirAccess.make_dir_recursive_absolute(folder)
	root.get_texture().get_image().save_png(folder.path_join(filename + ".png"))

func run_test() -> void:
	root.size = Vector2i(1920,1080)
	await _visual_checks()
	_physics_checks()
	await _training_checks()
	print("test_stayer_training failures: %d" % failures)
	quit(1 if failures > 0 else 0)

func _visual_checks() -> void:
	var pacer := StayerVisual.new()
	root.add_child(pacer)
	await settle()
	check(pacer.animator != null, "Stayer asset has an AnimationPlayer")
	for clip in StayerVisual.CLIPS.values():
		check(pacer.animator.has_animation(clip), "GLB animation available: " + clip)
	check(pacer.jersey != null and pacer.bib != null and pacer.piping != null and pacer.roller_bone >= 0, "Jersey, bib, piping and roller bone found")
	check(pacer.bib.visible and pacer.piping.visible and pacer.jersey.get_surface_override_material(0) == null, "Plain black kit with bib by default")
	check(pacer.set_country_kit("italy") and pacer.jersey.get_surface_override_material(0) is ShaderMaterial, "Short-sleeved kit (coverage alpha) uses the coverage shader")
	check(not pacer.bib.visible and not pacer.piping.visible, "National kit hides bib and piping")
	var drawn: Image = (load("res://assets/riders/national_kits/italy/skinsuit.png") as Texture2D).get_image()
	var worn: Image = pacer._turned_kit("italy").get_image()
	if drawn.is_compressed(): drawn.decompress()
	check(range(180, 256).all(func(x: int) -> bool: return worn.get_pixel(x, 95).is_equal_approx(drawn.get_pixel(435 - x, 95))), "The lettering on the chest of a kit is turned over for the pacer")
	check(pacer.set_country_kit("belgium") and pacer.jersey.get_surface_override_material(0) is StandardMaterial3D, "Opaque kit atlas applies as a texture")
	check(not pacer.set_country_kit("atlantis") and pacer.country_kit == "belgium", "Unknown kit is refused and keeps the current kit")
	pacer.bib_over_kit = true
	check(pacer.set_bib_number(3) and pacer.bib.visible, "Bib can be worn over the national kit")
	var numbered := pacer.bib.get_surface_override_material(0) as StandardMaterial3D
	check(numbered != null and numbered.albedo_texture.resource_path.ends_with("stayer_bib_3.png"), "Bib number texture swaps")
	pacer.bib_over_kit = false
	pacer.set_jacket(true)
	var jacket := pacer.jersey.get_surface_override_material(0) as StandardMaterial3D
	check(jacket != null and jacket.albedo_texture.resource_path == StayerVisual.JACKET_PATH and not pacer.bib.visible and not pacer.piping.visible, "Jacket replaces the kit, without bib")
	pacer.set_jacket(false)
	check((pacer.jersey.get_surface_override_material(0) as StandardMaterial3D).albedo_texture.resource_name.ends_with("belgium/skinsuit.png"), "Taking the jacket off shows the national kit again")
	pacer.bib_over_kit = true
	check(pacer.set_country_kit("") and pacer.jersey.get_surface_override_material(0) == null and pacer.piping.visible, "Empty kit restores the plain kit")
	var start_angle := pacer.roller_angle
	pacer.roller_speed_mps = 10.0
	pacer._process(.1)
	check(absf(pacer.roller_angle - start_angle) > 1.0, "Roller spins when given a surface speed")
	pacer.gesture("speed_up")
	check(pacer.last_gesture == "speed_up" and pacer.animator.current_animation == StayerVisual.CLIPS.speed_up, "Gestures play like on the derny")
	pacer.queue_free()

func _physics_checks() -> void:
	var session := Session.new()
	check(is_equal_approx(Session.draft_reduction(3.0, 0.0), .60), "Derny shelter unchanged")
	session.configure_motor("stayer")
	check(is_equal_approx(session.shelter(session.follow_gap(), 0.0), .75), "Stayer gives up to 75 percent right behind the roller")
	check(session.shelter(10.0, 0.0) > Session.draft_reduction(10.0, 0.0), "Stayer wake reaches further back than the derny's")
	check(session.shelter(3.0, 1.0) == 0.0 and session.shelter(1.2, 0.0) == 0.0, "No shelter beside or overlapping the stayer")
	check(session.follow_gap() < Session.MOTORS.derny.follow_gap, "Rider follows closer: front tyre just behind the roller")
	session.start(0.0, 75)
	check(session.start_speed_kmh == 75, "Stayer start speed up to 80 km/h")
	session.stop("")
	session.configure_motor("derny")
	session.start(0.0, 75)
	check(session.start_speed_kmh == 60, "Derny start speed stays capped at 60 km/h")

func _training_checks() -> void:
	var game := Game.new()
	root.add_child(game)
	game.set_physics_process(false)
	await settle()
	var menu = game.setup_panel
	menu.training_store.folder = "user://test_stayer_archive"
	menu.show_piste_training()
	menu.piste_tiles["derny"].pressed.emit()
	var page = menu.derny_page
	check(not page.heavy_motor_button.disabled, "Heavy motorbike tile is available")
	page.heavy_motor_button.pressed.emit()
	check(page.motor_kind == "stayer" and page.heavy_motor_button.button_pressed and not page.derny_motor_button.button_pressed, "Heavy motorbike is selected")
	check(page.start_speed.max_value == 80 and page.start_button.text == "DERNY_START_STAYER_TRAINING", "Start speed range and button follow the motorbike")
	await shot("stayer_setup")
	page.start_speed.value = 40
	page.begin()
	await settle()
	var scene = game.piste_training
	check(scene != null and scene.active and page.session.phase == "RUNUP", "Stayer training starts with the approach lap")
	check(scene.pilot is StayerVisual and scene.pilot.animator != null, "Stayer pacer replaces the derny")
	check(scene.activity.get("motor", "") == "stayer", "Activity records the motorbike")
	check(scene.pilot.jacket and (scene.pilot.jersey.get_surface_override_material(0) as StandardMaterial3D).albedo_texture.resource_path == StayerVisual.JACKET_PATH, "In the training the pacer wears his red/black jacket")
	scene.advance(.1)
	check(scene.reduction > .74 and scene.reduction <= .75, "Shelter behind the stayer is capped at 75 percent")
	scene.demo_power = 0
	for i in range(500):
		if scene.session.phase != "RUNUP": break
		scene.advance(.25)
	check(scene.session.phase == "PACE", "Assisted lap hands over to pacing")
	scene.demo_power = 1500
	for i in range(20): scene.advance(.25)
	check(scene.gap() >= page.session.follow_gap() - .01 and scene.too_close, "Rider is held just behind the roller")
	scene._present(.1)
	check(scene.hud.dial.caption == "Stayer", "Pacing dial names the stayer")
	await shot("stayer_riding")
	if "--capture" in OS.get_cmdline_user_args():
		# Side view: front tyre just behind the roller.
		scene.hud.hide(); scene.popup.hide(); menu.hide()
		game.bikes[0].visible = true
		var basis: Basis = scene.pilot.global_basis
		var middle: Vector3 = scene.pilot.global_position - basis.z * 1.7 + Vector3.UP * .8
		game.camera.global_position = middle - basis.x * 4.2 + Vector3.UP * .5
		game.camera.look_at(middle)
		game.camera.fov = 40
		await shot("stayer_side")
	page.finish("test")
	await settle()
	page.select_motor("derny")
	check(page.session.motor_kind == "derny" and page.start_speed.max_value == 60, "Switching back to the derny restores its limits")
	page.begin()
	await settle()
	check(game.piste_training.pilot is DernyVisual, "Derny pacer returns for a derny session")
	page.finish("test")
