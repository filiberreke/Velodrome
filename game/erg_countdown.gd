extends AudioStreamPlayer
## Three low beeps in the last three seconds before the next step or the end, a high one when it is there.
const BEEP := preload("res://assets/audio/erg_beep.wav")
const CHANGE := preload("res://assets/audio/erg_beep_change.wav")
const BEEPS := 3
const SHORTEST_STEP := 6.0 ## Shorter steps would beep almost without a break.
const RAN_OUT := 0.25 ## With more than this left the step was skipped or stopped: no high beep.
var beeps := 0 ## Low beeps since the start of the ride.
var changes := 0 ## High beeps since the start of the ride.
var last := 0
var left := 0.0 ## On the clock at the previous update.

func _ready() -> void:
	volume_db = -10.0 # The beeps are far louder than the other sounds.

func reset() -> void:
	beeps = 0
	changes = 0
	last = 0

## Follows the clock of the ride, so a pause or a skipped step needs nothing extra.
func update(remaining: float, step_seconds: float) -> void:
	if last == 1 and left <= RAN_OUT and (remaining <= 0.0 or remaining > left):
		changes += 1
		_sound(CHANGE)
	left = remaining
	var second := ceili(remaining)
	if remaining <= 0.0 or second > BEEPS or step_seconds < SHORTEST_STEP:
		last = 0
		return
	if second == last: return
	last = second
	beeps += 1
	_sound(BEEP)

func _sound(tone: AudioStream) -> void:
	stream = tone
	play()
