extends "res://tests/test_sprint_simulations.gd"
## A duel starts with the player's first pedal stroke, at walking pace. A real attack is still answered.
class Live extends "res://main.gd":
	func _bind_bridge(_port: int = UDP_PORT) -> Error: return super._bind_bridge(0)

func run() -> void:
	var live := Live.new()
	root.add_child(live)
	live.set_physics_process(false)
	live.race_mode = live.SPRINT_MODE
	live.trainer_seen = true
	live.clock = 0.0
	live.watts = 0.0
	check(live._duel_waits_for_player(), "Nobody moves before the player")
	live.watts = 8.0
	check(live._duel_waits_for_player(), "Sensor noise is not a start")
	live.watts = 60.0
	check(not live._duel_waits_for_player(), "The first pedal stroke starts the duel")
	live.clock = 0.1
	live.watts = 0.0
	check(not live._duel_waits_for_player(), "Coasting later does not stop the clock")
	live.clock = 0.0
	live.sprint_first_ai = SprintAI.new()
	check(not live._duel_waits_for_player(), "Two virtual riders do not wait")
	live.sprint_first_ai = null
	live.trainer_seen = false
	check(not live._duel_waits_for_player(), "The keyboard starts by itself")
	live.trainer_seen = true
	live.race_mode = 4
	check(not live._duel_waits_for_player(), "A pursuit keeps its fixed start")
	live.queue_free()
	for venue_id in ["velodrome", "gent", "roubaix", "berlin"]:
		for profile in [1, 2, 3]:
			for sample in range(3):
				var label := "%s profile=%d seed=%d" % [venue_id, profile, sample]
				var game = fixture(venue_id, profile, sample)
				var peak := 0.0
				var fastest := 0.0
				var lead := 0.0
				while game.clock < 8.0:
					game.watts = 150.0
					game.clock += 0.1
					game._advance_race(0.1)
					peak = maxf(peak, game.ai_power_w[1])
					fastest = maxf(fastest, game.speeds[1])
					lead = maxf(lead, game.distances[1] - game.distances[0])
				check(game.speeds[1] > 1.5, "The opponent does ride: " + label)
				check(peak < 280.0 and fastest < 6.0 and lead < 6.0, "Quiet start: %s %.0f W %.1f m/s %.1f m" % [label, peak, fastest, lead])
				# The player attacks from the wheel or from the front.
				peak = 0.0
				while game.clock < 13.0:
					game.watts = 800.0
					game.clock += 0.1
					game._advance_race(0.1)
					peak = maxf(peak, game.ai_power_w[1])
				check(peak > 500.0, "An early attack is answered: %s %.0f W" % [label, peak])
				game.free()
	print("SPRINT_START checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)
