extends "res://tests/test_sprint_simulations.gd"
## Line rules for virtual riders in the sprint: from second place round the outside, unless one and a
## half rider widths are free underneath, and sprinting from the front on the inside. A player who just rides on is always passed.
const DT := 0.05

func ride_past(venue_id: String, profile: int, lane: int, watts: float) -> void:
	var game = fixture(venue_id, profile, 1)
	game.player_lane = lane
	var label := "%s profile=%d lane=%d %.0f W" % [venue_id, profile, lane, watts]
	var stuck := 0.0; var longest := 0.0; var gap_before := 0.0
	while not game._all_riders_finished() and game.clock < 400.0:
		game.watts = watts if game.speeds[0] > 7.0 else 300.0
		game.clock += DT; game._advance_race(DT)
		if game.finish_times[0] >= 0.0 or game.finish_times[1] >= 0.0: continue
		var gap: float = game.distances[0] - game.distances[1]
		if gap_before > 0.0 and gap <= 0.0:
			check(game.lane_offsets[1] > game.lane_offsets[0] or game.lane_offsets[0] - 1.18 >= 1.27, "The virtual rider only passes underneath with ample room: " + label)
		gap_before = gap
		stuck = stuck + DT if game.x_ai.state == "SPRINT" and gap > 0.0 and gap < 4.0 else 0.0
		longest = maxf(longest, stuck)
	check(longest < 8.0, "A sprinting rider does not stay stuck behind a slow player: " + label)
	check(game.finish_times[1] < game.finish_times[0], "A player who never sprints is beaten: " + label)
	game.free()

func lines() -> void:
	for own in [1.18, 1.78, 2.38, 3.58, 5.98]:
		var ai := SprintAI.new()
		ai.reset([0, 2], [1.0, 1.0], [2.38, own]); ai.state = "SPRINT"
		ai._choose_line([90.0, 100.0], [10.0, 10.0], [2.38, own], [-1.0, -1.0])
		check(ai.lane_targets[1] == 1.18, "Sprinting from the front takes the inside, also from %.2f" % own)
	for leader in [1.18, 1.78, 2.38, 3.58, 4.78, 5.98]:
		var ai := SprintAI.new()
		ai.reset([0, 2], [1.0, 1.0], [leader, 1.18]); ai.state = "SPRINT"
		ai._choose_line([103.0, 100.0], [10.0, 10.0], [leader, 1.18], [-1.0, -1.0])
		if leader < 2.45: check(ai.lane_targets[1] >= leader + 1.05, "Passing goes above a leader on %.2f" % leader)
		else: check(ai.lane_targets[1] == 1.18, "Ample room: the pass goes underneath a leader on %.2f" % leader)
	var above := SprintAI.new()
	above.reset([0, 2], [1.0, 1.0], [3.58, 4.78]); above.state = "SPRINT"
	above._choose_line([103.0, 100.0], [10.0, 10.0], [3.58, 4.78], [-1.0, -1.0])
	check(above.lane_targets[1] >= 4.63, "A rider already above the leader stays outside")
	var high := SprintAI.new()
	high.reset([0, 2], [1.0, 1.0], [7.18, 1.18]); high.state = "SPRINT"
	high._choose_line([103.0, 100.0], [10.0, 10.0], [7.18, 1.18], [-1.0, -1.0])
	check(high.lane_targets[1] == 1.18, "A leader against the top boarding is passed on the inside")

func run() -> void:
	lines()
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		for profile in [1, 2, 3]:
			for lane in [0, 1, 2, 3, 5, 10]: ride_past(venue_id, profile, lane, 180.0)
	print("SPRINT_PASSING checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
