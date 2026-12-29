class_name MeshBaker
extends RefCounted
## Joins many simple shapes into one mesh, so a whole room is one draw call.
## Colour goes into the vertices. Alpha means "glow" for the toon material and
## "looseness" for the cloth material.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()
var _marks: Array[Vector4] = []            # first vertex, kind, x, z


## What the toon material does with the shapes added from now on, when the camera
## goes up high. See HallPlan.Part.
func mark(kind: int, x := 0.0, z := 0.0) -> void:
	_marks.append(Vector4(_v.size(), kind, x, z))


func add(mesh: Mesh, at: Transform3D, color: Color, glow := 0.0) -> void:
	for s in mesh.get_surface_count():
		add_arrays(mesh.surface_get_arrays(s), at, color, glow)


func add_arrays(a: Array, at: Transform3D, color: Color, glow := 0.0) -> void:
	var base := _v.size()
	var nb := at.basis.inverse().transposed()
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c := Color(color.r, color.g, color.b, glow).srgb_to_linear()
	c.a = glow
	for k in verts.size():
		_v.append(at * verts[k])
		_n.append((nb * norms[k]).normalized())
		_c.append(c)
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size()))
	for k in idx:
		_i.append(base + k)


func box(center: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY, glow := 0.0) -> void:
	var m := BoxMesh.new()
	m.size = size
	add(m, Transform3D(turn, center), color, glow)


func cylinder(center: Vector3, bottom: float, top: float, height: float, sides: int, color: Color, turn := Basis.IDENTITY, glow := 0.0) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = bottom
	m.top_radius = top
	m.height = height
	m.radial_segments = sides
	m.rings = 1
	add(m, Transform3D(turn, center), color, glow)


func ball(center: Vector3, radius: float, color: Color, squash := Vector3.ONE, glow := 0.0) -> void:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 20
	m.rings = 10
	add(m, Transform3D(Basis.from_scale(squash), center), color, glow)


func ring(center: Vector3, inner: float, outer: float, color: Color, turn := Basis.IDENTITY, glow := 0.0, segments := 48) -> void:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = segments
	m.ring_segments = 8
	add(m, Transform3D(turn, center), color, glow)


## Spins a side profile (x = radius, y = height) around the Y axis.
func lathe(profile: PackedVector2Array, sides: int, color: Color, looseness := Callable(), folds := 0, fold_depth := 0.0) -> void:
	var base := _v.size()
	var lin := color.srgb_to_linear()
	for p in profile.size():
		var prev := profile[maxi(p - 1, 0)]
		var next := profile[mini(p + 1, profile.size() - 1)]
		var slope := (next - prev).normalized()
		for s in sides + 1:
			var a := TAU * s / sides
			var t := 1.0 - clampf(profile[p].y / maxf(profile[-1].y, 0.001), 0.0, 1.0)
			var r := profile[p].x * (1.0 + sin(a * folds) * fold_depth * t)
			_v.append(Vector3(cos(a) * r, profile[p].y, sin(a) * r))
			_n.append(Vector3(cos(a) * slope.y, -slope.x, sin(a) * slope.y).normalized())
			var free: float = looseness.call(profile[p]) if looseness.is_valid() else 0.0
			_c.append(Color(lin.r, lin.g, lin.b, free))
	for p in profile.size() - 1:
		for s in sides:
			var a := base + p * (sides + 1) + s
			var b := a + sides + 1
			_i.append_array([a, a + 1, b, b, a + 1, b + 1])


## A tube along a line of points.
func tube(points: PackedVector3Array, radius: float, color: Color, sides := 8, glow := 0.0) -> void:
	var same := PackedFloat32Array()
	same.resize(points.size())
	same.fill(radius)
	taper(points, same, color, sides, glow)


## A tube whose thickness changes along the way.
func taper(points: PackedVector3Array, radii: PackedFloat32Array, color: Color, sides := 8, glow := 0.0) -> void:
	var base := _v.size()
	var lin := color.srgb_to_linear()
	for p in points.size():
		var dir := (points[mini(p + 1, points.size() - 1)] - points[maxi(p - 1, 0)]).normalized()
		var side := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.UP).normalized()
		var up := side.cross(dir)
		for s in sides + 1:
			var a := TAU * s / sides
			var n := side * cos(a) + up * sin(a)
			_v.append(points[p] + n * radii[p])
			_n.append(n)
			_c.append(Color(lin.r, lin.g, lin.b, glow))
	for p in points.size() - 1:
		for s in sides:
			var a := base + p * (sides + 1) + s
			var b := a + sides + 1
			_i.append_array([a, b, a + 1, b, b + 1, a + 1])


## A flat strip through pairs of points, for cloth.
func strip(left: PackedVector3Array, right: PackedVector3Array, normal: Vector3, colors: Array[Color], looseness: PackedFloat32Array) -> void:
	var base := _v.size()
	for p in left.size():
		var c := colors[mini(p, colors.size() - 1)].srgb_to_linear()
		c.a = looseness[p]
		for v: Vector3 in [left[p], right[p]]:
			_v.append(v)
			_n.append(normal)
			_c.append(c)
	for p in left.size() - 1:
		var a := base + p * 2
		_i.append_array([a, a + 1, a + 2, a + 2, a + 1, a + 3])


func triangle_count() -> int:
	return _i.size() / 3


func commit(material: Material) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_INDEX] = _i
	if not _marks.is_empty():
		var kinds := PackedVector2Array()
		var places := PackedVector2Array()
		var now := Vector4.ZERO
		var next := 0
		for k in _v.size():
			while next < _marks.size() and int(_marks[next].x) <= k:
				now = _marks[next]
				next += 1
			kinds.append(Vector2(now.y, 0))
			places.append(Vector2(now.z, now.w))
		a[Mesh.ARRAY_TEX_UV] = kinds
		a[Mesh.ARRAY_TEX_UV2] = places
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, material)
	return m
