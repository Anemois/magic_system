extends SceneTree
## Rebuilds every mesh and the hall scene.
## Run from the project folder: godot --headless -s tools/build_art.gd
## Change colours and shapes here, not in the generated files in game/art.

const OUT := "res://game/art/"

const STONE := Color("8a7f9c")
const STONE_DARK := Color("6a6084")
const STONE_LIGHT := Color("aea2b8")
const WOOD := Color("7d4a4c")
const WOOD_DARK := Color("55303f")
const BRASS := Color("c98a3a")
const STRAW := Color("d8a45c")
const CLOTH := Color("8c2f4e")
const ROBE := Color("74568c")
const ROBE_LIGHT := Color("ead9ba")
const GLOVE := Color("efe2cf")

const GALLERY_MARK := 5.4

var toon: ShaderMaterial
var cloth: ShaderMaterial
var rng := RandomNumberGenerator.new()
var triangles := 0


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	rng.seed = 77
	toon = _material("toon", "toon_material")
	cloth = _material("cloth", "cloth_material")
	_material("floor", "floor_material")
	_hall()
	_banners()
	_mage()
	_dummy()
	print("triangles in all meshes: ", triangles)
	quit()


func _material(shader: String, file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	ResourceSaver.save(m, OUT + file + ".tres")
	return load(OUT + file + ".tres")


func _save(b: MeshBaker, file: String, material: Material) -> void:
	triangles += b.triangle_count()
	ResourceSaver.save(b.commit(material), OUT + file + ".res", ResourceSaver.FLAG_COMPRESS)


## The hall is saved in slices along its length, so the camera and the spell
## lights only draw the slices they reach.
func _hall() -> void:
	var slices: Array[MeshBaker] = []
	for i in HallPlan.SLICES:
		slices.append(MeshBaker.new())
	var at := func(z: float) -> MeshBaker: return slices[HallPlan.slice_of(z)]
	var b := MeshBaker.new()
	var w := HallPlan.HALF_WIDE
	var l := HallPlan.HALF_LONG
	var h := HallPlan.HIGH
	# Side walls and ceiling also keep the moonlight inside the window's shape.
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (w + 0.5), h / 2.0, 0), Vector3(1.0, h + 1.0, l * 2.0 + 2.0), STONE_DARK)
		b.mark(HallPlan.Part.GALLERY)
		_gallery(b, side)
		b.mark(HallPlan.Part.FIXED)
	b.box(Vector3(0, h + 0.6, 0), Vector3(w * 2.0 + 2.0, 1.0, l * 2.0 + 2.0), Color("211c42"))
	_window_wall(slices[0])
	_door_wall(slices[-1])

	var rows := HallPlan.column_rows()
	for z in rows:
		at.call(z).mark(HallPlan.Part.ROOF)
		_arch(at.call(z), z)
		at.call(z).mark(HallPlan.Part.FIXED)
	for side: float in [-1.0, 1.0]:
		for z in rows:
			var here: MeshBaker = at.call(z)
			here.mark(HallPlan.Part.COLUMN, side * HallPlan.COLUMN_X, z)
			_column(here, Vector3(side * HallPlan.COLUMN_X, 0, z))
			here.mark(HallPlan.Part.ROOF)
			_aisle_arch(here, side, z)
			here.mark(HallPlan.Part.GALLERY)
			_gallery_brace(here, side, z)
			here.mark(HallPlan.Part.FIXED)
		for k in rows.size() - 1:
			var middle := rows[k] + HallPlan.BAY / 2.0
			_shelf(at.call(middle), side, middle, 0.0)
			_shelf(at.call(middle), side, middle, HallPlan.GALLERY_Y + 0.15)
			at.call(middle).mark(HallPlan.Part.ROOF)
			_side_arch(at.call(middle), side, middle)
			at.call(middle).mark(HallPlan.Part.FIXED)
	for slice in slices:
		slice.mark(HallPlan.Part.GALLERY)
	for z in range(-23, 24):
		for side: float in [-1.0, 1.0]:
			for part: float in [0.0, 0.5]:
				at.call(z + part).cylinder(Vector3(side * HallPlan.GALLERY_EDGE, HallPlan.GALLERY_Y + 0.6, z + part), 0.028, 0.028, 0.95, 5, BRASS.darkened(0.15))

	for slice in slices:
		slice.mark(HallPlan.Part.FIXED)

	for spot: Vector4 in [Vector4(-11.75, 0, 1.4, 1.0), Vector4(11.75, 0, -7.2, -1.0), Vector4(-11.75, 0, -16.8, 1.0), Vector4(11.75, 0, 10.8, -1.0)]:
		_ladder(at.call(spot.z), Vector3(spot.x, spot.y, spot.z), spot.w)
	for t in HallPlan.TABLES:
		_table(at.call(t.y), Vector3(t.x, 0, t.y))
	for z in rows:
		_book_pile(at.call(z), Vector3(-HallPlan.COLUMN_X - 0.75, 0, z + rng.randf_range(-0.3, 0.3)))
		if rng.randf() < 0.75:
			_book_pile(at.call(z), Vector3(HallPlan.COLUMN_X + 0.8, 0, z + rng.randf_range(-0.3, 0.3)))
	for slice in slices:
		slice.mark(HallPlan.Part.ROOF)
	for spot in HallPlan.LANTERNS:
		_lantern(at.call(spot.z), spot, 7.4)
	for slice in slices:
		slice.mark(HallPlan.Part.GALLERY)
	for spot in HallPlan.AISLE_LAMPS:
		_lantern(at.call(spot.z), spot, HallPlan.GALLERY_Y - spot.y - 0.2)
	_save(b, "hall_walls", toon)
	for i in slices.size():
		_save(slices[i], "hall_%d" % (i + 1), toon)
	_orrery()


## The far wall is a flat sheet with a round hole for the rose window.
func _window_wall(b: MeshBaker) -> void:
	var z := -HallPlan.HALF_LONG
	var center := Vector2(0, 9.6)
	var radius := 4.7
	var segments := 64
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for s in segments + 1:
		var dir := Vector2.from_angle(TAU * s / segments)
		var reach := minf(14.0 / maxf(absf(dir.x), 0.0001), (10.0 if dir.y < 0.0 else 8.5) / maxf(absf(dir.y), 0.0001))
		var inner := center + dir * radius
		var outer := center + dir * reach
		v.append(Vector3(inner.x, inner.y, z))
		v.append(Vector3(outer.x, outer.y, z))
		n.append_array([Vector3.BACK, Vector3.BACK])
	for s in segments:
		idx.append_array([s * 2, s * 2 + 2, s * 2 + 1, s * 2 + 2, s * 2 + 3, s * 2 + 1])
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_INDEX] = idx
	b.add_arrays(a, Transform3D.IDENTITY, STONE_DARK)
	var flat := Basis(Vector3.RIGHT, PI / 2.0)
	var c := Vector3(0, 9.6, z)
	var k15 := radius / 3.1
	b.ring(c, 2.95 * k15, 3.4 * k15, STONE_LIGHT, flat, 0.0, 72)
	b.ring(c, 1.98 * k15, 2.10 * k15, STONE, flat, 0.0, 60)
	b.ring(c, 0.86 * k15, 1.00 * k15, STONE, flat, 0.0, 40)
	for k in 12:
		var turn := Basis(Vector3.BACK, TAU * k / 12.0)
		b.box(c + turn * Vector3(0, 1.97 * k15, 0), Vector3(0.14, 2.1 * k15, 0.2), STONE, turn)
		var bud := Basis(Vector3.BACK, TAU * (k + 0.5) / 12.0)
		b.ring(c + bud * Vector3(0, 2.5 * k15, 0), 0.27 * k15, 0.36 * k15, STONE, flat, 0.0, 20)
	# A raised step and a low shelf of books below the window
	b.box(Vector3(0, 0.12, z + 1.0), Vector3(15.0, 0.24, 2.0), STONE)
	b.box(Vector3(0, 0.12, z + 2.05), Vector3(15.0, 0.18, 0.14), BRASS)
	for x: float in [-5.6, -2.8, 0.0, 2.8, 5.6]:
		b.box(Vector3(x, 1.1, z + 0.45), Vector3(2.5, 1.9, 0.6), WOOD_DARK)
		for row in 2:
			b.box(Vector3(x, 0.75 + row * 0.8, z + 0.62), Vector3(2.3, 0.62, 0.35), Color("22122a"))
			var at := x - 1.05
			while at < x + 1.0:
				var wide := rng.randf_range(0.07, 0.15)
				var tall := rng.randf_range(0.42, 0.56)
				b.box(Vector3(at + wide / 2.0, 0.46 + row * 0.8 + tall / 2.0, z + 0.68), Vector3(wide * 0.92, tall, 0.34), _book_color())
				at += wide
		b.box(Vector3(x, 2.12, z + 0.45), Vector3(2.65, 0.14, 0.75), WOOD)


## Behind the player: tall doors under a brass arch.
func _door_wall(b: MeshBaker) -> void:
	var z := HallPlan.HALF_LONG
	b.box(Vector3(0, 8.5, z + 0.5), Vector3(28, 18.5, 1.0), STONE_DARK)
	var flat := Basis(Vector3.RIGHT, PI / 2.0)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 1.32, 2.6, z - 0.08), Vector3(2.5, 5.2, 0.22), WOOD)
		for x: float in [0.35, 1.32, 2.28]:
			b.box(Vector3(side * x, 2.6, z - 0.2), Vector3(0.12, 5.2, 0.08), WOOD_DARK)
		for y: float in [0.7, 2.6, 4.5]:
			b.box(Vector3(side * 1.32, y, z - 0.24), Vector3(2.4, 0.16, 0.06), BRASS)
		b.ring(Vector3(side * 0.42, 2.3, z - 0.32), 0.13, 0.19, BRASS, flat, 0.0, 20)
		b.box(Vector3(side * 2.95, 2.9, z - 0.2), Vector3(0.6, 5.8, 0.6), STONE_LIGHT)
		b.box(Vector3(side * 2.95, 5.95, z - 0.22), Vector3(0.8, 0.25, 0.8), BRASS)
		for k in 2:
			_shelf_flat(b, Vector3(side * (5.2 + k * 3.4), 0, z - 0.3))
	b.cylinder(Vector3(0, 5.2, z - 0.05), 2.58, 2.58, 0.2, 40, WOOD_DARK, flat)
	b.ring(Vector3(0, 5.2, z - 0.2), 2.5, 3.0, STONE_LIGHT, flat, 0.0, 56)
	b.ring(Vector3(0, 5.2, z - 0.35), 1.2, 1.3, BRASS, flat, 0.0, 40)
	b.ball(Vector3(0, 5.2 + 1.25, z - 0.4), 0.2, Color("ffe9b8"), Vector3.ONE, 0.6)
	# A clock that has stopped
	var c := Vector3(0, 11.6, z - 0.1)
	b.cylinder(c, 1.7, 1.7, 0.2, 48, Color("e8dcc0"), flat)
	b.ring(c + Vector3(0, 0, -0.1), 1.6, 1.95, BRASS, flat, 0.0, 56)
	for k in 12:
		var turn := Basis(Vector3.BACK, TAU * k / 12.0)
		b.box(c + turn * Vector3(0, 1.36, 0) + Vector3(0, 0, -0.14), Vector3(0.08, 0.26, 0.05), Color("33203a"), turn)
	b.box(c + Basis(Vector3.BACK, 0.9) * Vector3(0, 0.4, 0) + Vector3(0, 0, -0.16), Vector3(0.11, 0.9, 0.04), Color("33203a"), Basis(Vector3.BACK, 0.9))
	b.box(c + Basis(Vector3.BACK, -0.35) * Vector3(0, 0.55, 0) + Vector3(0, 0, -0.18), Vector3(0.07, 1.2, 0.04), Color("33203a"), Basis(Vector3.BACK, -0.35))


func _column(b: MeshBaker, at: Vector3) -> void:
	var high := HallPlan.COLUMN_HIGH
	b.box(at + Vector3(0, 0.2, 0), Vector3(1.25, 0.4, 1.25), STONE_LIGHT)
	b.cylinder(at + Vector3(0, 0.58, 0), 0.58, 0.46, 0.36, 14, STONE)
	b.cylinder(at + Vector3(0, high / 2.0, 0), 0.42, 0.36, high - 1.2, 14, STONE)
	for y: float in [1.7, GALLERY_MARK, high - 1.0]:
		b.ring(at + Vector3(0, y, 0), 0.36, 0.49, BRASS, Basis.IDENTITY, 0.0, 26)
	b.cylinder(at + Vector3(0, high - 0.4, 0), 0.36, 0.68, 0.6, 14, STONE_LIGHT)
	b.box(at + Vector3(0, high, 0), Vector3(1.35, 0.26, 1.35), STONE_LIGHT)


## Ribs over the middle of the hall.
func _arch(b: MeshBaker, z: float) -> void:
	var top := HallPlan.HIGH - 0.6
	for side: float in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		for k in 15:
			var a := k / 14.0 * PI * 0.5
			pts.append(Vector3(side * HallPlan.COLUMN_X * cos(a), HallPlan.COLUMN_HIGH + (top - HallPlan.COLUMN_HIGH) * pow(sin(a), 0.82), z))
		b.tube(pts, 0.30, STONE, 8)
	b.ball(Vector3(0, top, z), 0.5, BRASS)


## A small arch from each column to the wall.
func _aisle_arch(b: MeshBaker, side: float, z: float) -> void:
	var pts := PackedVector3Array()
	for k in 11:
		var a := k / 10.0 * PI
		pts.append(Vector3(side * (10.5 - cos(a) * 2.5), HallPlan.COLUMN_HIGH + sin(a) * 1.7, z))
	b.tube(pts, 0.2, STONE, 8)


## Pointed arches between columns, along the hall.
func _side_arch(b: MeshBaker, side: float, z: float) -> void:
	var pts := PackedVector3Array()
	for k in 17:
		var t := k / 16.0 * 2.0 - 1.0
		pts.append(Vector3(side * HallPlan.COLUMN_X, HallPlan.COLUMN_HIGH + 0.1 + (1.0 - pow(absf(t), 1.7)) * 2.3, z + t * HallPlan.BAY / 2.0))
	b.tube(pts, 0.22, STONE, 8)


func _shelf(b: MeshBaker, side: float, z: float, y: float) -> void:
	var x := side * 12.62
	var long := HallPlan.BAY - 0.7
	for edge: float in [-1.0, 0.0, 1.0]:
		b.box(Vector3(x, y + 2.9, z + edge * long / 2.0), Vector3(0.62, 5.8, 0.14), WOOD_DARK)
	b.box(Vector3(side * 12.86, y + 2.9, z), Vector3(0.1, 5.8, long), Color("22122a"))
	for row in 9:
		b.box(Vector3(x, y + 0.12 + row * 0.7, z), Vector3(0.6, 0.08, long), WOOD)
	b.box(Vector3(x, y + 5.95, z), Vector3(0.8, 0.22, long + 0.3), WOOD)
	b.box(Vector3(x - side * 0.36, y + 5.95, z), Vector3(0.05, 0.12, long + 0.1), BRASS)


## Shelves against the door wall
func _shelf_flat(b: MeshBaker, at: Vector3) -> void:
	b.box(at + Vector3(0, 2.4, 0.1), Vector3(3.1, 4.8, 0.4), WOOD_DARK)
	for row in 6:
		b.box(at + Vector3(0, 0.12 + row * 0.78, -0.12), Vector3(2.95, 0.08, 0.5), WOOD)
		if row == 5:
			continue
		var x := -1.4
		while x < 1.32:
			var wide := rng.randf_range(0.07, 0.16)
			var tall := rng.randf_range(0.42, 0.62)
			b.box(at + Vector3(x + wide / 2.0, 0.16 + row * 0.78 + tall / 2.0, -0.14), Vector3(wide * 0.92, tall, 0.36), _book_color())
			x += wide
	b.box(at + Vector3(0, 4.85, -0.05), Vector3(3.3, 0.2, 0.7), WOOD)


## The upper walkway with its brass rail.
func _gallery(b: MeshBaker, side: float) -> void:
	var y := HallPlan.GALLERY_Y
	var edge := side * HallPlan.GALLERY_EDGE
	var long := HallPlan.HALF_LONG * 2.0
	b.box(Vector3(side * (HallPlan.GALLERY_EDGE + 1.2), y, 0), Vector3(2.4, 0.24, long), WOOD)
	b.box(Vector3(edge, y, 0), Vector3(0.12, 0.36, long), WOOD_DARK)
	b.box(Vector3(edge - side * 0.07, y, 0), Vector3(0.04, 0.12, long), BRASS)
	b.box(Vector3(edge, y + 1.05, 0), Vector3(0.10, 0.07, long), BRASS)
	b.box(Vector3(edge, y + 0.30, 0), Vector3(0.06, 0.05, long), BRASS.darkened(0.2))


func _gallery_brace(b: MeshBaker, side: float, z: float) -> void:
	b.box(Vector3(side * 11.35, HallPlan.GALLERY_Y - 0.72, z), Vector3(0.16, 1.9, 0.18), WOOD_DARK, Basis(Vector3.BACK, side * 0.75))
	b.ball(Vector3(side * HallPlan.GALLERY_EDGE, HallPlan.GALLERY_Y + 1.16, z), 0.11, BRASS)


func _table(b: MeshBaker, at: Vector3) -> void:
	b.box(at + Vector3(0, 0.78, 0), Vector3(1.15, 0.09, 2.3), WOOD.lightened(0.08))
	b.box(at + Vector3(0, 0.72, 0), Vector3(1.0, 0.06, 2.1), WOOD_DARK)
	for x: float in [-0.45, 0.45]:
		for z: float in [-0.98, 0.98]:
			b.cylinder(at + Vector3(x, 0.36, z), 0.045, 0.07, 0.72, 8, WOOD_DARK)
	# An open book, a pile and a candle
	for side: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, 0.3) * Basis(Vector3.BACK, side * 0.16)
		b.box(at + Vector3(0.1, 0.86, -0.35) + turn * Vector3(side * 0.16, 0, 0), Vector3(0.31, 0.035, 0.42), Color("f3e3bd"), turn)
	var y := 0.825
	for k in 4:
		var thick := rng.randf_range(0.05, 0.1)
		b.box(at + Vector3(-0.15, y + thick / 2.0, 0.55), Vector3(0.38, thick, 0.5), _book_color(), Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)))
		y += thick
	b.cylinder(at + Vector3(0.35, 0.92, 0.2), 0.035, 0.035, 0.2, 8, Color("f0e4c8"))
	b.ball(at + Vector3(0.35, 1.07, 0.2), 0.035, Color("ffc35a"), Vector3(0.8, 1.7, 0.8), 1.0)
	b.box(at + Vector3(0, 0.40, 1.65), Vector3(0.62, 0.08, 0.5), WOOD)
	b.box(at + Vector3(0, 0.20, 1.65), Vector3(0.5, 0.36, 0.4), WOOD_DARK)


## Brass rings turning above the middle of the hall. Each ring is its own mesh.
func _orrery() -> void:
	var sizes: Array[float] = [3.0, 2.25, 1.5]
	var worlds: Array[Color] = [Color("4f8fc0"), Color("c9664a"), Color("d8b45c")]
	for i in 3:
		var b := MeshBaker.new()
		var r := sizes[i]
		b.ring(Vector3.ZERO, r - 0.05, r + 0.05, BRASS, Basis.IDENTITY, 0.0, 72)
		b.ring(Vector3.ZERO, r - 0.18, r - 0.14, BRASS.darkened(0.2), Basis.IDENTITY, 0.0, 72)
		for k in 36:
			var a := TAU * k / 36.0
			b.box(Vector3(cos(a), 0, sin(a)) * (r - 0.1), Vector3(0.12, 0.03, 0.03), BRASS.lightened(0.1), Basis(Vector3.UP, -a))
		b.ball(Vector3(r, 0, 0), 0.32 - i * 0.05, worlds[i])
		b.ring(Vector3(r, 0, 0), 0.40 - i * 0.05, 0.47 - i * 0.05, BRASS, Basis(Vector3.RIGHT, 0.5), 0.0, 28)
		b.ball(Vector3(-r, 0, 0), 0.10, BRASS)
		if i == 2:
			b.ball(Vector3.ZERO, 0.55, Color("ffd68a"), Vector3.ONE, 0.75)
			for k in 12:
				var way := Basis(Vector3.UP, TAU * k / 12.0) * Basis(Vector3.BACK, 0.5 if k % 2 == 0 else -0.5)
				b.cylinder(way * Vector3(0.72, 0, 0), 0.07, 0.0, 0.36, 5, BRASS, way * Basis(Vector3.BACK, -PI / 2.0))
		_save(b, "orrery_%d" % (i + 1), toon)
	var rod := MeshBaker.new()
	rod.cylinder(Vector3(0, 2.6, 0), 0.045, 0.045, 4.2, 8, BRASS.darkened(0.2))
	_save(rod, "orrery_rod", toon)


func _ladder(b: MeshBaker, at: Vector3, lean: float) -> void:
	var turn := Basis(Vector3.BACK, 0.10 * lean)
	for edge: float in [-0.28, 0.28]:
		b.box(at + turn * Vector3(0, 2.7, edge), Vector3(0.09, 5.5, 0.07), BRASS.darkened(0.25), turn)
	for k in 12:
		b.box(at + turn * Vector3(0, 0.35 + k * 0.43, 0), Vector3(0.07, 0.06, 0.56), WOOD.lightened(0.12), turn)


func _book_color() -> Color:
	var palette: Array[Color] = [Color("8c2f4e"), Color("2f6f7a"), Color("3b4f9c"), Color("b06a35"), Color("6b3f86"), Color("35705a"), Color("a63d3d"), Color("cfa75f")]
	return palette[rng.randi() % palette.size()].darkened(rng.randf() * 0.35)


func _book_pile(b: MeshBaker, at: Vector3) -> void:
	var y := 0.0
	for k in rng.randi_range(4, 8):
		var thick := rng.randf_range(0.07, 0.14)
		var turn := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6))
		var size := Vector3(rng.randf_range(0.36, 0.5), thick, rng.randf_range(0.48, 0.62))
		var c := _book_color()
		var mid := at + Vector3(rng.randf_range(-0.05, 0.05), y + thick / 2.0, rng.randf_range(-0.05, 0.05))
		b.box(mid, size, c, turn)
		b.box(mid + turn * Vector3(0.03, 0, 0), Vector3(size.x, thick * 0.72, size.z * 0.95), Color("e6d6b4"), turn)
		y += thick


func _lantern(b: MeshBaker, at: Vector3, chain: float) -> void:
	b.box(at + Vector3(0, chain / 2.0 + 0.4, 0), Vector3(0.03, chain, 0.03), BRASS.darkened(0.4))
	b.cylinder(at + Vector3(0, 0.36, 0), 0.30, 0.04, 0.24, 6, BRASS)
	b.cylinder(at + Vector3(0, -0.32, 0), 0.10, 0.24, 0.14, 6, BRASS)
	b.cylinder(at, 0.15, 0.19, 0.46, 6, Color("ffb45a"), Basis.IDENTITY, 0.9)
	for k in 6:
		var turn := Basis(Vector3.UP, TAU * k / 6.0)
		b.box(at + turn * Vector3(0.23, 0, 0), Vector3(0.03, 0.52, 0.03), BRASS, turn)


func _banners() -> void:
	var b := MeshBaker.new()
	for side: float in [-1.0, 1.0]:
		for k in 7:
			var z := HallPlan.column_rows()[k] + HallPlan.BAY / 2.0
			var hue := CLOTH if (k + (0 if side < 0 else 1)) % 2 == 0 else Color("1f6470")
			var x := side * (HallPlan.COLUMN_X - 0.1)
			var left := PackedVector3Array()
			var right := PackedVector3Array()
			var free := PackedFloat32Array()
			var colors: Array[Color] = []
			for s in 15:
				var t := s / 14.0
				var y := 11.4 - t * 4.4
				var half := 0.72 * (1.0 if t < 0.8 else 1.0 - (t - 0.8) * 4.6)
				left.append(Vector3(x, y, z - half))
				right.append(Vector3(x, y, z + half))
				free.append(t)
				colors.append(BRASS if s in [2, 3, 11] else hue)
			b.strip(left, right, Vector3(-side, 0, 0), colors, free)
	_save(b, "banners", cloth)


func _mage() -> void:
	# Robe: loose at the hem, fixed at the shoulders.
	var robe := MeshBaker.new()
	var free := func(p: Vector2) -> float: return clampf(1.0 - p.y / 1.0, 0.0, 1.0) * 0.8
	robe.lathe(PackedVector2Array([Vector2(0.60, 0.03), Vector2(0.55, 0.16), Vector2(0.47, 0.40), Vector2(0.37, 0.72), Vector2(0.30, 0.98), Vector2(0.29, 1.16), Vector2(0.20, 1.34), Vector2(0.08, 1.40)]), 40, ROBE, free, 9, 0.13)
	robe.lathe(PackedVector2Array([Vector2(0.625, 0.02), Vector2(0.605, 0.10)]), 40, BRASS, free, 9, 0.13)
	robe.lathe(PackedVector2Array([Vector2(0.47, 0.92), Vector2(0.42, 1.06), Vector2(0.31, 1.24), Vector2(0.12, 1.41)]), 32, ROBE_LIGHT, func(p: Vector2) -> float: return clampf((1.24 - p.y) * 1.2, 0.0, 0.5), 6, 0.10)
	robe.lathe(PackedVector2Array([Vector2(0.485, 0.90), Vector2(0.462, 0.945)]), 32, BRASS, func(_p: Vector2) -> float: return 0.4, 6, 0.10)
	# Scarf tails
	for tail in 2:
		var left := PackedVector3Array()
		var right := PackedVector3Array()
		var loose := PackedFloat32Array()
		var colors: Array[Color] = []
		for s in 14:
			var t := s / 13.0
			var c := Vector3(0.10 + tail * 0.13 + t * 0.12, 1.36 - t * (0.95 - tail * 0.2), 0.30 + t * 0.34)
			left.append(c - Vector3(0.075, 0, 0))
			right.append(c + Vector3(0.075, 0, 0))
			loose.append(0.15 + t * 1.25)
			colors.append(Color("f0b04a") if s >= 11 else Color("d8543c"))
		robe.strip(left, right, Vector3.BACK, colors, loose)
	_save(robe, "mage_robe", cloth)

	var head := MeshBaker.new()
	head.ring(Vector3(0, 1.40, 0), 0.10, 0.27, Color("d8543c"), Basis(Vector3.RIGHT, 0.12), 0.0, 28)
	head.ball(Vector3(0, 1.64, 0.0), 0.27, ROBE, Vector3(1.0, 1.04, 1.06))
	# Hood tip droops to one side.
	var tip := PackedVector3Array()
	var width := PackedFloat32Array()
	for k in 13:
		var t := k / 12.0
		tip.append(Vector3(-0.02 - t * t * 0.46, 1.70 + sin(t * 2.0) * 0.36 - t * t * 0.20, 0.03 + t * 0.16))
		width.append(lerpf(0.262, 0.035, pow(t, 0.8)))
	head.taper(tip, width, ROBE, 20)
	head.ball(tip[12], 0.055, BRASS)
	head.tube(PackedVector3Array([tip[7] + Vector3(0, 0, -0.001), tip[7], tip[8]]), width[7] + 0.012, BRASS, 16)
	head.ring(Vector3(0, 1.62, -0.13), 0.185, 0.255, ROBE_LIGHT, Basis(Vector3.RIGHT, PI / 2.0 - 0.1), 0.0, 28)
	head.ball(Vector3(0, 1.62, -0.10), 0.205, Color("0b0718"))
	for side: float in [-0.075, 0.075]:
		head.ball(Vector3(side, 1.645, -0.285), 0.032, Color("ffe9a8"), Vector3(1, 1.5, 0.6), 0.9)
	_save(head, "mage_head", toon)

	# Three fat fingers and a thumb read better than a real hand at this distance.
	var glove := MeshBaker.new()
	glove.ball(Vector3.ZERO, 0.105, GLOVE, Vector3(1.0, 0.72, 1.05), 0.07)
	for f in 3:
		var spread := (f - 1.0) * 0.066
		glove.taper(PackedVector3Array([Vector3(spread * 0.8, 0.0, -0.05), Vector3(spread * 1.15, 0.022, -0.12), Vector3(spread * 1.25, 0.055, -0.175)]), PackedFloat32Array([0.045, 0.043, 0.036]), GLOVE, 10, 0.07)
		glove.ball(Vector3(spread * 1.25, 0.055, -0.175), 0.037, GLOVE, Vector3.ONE, 0.07)
	glove.taper(PackedVector3Array([Vector3(0.06, 0.0, 0.0), Vector3(0.125, 0.03, -0.03), Vector3(0.150, 0.065, -0.065)]), PackedFloat32Array([0.045, 0.042, 0.035]), GLOVE, 10, 0.07)
	glove.ball(Vector3(0.150, 0.065, -0.065), 0.036, GLOVE, Vector3.ONE, 0.07)
	glove.ring(Vector3(0, 0, 0.10), 0.065, 0.118, BRASS, Basis(Vector3.RIGHT, PI / 2.0), 0.05, 20)
	glove.ball(Vector3(0, 0, 0.105), 0.094, ROBE, Vector3(1, 1, 0.80))      # the wrist, for who looks from behind
	glove.ring(Vector3(0, 0, 0.145), 0.052, 0.088, ROBE_LIGHT, Basis(Vector3.RIGHT, PI / 2.0), 0.0, 20)
	_save(glove, "mage_glove", toon)

	var book := MeshBaker.new()
	for side: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.BACK, side * 0.32)
		book.box(turn * Vector3(side * 0.15, -0.018, 0), Vector3(0.30, 0.02, 0.40), CLOTH, turn)
		book.box(turn * Vector3(side * 0.142, 0.012, 0), Vector3(0.27, 0.045, 0.36), Color("f3e3bd"), turn)
		for row in 5:
			book.box(turn * Vector3(side * 0.142, 0.036, -0.12 + row * 0.055), Vector3(0.19, 0.003, 0.014), Color("6b4a7c"), turn)
	_save(book, "mage_book", toon)

	var stitch := MeshBaker.new()
	stitch.box(Vector3.ZERO, Vector3(0.075, 0.075, 0.03), Color.WHITE, Basis(Vector3.BACK, PI / 4.0))
	_save(stitch, "heat_stitch", null)


func _dummy() -> void:
	var b := MeshBaker.new()
	b.cylinder(Vector3(0, 0.05, 0), 0.50, 0.44, 0.10, 14, WOOD_DARK)
	b.cylinder(Vector3(0, 0.45, 0), 0.07, 0.07, 0.9, 10, WOOD)
	b.lathe(PackedVector2Array([Vector2(0.05, 0.62), Vector2(0.30, 0.72), Vector2(0.38, 1.0), Vector2(0.36, 1.3), Vector2(0.24, 1.52), Vector2(0.05, 1.56)]), 24, STRAW)
	for y: float in [0.80, 1.44]:
		b.ring(Vector3(0, y, 0), 0.27, 0.36, Color("7a3b34"), Basis.IDENTITY, 0.0, 28)
	var tilt := Basis(Vector3.BACK, PI / 2.0)
	b.cylinder(Vector3(0, 1.28, 0), 0.05, 0.05, 1.45, 8, WOOD, tilt)
	for side: float in [-1.0, 1.0]:
		for k in 7:
			var a := TAU * k / 7.0
			var fan := Basis(Vector3.BACK, side * -PI / 2.0) * Basis(Vector3(cos(a), 0, sin(a)), 0.32)
			b.cylinder(Vector3(side * 0.80, 1.28, 0) , 0.012, 0.022, 0.30, 5, STRAW.lightened(0.15), fan)
	# Painted target on the chest, facing the caster.
	var face := Basis(Vector3.RIGHT, PI / 2.0)
	var rings: Array = [[0.25, Color("f2e4c8"), 0.36], [0.17, Color("c23a45"), 0.375], [0.085, Color("f2e4c8"), 0.39]]
	for r: Array in rings:
		b.cylinder(Vector3(0, 1.08, r[2]), r[0], r[0], 0.03, 24, r[1], face)
	b.ball(Vector3(0, 1.76, 0), 0.24, STRAW, Vector3(1, 0.95, 1))
	for side: float in [-0.085, 0.085]:
		b.ball(Vector3(side, 1.78, 0.215), 0.034, Color("1a1030"))
	b.box(Vector3(0, 1.67, 0.225), Vector3(0.13, 0.018, 0.02), Color("7a3b34"), Basis(Vector3.BACK, 0.12))
	_save(b, "dummy", toon)

	var helmet := MeshBaker.new()
	helmet.cylinder(Vector3(0, 0.10, 0), 0.265, 0.20, 0.24, 18, Color("7f86b8"))
	helmet.ring(Vector3(0, -0.01, 0), 0.24, 0.295, BRASS, Basis.IDENTITY, 0.0, 28)
	_save(helmet, "dummy_helmet", toon)
