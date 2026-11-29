extends RefCounted
## Scratch classification and physical peloton lapping on a closed track.
## IMPORTANT: all distances are cumulative, NOT modulo distances.
const PelotonState := preload("res://peloton_state.gd")
var LAP_M := 250.0
const CONTACT_BEHIND_M := 2.0
const CLUSTER_GAP_M := 12.0
var credits: Array[int] = []
var events: Array[Dictionary] = []
var previous_progress: Array[float] = []
var completed_laps := 0
var finish_clock := -1.0

func reset(count: int) -> void:
	finish_clock = -1.0
	completed_laps = 0
	credits.resize(count)
	credits.fill(0)
	previous_progress.clear()
	events.clear()

static func ahead_gap(follower_m: float, leader_m: float, lap_length: float = 250.0) -> float:
	# Geometric gap from one wheel to the next, wrapping across the start line.
	# Absolute lap advantage remains stored separately.
	return fposmod(leader_m - follower_m, lap_length)

func examine(progress: Array[float], finished: Array[float], seconds: float) -> void:
	if previous_progress.size() != progress.size():
		previous_progress = progress.duplicate()
		return
	# Group riders by race distance so riders can rejoin after gaining or losing a lap.
	var positions := PelotonState.race_positions(progress, credits, LAP_M)
	var active: Array[int] = []
	for i in range(progress.size()):
		if finished[i] < 0.0:
			active.append(i)
	active.sort_custom(func(a: int, b: int) -> bool: return positions[a] < positions[b])
	var clusters: Array = []
	for i in active:
		if clusters.is_empty() or positions[i] - positions[int(clusters[-1][-1])] > CLUSTER_GAP_M:
			clusters.append([i])
		else:
			clusters[-1].append(i)
	var bunch: Array = []
	for group in clusters:
		if group.size() > bunch.size():
			bunch = group
	if bunch.size() >= 3:
		var tail: int = int(bunch[0])
		var front: int = int(bunch[-1])
		var contact := LAP_M - CONTACT_BEHIND_M
		for i in active:
			if bunch.has(i): continue
			var gain_gap := positions[i] - positions[tail]
			var loss_gap := positions[front] - positions[i]
			# The attacker catches the tail. The straggler is caught by the front.
			# Compare the same pair at the preceding sample using the current credits.
			var gain_before := gain_gap - (progress[i] - previous_progress[i]) + (progress[tail] - previous_progress[tail])
			var loss_before := loss_gap - (progress[front] - previous_progress[front]) + (progress[i] - previous_progress[i])
			if gain_before < contact and gain_gap >= contact:
				credits[i] += 1
				events.append({"rider": i, "kind": "gain", "time_s": seconds, "physical_gap_m": maxf(0.0, LAP_M - gain_gap), "bunch_size": bunch.size()})
			elif loss_before < contact and loss_gap >= contact:
				credits[i] -= 1
				events.append({"rider": i, "kind": "loss", "time_s": seconds, "physical_gap_m": maxf(0.0, LAP_M - loss_gap), "bunch_size": bunch.size()})
	previous_progress = progress.duplicate()

func better(a: int, b: int, finish_times: Array[float], progress: Array[float]) -> bool:
	if credits[a] != credits[b]:
		return credits[a] > credits[b]
	var af: bool = finish_times[a] >= 0.0
	var bf: bool = finish_times[b] >= 0.0
	if af and bf:
		return finish_times[a] < finish_times[b]
	if af != bf:
		return af
	return progress[a] > progress[b]

func advance(previous: Array[float], current: Array[float], seconds: float, dt: float, finish_times: Array[float], laps: int) -> void:
	# Keep odometers intact; a lap gained changes classification, not the finish line.
	if previous_progress.size() != previous.size(): previous_progress = previous.duplicate()
	var crossings: Array[Dictionary] = []
	for i in range(current.size()):
		if finish_times[i] >= 0.0: continue
		for lap in range(maxi(1, floori(previous[i] / LAP_M) + 1), floori(current[i] / LAP_M) + 1):
			var fraction: float = (lap * LAP_M - previous[i]) / maxf(0.000000001, current[i] - previous[i])
			crossings.append({"rider": i, "lap": lap, "seconds": seconds - dt + dt * fraction})
	crossings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.rider < b.rider if a.seconds == b.seconds else a.seconds < b.seconds)
	for crossing in crossings:
		if finish_clock < 0.0:
			var at: Array[float] = []
			var fraction: float = clampf((crossing.seconds - seconds + dt) / maxf(dt, 0.000000001), 0.0, 1.0)
			for i in range(current.size()): at.append(lerpf(previous[i], current[i], fraction))
			examine(at, finish_times, crossing.seconds)
			var race_lap := int(crossing.lap) - credits[int(crossing.rider)]
			completed_laps = maxi(completed_laps, mini(laps, race_lap))
			if completed_laps == laps:
				finish_clock = crossing.seconds
		if finish_clock >= 0.0 and finish_times[crossing.rider] < 0.0:
			finish_times[crossing.rider] = crossing.seconds
	if finish_clock < 0.0: examine(current, finish_times, seconds)
