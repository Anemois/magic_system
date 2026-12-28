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


func _hall() -> void:
	var b := MeshBaker.new()
	# Side walls and ceiling also keep the moonlight inside the window's shape.
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 6.6, 5, -5), Vector3(1.0, 11, 30), STONE_DARK)
	b.box(Vector3(0, 11.2, -5), Vector3(15, 1.0, 30), Color("211c42"))
	b.box(Vector3(0, 5, 10.2), Vector3(15, 12, 0.4), STONE_DARK)
	_end_wall(b)

	for side: float in [-1.0, 1.0]:
		for k in 7:
			_column(b, Vector3(side * 4.75, 0, 5.0 - k * 4.0))
		for k in 6:
			_shelf(b, side, 3.0 - k * 4.0)
	for k in 7:
		_arch(b, 5.0 - k * 4.0)

	_ladder(b, Vector3(-5.05, 0, -4.2), 1.0)
	_ladder(b, Vector3(5.05, 0, -8.6), -1.0)
	for spot: Vector3 in [Vector3(-3.9, 0, -1.4), Vector3(4.0, 0, -4.9), Vector3(-4.0, 0, -9.6), Vector3(3.7, 0, -12.4), Vector3(3.9, 0, 0.6), Vector3(-3.7, 0, -14.9)]:
		_book_pile(b, spot)
	for spot: Vector3 in [Vector3(-3.1, 6.1, -3), Vector3(3.1, 6.1, -7), Vector3(-3.1, 6.1, -11), Vector3(3.1, 6.1, -15)]:
		_lantern(b, spot)
	_save(b, "hall", toon)


func _end_wall(b: MeshBaker) -> void:
	var z := -18.8
	var center := Vector2(0, 6.0)
	var radius := 3.1
	var segments := 64
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for s in segments + 1:
		var dir := Vector2.from_angle(TAU * s / segments)
		var reach := minf(7.5 / maxf(absf(dir.x), 0.0001), (6.5 if dir.y < 0.0 else 5.5) / maxf(absf(dir.y), 0.0001))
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
	var c := Vector3(0, 6.0, z)
	b.ring(c, 2.95, 3.4, STONE_LIGHT, flat, 0.0, 72)
	b.ring(c, 1.98, 2.10, STONE, flat, 0.0, 60)
	b.ring(c, 0.86, 1.00, STONE, flat, 0.0, 40)
	for k in 12:
		var turn := Basis(Vector3.BACK, TAU * k / 12.0)
		b.box(c + turn * Vector3(0, 1.97, 0), Vector3(0.10, 2.1, 0.16), STONE, turn)
		var bud := Basis(Vector3.BACK, TAU * (k + 0.5) / 12.0)
		b.ring(c + bud * Vector3(0, 2.5, 0), 0.27, 0.36, STONE, flat, 0.0, 20)


func _column(b: MeshBaker, at: Vector3) -> void:
	b.box(at + Vector3(0, 0.18, 0), Vector3(1.0, 0.36, 1.0), STONE_LIGHT)
	b.cylinder(at + Vector3(0, 0.5, 0), 0.46, 0.38, 0.28, 12, STONE)
	b.cylinder(at + Vector3(0, 3.4, 0), 0.34, 0.30, 5.6, 12, STONE)
	b.ring(at + Vector3(0, 1.5, 0), 0.31, 0.41, BRASS, Basis.IDENTITY, 0.0, 24)
	b.ring(at + Vector3(0, 5.4, 0), 0.28, 0.38, BRASS, Basis.IDENTITY, 0.0, 24)
	b.cylinder(at + Vector3(0, 6.4, 0), 0.30, 0.56, 0.5, 12, STONE_LIGHT)
	b.box(at + Vector3(0, 6.75, 0), Vector3(1.1, 0.22, 1.1), STONE_LIGHT)


func _arch(b: MeshBaker, z: float) -> void:
	for side: float in [-1.0, 1.0]:
		var pts := PackedVector3Array()
		for k in 13:
			var a := k / 12.0 * PI * 0.40
			pts.append(Vector3(side * (4.75 - 7.0 * (1.0 - cos(a))), 6.8 + 7.0 * sin(a) * 0.58, z))
		b.tube(pts, 0.26, STONE, 8)
	b.ball(Vector3(0, 10.7, z), 0.4, BRASS)


func _shelf(b: MeshBaker, side: float, z: float) -> void:
	var x := side * 5.82
	for edge: float in [-1.0, 1.0]:
		b.box(Vector3(x, 2.9, z + edge * 1.62), Vector3(0.62, 5.8, 0.12), WOOD_DARK)
	b.box(Vector3(side * 6.06, 2.9, z), Vector3(0.1, 5.8, 3.2), Color("22122a"))
	for row in 9:
		b.box(Vector3(x, 0.12 + row * 0.7, z), Vector3(0.6, 0.08, 3.2), WOOD)
	b.box(Vector3(x, 5.95, z), Vector3(0.8, 0.22, 3.5), WOOD)
	b.box(Vector3(x - side * 0.36, 5.95, z), Vector3(0.05, 0.12, 3.3), BRASS)


func _ladder(b: MeshBaker, at: Vector3, lean: float) -> void:
	var turn := Basis(Vector3.BACK, 0.14 * lean)
	for edge: float in [-0.28, 0.28]:
		b.box(at + turn * Vector3(0, 2.4, edge), Vector3(0.09, 4.9, 0.07), BRASS.darkened(0.25), turn)
	for k in 11:
		b.box(at + turn * Vector3(0, 0.35 + k * 0.42, 0), Vector3(0.07, 0.06, 0.56), WOOD.lightened(0.12), turn)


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


func _lantern(b: MeshBaker, at: Vector3) -> void:
	b.box(at + Vector3(0, 2.2, 0), Vector3(0.03, 3.8, 0.03), BRASS.darkened(0.4))
	b.cylinder(at + Vector3(0, 0.36, 0), 0.30, 0.04, 0.24, 6, BRASS)
	b.cylinder(at + Vector3(0, -0.32, 0), 0.10, 0.24, 0.14, 6, BRASS)
	b.cylinder(at, 0.15, 0.19, 0.46, 6, Color("ffb45a"), Basis.IDENTITY, 0.9)
	for k in 6:
		var turn := Basis(Vector3.UP, TAU * k / 6.0)
		b.box(at + turn * Vector3(0.23, 0, 0), Vector3(0.03, 0.52, 0.03), BRASS, turn)


func _banners() -> void:
	var b := MeshBaker.new()
	for side: float in [-1.0, 1.0]:
		for k in 5:
			var z := 1.0 - k * 4.0
			var hue := CLOTH if (k + (0 if side < 0 else 1)) % 2 == 0 else Color("1f6470")
			var x := side * 4.05
			var left := PackedVector3Array()
			var right := PackedVector3Array()
			var free := PackedFloat32Array()
			var colors: Array[Color] = []
			for s in 15:
				var t := s / 14.0
				var y := 6.4 - t * 3.0
				var half := 0.48 * (1.0 if t < 0.8 else 1.0 - (t - 0.8) * 4.6)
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
