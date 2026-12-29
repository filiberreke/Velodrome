extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("run_test")

func run_test() -> void:
	var session := preload("res://workout_run.gd").new()
	var blocks := []
	for i in range(20):
		blocks.append({"kind":"SteadyState", "duration":10, "power_low":0.8, "power_high":0.8})
	blocks[0].kind = "Ramp"
	blocks[0].power_low = 0.5
	blocks[0].power_high = 1.0
	session.load_workout({"blocks":blocks})
	session.start(0)
	for i in range(10):
		session.advance(1, 200 * (0.5 + (i + 0.5) * 0.05))
	session.advance(8, 160)
	session.advance(2, 0)
	session.advance(7, 160)
	session.advance(3, -1)
	check(is_equal_approx(session.average_watts(0), 150) and session.step_passed(0), "Ramp compares time-weighted actual and target")
	check(session.average_watts(1) == 128 and not session.step_passed(1), "Eight seconds at target cannot mask low average power")
	check(session.average_watts(2) == 160 and session.step_passed(2), "Missing readings are excluded from the measured average")
	session.advance(10, 150)
	session.advance(10, 149)
	session.advance(10, 171)
	check(session.step_passed(3) and session.step_verdict(4) == -1 and session.step_verdict(5) == 1, "On target means within 10 W or 5 %, too hard is off target as well")

	var panel := preload("res://erg_step_timeline.gd").new()
	root.add_child(panel)
	panel.size = Vector2(322, 440)
	panel.prepare(session)
	panel.update_step(0, 100, 10)
	await process_frame
	await process_frame
	check(panel.get_v_scroll_bar().visible, "Twenty steps expose scrollbar")
	panel.scroll_vertical = 100000
	var last_offset := panel.scroll_vertical
	check(last_offset >= 20 * panel.ROW - panel.size.y, "Manual scroll reaches final step")
	panel.update_step(0, 105, 9)
	check(panel.scroll_vertical == last_offset, "Live updates preserve manual browsing")
	panel.update_step(10, 160, 10)
	panel._process(panel.TRANSITION * 0.5)
	check(is_equal_approx(panel._weight(0), 0.5) and is_equal_approx(panel._weight(10), 0.5), "Outgoing and incoming rings resize together")
	panel._process(panel.TRANSITION)
	check(absi(panel.scroll_vertical - roundi(panel._follow_offset())) <= 1, "Next step recentres timeline")
	panel.scroll_vertical = 0
	check(panel.scroll_vertical == 0, "Manual scroll reaches first step")
	session.start(0)
	check(session.step_power.is_empty(), "A new run resets completion scores")
	panel.free()
	print("ERG_TIMELINE failures=", failures)
	quit(failures)
