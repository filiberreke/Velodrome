extends SceneTree
class Game extends "res://main.gd":
	var follow_leadout := false
	func _ready() -> void: set_physics_process(false)
	func _save_recording(_reason: String) -> void: pass
	func flying_lap_leadout_leads_camera() -> bool: return follow_leadout
class Visual extends Node3D:
	var sway := 0.0
	func get_pov_sway() -> float: return sway
var failures := 0
var cases := 0
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var game := Game.new(); root.add_child(game)
	game.camera = Camera3D.new(); game.add_child(game.camera)
	var bike := Node3D.new(); bike.add_child(Visual.new()); game.add_child(bike)
	game.bikes = [bike]
	var leadout := Node3D.new(); leadout.add_child(Visual.new()); game.add_child(leadout)
	game.flying_lap_leadout.leadout = leadout
	game.camera_mode = 2
	var bend := 0.0
	for venue_id in game.VenueCatalog.available_ids():
		game.venue = game.VenueCatalog.find(venue_id)
		game.LAP = game.venue.lap_length_m
		game.TRACK_EDGE = game.venue.apron_width_m
		game.TRACK_OUTER_EDGE = game.venue.track_outer_offset_m
		game.STRAIGHT_BANK_DEG = game.venue.straight_bank_deg
		game.CORNER_BANK_DEG = game.venue.corner_bank_deg
		game.FINISH_REFERENCE_S = game.venue.transition_m*.5 + game.venue.finish_straight_clearance_m
		game.track_geometry = preload("res://track_geometry.gd").new(game.venue)
		bend = 0.0
		for metre in range(ceili(game.LAP)):
			if game._curve_factor(float(metre)) > .999: bend = float(metre); break
		for distance in [0.0,bend,bend+game.LAP*.5]:
			for lane in [1.18,4.0]:
				var position: Vector3 = game._at(distance,lane)+Vector3.UP*.1
				var forward: Vector3 = game._direction(distance,lane)
				for lean in [-game._bank_angle(game._track_s(distance)),game._corner_lean(distance,10.0)]:
					bike.position = position; bike.rotation = Vector3(0,atan2(forward.x,forward.z),lean)
					# An unrelated/stale rider roll must not reverse the actual frame.
					game.visual_rolls[0] = -lean
					game._follow_rider_camera(distance,lane,1.0,false,position)
					var up: Vector3 = bike.global_basis.y.normalized()
					check(game.camera.global_position.distance_to(position+up*1.63+forward*.35) < .001, "POV eye follows banked frame: " + venue_id)
					var view: Vector3 = -game.camera.global_basis.z
					var projected_up: Vector3 = (up-view*up.dot(view)).normalized()
					check(game.camera.global_basis.y.dot(projected_up) > .9999, "POV and frame lean in the same world direction: " + venue_id)
					cases += 1
	# A leading rider can lean differently from the player behind.
	game.follow_leadout = true; game.visual_rolls[0] = .5
	leadout.position = bike.position; leadout.rotation = bike.rotation
	game._follow_rider_camera(bend,4.0,1.0,false,leadout.position)
	var view: Vector3 = -game.camera.global_basis.z
	var projected_up: Vector3 = (leadout.global_basis.y-view*leadout.global_basis.y.dot(view)).normalized()
	check(game.camera.global_basis.y.dot(projected_up) > .9999, "POV follows leadout frame instead of player's cached lean")
	game.follow_leadout = false; game.look_back_held = true
	game._follow_rider_camera(bend,4.0,1.0,false,bike.position)
	check(is_equal_approx(game.camera_roll,-game.visual_rolls[0]*.08), "Rear view retains its existing mild roll")
	game.look_back_held = false; game.camera_mode = 3
	game._follow_rider_camera(bend,4.0,1.0,false,bike.position)
	check(is_zero_approx(game.camera_roll), "Side view stays level")
	game.free()
	print("POV_FRAME_FOLLOW cases=",cases," failures=",failures)
	quit(1 if failures else 0)
