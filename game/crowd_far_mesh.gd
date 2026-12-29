extends RefCounted
## Distance version of the crowd people: one small mesh per posture instead of
## one per pose. UV.x holds the same body-region ids as the Blender meshes, so
## crowd.gdshader keeps every person's own shirt, skin, hair and trousers.
## People face +Z with their feet on the origin, like crowd_people.glb.
const SKIN := 0
const HAIR := 1
const SHIRT := 2
const BOTTOM := 3
const SHOES := 4
const DARK := 5
const ACCENT := 8
const COAT := 14
const CUFF := 15

static var cache := {}

static func posture(variant: String) -> String:
	return ("seat" if variant.begins_with("seat") else "stand") + ("_cheer" if variant.ends_with("cheer") else "")

## `wear` = "" for a dry day, or the clothes for "rain" or "snow" (standing people only).
static func get_mesh(key: String, wear := "") -> ArrayMesh:
	var id := key + wear
	if not cache.has(id): cache[id] = _build(key.begins_with("seat"), key.ends_with("cheer"), wear)
	return cache[id]

static func _build(seated: bool, cheering: bool, wear: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coat := COAT if wear == "rain" else SHIRT
	var sleeve := SKIN if wear == "" else coat
	var shoes := SHOES if wear == "" else DARK
	var hip := 0.46 if seated else 0.86
	var lean := -0.06 if seated else 0.0
	for side in [-1.0, 1.0]:
		var x: float = side * 0.095
		if seated:
			_limb(st, Vector3(x, 0.52, 0.0), Vector3(x, 0.50, 0.46), 0.085, 0.07, BOTTOM)
			_limb(st, Vector3(x, 0.50, 0.44), Vector3(x, 0.08, 0.46), 0.065, 0.05, BOTTOM)
			_limb(st, Vector3(x, 0.05, 0.40), Vector3(x, 0.05, 0.63), 0.05, 0.04, SHOES)
		else:
			_limb(st, Vector3(x, 0.92, 0), Vector3(x * 1.1, 0.07, 0), 0.10, 0.06, BOTTOM)
			_limb(st, Vector3(x * 1.1, 0.05, -0.08), Vector3(x * 1.1, 0.05, 0.17), 0.05, 0.04, shoes)
		var shoulder := Vector3(side * 0.20, hip + 0.52, lean)
		if cheering:
			var elbow := Vector3(side * 0.28, hip + 0.80, lean + 0.06)
			_limb(st, shoulder, elbow, 0.055, 0.045, coat)
			_limb(st, elbow, Vector3(side * 0.26, hip + 1.10, lean + 0.05), 0.042, 0.045, sleeve)
		else:
			var elbow := Vector3(side * 0.26, hip + 0.24, lean + 0.02)
			var hand := Vector3(side * 0.13, hip + 0.16, 0.24) if seated else Vector3(side * 0.24, hip - 0.04, 0.10)
			_limb(st, shoulder, elbow, 0.055, 0.045, coat)
			_limb(st, elbow, hand, 0.042, 0.04, sleeve)
	_body(st, [[hip - 0.02, 0.165, 0.11], [hip + 0.28, 0.17, 0.115], [hip + 0.54, 0.205, 0.11], [hip + 0.61, 0.06, 0.06]], lean, coat)
	if wear != "": _body(st, [[hip - 0.18, 0.225, 0.19], [hip + 0.04, 0.21, 0.18], [hip + 0.24, 0.175, 0.125]], lean, coat)
	_body(st, [[hip + 0.60, 0.055, 0.055], [hip + 0.68, 0.10, 0.11], [hip + 0.80, 0.115, 0.125]], lean + 0.01, SKIN)
	if wear == "snow":
		_body(st, [[hip + 0.77, 0.15, 0.155], [hip + 0.83, 0.15, 0.155]], lean, CUFF)
		_body(st, [[hip + 0.82, 0.145, 0.15], [hip + 0.90, 0.115, 0.12], [hip + 0.955, 0.02, 0.02]], lean, ACCENT)
	elif wear == "rain":
		# The hood; for whoever has an umbrella the shader makes hair of it.
		_body(st, [[hip + 0.62, 0.115, 0.12], [hip + 0.80, 0.145, 0.145]], lean - 0.04, coat, 0.6)
		_body(st, [[hip + 0.79, 0.145, 0.15], [hip + 0.88, 0.115, 0.125], [hip + 0.93, 0.02, 0.02]], lean - 0.01, coat, 0.6)
		if not cheering:
			var top := Vector3(-0.10, hip + 1.17, 0.10)
			_limb(st, Vector3(-0.19, hip + 0.28, 0.18), top, 0.011, 0.011, DARK, 0.9)
			for k in 8:
				var rim := [Vector3(sin(TAU * k / 8.0), 0, cos(TAU * k / 8.0)) * 0.5, Vector3(sin(TAU * (k + 1) / 8.0), 0, cos(TAU * (k + 1) / 8.0)) * 0.5]
				var a: Vector3 = top + rim[0] + Vector3.DOWN * 0.17
				var b: Vector3 = top + rim[1] + Vector3.DOWN * 0.17
				var n: Vector3 = (rim[0] + rim[1]).normalized() * 0.33 + Vector3.UP
				_quad(st, [[a, n], [b, n], [top, n], [top, n]], ACCENT, 0.9)
				_quad(st, [[b, -n], [a, -n], [top, -n], [top, -n]], ACCENT, 0.9)
	else: _body(st, [[hip + 0.79, 0.12, 0.13], [hip + 0.86, 0.105, 0.115], [hip + 0.91, 0.02, 0.02]], lean, HAIR)
	return st.commit()

## Six-sided stack of ellipses, open at both ends (they sit inside another part).
static func _body(st: SurfaceTool, rings: Array, z: float, region: int, mark := 0.5) -> void:
	for r in rings.size() - 1:
		for k in 6:
			var quad := []
			for corner in [[r, k], [r + 1, k], [r + 1, k + 1], [r, k + 1]]:
				var ring: Array = rings[corner[0]]
				var angle: float = TAU * float(corner[1]) / 6.0
				var direction := Vector3(sin(angle), 0, cos(angle))
				quad.append([Vector3(direction.x * ring[1], ring[0], z + direction.z * ring[2]), direction])
			_quad(st, quad, region, mark)

## Four-sided tapered bar with smooth normals.
static func _limb(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, region: int, mark := 0.5) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.8 else Vector3.UP).normalized()
	for k in 4:
		var n0 := u.rotated(axis, TAU * (k + 0.5) / 4.0)
		var n1 := u.rotated(axis, TAU * (k + 1.5) / 4.0)
		_quad(st, [[a + n0 * ra, n0], [b + n0 * rb, n0], [b + n1 * rb, n1], [a + n1 * ra, n1]], region, mark)

## `mark` goes into UV.y: 0.6 = a hood, 0.9 = an umbrella (see crowd.gdshader).
static func _quad(st: SurfaceTool, q: Array, region: int, mark := 0.5) -> void:
	var facing: Vector3 = (q[1][0] - q[0][0]).cross(q[2][0] - q[0][0])
	# Godot front faces are clockwise.
	var order := [0, 2, 1, 0, 3, 2] if facing.dot(q[0][1] + q[2][1]) > 0.0 else [0, 1, 2, 0, 2, 3]
	st.set_uv(Vector2((region + 0.5) / 16.0, mark))
	for i in order:
		st.set_normal(q[i][1])
		st.add_vertex(q[i][0])
