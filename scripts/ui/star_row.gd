class_name StarRow
extends Node3D
## Three stars in a row, each lit (earned) or dim. They are meshes, not text:
## the game's fonts have no star in them.

const POINTS := 5
const INNER := 0.45 ## Radius of the inner corners, as a fraction of the points'.

static var _mesh: ArrayMesh
static var _lit: StandardMaterial3D
static var _dim: StandardMaterial3D

var stars: Array[MeshInstance3D] = []
var _radius := 0.1


## [param radius]: of one star, in metres. [param spacing]: between centres.
func _init(radius: float, spacing: float) -> void:
	_radius = radius
	if _mesh == null:
		_mesh = _star_mesh()
		_lit = Mat.neon(Palette.GOLD, 2.6)
		_lit.cull_mode = BaseMaterial3D.CULL_DISABLED
		_dim = Mat.neon(Color(0.2, 0.17, 0.32), 1.0)
		_dim.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 3:
		var star := Mat.add_mesh(self, _mesh, _dim, Vector3(float(i - 1) * spacing, 0.0, 0.0))
		stars.append(star)
		set_star(i, false)


## Lights the first [param count] stars.
func show_stars(count: int) -> void:
	for i in stars.size():
		set_star(i, i < count)


## [param punch] scales the star, for the moment it lands.
func set_star(index: int, lit: bool, punch := 1.0) -> void:
	var star := stars[index]
	star.material_override = _lit if lit else _dim
	var s := _radius * punch
	star.scale = Vector3(s, s, s)


## A flat star of radius 1 in the XY plane, one point straight up.
static func _star_mesh() -> ArrayMesh:
	var verts := PackedVector3Array([Vector3.ZERO])
	var normals := PackedVector3Array([Vector3.BACK])
	for i in POINTS * 2:
		var a := PI * 0.5 + PI * float(i) / float(POINTS)
		var r := 1.0 if i % 2 == 0 else INNER
		verts.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
		normals.append(Vector3.BACK)
	var indices := PackedInt32Array()
	for i in POINTS * 2:
		indices.append_array(PackedInt32Array([0, 1 + (i + 1) % (POINTS * 2), 1 + i]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
