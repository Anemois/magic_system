extends SceneTree
## Creates the effect scenes, the spell, the mage, the dummy and the hall.
## Run: godot --headless -s tools/build_scenes.gd
## Afterwards you can open and edit the .tscn files in the editor. Running this
## again overwrites those edits.

const ART := "res://game/art/"

var quad := QuadMesh.new()
var root_of_scene: Node


func _init() -> void:
	_mage()
	_dummy()
	_hall()
	quit()


# --- helpers ---------------------------------------------------------------

func _pack(n: Node, path: String) -> void:
	_own(n, n)
	var p := PackedScene.new()
	p.pack(n)
	var err := ResourceSaver.save(p, path)
	print(path, "" if err == OK else "  ERROR %d" % err)
	n.free()


func _own(n: Node, top: Node) -> void:
	for c in n.get_children():
		c.owner = top
		_own(c, top)


func _shader(name: String, values := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % name)
	for k: String in values:
		m.set_shader_parameter(k, values[k])
	return m


func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 2.0
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	t.width = 64
	return t


func _particles(parent: Node, name: String, amount: int, life: float, mat: ParticleProcessMaterial, mesh: Mesh, draw: Material, one_shot := true, explosive := 1.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = name
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = explosive
	p.emitting = false
	p.process_material = mat
	p.draw_pass_1 = mesh
	p.material_override = draw
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-5, -5, -5), Vector3(10, 10, 10))   # fixed, so it is never recalculated
	p.fixed_fps = 60
	parent.add_child(p)
	return p


func _process_mat(speed: Vector2, size: Vector2, gravity := Vector3.ZERO, sphere := 0.1) -> ParticleProcessMaterial:
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = sphere
	m.direction = Vector3.UP
	m.spread = 180.0
	m.initial_velocity_min = speed.x
	m.initial_velocity_max = speed.y
	m.scale_min = size.x
	m.scale_max = size.y
	m.gravity = gravity
	return m


func _spark_mat(color := Color(1.0, 0.62, 0.22), boost := 5.0, see_through := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(color.r * boost, color.g * boost, color.b * boost)
	# Sparks skip the depth pass, so the ink lines do not outline them.
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if see_through else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A thin diamond, so sparks are drawn strokes and not squares.
func _spark_mesh(width: float, length: float) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, length * 0.35, 0), Vector3(width, 0, 0), Vector3(0, -length * 0.65, 0), Vector3(-width, 0, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _mesh(parent: Node, name: String, mesh: Mesh, mat: Material = null, shadow := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = name
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


# --- actors ----------------------------------------------------------------

func _mage() -> void:
	var n := Node3D.new()
	n.name = "Mage"
	n.set_script(load("res://game/mage.gd"))
	var body := Node3D.new()
	body.name = "Body"
	body.rotation.y = -0.16
	n.add_child(body)
	_mesh(body, "Robe", load(ART + "mage_robe.res"), null, true)
	var head := Node3D.new()
	head.name = "Head"
	body.add_child(head)
	_mesh(head, "Hood", load(ART + "mage_head.res"), null, true)
	_mesh(n, "Book", load(ART + "mage_book.res"), null, true)
	_mesh(n, "GloveLeft", load(ART + "mage_glove.res"), null, true).scale = Vector3(-1.15, 1.15, 1.15)
	_mesh(n, "GloveRight", load(ART + "mage_glove.res"), null, true).scale = Vector3(1.15, 1.15, 1.15)
	_pack(n, "res://game/mage.tscn")


func _dummy() -> void:
	var n := Node3D.new()
	n.name = "Dummy"
	n.set_script(load("res://game/dummy.gd"))
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	n.add_child(pivot)
	_mesh(pivot, "Body", load(ART + "dummy.res"), null, true)
	_mesh(pivot, "Helmet", load(ART + "dummy_helmet.res"), null, true).rotation.z = -0.12
	_pack(n, "res://game/dummy.tscn")


func _hall() -> void:
	var n := Node3D.new()
	n.name = "Hall"
	n.set_script(load("res://game/hall.gd"))
	var long := HallPlan.HALF_LONG * 2.0
	var wide := HallPlan.HALF_WIDE * 2.0
	_mesh(n, "Walls", load(ART + "hall_walls.res"), null, true)
	for i in HallPlan.SLICES:
		_mesh(n, "Slice%d" % (i + 1), load(ART + "hall_%d.res" % (i + 1)), null, true)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(wide + 1.0, long + 1.0)
	_mesh(n, "Floor", floor_mesh, load(ART + "floor_material.tres"))
	_mesh(n, "Banners", load(ART + "banners.res"), null, true)

	var orrery := Node3D.new()
	orrery.name = "Orrery"
	orrery.position = Vector3(0, 11.2, 0)
	n.add_child(orrery)
	_mesh(orrery, "Rod", load(ART + "orrery_rod.res"))
	for i in 3:
		_mesh(orrery, "Ring%d" % (i + 1), load(ART + "orrery_%d.res" % (i + 1)))

	var books := Node3D.new()
	books.name = "Books"
	books.set_script(load("res://game/bookshelves.gd"))
	books.set("book_material", load(ART + "toon_material.tres"))
	n.add_child(books)

	var pane := QuadMesh.new()
	pane.size = Vector2(9.7, 9.7)
	_mesh(n, "Window", pane, _shader("window")).position = Vector3(0, 9.6, -HallPlan.HALF_LONG - 0.35)

	# Moonlight falls through the real window frame, so its pattern lands on the floor.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.52, 0.74, 1.0)
	moon.light_energy = 1.25
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 46.0
	moon.shadow_bias = 0.06
	moon.shadow_normal_bias = 1.2
	moon.rotation = Vector3(deg_to_rad(-31.0), PI, 0.0)
	n.add_child(moon)

	var shaft := QuadMesh.new()
	shaft.size = Vector2(2.2, 21.0)
	for i in 5:
		var tilt := deg_to_rad(31.0)
		var s := _mesh(n, "Shaft%d" % (i + 1), shaft, _shader("light_shaft", {seed = i * 1.7 + 0.3, strength = 0.085 - absf(i - 2.0) * 0.012}))
		s.position = Vector3((i - 2) * 1.5, 9.6 - sin(tilt) * 9.0, -HallPlan.HALF_LONG + 0.6 + cos(tilt) * 9.0)
		s.rotation = Vector3(-(PI / 2.0 - tilt), (i - 2) * 0.05, 0.0)

	for spot in HallPlan.LANTERNS:
		_lamp(n, spot, 1.7, 10.0)
	for spot in HallPlan.AISLE_LAMPS:
		_lamp(n, spot, 1.3, 6.5)
	var sun := _lamp(n, Vector3(0, 11.2, 0), 1.5, 11.0)
	sun.name = "OrreryGlow"

	# A lamp over the first targets, so they are easy to read.
	var lamp := SpotLight3D.new()
	lamp.name = "TargetLamp"
	lamp.position = Vector3(0, 9.0, 6.0)
	lamp.rotation = Vector3(deg_to_rad(-62.0), 0, 0)
	lamp.light_color = Color(1.0, 0.72, 0.45)
	lamp.light_energy = 2.6
	lamp.spot_range = 13.0
	lamp.spot_angle = 36.0
	lamp.spot_attenuation = 0.6
	n.add_child(lamp)

	var dust_mat := _process_mat(Vector2(0.02, 0.10), Vector2(0.5, 1.4), Vector3.ZERO, 0.0)
	dust_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dust_mat.emission_box_extents = Vector3(7.0, 4.0, 17.0)
	dust_mat.scale_curve = _curve([Vector2(0, 0.0), Vector2(0.3, 1.0), Vector2(0.7, 1.0), Vector2(1, 0.0)])
	dust_mat.turbulence_enabled = true
	dust_mat.turbulence_noise_strength = 0.35
	dust_mat.turbulence_influence_min = 0.02
	dust_mat.turbulence_influence_max = 0.05
	var dust := _particles(n, "Dust", 240, 9.0, dust_mat, _spark_mesh(0.013, 0.026), _spark_mat(Color(0.62, 0.78, 1.0), 0.9), false, 0.0)
	dust.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	dust.position = Vector3(0, 4.2, 0.0)
	dust.preprocess = 9.0
	dust.emitting = true
	dust.fixed_fps = 30
	dust.visibility_aabb = AABB(Vector3(-9, -5, -19), Vector3(18, 10, 38))

	var env := WorldEnvironment.new()
	env.name = "World"
	var w := Environment.new()
	w.background_mode = Environment.BG_COLOR
	w.background_color = Color(0.03, 0.03, 0.09)
	w.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	w.ambient_light_color = Color(0.20, 0.20, 0.45)
	w.ambient_light_energy = 0.5
	w.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	w.tonemap_white = 5.0
	w.tonemap_exposure = 1.1
	w.glow_enabled = true
	w.glow_normalized = false
	w.glow_intensity = 0.42
	w.glow_strength = 1.0
	w.glow_bloom = 0.0
	w.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	w.glow_hdr_threshold = 1.15
	for i in 7:
		w.set_glow_level(i, [0.0, 0.7, 0.8, 0.6, 0.45, 0.25, 0.0][i])
	w.adjustment_enabled = true
	w.adjustment_saturation = 1.08
	w.adjustment_contrast = 1.04
	w.fog_enabled = true
	w.fog_light_color = Color(0.13, 0.14, 0.36)
	w.fog_density = 0.0115
	w.fog_sky_affect = 0.0
	env.environment = w
	n.add_child(env)
	_pack(n, "res://game/hall.tscn")


func _lamp(n: Node, at: Vector3, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = "Lantern"
	l.position = at
	l.light_color = Color(1.0, 0.62, 0.30)
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.0
	n.add_child(l, true)
	return l
