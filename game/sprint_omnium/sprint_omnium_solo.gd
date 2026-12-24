extends RefCounted
## Laat een AI-renner een tijdrit rijden met de gewone solofysica van het spel (kilometer, baanronde, vliegende 200 m).
## Vermogen, W'-reserve en vermoeidheid komen uit hetzelfde model als de wedstrijd-AI (x_scratch_ai.gd).
## Tijdens de stap neemt het vermogen van de AI de plaats in van dat van de speler, die intussen op de rollen zit.

const DEADLINE := 240.0
## Stuk van de aanloop dat op televisie te zien is voor een vliegende start.
const TV_RUN_UP_M := 120.0

## Tempoverdeling op de kilometer: zo lang (s) en zo hard (deel van het piekvermogen) vertrekken.
var kilo_start_s := 9.0
var kilo_start_share := 0.70

var budget = preload("res://x_scratch_ai.gd").new()
var kind := ""
var power := 0.0
var elapsed := 0.0

func prepare(game: Node, rider: Dictionary, race_kind: String, strength: float, seed: int) -> void:
	kind = race_kind
	power = 0.0
	elapsed = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var scale := strength / 100.0 * float(rider.get("form", 1.0)) * rng.randf_range(0.99, 1.01)
	var profiles: Array[int] = [int(rider.profile)]
	var forms: Array[float] = [1.0]
	var lanes: Array[float] = [game.lane_offsets[0]]
	budget.reset(profiles, forms, lanes)
	budget.cp[0] = float(rider.cp_w) * scale
	budget.pmax[0] = maxf(budget.cp[0] + 1.0, float(rider.max_power_w) * scale)
	budget.wmax[0] = float(rider.w_prime_j) * scale
	var reserve := clampf(float(rider.get("reserve", 1.0)), 0.0, 1.0)
	budget.wprime[0] = budget.wmax[0] * reserve
	budget.fatigue[0] = (1.0 - reserve) * 0.10

func begin(game: Node) -> void:
	if kind == "kilo":
		game.start_state = "RACING"
		game.pursuit_start.release(game)
	else:
		game.flying_start.begin(game, game._flying_run_up_length())

func reserve() -> float:
	return clampf(budget.wprime[0] / maxf(1.0, budget.wmax[0]), 0.0, 1.0)

func timed_out() -> bool:
	return elapsed > DEADLINE

## Nog te vroeg om in beeld te brengen: de aanloop van een vliegende start wordt voor televisie ingekort.
func before_broadcast(game: Node) -> bool:
	return game.start_state == "RUN_UP" and game.distances[0] < game.flying_start.length_m - TV_RUN_UP_M

func step(game: Node, dt: float) -> void:
	elapsed += dt
	power = budget._phys_power(0, _target(game), dt)
	var own_watts: float = game.watts
	var own_trainer: bool = game.trainer_seen
	game.watts = power
	game.trainer_seen = true
	if game.start_state == "RUN_UP":
		game.flying_start.step(game, dt)
	else:
		game.clock += dt
		game._advance_race(dt)
	game.watts = own_watts
	game.trainer_seen = own_trainer
	game.sprint_event.replay_power = [power]
	game.sprint_event.replay_cadence = clampf(float(game.speeds[0]) * 6.4, 0.0, 130.0)

func _target(game: Node) -> float:
	var cp := float(budget.cp[0])
	var speed := float(game.speeds[0])
	var spare := maxf(0.0, budget.wprime[0] - budget.wmax[0] * 0.02)
	if kind == "kilo":
		# Hard vertrekken, daarna de resterende reserve gelijkmatig over de afstand uitsmeren.
		var remaining: float = game._race_length() - game.distances[0]
		var seconds := maxf(1.5, remaining / maxf(speed, 13.0))
		var even := cp + spare / seconds
		return maxf(even, float(budget.pmax[0]) * kilo_start_share) if elapsed < kilo_start_s else even
	var left: float = game._race_length() - game.distances[0]
	if game.start_state == "RUN_UP":
		var fraction: float = game.distances[0] / game.flying_start.length_m
		if fraction < 0.70: return cp * (1.45 if game.flying_start.elapsed < 6.0 else 1.0)
		left = game._race_length() + game.flying_start.length_m - game.distances[0]
	return cp + spare / maxf(2.0, left / (maxf(speed, 10.0) * 1.12))
