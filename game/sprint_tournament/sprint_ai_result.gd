extends RefCounted

# Medians at 100%, normalized from 18 headless H2H calibration runs.
# Berlin was added later: Vélodrome times 1.0148, the ratio of the medians in one and the same run.
const REFERENCE_SECONDS := {"gent": 69.84, "velodrome": 100.17, "roubaix": 140.17, "berlin": 101.65}

static func calculated(tournament: Dictionary, heat: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(heat.seed)
	var ratings: Array[float] = []
	var reserves := {}
	var duration := float(REFERENCE_SECONDS[tournament.setup.venue])
	duration *= pow(float(tournament.setup.strength) / 100.0, -0.32)
	for id: String in heat.riders:
		var rider: Dictionary = tournament.entrants[id]
		var qualify := float(tournament.qualification[tournament.seeds.find(id)].ms)
		var watts := maxf(1.0, float(rider.max_power_w))
		var capacity := maxf(1.0, float(rider.w_prime_j))
		var cp := maxf(1.0, float(rider.cp_w))
		var reserve := float(rider.reserve)
		# Qualification already includes day form and the shared difficulty.
		# Peak-to-CP and available W' add the short acceleration and repeat-effort effects.
		var rating := -4.044 * log(qualify / 12000.0) + 0.775 * log(watts / cp)
		rating += 0.800 * log(capacity / 25000.0) + 2.356 * reserve
		rating += 0.10 if id == heat.inside else 0.0
		ratings.append(rating)
		var impulse := minf(watts - cp, capacity * reserve / 12.0)
		var use := maxf(0.0, impulse) * rng.randf_range(9.0, 14.0)
		reserves[id] = clampf(reserve - use / capacity, 0.0, 1.0)
	var probability := clampf(1.0 / (1.0 + exp(ratings[1] - ratings[0])), 0.04, 0.96)
	var winner: String = heat.riders[0] if rng.randf() < probability else heat.riders[1]
	return {"method": "calculated", "winner": winner, "seconds": duration * rng.randf_range(0.88, 1.12), "reserves": reserves}
