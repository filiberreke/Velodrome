extends RefCounted
## Puts the coach at the riders' boxes in rides against the clock and shows our last lap.
const CoachVisual := preload("res://coach_visual.gd")
var coach: Node3D
var _placed := ""

static func rides_against_clock(game) -> bool:
	return game.race_mode in [4, 5, 7, game.FLYING_LAP_MODE, game.FLYING_200_MODE]

func clear() -> void:
	if is_instance_valid(coach): coach.queue_free()
	coach = null
	_placed = ""

func update(game) -> void:
	var wanted: bool = rides_against_clock(game) and game.start_state != "SETUP" and not game.highlight_player.active
	if not wanted:
		if is_instance_valid(coach): coach.hide()
		return
	if not is_instance_valid(coach):
		coach = CoachVisual.new()
		game.add_child(coach)
	if game.venue.id != _placed:
		_placed = game.venue.id
		coach.place(game)
	coach.show()
	_write(game)

func _write(game) -> void:
	# Rider 0 is the player; in the team pursuit index 0 holds our team's laps.
	if not game.lap_times.is_empty() and not game.lap_times[0].is_empty():
		coach.show_race_lap(float(game.lap_times[0][-1]), game.last_lap_crossing[0])
	elif game.race_mode == game.FLYING_200_MODE and game.finish_times[0] >= 0.0:
		coach.show_race_lap(game.finish_times[0], game.finish_times[0])
	else:
		coach.clear_board()
