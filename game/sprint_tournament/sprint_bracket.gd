extends RefCounted

const ROUNDS := ["sixteenth", "eighth", "quarter", "semi", "bronze", "gold"]

static func formats(preset: String) -> Dictionary:
	var result := {}
	for i in ROUNDS.size():
		result[ROUNDS[i]] = 2 if preset == "best_of_three" or (preset == "worlds" and i >= 2) else 1
	return result

static func build(seeds: Array, wins: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var duels := {}
	if seeds.size() == 28:
		for i in range(5, 17):
			_add(duels, "A%d" % i, "sixteenth", ["S%d" % i, "S%d" % (33 - i)], wins, rng)
	if seeds.size() >= 16:
		for i in range(1, 9):
			_add(duels, "B%d" % i, "eighth", [_slot(i, seeds.size()), _slot(17 - i, seeds.size())], wins, rng)
	for i in range(1, 5):
		var prefix := "S" if seeds.size() == 8 else "B"
		_add(duels, "C%d" % i, "quarter", [prefix + str(i), prefix + str(9 - i)], wins, rng)
	_add(duels, "D1", "semi", ["C1", "C4"], wins, rng)
	_add(duels, "D2", "semi", ["C2", "C3"], wins, rng)
	_add(duels, "E1", "bronze", ["-D1", "-D2"], wins, rng)
	_add(duels, "E2", "gold", ["D1", "D2"], wins, rng)
	return duels

static func _slot(index: int, count: int) -> String:
	return ("A" if count == 28 and index >= 5 else "S") + str(index)

static func _add(duels: Dictionary, id: String, round_id: String, sources: Array, wins: Dictionary, rng: RandomNumberGenerator) -> void:
	var first := rng.randi_range(0, 1)
	duels[id] = {
		"id": id, "round": round_id, "sources": sources, "needed": int(wins[round_id]),
		"inside": [first, 1 - first, rng.randi_range(0, 1)],
		"heat_seeds": [rng.randi(), rng.randi(), rng.randi()],
		"heats": [], "score": [0, 0], "winner": "", "loser": "",
	}

static func riders(duel: Dictionary, duels: Dictionary, seeds: Array) -> Array[String]:
	var result: Array[String] = []
	for source: String in duel.sources:
		if source.begins_with("S"):
			result.append(String(seeds[int(source.substr(1)) - 1]))
		elif source.begins_with("-"):
			result.append(String(duels[source.substr(1)].loser))
		else:
			result.append(String(duels[source].winner))
	return result

static func next_heat(duels: Dictionary, seeds: Array, player: String) -> Dictionary:
	var first_round := -1
	var pending: Array[Dictionary] = []
	var own := {}
	for duel: Dictionary in duels.values():
		if duel.winner.is_empty():
			first_round = mini(ROUNDS.find(duel.round), 4)
			break
	for duel: Dictionary in duels.values():
		if mini(ROUNDS.find(duel.round), 4) != first_round:
			continue
		var field := riders(duel, duels, seeds)
		if player in field:
			own = duel
		if duel.winner.is_empty() and not field.has(""):
			pending.append(duel)
	if pending.is_empty():
		return {}
	var linked := _linked(duels, own, first_round, seeds, player)
	var next: Dictionary = pending[0]
	if first_round == 4:
		for duel in pending:
			if duel.heats.size() < next.heats.size():
				next = duel
	elif not own.is_empty() and own.winner.is_empty():
		next = own
		for duel in pending:
			if duel.id == linked and duel.heats.size() <= own.heats.size():
				next = duel
				break
	else:
		for duel in pending:
			if duel.id == linked:
				next = duel
				break
	var number: int = next.heats.size()
	var field := riders(next, duels, seeds)
	return {
		"duel": next.id, "round": next.round, "number": number + 1, "riders": field,
		"seed": int(next.heat_seeds[number]), "inside": field[int(next.inside[number])],
		"own": player in field, "linked": next.id == linked or first_round >= 3,
	}

static func _linked(duels: Dictionary, own: Dictionary, stage: int, seeds: Array, player: String) -> String:
	if own.is_empty():
		var seed_index := seeds.find(player)
		if stage == 0 and seed_index in range(4):
			return "A%d" % (16 - seed_index)
		return ""
	if stage == 4:
		return "E1" if own.id == "E2" else "E2"
	if stage == 3:
		return "D1" if own.id == "D2" else "D2"
	for duel: Dictionary in duels.values():
		if own.id in duel.sources:
			for source: String in duel.sources:
				if source != own.id and duels.has(source):
					return source
	return ""

static func record(duel: Dictionary, field: Array[String], result: Dictionary) -> void:
	var winner: String = result.winner
	var index := field.find(winner)
	duel.heats.append(result.duplicate(true))
	duel.score[index] += 1
	if int(duel.score[index]) == int(duel.needed):
		duel.winner = winner
		duel.loser = field[1 - index]

static func standings(duels: Dictionary, seeds: Array) -> Array[String]:
	var result: Array[String] = []
	if duels.E1.winner.is_empty() or duels.E2.winner.is_empty():
		return result
	result.assign([duels.E2.winner, duels.E2.loser, duels.E1.winner, duels.E1.loser])
	for round_id in ["quarter", "eighth", "sixteenth"]:
		var eliminated := {}
		for duel: Dictionary in duels.values():
			if duel.round == round_id:
				eliminated[duel.loser] = true
		for id: String in seeds:
			if eliminated.has(id):
				result.append(id)
	return result
