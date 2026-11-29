extends RefCounted
## Elimination-only reservation and longitudinal safety, in reference metres.
const LAP := 250.0
const LANE_SPACING := 0.60
const LANES := [1.18, 1.78, 2.38, 2.98, 3.58, 4.18, 4.78, 5.38, 5.98, 6.58, 7.18]
const MIN_GAP := 2.0
const LATERAL_CLEARANCE := 0.55 # Adjacent 0.60 m lines remain separate.
const LATERAL_CONTACT := LATERAL_CLEARANCE - 0.00001 # Shared by lane moves and the speed cap.
const MERGE_GAP := MIN_GAP + 0.05
const MERGE_REACTION_SECONDS := 0.25
const MERGE_BRAKING_MPS2 := 2.0

static func signed_gap(a: float, b: float, lap_length: float = 250.0) -> float:
	return fposmod(b-a+lap_length*0.5,lap_length)-lap_length*0.5

static func leaves_safely(gap: float, relative_speed: float, duration: float, clearance: float = MIN_GAP) -> bool:
	var future := gap+relative_speed*duration
	return gap*future>0.0 and minf(absf(gap),absf(future))>=clearance-0.00001

static func can_merge(gap: float, relative_speed: float, duration: float) -> bool:
	# The faster follower needs room to react and match the wheel ahead.
	var closing_speed := maxf(0.0, -signf(gap) * relative_speed)
	var reaction_distance := closing_speed * maxf(duration, MERGE_REACTION_SECONDS)
	var braking_distance := closing_speed * closing_speed / (2.0 * MERGE_BRAKING_MPS2)
	return absf(gap) >= MERGE_GAP + reaction_distance + braking_distance - 0.00001

static func laterally_separate(a: float, a_next: float, b: float, b_next: float) -> bool:
	var first := a-b; var last := a_next-b_next
	return first * last > 0.0 and minf(absf(first), absf(last)) >= LATERAL_CONTACT

static func moving_apart(a: float, a_next: float, b: float, b_next: float) -> bool:
	# Recover from existing overlap without permitting a crossing through a rider.
	var first := a-b; var last := a_next-b_next
	return absf(first)<LATERAL_CONTACT and first*last>=0.0 and absf(last)>absf(first)+0.000001

static func constrain_lanes(distances: Array[float], speeds: Array[float], previous: Array[float], requested: Array[float], done: Array[float], metrics: Array[float], dt: float, reserved: Dictionary = {}, reservation_seconds: float = 0.0, lap_length: float = 250.0) -> Array[float]:
	var result: Array[float] = requested.duplicate()
	var has_reservation := not reserved.is_empty()
	if not has_reservation and requested == previous:
		return result
	for iteration in range(3):
		for a in range(previous.size()):
			if done[a]>=0.0: continue
			for b in range(a+1,previous.size()):
				if done[b] >= 0.0: continue
				var path_a := result[a]
				var path_b := result[b]
				if has_reservation:
					path_a = reserved.get(a, path_a)
					path_b = reserved.get(b, path_b)
				if laterally_separate(previous[a],path_a,previous[b],path_b): continue
				if moving_apart(previous[a],path_a,previous[b],path_b): continue
				var gap := signed_gap(distances[a],distances[b],lap_length)
				var reference_a := speeds[a] / metrics[a]
				var reference_b := speeds[b] / metrics[b]
				if has_reservation and reserved.has(a) != reserved.has(b):
					# Reserve the sweep against nearby lane changes for its full
					# remaining duration. A wheel can brake during that window.
					var approach := maxf(reference_a, reference_b) * reservation_seconds
					if absf(gap) < MERGE_GAP + approach:
						if reserved.has(a):
							result[b] = previous[b]
						else:
							result[a] = previous[a]
						continue
				var relative := reference_b - reference_a
				if can_merge(gap, relative, dt): continue
				# Existing legal followers may move apart without a new-merge buffer.
				var first: float = previous[a]-previous[b]; var last: float = result[a]-result[b]
				if absf(first)<LATERAL_CONTACT and leaves_safely(gap,relative,dt): continue
				if absf(last)>absf(first) and leaves_safely(gap,relative,dt): continue
				# The group was accepted as one move. A new lateral request
				# cannot enter its reserved corridor during the glide.
				if reserved.has(a) or reserved.has(b):
					if not reserved.has(a): result[a] = previous[a]
					if not reserved.has(b): result[b] = previous[b]
					continue
				var delta: float = last-first
				if absf(delta)<0.000001: continue
				var fraction := clampf((absf(first)-LATERAL_CLEARANCE)/absf(delta),0.0,1.0)
				result[a]=lerpf(previous[a],result[a],fraction)
				result[b]=lerpf(previous[b],result[b],fraction)
	return result

static func physical_order(distances: Array[float], active: Array[int], lap_length: float = 250.0) -> Dictionary:
	# Unwrap at the largest empty piece of track, including lapped traffic.
	var order: Array[int]=active.duplicate()
	order.sort_custom(func(a: int,b: int)->bool:
		var pa:=fposmod(distances[a],lap_length);var pb:=fposmod(distances[b],lap_length)
		return a>b if absf(pa-pb)<0.000000001 else pa<pb)
	var front:=0;var biggest:=-1.0
	for index in range(order.size()):
		var next: int=order[(index+1)%order.size()]
		var gap: float=fposmod(distances[next],lap_length)-fposmod(distances[order[index]],lap_length)
		if index==order.size()-1: gap+=lap_length
		gap=maxf(0.0,gap)
		if gap>biggest: biggest=gap;front=index
	var sorted: Array[int]=[];var coordinates: Dictionary={};var previous:=0.0
	for k in range(order.size()):
		var rider: int=order[posmod(front-k,order.size())]
		var coordinate:=fposmod(distances[rider],lap_length)
		if k>0:
			while coordinate>previous+0.00001: coordinate-=lap_length
		coordinates[rider]=coordinate;previous=coordinate;sorted.append(rider)
	return {"order":sorted,"coordinates":coordinates}
