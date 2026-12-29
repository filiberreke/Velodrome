extends RefCounted
## Shared two-rider contact constraint. Both riders submit motion before either
## is accepted. Watts never grant priority, and a sweep cannot tunnel through a bike.
const LENGTH := 2.0
const WIDTH := 0.85
const EPS := 0.00001

static func constrain_lanes(positions: Array[float], speeds: Array[float], previous: Array[float], requested: Array[float], finished: Array[float], dt: float, lap_length: float = 250.0) -> Array[float]:
	var result: Array[float] = requested.duplicate()
	if finished[0] >= 0.0 or finished[1] >= 0.0: return result
	var gap := fposmod(positions[0]-positions[1]+lap_length*0.5,lap_length)-lap_length*0.5
	if absf(gap) >= LENGTH-EPS and absf(speeds[0]-speeds[1]) <= 0.5:
		# A matched wheel can cross behind the leader. The exact step solve
		# preserves longitudinal clearance throughout that lateral sweep.
		return result
	# Include acceleration uncertainty when reserving a lateral path. The exact
	# longitudinal solve follows after normal power, drag and gravity integration.
	if absf(gap) - absf(speeds[0]-speeds[1])*dt - 5.0*dt*dt >= LENGTH: return result
	var first := previous[0]-previous[1]
	var last := result[0]-result[1]
	if first*last > 0.0 and absf(last) >= WIDTH+EPS and absf(first) >= WIDTH: return result
	# Leaving an existing wheel corridor is allowed; closing speed is constrained
	# until the rider is actually clear, rather than assuming an instant lane jump.
	if absf(first) < WIDTH and first*last >= 0.0 and absf(last) >= absf(first): return result
	var change := last-first
	if absf(change) <= EPS: return previous.duplicate()
	var fraction := clampf((absf(first)-WIDTH-EPS)/absf(change),0.0,1.0)
	for i in range(2): result[i] = lerpf(previous[i],result[i],fraction)
	return result

static func lateral_window(first: float, last: float) -> Vector2:
	var change := last-first
	if absf(change) < EPS:
		return Vector2(0.0,1.0) if absf(first) < WIDTH else Vector2(1.0,0.0)
	var a := (-WIDTH-first)/change
	var b := (WIDTH-first)/change
	return Vector2(maxf(0.0,minf(a,b)),minf(1.0,maxf(a,b)))

static func constrain_steps(positions: Array[float], previous_lanes: Array[float], lanes: Array[float], requested: Array[float], finished: Array[float], lap_length: float = 250.0) -> Array[float]:
	var result: Array[float] = requested.duplicate()
	if finished[0] >= 0.0 or finished[1] >= 0.0: return result
	var window := lateral_window(previous_lanes[0]-previous_lanes[1],lanes[0]-lanes[1])
	if window.x >= window.y: return result
	var gap := fposmod(positions[0]-positions[1]+lap_length*0.5,lap_length)-lap_length*0.5
	if absf(gap) < LENGTH-EPS:
		# Callers may load an old overlapping save; let riders separate without
		# inventing a position correction. New overlaps are prevented upstream.
		return result
	var leader := 0 if gap > 0.0 else 1
	var follower := 1-leader
	var clearance := absf(gap)-LENGTH-EPS
	for fraction in [window.x,window.y]:
		if fraction <= EPS: continue
		result[follower] = minf(result[follower],maxf(0.0,result[leader]+clearance/fraction))
	return result
