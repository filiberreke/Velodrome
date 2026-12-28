extends "res://erg_pause.gd"
## Asks before a track training ends. As long as it is open the ride stands still.
var ride: Node3D

func open(training: Node3D) -> void:
	if not training.active or not training.session.running(): return
	ride = training
	asking = true
	move_to_front()
	refresh()

func cancel() -> void:
	asking = false
	refresh()

func _stop() -> void:
	asking = false
	refresh()
	ride.page.finish(String(TranslationServer.translate("MAIN_STOPPED_MANUALLY")))

## Once you ask the derny for another speed, this brings its own plan back.
func _skip() -> void:
	ride.session.resume_automatic()
	cancel()

func refresh() -> void:
	asking = asking and is_instance_valid(ride) and ride.active and ride.session.running()
	if asking == visible: return
	visible = asking
	if asking:
		heading.text = "ERG_PAUSED"
		detail.text = "PISTE_PAUSED_DETAIL"
		resume_button.text = "ERG_RESUME"
		stop_button.text = "FTP_RAMP_HUD_STOP_TRAINING"
		skip_button.text = "DERNY_RESUME_PLAN"
		skip_button.visible = ride.session.has_method("can_resume_automatic") and ride.session.can_resume_automatic()
		resume_button.grab_focus()
	elif get_viewport() != null and is_ancestor_of_focus(): get_viewport().gui_release_focus()
