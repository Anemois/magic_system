extends SceneTree
## Creates the effect scenes, the spell, the mage, the dummy and the hall.
## Run: godot --headless -s tools/build_scenes.gd
## Afterwards you can open and edit the .tscn files in the editor. Running this
## again overwrites those edits.

const ART := "res://game/art/"

var quad := QuadMesh.new()
var root_of_scene: Node


func _init() -> void:
	_gather()
	_chill()
	_ignite()
	_snap()
	_shards()
	_fizzle()
	_explosion()
	_pages()
	_scorch()
	_spell()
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


func _effect(name: String, seconds: float, script := "res://fx/effect.gd") -> Node3D:
	var n := Node3D.new()
	n.name = name
	n.set_script(load(script))
	n.set("seconds", seconds)
	return n


func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 2.0
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	t.width = 64
	return t


func _ramp(colors: Array, at: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.colors = PackedColorArray(colors)
	g.offsets = PackedFloat32Array(at)
	var t := GradientTexture1D.new()
	t.gradient = g
	t.width = 64
	t.use_hdr = true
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


func _flame_mat() -> ShaderMaterial:
	return _shader("puff")


func _smoke_mat() -> ShaderMaterial:
	return _shader("puff", {inner = Color(0.42, 0.34, 0.62), outer = Color(0.19, 0.14, 0.34), inner_boost = 1.0, outer_boost = 1.0, pointed = 0.0, opacity = 0.92, rise = 0.5})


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


func _along_speed(p: GPUParticles3D) -> void:
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY


func _mesh(parent: Node, name: String, mesh: Mesh, mat: Material = null, shadow := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = name
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


# --- effects ---------------------------------------------------------------

func _gather() -> void:
	var e := _effect("Gather", 0.5)
	var m := _process_mat(Vector2.ZERO, Vector2(0.7, 1.4))
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	m.emission_sphere_radius = 1.15
	m.radial_velocity_min = -5.2
	m.radial_velocity_max = -3.6
	m.orbit_velocity_min = 0.0
	m.scale_curve = _curve([Vector2(0, 0.2), Vector2(0.5, 1.0), Vector2(1, 0.0)])
	_along_speed(_particles(e, "Streaks", 30, 0.27, m, _spark_mesh(0.018, 0.5), _spark_mat(Color(0.35, 0.68, 1.0), 3.4), true, 0.75))
	_pack(e, "res://fx/gather.tscn")


func _chill() -> void:
	var e := _effect("Chill", 0.8)
	var m := _process_mat(Vector2(1.6, 4.0), Vector2(0.6, 1.5), Vector3(0, -1.5, 0), 0.2)
	m.damping_min = 5.0
	m.damping_max = 8.0
	m.scale_curve = _curve([Vector2(0, 1.2), Vector2(0.6, 0.9), Vector2(1, 0.0)])
	_along_speed(_particles(e, "Needles", 26, 0.42, m, _spark_mesh(0.030, 0.26), _spark_mat(Color(0.45, 1.0, 1.0), 2.6)))
	var mist := _process_mat(Vector2(0.4, 1.3), Vector2(0.35, 0.65), Vector3(0, -0.5, 0), 0.25)
	mist.angle_max = 360.0
	_particles(e, "Mist", 9, 0.6, mist, quad, _shader("puff", {inner = Color(0.80, 1.0, 1.0), outer = Color(0.30, 0.72, 0.90), inner_boost = 0.9, outer_boost = 0.55, pointed = 0.0, opacity = 0.55, rise = 0.4}))
	_pack(e, "res://fx/chill.tscn")


func _ignite() -> void:
	var e := _effect("Ignite", 0.8)
	var m := _process_mat(Vector2(0.6, 2.2), Vector2(0.35, 0.75), Vector3(0, 3.5, 0), 0.12)
	m.angle_min = -25.0
	m.angle_max = 25.0
	_particles(e, "Flames", 16, 0.42, m, quad, _flame_mat())
	var s := _process_mat(Vector2(2.0, 5.5), Vector2(0.6, 1.3), Vector3(0, -5, 0), 0.05)
	s.scale_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.0)])
	_along_speed(_particles(e, "Sparks", 22, 0.5, s, _spark_mesh(0.014, 0.24), _spark_mat()))
	_pack(e, "res://fx/ignite.tscn")


func _snap() -> void:
	var e := _effect("Snap", 0.4)
	var m := _process_mat(Vector2(2.4, 3.6), Vector2(0.6, 1.1), Vector3.ZERO, 0.3)
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	m.damping_min = 9.0
	m.damping_max = 12.0
	m.scale_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.0)])
	_along_speed(_particles(e, "Glints", 18, 0.28, m, _spark_mesh(0.02, 0.2), _spark_mat(Color(0.65, 0.92, 1.0), 3.0)))
	_pack(e, "res://fx/snap.tscn")


func _shards() -> void:
	var e := _effect("Shards", 1.1)
	var m := _process_mat(Vector2(1.5, 5.0), Vector2(0.5, 1.5), Vector3(0, -9.8, 0), 0.25)
	m.angular_velocity_min = -720.0
	m.angular_velocity_max = 720.0
	m.angle_max = 360.0
	m.particle_flag_rotate_y = true
	m.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	m.collision_bounce = 0.35
	m.collision_friction = 0.4
	m.scale_curve = _curve([Vector2(0, 1.0), Vector2(0.75, 0.9), Vector2(1, 0.0)])
	_particles(e, "Glass", 20, 1.0, m, _spark_mesh(0.045, 0.15), _spark_mat(Color(0.55, 0.88, 1.0), 1.7))
	_pack(e, "res://fx/shards.tscn")


func _fizzle() -> void:
	var e := _effect("Fizzle", 1.0)
	var m := _process_mat(Vector2(0.2, 0.7), Vector2(0.2, 0.42), Vector3(0, 1.2, 0), 0.08)
	m.angle_max = 360.0
	_particles(e, "Smoke", 8, 0.8, m, quad, _smoke_mat())
	_pack(e, "res://fx/fizzle.tscn")


func _explosion() -> void:
	var e := _effect("Explosion", 1.9, "res://fx/explosion.gd")
	var star_quad := QuadMesh.new()
	star_quad.size = Vector2(3.6, 3.6)
	_mesh(e, "Star", star_quad, _shader("star"))
	var ring_plane := PlaneMesh.new()
	ring_plane.size = Vector2(6.4, 6.4)
	_mesh(e, "Ring", ring_plane, _shader("shockwave"))

	var smoke := _process_mat(Vector2(0.7, 2.7), Vector2(0.9, 1.7), Vector3(0, 1.1, 0), 0.35)
	smoke.damping_min = 1.6
	smoke.damping_max = 2.6
	smoke.angle_max = 360.0
	smoke.scale_curve = _curve([Vector2(0, 0.45), Vector2(0.35, 1.0), Vector2(1, 1.25)])
	smoke.color_ramp = _ramp([Color(3.4, 1.5, 0.75), Color(1.25, 0.85, 0.95), Color(0.75, 0.8, 1.05)], [0.0, 0.22, 1.0])
	_particles(e, "Smoke", 16, 1.5, smoke, quad, _smoke_mat())

	var fire := _process_mat(Vector2(1.6, 5.4), Vector2(0.55, 1.25), Vector3(0, 2.4, 0), 0.25)
	fire.damping_min = 5.0
	fire.damping_max = 8.0
	fire.angle_min = -40.0
	fire.angle_max = 40.0
	fire.scale_curve = _curve([Vector2(0, 0.6), Vector2(0.25, 1.2), Vector2(1, 0.8)])
	_particles(e, "Fire", 24, 0.62, fire, quad, _flame_mat())

	var spark := _process_mat(Vector2(3.5, 11.0), Vector2(0.6, 1.6), Vector3(0, -9.0, 0), 0.15)
	spark.direction = Vector3(0, 1, 0.25)
	spark.spread = 95.0
	spark.damping_min = 0.6
	spark.damping_max = 1.6
	spark.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	spark.collision_bounce = 0.45
	spark.collision_friction = 0.25
	spark.scale_curve = _curve([Vector2(0, 1.0), Vector2(0.6, 0.8), Vector2(1, 0.0)])
	spark.color_ramp = _ramp([Color(1.6, 1.5, 1.2), Color(1, 0.8, 0.6), Color(0.75, 0.2, 0.1)], [0.0, 0.35, 1.0])
	_along_speed(_particles(e, "Sparks", 60, 1.05, spark, _spark_mesh(0.018, 0.34), _spark_mat()))

	var chunk := _process_mat(Vector2(2.0, 6.5), Vector2(0.5, 1.5), Vector3(0, -11, 0), 0.2)
	chunk.spread = 80.0
	chunk.angular_velocity_min = -500.0
	chunk.angular_velocity_max = 500.0
	chunk.particle_flag_rotate_y = true
	chunk.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	chunk.collision_bounce = 0.3
	chunk.collision_friction = 0.5
	chunk.color = Color(0.16, 0.12, 0.25)
	chunk.scale_curve = _curve([Vector2(0, 1.0), Vector2(0.8, 0.9), Vector2(1, 0.0)])
	var cube := BoxMesh.new()
	cube.size = Vector3(0.07, 0.07, 0.07)
	_particles(e, "Chunks", 12, 1.3, chunk, cube, _spark_mat(Color.WHITE, 1.0, false))
	_pack(e, "res://fx/explosion.tscn")


func _pages() -> void:
	var e := _effect("Pages", 4.2)
	var m := _process_mat(Vector2(1.5, 4.6), Vector2(0.7, 1.2), Vector3(0, -0.55, 0), 0.6)
	m.spread = 75.0
	m.damping_min = 1.6
	m.damping_max = 2.6
	m.angle_max = 360.0
	m.particle_flag_rotate_y = true
	m.angular_velocity_min = -200.0
	m.angular_velocity_max = 200.0
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 1.4
	m.turbulence_noise_scale = 2.2
	m.turbulence_influence_min = 0.05
	m.turbulence_influence_max = 0.14
	m.scale_curve = _curve([Vector2(0, 0.0), Vector2(0.08, 1.0), Vector2(0.85, 1.0), Vector2(1, 0.0)])
	var page := BoxMesh.new()
	page.size = Vector3(0.17, 0.235, 0.004)
	m.color = Color(0.86, 0.76, 0.56, 0.0)
	_particles(e, "Pages", 12, 4.0, m, page, load(ART + "toon_material.tres"))
	_pack(e, "res://fx/pages.tscn")


func _scorch() -> void:
	var e := _effect("Scorch", 7.0, "res://fx/scorch.gd")
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.4, 2.4)
	_mesh(e, "Mark", plane, _shader("scorch"))
	_pack(e, "res://fx/scorch.tscn")


# --- actors ----------------------------------------------------------------

func _spell() -> void:
	var n := Node3D.new()
	n.name = "Spell"
	n.set_script(load("res://game/spell_view.gd"))
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 32
	ball.rings = 20
	_mesh(n, "Core", ball, _shader("fire_core"))
	_mesh(n, "Mana", ball, _shader("fire_core", {hot = Color(0.88, 0.97, 1.0), mid = Color(0.30, 0.68, 1.0), edge = Color(0.16, 0.26, 0.92)}))
	var glass := _shader("shell")
	for i in 5:
		_mesh(n, "Shell%d" % (i + 1), ball, glass)
	var m := _process_mat(Vector2(0.1, 0.6), Vector2(0.5, 1.0), Vector3(0, 1.4, 0), 0.30)
	m.angle_min = -50.0
	m.angle_max = 50.0
	m.scale_curve = _curve([Vector2(0, 0.9), Vector2(0.15, 1.0), Vector2(1, 0.18)])
	var f := _particles(n, "Flames", 40, 0.42, m, quad, _flame_mat(), false, 0.0)
	f.visibility_aabb = AABB(Vector3(-12, -12, -12), Vector3(24, 24, 24))
	f.interpolate = false
	var s := _process_mat(Vector2(0.4, 1.7), Vector2(0.5, 1.2), Vector3(0, 0.9, 0), 0.2)
	s.turbulence_enabled = true
	s.turbulence_noise_strength = 2.0
	s.turbulence_noise_scale = 3.0
	s.turbulence_influence_min = 0.08
	s.turbulence_influence_max = 0.2
	s.scale_curve = _curve([Vector2(0, 1.0), Vector2(1, 0.0)])
	var g := _particles(n, "Embers", 46, 1.0, s, _spark_mesh(0.014, 0.10), _spark_mat(), false, 0.0)
	g.visibility_aabb = AABB(Vector3(-12, -12, -12), Vector3(24, 24, 24))
	g.interpolate = false
	_along_speed(g)
	_pack(n, "res://game/spell.tscn")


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
	var m := _process_mat(Vector2(0.2, 0.8), Vector2(0.30, 0.62), Vector3(0, 2.6, 0), 0.34)
	m.emission_shape_scale = Vector3(1, 1.7, 0.8)
	m.emission_shape_offset = Vector3(0, 1.1, 0.1)
	m.angle_min = -20.0
	m.angle_max = 20.0
	_particles(pivot, "Flames", 18, 0.6, m, quad, _flame_mat(), false, 0.0)
	_pack(n, "res://game/dummy.tscn")


func _hall() -> void:
	var n := Node3D.new()
	n.name = "Hall"
	_mesh(n, "Room", load(ART + "hall.res"), null, true)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(14, 31)
	_mesh(n, "Floor", floor_mesh, load(ART + "floor_material.tres")).position = Vector3(0, 0, -4.5)
	_mesh(n, "Banners", load(ART + "banners.res"), null, true)

	var books := MultiMeshInstance3D.new()
	books.name = "Books"
	books.set_script(load("res://game/bookshelves.gd"))
	books.set("book_material", load(ART + "toon_material.tres"))
	books.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(books)

	var pane := QuadMesh.new()
	pane.size = Vector2(6.4, 6.4)
	_mesh(n, "Window", pane, _shader("window")).position = Vector3(0, 6.0, -19.25)

	# Moonlight falls through the real window frame, so its pattern lands on the floor.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.52, 0.74, 1.0)
	moon.light_energy = 1.25
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.directional_shadow_max_distance = 34.0
	moon.shadow_bias = 0.05
	moon.shadow_normal_bias = 1.0
	moon.rotation = Vector3(deg_to_rad(-35.0), PI, 0.0)
	n.add_child(moon)

	var shaft := QuadMesh.new()
	shaft.size = Vector2(1.5, 13.5)
	for i in 5:
		var s := _mesh(n, "Shaft%d" % (i + 1), shaft, _shader("light_shaft", {seed = i * 1.7 + 0.3, strength = 0.085 - absf(i - 2.0) * 0.012}))
		var tilt := deg_to_rad(35.0)
		s.position = Vector3((i - 2) * 1.0, 6.0 - sin(tilt) * 5.6, -18.6 + cos(tilt) * 5.6)
		s.rotation = Vector3(PI / 2.0 - tilt, 0.0, 0.0).rotated(Vector3.RIGHT, 0.0)
		s.rotation = Vector3(-(PI / 2.0 - tilt), (i - 2) * 0.05, 0.0)

	for spot: Vector3 in [Vector3(-3.1, 6.1, -3), Vector3(3.1, 6.1, -7), Vector3(-3.1, 6.1, -11), Vector3(3.1, 6.1, -15)]:
		var l := OmniLight3D.new()
		l.name = "Lantern"
		l.position = spot
		l.light_color = Color(1.0, 0.62, 0.30)
		l.light_energy = 1.1
		l.omni_range = 6.4
		l.omni_attenuation = 1.0
		n.add_child(l, true)

	# A lamp over the targets, so they are easy to read from the far end.
	var lamp := SpotLight3D.new()
	lamp.name = "TargetLamp"
	lamp.position = Vector3(0, 6.6, -8.0)
	lamp.rotation = Vector3(deg_to_rad(-58.0), 0, 0)
	lamp.light_color = Color(1.0, 0.72, 0.45)
	lamp.light_energy = 2.6
	lamp.spot_range = 10.0
	lamp.spot_angle = 34.0
	lamp.spot_attenuation = 0.6
	n.add_child(lamp)

	var dust_mat := _process_mat(Vector2(0.02, 0.10), Vector2(0.5, 1.4), Vector3.ZERO, 0.0)
	dust_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dust_mat.emission_box_extents = Vector3(4.2, 3.0, 9.0)
	dust_mat.scale_curve = _curve([Vector2(0, 0.0), Vector2(0.3, 1.0), Vector2(0.7, 1.0), Vector2(1, 0.0)])
	dust_mat.turbulence_enabled = true
	dust_mat.turbulence_noise_strength = 0.35
	dust_mat.turbulence_influence_min = 0.02
	dust_mat.turbulence_influence_max = 0.05
	var dust := _particles(n, "Dust", 130, 9.0, dust_mat, _spark_mesh(0.013, 0.026), _spark_mat(Color(0.62, 0.78, 1.0), 0.9), false, 0.0)
	dust.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	dust.position = Vector3(0, 3.2, -8.0)
	dust.preprocess = 9.0
	dust.emitting = true
	dust.fixed_fps = 30
	dust.visibility_aabb = AABB(Vector3(-6, -4, -11), Vector3(12, 8, 22))

	var ground := GPUParticlesCollisionBox3D.new()
	ground.name = "ParticleFloor"
	ground.size = Vector3(14, 1, 31)
	ground.position = Vector3(0, -0.5, -4.5)
	n.add_child(ground)

	var env := WorldEnvironment.new()
	env.name = "World"
	var w := Environment.new()
	w.background_mode = Environment.BG_COLOR
	w.background_color = Color(0.03, 0.03, 0.09)
	w.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	w.ambient_light_color = Color(0.20, 0.20, 0.45)
	w.ambient_light_energy = 0.35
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
	w.fog_density = 0.016
	w.fog_sky_affect = 0.0
	env.environment = w
	n.add_child(env)
	_pack(n, "res://game/hall.tscn")
