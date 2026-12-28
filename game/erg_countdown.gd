extends AudioStreamPlayer
## Three beeps in the last three seconds before the next step or the end.
const BEEPS := 3
const SHORTEST_STEP := 6.0 ## Shorter steps would beep almost without a break.
var beeps := 0 ## Played since the start of the ride.
var last := 0

func _ready() -> void:
	stream = preload("res://assets/audio/erg_beep.wav")
	volume_db = -10.0 # The beep is far louder than the other sounds.

func reset() -> void:
	beeps = 0
	last = 0

## Follows the clock of the ride, so a pause or a skipped step needs nothing extra.
func update(remaining: float, step_seconds: float) -> void:
	var second := ceili(remaining)
	if remaining <= 0.0 or second > BEEPS or step_seconds < SHORTEST_STEP:
		last = 0
		return
	if second == last: return
	last = second
	beeps += 1
	play()
