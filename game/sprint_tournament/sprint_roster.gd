extends RefCounted

## 12 en 18 renners zijn voor het sprint-omnium (vooral sprinters).
const QUOTAS := {8: [3, 2, 2], 12: [7, 2, 2], 16: [7, 4, 4], 18: [11, 3, 3], 28: [13, 7, 7]}
const PROFILES := [2, 1, 3]
const CATEGORIES := ["men", "women"]

static func generate(entries: Array, player: Dictionary, size: int, category: String, rng: RandomNumberGenerator, random: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not QUOTAS.has(size) or category not in ["men", "women", "mixed"] or String(player.get("id", "")).is_empty():
		return result
	var buckets := [[], [], []]
	var ids := {String(player.id): true}
	for rider in entries:
		if rider.category not in CATEGORIES or (category != "mixed" and rider.category != category):
			continue
		var profile := PROFILES.find(int(rider.profile))
		if profile < 0 or int(rider.get("slot", 0)) in range(1, 14) or ids.has(rider.id):
			continue
		ids[rider.id] = true
		buckets[profile].append(rider)
	if ids.size() < size:
		return result
	for bucket in buckets:
		bucket.sort_custom(_stronger)
		if random:
			for i in range(bucket.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var swap: Dictionary = bucket[i]
				bucket[i] = bucket[j]
				bucket[j] = swap
	var human := player.duplicate(true)
	human.is_player = true
	result.append(human)
	var counts := {"men": 0, "women": 0}
	var quotas: Array = QUOTAS[size]
	# Take the required profile places first. Alternate the leading gender across
	# profiles, even when the previous profile contained an odd number of places.
	for p in PROFILES.size():
		var bucket: Array = buckets[p]
		for _place in mini(int(quotas[p]), bucket.size()):
			_select(bucket, result, counts, category)
	# If a profile is short, use the other profiles in alternating order.
	while result.size() < size:
		for bucket in buckets:
			if not bucket.is_empty() and result.size() < size:
				_select(bucket, result, counts, category)
	# Repair the gender balance within profiles where possible. If that still
	# leaves an imbalance, fill the gender shortfall from the remaining profiles.
	if category == "mixed":
		for same_profile in [true, false]:
			_balance(result, buckets, counts, same_profile)
	return result

static func _stronger(a: Dictionary, b: Dictionary) -> bool:
	return String(a.id) < String(b.id) if a.max_power_w == b.max_power_w else a.max_power_w > b.max_power_w

static func _select(bucket: Array, result: Array[Dictionary], counts: Dictionary, category: String) -> void:
	var index := 0
	if category == "mixed" and counts.men != counts.women:
		var wanted := "men" if counts.men < counts.women else "women"
		var preferred := bucket.find_custom(func(rider: Dictionary) -> bool: return rider.category == wanted)
		if preferred >= 0:
			index = preferred
	var rider: Dictionary = bucket.pop_at(index)
	result.append(rider.duplicate(true))
	counts[rider.category] += 1

static func _balance(result: Array[Dictionary], buckets: Array, counts: Dictionary, same_profile: bool) -> void:
	if absi(counts.men - counts.women) <= 1:
		return
	var wanted := "men" if counts.men < counts.women else "women"
	for i in range(result.size() - 1, 0, -1):
		var previous := result[i]
		if previous.category == wanted:
			continue
		for p in PROFILES.size():
			if same_profile and previous.profile != PROFILES[p]:
				continue
			var bucket: Array = buckets[p]
			var index := bucket.find_custom(func(rider: Dictionary) -> bool: return rider.category == wanted)
			if index < 0:
				continue
			var replacement: Dictionary = bucket.pop_at(index)
			result[i] = replacement.duplicate(true)
			counts[wanted] += 1
			counts[previous.category] -= 1
			break
		if absi(counts.men - counts.women) <= 1:
			return
