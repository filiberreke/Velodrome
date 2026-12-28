extends SceneTree
const Session := preload("res://derny_session.gd")
var failures := 0
var changes: Array[int] = []
var signals: Array[String] = []
func check(ok: bool, message: String) -> void:
	if not ok: failures += 1; push_error(message)
func _initialize() -> void:
	var session := Session.new()
	session.speed_changed.connect(func(kmh): changes.append(kmh))
	session.gesture_requested.connect(func(action): signals.append(action))
	session.start(100)
	check(session.phase == "RUNUP" and session.derny_distance == 103, "Starts behind derny with an approach lap")
	for i in range(10000):
		session.advance(.01, 1.0, session.derny_distance - 3, 1.0)
		if session.phase == "PACE": break
	check(session.runup_distance >= 250 and changes == [30], "Full physical lap precedes 30 km/h announcement")
	for i in range(6000): session.advance(.01, 1.0, session.derny_distance - 3, 1.0)
	check(is_equal_approx(session.target_kmh, 31) and session.completed_kmh == 30, "Minute one completes 30 and raises speed to 31")
	check(changes == [30,31], "One central speed event per new step")
	check(signals.count("speed_up") == 2, "One thumbs-up for start and one for first increase")
	var sheltered := Session.draft_reduction(3, 0)
	check(is_equal_approx(sheltered, .60), "Derny shelter is capped at 60 percent")
	check(Session.draft_reduction(-2, 0) == 0 and Session.draft_reduction(3, 1.1) == 0, "Passing and riding beside derny remove shelter")
	check(Session.draft_reduction(10, 0) < sheltered, "Wake fades with distance")
	check(Session.next_speed(12, 150, sheltered, .1) > Session.next_speed(12, 150, 0, .1), "Wake affects force-based speed")
	for i in range(400): session.advance(.01, 1, session.derny_distance - 20, 1)
	check(session.running(), "Brief gap does not end training")
	session.advance(.01, 1, session.derny_distance - 3, 1)
	check(session.loss_seconds == 0, "Rejoining resets loss timer")
	for i in range(501): session.advance(.01, 1, session.derny_distance - 20, 1)
	check(session.running() and session.waiting, "After a sustained gap the pacer waits instead of ending the session")
	var clock: float = session.step_elapsed
	for i in range(3000): session.advance(.01, 1, session.derny_distance - 20, 1, 5.0, 0.0, 20.0)
	check(session.pace_kmh < 20.0 and session.step_elapsed == clock, "While waiting the pacer rides slower than you and the step stands still")
	session.advance(.01, 1, session.derny_distance - 4, 1, 5.0, 0.0, 20.0)
	check(not session.waiting and session.rejoining and session.pace_kmh == session.target_kmh, "Back in the wheel the pacer speeds up again")
	session.advance(.01, 1, session.derny_distance - 3, 1, session.target_kmh/3.6)
	check(not session.rejoining, "At the old speed the training goes on")
	var held: int = session.completed_kmh
	for i in range(9000): session.advance(.01, 1, session.derny_distance + 5, 1)
	check(session.completed_kmh == held, "Riding ahead of the pacer completes no step")
	for i in range(9000): session.advance(.01, 1, session.derny_distance - 3, 1, -1.0, 1.0)
	check(session.completed_kmh == held, "Riding beside the pacer completes no step")
	session.start(0)
	signals.clear()
	for i in range(1600): session.advance(.01, 1, session.derny_distance - 3, 1)
	var close_count := signals.count("look_back")
	session.look_cooldown = 0
	for i in range(1600): session.advance(.01, 1, session.derny_distance - 7, 1)
	check(signals.count("look_back") - close_count > close_count, "Pilot checks behind more frequently at larger gap")
	check(not signals.has("slow_down"), "No slowing hand in increasing-speed training")
	changes.clear()
	session.start(0,35)
	for i in range(10000):
		session.advance(.01,1,session.derny_distance-3,1)
		if session.phase == "PACE": break
	check(changes == [35] and session.target_kmh == 35,"Chosen start speed follows approach lap")
	for i in range(6000): session.advance(.01,1,session.derny_distance-3,1)
	check(changes == [35,36] and session.completed_kmh == 35,"Minute steps and result use chosen starting speed")
	session.start(0,10)
	check(session.target_kmh < 10,"Low chosen speeds still have a gradual approach")
	check(Session.lane_at_speed(30,30) == 1.18 and Session.lane_at_speed(34.9,30) == 1.18,"Pilot begins on lowest line")
	check(is_equal_approx(Session.lane_at_speed(35,30),1.78) and is_equal_approx(Session.lane_at_speed(40,30),2.38),"Every extra 5 km/h raises one riding corridor")
	check(Session.lane_at_speed(100,30) == 3.55,"Pilot never moves above blue line")
	session.phase = "PACE"
	session.target_kmh = 30
	session.step_elapsed = 45
	session.change_tempo(1)
	check(session.target_kmh == 31 and session.step_elapsed == 0 and signals[-1] == "speed_up","Manual increase changes one km/h and resets countdown")
	session.change_tempo(-1)
	check(session.target_kmh == 30 and signals[-1] == "slow_down","Manual decrease signals the slowing hand")
	for direction in [1,-1]:
		session.start(0)
		session.phase = "PACE"
		session.target_kmh = 30
		session.step_elapsed = 59.99
		check(session.change_tempo(direction) and not session.automatic_pacing,"Either tempo button takes permanent manual control")
		changes.clear()
		signals.clear()
		for i in range(18000): session.advance(.01,1,session.derny_distance-3,1)
		check(session.target_kmh == 30+direction and changes.is_empty(),"Manual target stays fixed across three minute boundaries")
		check(not signals.has("speed_up"),"Manual pacing never announces an automatic increase")
		check(session.completed_kmh == 30+direction,"Held manual speed still counts as a completed minute")
		session.start(0)
		check(session.automatic_pacing,"New training restores automatic progression")
	session.phase = "PACE"
	session.target_kmh = Session.MIN_START_KMH
	check(not session.change_tempo(-1) and not session.automatic_pacing,"Slower at minimum speed still takes manual control")
	check(not session.change_tempo(0),"Empty direction does not change tempo")
	_plans()
	print("DERNY_SESSION failures=", failures)
	quit(0 if failures == 0 else 1)

func _ride(session, seconds: float) -> void:
	for i in range(roundi(seconds*100)): session.advance(.01, 1, session.derny_distance-3, 1)

func _plans() -> void:
	var session := Session.new()
	var speeds := []
	var calls := []
	session.speed_changed.connect(func(kmh): speeds.append(kmh))
	session.gesture_requested.connect(func(action): calls.append(action))
	session.tempo = "steady"
	session.start(0, 40)
	session.phase = "PACE"
	session.target_kmh = 40
	_ride(session, 180)
	check(speeds.is_empty() and session.target_kmh == 40 and session.completed_kmh == 40 and session.next_change() < 0, "A steady pace never changes by itself")
	session.tempo = "blocks"
	session.block_count = 2
	session.block_minutes = 3
	session.rest_minutes = 1
	session.block_rise_kmh = 6
	session.start(0, 35)
	session.phase = "PACE"
	session.target_kmh = 35
	calls.clear()
	_ride(session, 60.1)
	check(speeds == [41] and calls.has("speed_up") and session.step_seconds() == 180, "The first block follows the warm-up")
	calls.clear()
	_ride(session, 180)
	check(speeds == [41, 35] and calls.has("slow_down"), "Recovery at the starting speed")
	_ride(session, 30)
	var clock: float = session.step_elapsed
	for i in range(1000): session.advance(.01, 1, session.derny_distance-12, 1)
	check(session.step_elapsed == clock, "Out of the wheel the block stands still")
	session.change_tempo(1)
	check(session.target_kmh == 36 and session.can_resume_automatic() and session.next_change() < 0, "Your own pace interrupts the plan")
	session.resume_automatic()
	check(session.target_kmh == 35 and session.automatic_pacing and session.part == 2, "The plan continues with the same part")
	_ride(session, 60+180+300)
	check(session.target_kmh == 35 and session.blocks_done() and session.next_change() < 0 and session.running() and session.completed_kmh == 41, "After the last block you ride on at the starting speed")
	session.tempo = "steps"
	session.waits = false
	session.start(0, 40)
	session.phase = "PACE"
	session.target_kmh = 40
	for i in range(499): session.advance(.01, 1, session.derny_distance-20, 1)
	check(session.running(), "Five seconds to come back")
	for i in range(3): session.advance(.01, 1, session.derny_distance-20, 1)
	check(not session.running() and session.reason == String(TranslationServer.translate("DERNY_LOST")) and not session.waiting, "Without waiting the training ends when you lose the wheel: "+session.reason)
