extends SceneTree
## The Ronde van Vlaanderen Brug: down in time at any speed, wide enough for the yacht, and the canal
## under it comes from far and goes on out of sight.
const World := preload("res://venues/flanders/flanders_world.gd")
const Flanders := preload("res://venues/flanders/flanders_route.gd")

class Wheel extends RefCounted:
	var progress := 0.0
	var away := false
	var node := Node3D.new()

class Race extends RefCounted:
	var car := Wheel.new()
	var lead := Wheel.new()
	var second := Wheel.new()
	func bunch(player: float) -> Vector2: return Vector2(player - 9.0, player + 12.0)

class Ride extends Node:
	var way := 1
	var progress := 0.0
	var speed := 0.0
	var convoy := Race.new()

var failures := 0

func check(ok: bool, text: String) -> void:
	if not ok:
		failures += 1
		push_error("FAILED: " + text)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	var route := Flanders.new()
	var world := World.new()
	root.add_child(world)
	world.prepare(route, preload("res://crowd_kit.gd").new(), 0.5, false)
	world.hills = route
	world._drawbridge()
	var bridge: Node3D = world.drawbridge
	var span := route.drawbridge
	check(is_equal_approx(bridge.middle, (span.from + span.to) * 0.5), "The bridge stands in its section")
	# The canal.
	var course := route.data.canal
	var road := route.roads[Flanders.BACK]
	for end in [0, course.size() - 1]:
		var gap := INF
		for item in route.roads: for p in item.points: gap = minf(gap, p.distance_to(course[end]))
		check(gap > 250.0, "The canal ends far from every road (%.0f m)" % gap)
	var sharpest := 0.0
	for i in range(2, course.size() - 2, 2): sharpest = maxf(sharpest, absf((course[i] - course[i - 2]).angle_to(course[i + 2] - course[i])))
	check(sharpest < 0.12, "It has no sharp corners (%.2f)" % sharpest)
	var crossed := 0
	for i in course.size() - 1:
		for k in range(0, road.points.size() - 8, 8):
			if Geometry2D.segment_intersects_segment(course[i], course[i + 1], road.points[k], road.points[k + 8]) != null:
				crossed += 1
				check(absf(k * route.STEP - bridge.middle) < 6.0, "Road and canal cross at the bridge")
	check(crossed == 1, "And only there (%d)" % crossed)
	# Room for the yacht: 17.3 m wide.
	bridge.lifted = 1.0
	bridge._show()
	var tips := []
	for leaf: Node3D in bridge.leaves: tips.append((leaf.get_parent().transform * leaf.transform * Vector3(0, 0, bridge.HINGE)).z)
	check(absf(tips[0] - tips[1]) > 18.5, "The yacht of the GO fits through (%.1f m)" % absf(tips[0] - tips[1]))
	# From a stroll to a sprint, and with a sudden jump just when it matters.
	for item in [[4.0, 4.0], [9.0, 9.0], [13.0, 13.0], [18.0, 18.0], [8.0, 17.0], [11.0, 21.0], [22.0, 22.0]]:
		var ride := Ride.new()
		ride.progress = 300.0
		ride.speed = item[0]
		var opened := 0.0
		var danger := 0
		var scraped := 0
		var waited := 0.0
		while ride.progress < bridge.middle + 420.0:
			if ride.progress > bridge.middle - 240.0: ride.speed = move_toward(ride.speed, item[1], 0.05)
			ride.progress += ride.speed / 30.0
			ride.convoy.car.progress = ride.progress + 45.0
			ride.convoy.lead.progress = ride.progress + 26.0
			ride.convoy.second.progress = ride.progress - 16.0
			world.animate(1.0 / 30.0, ride)
			opened = maxf(opened, bridge.lifted)
			for progress in [ride.progress + 45.0, ride.progress, ride.progress - 16.0]:
				if absf(progress - bridge.middle) < 23.0 and (bridge.lifted > 0.0 or bridge.barred > 0.4): danger += 1
			if bridge.boat.position.distance_to(bridge.position) < 10.0 and bridge.lifted < 1.0: scraped += 1
			if ride.progress > bridge.middle and bridge.lifted >= 1.0: waited += 1.0
		check(opened == 1.0 and scraped == 0, "Open for the boat at %s m/s (%d)" % [item, scraped])
		check(danger == 0, "Flat for the race at %s m/s (%d)" % [item, danger])
		check(waited > 0.0, "Open again behind the race at %s m/s" % [item])
		for wheel in [ride.convoy.car, ride.convoy.lead, ride.convoy.second]: wheel.node.free()
		ride.free()
	world.free()
	print("FLANDERS_DRAWBRIDGE failures=%d" % failures)
	quit(0 if failures == 0 else 1)
