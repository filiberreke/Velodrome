extends SceneTree
# Run with Godot installed: godot --headless --path PROJECT --script res://test_scratch_lap_rules.gd
const Rules = preload("res://scratch_lap_rules.gd")
func _initialize() -> void:
	var rules = Rules.new()
	rules.reset(5)
	assert(is_equal_approx(Rules.ahead_gap(760.0, 515.0), 5.0))
	assert(is_equal_approx(Rules.ahead_gap(500.0, 510.0), 10.0))
	var positions: Array[float] = [743.0, 501.0, 504.0, 507.0, 250.0]
	var ends: Array[float] = [-1.0, -1.0, -1.0, -1.0, -1.0]
	rules.examine(positions, ends, 100.0)
	assert(rules.credits[0] == 0)
	positions[0] = 749.5 # 248.5m ahead of the bunch tail (rear-wheel contact).
	rules.examine(positions, ends, 101.0)
	assert(rules.credits[0] == 1)
	rules.examine(positions, ends, 102.0)
	assert(rules.events.size() == 1)
	ends = [107.0, 104.0, 105.0, 106.0, 110.0]
	assert(rules.better(0, 1, ends, positions))
	rules.reset(5)
	assert(rules.credits[0] == 0 and rules.events.is_empty())
	# Passing through the same physical point without a full-lap advantage is not a gain.
	positions = [520.0, 501.0, 504.0, 507.0, 250.0]
	ends = [-1.0, -1.0, -1.0, -1.0, -1.0]
	rules.examine(positions, ends, 10.0)
	positions[0] = 524.0
	rules.examine(positions, ends, 11.0)
	assert(rules.credits[0] == 0)
	# The exact same detector works for player and all AI rider IDs.
	rules.reset(5)
	positions = [501.0, 504.0, 507.0, 743.0, 245.0]
	rules.examine(positions, ends, 10.0)
	positions[3] = 749.5
	rules.examine(positions, ends, 11.0)
	assert(rules.credits[3] == 1)
	# The front of the Gent bunch can lap a rider before its tail gets there.
	# Both riders remain eligible for a second lap and repeat samples count once.
	rules.LAP_M = 1000.0 / 6.0
	rules.reset(5)
	var lap: float = rules.LAP_M
	positions = [500.0, 504.0, 508.0, 500.0 + lap - 3.0, 508.0 - lap + 3.0]
	rules.examine(positions, ends, 20.0)
	positions = [502.0, 506.0, 510.0, positions[3] + 4.0, positions[4]]
	rules.examine(positions, ends, 21.0)
	assert(rules.credits == [0, 0, 0, 1, -1])
	assert(rules.events.size() == 2)
	rules.examine(positions, ends, 22.0)
	assert(rules.events.size() == 2)
	positions = [502.0 + lap, 506.0 + lap, 510.0 + lap, positions[3] + 2.0 * lap, positions[4]]
	rules.examine(positions, ends, 23.0)
	assert(rules.credits == [0, 0, 0, 2, -2])
	assert(rules.events.size() == 4)
	# A rider two laps down can regain a lap by catching the same bunch.
	positions[4] = positions[0] - lap + 1.0
	rules.examine(positions, ends, 24.0)
	assert(rules.credits[4] == -1 and rules.events.size() == 5)
	print("SCRATCH_LAP_RULES_OK")
	quit(0)
