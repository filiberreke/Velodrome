extends RefCounted
## Collects quads that each face a stated direction, so walls get correct
## normals and back faces can be culled.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3) -> void:
	var normal := (c - a).cross(b - d).normalized()
	if normal.dot(facing) < 0.0:
		normal = -normal
	# Godot front faces are clockwise.
	if (b - a).cross(c - a).dot(facing) > 0.0:
		vertices.append_array(PackedVector3Array([a, c, b, a, d, c]))
	else:
		vertices.append_array(PackedVector3Array([a, b, c, a, c, d]))
	for i in 6: normals.append(normal)

func commit(parent: Node3D, label: String, material: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
