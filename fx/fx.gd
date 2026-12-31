class_name Fx
extends Node3D
## Every effect in the game. All particles live in three shared systems, so a
## screen full of spells costs the same number of draw calls as one spell.

enum Look { FLAME, SMOKE, FROST, STEAM, MANA, VIOLET, WATER, PLASMA, CLOUD }

const LOOK_OF: Array[Look] = [Look.MANA, Look.FLAME, Look.FROST, Look.VIOLET, Look.STEAM, Look.WATER, Look.PLASMA, Look.CLOUD]   # by SpellBody.State
const GLOW: Array[Color] = [Color(0.25, 0.55, 1.0), Color(1.0, 0.50, 0.17), Color(0.45, 0.92, 1.0), Color(0.70, 0.45, 1.0), Color(0.75, 0.80, 0.95), Color(0.22, 0.62, 1.0), Color(1.0, 0.36, 0.72), Color(0.56, 0.50, 1.0)]
const SPARK: Array[Color] = [Color(0.9, 2.0, 3.4), Color(5.0, 3.0, 1.0), Color(1.3, 2.7, 2.8), Color(3.2, 2.2, 5.0), Color(1.6, 1.7, 2.0), Color(0.7, 1.7, 2.8), Color(5.0, 1.9, 3.8), Color(2.6, 2.2, 5.0)]

const PUFFS := 1100
const STREAKS := 1100
const DEBRIS := 140
const FULL_BLASTS := 3.0                    # after this many at once, blasts get simpler

const F := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR

static var density := 1.0

var _puffs: GPUParticles3D
var _streaks: GPUParticles3D
var _debris: GPUParticles3D
var _shapes := {}                           # name -> {nodes, left, seconds}
var _busy := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var quad := QuadMesh.new()
	_puffs = _system("Puffs", PUFFS, quad, "puff", {})
	_streaks = _system("Streaks", STREAKS, _diamond(), "streak", {along_speed = true})
	var box := BoxMesh.new()
	_debris = _system("Debris", DEBRIS, box, "debris", {tumble = true})

	var star := QuadMesh.new()
	star.size = Vector2(3.6, 3.6)
	_shape("star", star, "star", 8, 0.16)
	var ring := PlaneMesh.new()
	ring.size = Vector2(6.4, 6.4)
	_shape("ring", ring, "shockwave", 8, 0.6)
	var mark := PlaneMesh.new()
	mark.size = Vector2(2.4, 2.4)
	_shape("scorch", mark, "scorch", 14, 7.0)
	_shape("arc", _strip(20), "arc", 14, 0.26)


func _system(title: String, amount: int, mesh: Mesh, shader: String, settings: Dictionary) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = title
	p.amount = amount
	p.lifetime = 8.0
	p.emitting = false
	p.fixed_fps = 0
	p.interpolate = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 40, 80))
	var motion := ShaderMaterial.new()
	motion.shader = load("res://shaders/particle_motion.gdshader")
	for k: String in settings:
		motion.set_shader_parameter(k, settings[k])
	p.process_material = motion
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/%s.gdshader" % shader)
	p.draw_pass_1 = mesh
	p.material_override = look
	add_child(p)
	return p


func _shape(key: String, mesh: Mesh, shader: String, count: int, seconds: float) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	var nodes: Array[MeshInstance3D] = []
	var left: Array[float] = []
	for i in count:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible = false
		if key == "arc":
			n.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 40, 80))
		add_child(n)
		nodes.append(n)
		left.append(0.0)
	_shapes[key] = {nodes = nodes, left = left, seconds = seconds}


## Takes the shape that has been showing longest.
func _show(key: String) -> MeshInstance3D:
	var s: Dictionary = _shapes[key]
	var pick := 0
	for i in s.left.size():
		if s.left[i] < s.left[pick]:
			pick = i
	s.left[pick] = s.seconds
	var n: MeshInstance3D = s.nodes[pick]
	n.visible = true
	n.set_instance_shader_parameter("seed", _rng.randf() * 50.0)
	return n


func _process(delta: float) -> void:
	_busy = maxf(0.0, _busy - delta * 7.0)
	for key: String in _shapes:
		var s: Dictionary = _shapes[key]
		for i in s.left.size():
			if s.left[i] <= 0.0:
				continue
			s.left[i] -= delta
			var n: MeshInstance3D = s.nodes[i]
			if s.left[i] <= 0.0:
				n.visible = false
			else:
				n.set_instance_shader_parameter("age" if key == "scorch" else "progress", 1.0 - s.left[i] / s.seconds)


# --- single particles ------------------------------------------------------

func puff(at: Vector3, speed: Vector3, size: float, life: float, look: Look, rise := 0.0, drag := 0.0, grow := Vector2(0.7, 1.0), tint := Color.WHITE) -> void:
	var angle := _rng.randf_range(-0.7, 0.7) if look == Look.FLAME else _rng.randf() * TAU
	_puffs.emit_particle(Transform3D(Vector3(size, life, look), Vector3(rise, drag, angle), Vector3(grow.x, grow.y, 0.0), at), speed, tint, Color.BLACK, F)


func streak(at: Vector3, speed: Vector3, size: float, life: float, color: Color, gravity := 0.0, drag := 0.0) -> void:
	_streaks.emit_particle(Transform3D(Vector3(size, life, 0.0), Vector3(gravity, drag, 0.0), Vector3(1.0, 0.35, 0.0), at), speed, color, Color.BLACK, F)


func chunk(at: Vector3, speed: Vector3, size: float, life: float, color: Color, gravity := -11.0, drag := 0.0, page := false) -> void:
	_debris.emit_particle(Transform3D(Vector3(size, life, float(page)), Vector3(gravity, drag, _rng.randf() * TAU), Vector3(1.0, 1.0, _rng.randf_range(-9, 9)), at), speed, color, Color.BLACK, F)


func any_way() -> Vector3:
	var z := _rng.randf_range(-1.0, 1.0)
	var a := _rng.randf() * TAU
	var r := sqrt(1.0 - z * z)
	return Vector3(cos(a) * r, z, sin(a) * r)


func _n(count: float) -> int:
	return maxi(1, roundi(count * density))


# --- words -----------------------------------------------------------------

func gather(at: Vector3) -> void:
	for i in _n(28):
		var d := any_way()
		streak(at + d * 1.15, -d * _rng.randf_range(3.6, 5.2), _rng.randf_range(0.5, 0.9), 0.24, SPARK[0])


func chill(at: Vector3) -> void:
	for i in _n(24):
		var d := any_way()
		streak(at + d * 0.2, d * _rng.randf_range(1.8, 4.4), _rng.randf_range(0.4, 0.75), 0.4, SPARK[2], -1.5, 6.0)
	for i in _n(8):
		puff(at + any_way() * 0.25, any_way() * _rng.randf_range(0.4, 1.3), _rng.randf_range(0.35, 0.65), 0.6, Look.FROST, -0.5)


## Mana turning into fire, ice or lightning.
func change(at: Vector3, state: SpellBody.State) -> void:
	var look := LOOK_OF[state]
	for i in _n(14):
		puff(at + any_way() * 0.12, any_way() * _rng.randf_range(0.6, 2.2), _rng.randf_range(0.35, 0.75), 0.42, look, 3.5 if state == SpellBody.State.FIRE else 0.0, 1.5)
	for i in _n(20):
		streak(at, any_way() * _rng.randf_range(2.0, 5.5), _rng.randf_range(0.35, 0.7), 0.45, SPARK[state], -5.0, 1.0)


func snap(at: Vector3, color: Color, size := 1.0) -> void:
	var c := Color(color.r * 2.6, color.g * 2.6, color.b * 2.6)
	for i in _n(16):
		var d := any_way()
		streak(at + d * 0.3 * size, d * _rng.randf_range(2.4, 3.8) * size, 0.5, 0.28, c, 0.0, 9.0)


func shards(at: Vector3) -> void:
	for i in _n(16 * _room()):
		var d := any_way()
		streak(at + d * 0.25, d * _rng.randf_range(1.5, 5.0), _rng.randf_range(0.5, 1.0), 0.8, Color(0.95, 1.5, 1.8), -9.8)


func fizzle(at: Vector3, size := 1.0) -> void:
	for i in _n(6 * _room()):
		puff(at + any_way() * 0.1, any_way() * 0.5 * size, _rng.randf_range(0.2, 0.42) * size, 0.8, Look.SMOKE, 1.2)


func dash(at: Vector3, way: Vector3) -> void:
	for i in _n(14):
		var side := any_way()
		puff(at + Vector3(side.x * 0.4, 0.15, side.z * 0.4), -way * _rng.randf_range(0.5, 3.0) + side * 0.6, _rng.randf_range(0.4, 0.8), 0.5, Look.STEAM, 0.6, 3.0, Vector2(0.6, 1.2), Color(0.7, 0.65, 0.95, 0.7))
	for i in _n(14):
		streak(at + Vector3(0, _rng.randf_range(0.2, 1.6), 0) + any_way() * 0.4, -way * _rng.randf_range(2.0, 6.0), 0.9, 0.3, Color(1.4, 1.2, 2.4), 0.0, 4.0)


# --- blasts ----------------------------------------------------------------

## How much room is left for new effects right now, 1 when quiet.
func _room() -> float:
	return clampf(1.25 - _busy / FULL_BLASTS, 0.12, 1.0)


func blast(at: Vector3, power: float, radius: float, state: SpellBody.State) -> void:
	var size := radius / 0.62
	var room := _room() * clampf(0.35 + power * 0.18, 0.4, 1.0)
	_busy += clampf(power * 0.35, 0.35, 1.0)
	var glow := GLOW[state]
	var star := _show("star")
	star.position = at
	star.scale = Vector3.ONE * size * (0.75 if state == SpellBody.State.STEAM or state == SpellBody.State.WATER else 1.0)
	star.set_instance_shader_parameter("tint", Color(glow.r, glow.g * 0.9, glow.b * 0.75))
	if at.y < 3.0:
		var ring := _show("ring")
		ring.position = Vector3(at.x, 0.035, at.z)
		ring.scale = Vector3.ONE * size * (0.9 + 0.2 * size)
		ring.set_instance_shader_parameter("tint", glow)
	if at.y < 1.8 and state != SpellBody.State.WATER and state != SpellBody.State.STEAM:
		var mark := _show("scorch")
		mark.position = Vector3(at.x, 0.018 + _rng.randf() * 0.01, at.z)
		mark.scale = Vector3.ONE * (0.5 + size * 0.55)
		mark.rotation.y = _rng.randf() * TAU
		mark.set_instance_shader_parameter("tint", glow)
	match state:
		SpellBody.State.FIRE:
			_fire(at, size, room, Look.FLAME, SPARK[1])
		SpellBody.State.PLASMA:
			_fire(at, size, room, Look.PLASMA, SPARK[6])
		SpellBody.State.WATER:
			for i in _n(18 * room):
				var d := any_way()
				puff(at + d * 0.2 * size, Vector3(d.x, absf(d.y) * 1.3 + 0.3, d.z) * _rng.randf_range(1.2, 3.6) * size, _rng.randf_range(0.4, 0.9) * size, _rng.randf_range(0.45, 0.8), Look.WATER, -8.0, 1.0, Vector2(0.6, 1.1))
			for i in _n(40 * room):
				var d := any_way()
				streak(at + d * 0.1, Vector3(d.x, absf(d.y) + 0.6, d.z) * _rng.randf_range(2.5, 6.5) * minf(size, 1.7), _rng.randf_range(0.6, 1.3), 0.9, SPARK[5], -12.0, 0.4)
		SpellBody.State.STEAM:
			for i in _n(26 * room):
				var d := any_way()
				puff(at + d * 0.3 * size, d * _rng.randf_range(2.0, 5.5) * size, _rng.randf_range(0.8, 1.6) * size, _rng.randf_range(0.8, 1.5), Look.STEAM, 0.8, 3.2, Vector2(0.5, 1.3))
		SpellBody.State.ICE:
			for i in _n(12 * room):
				puff(at + any_way() * 0.3 * size, any_way() * _rng.randf_range(0.8, 3.0) * size, _rng.randf_range(0.7, 1.3) * size, 0.8, Look.FROST, -0.6, 3.0, Vector2(0.6, 1.2))
			for i in _n(44 * room):
				var d := any_way()
				streak(at + d * 0.1, Vector3(d.x, absf(d.y) + 0.2, d.z) * _rng.randf_range(3.0, 8.0) * minf(size, 1.8), _rng.randf_range(0.8, 1.9), 0.9, SPARK[2], -9.0, 0.8)
		_:
			for i in _n(20 * room):
				puff(at, any_way() * _rng.randf_range(1.0, 3.5) * size, _rng.randf_range(0.4, 0.8) * size, 0.5, LOOK_OF[state], 0.0, 4.0)


func _fire(at: Vector3, size: float, room: float, flame: Look, spark: Color) -> void:
	for i in _n(14 * room):
		var d := any_way()
		puff(at + d * 0.35 * size, d * _rng.randf_range(0.7, 2.7) * size, _rng.randf_range(0.9, 1.7) * size, _rng.randf_range(1.1, 1.5), Look.SMOKE, 1.1 * size, 2.1, Vector2(0.45, 1.25))
	for i in _n(24 * room):
		var d := any_way()
		puff(at + d * 0.25 * size, d * _rng.randf_range(1.6, 5.4) * size, _rng.randf_range(0.65, 1.4) * size, _rng.randf_range(0.42, 0.66), flame, 2.4 * size, 6.5, Vector2(0.75, 1.1))
	for i in _n(48 * room):
		var d := any_way()
		d.y = absf(d.y) + 0.1
		streak(at + d * 0.15, d * _rng.randf_range(3.5, 11.0) * minf(size, 1.7), _rng.randf_range(0.7, 1.5), _rng.randf_range(0.6, 1.1), spark, -9.0, 1.1)
	for i in _n(10 * room):
		var d := any_way()
		d.y = absf(d.y)
		chunk(at, d * _rng.randf_range(2.0, 6.5) * minf(size, 1.7), _rng.randf_range(0.04, 0.12), 1.3, Color(0.035, 0.022, 0.07))


func pages(at: Vector3, count: float) -> void:
	for i in _n(count * _room()):
		var d := any_way()
		chunk(at + d * 0.6, Vector3(d.x, absf(d.y) + 0.4, d.z) * _rng.randf_range(1.5, 4.0), _rng.randf_range(0.2, 0.3), 3.6, Color(0.80, 0.66, 0.40), -0.6, 1.8, true)


func arc(from: Vector3, to: Vector3, power: float) -> void:
	for i in 2 if power > 1.5 and _busy < 2.0 else 1:
		var n := _show("arc")
		n.set_instance_shader_parameter("from", from)
		n.set_instance_shader_parameter("to", to)
		n.set_instance_shader_parameter("width", (0.055 + 0.035 * sqrt(power)) * (1.0 if i == 0 else 0.5))
	_busy += 0.2
	for i in _n(16 * _room()):
		streak(to, any_way() * _rng.randf_range(1.5, 6.0), 0.6, 0.4, SPARK[3], -8.0, 1.0)


## Someone burning, dripping or frozen. Returns the colour to light them with; its
## alpha is how much.
func wear(t: Target, at: Transform3D, delta: float) -> Color:
	var glow := Color(1, 1, 1, 0)
	if t.burning > 0.0:
		var n := delta * 26.0 * density
		while randf() < n:
			n -= 1.0
			puff(at * Vector3(randf_range(-0.34, 0.34), randf_range(0.4, 1.7), randf_range(-0.2, 0.34)), Vector3(0, 0.6, 0), randf_range(0.30, 0.62), 0.55, Look.FLAME, 2.6, 0.0, Vector2(0.9, 0.3))
		glow = Color(1.0, 0.45, 0.16, minf(t.burning, 1.0) * 0.22)
	elif t.frozen > 0.0:
		if randf() < delta * 9.0:
			puff(at * Vector3(randf_range(-0.4, 0.4), randf_range(0.3, 1.6), 0.3), Vector3(0, -0.2, 0), 0.4, 0.8, Look.FROST)
		glow = Color(0.25, 0.75, 1.0, minf(t.frozen, 1.0) * 0.55)
	elif t.wet > 0.02:
		if randf() < delta * 14.0:
			streak(at * Vector3(randf_range(-0.45, 0.45), randf_range(0.5, 1.7), randf_range(-0.1, 0.4)), Vector3.ZERO, 0.35, 0.5, SPARK[SpellBody.State.WATER], -9.0)
		glow = Color(0.08, 0.36, 0.95, minf(t.wet, 1.0) * 0.30)
	return glow


## Shows everything once, out of sight, so no shader has to load in a fight.
func warm_up(at: Vector3) -> void:
	for state in 8:
		blast(at, 0.1, 0.05, state)
	arc(at, at + Vector3.UP * 0.1, 0.1)
	pages(at, 1)
	fizzle(at, 0.1)
	_busy = 0.0


# --- meshes ----------------------------------------------------------------

func _diamond() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, 0.35, 0), Vector3(0.5, 0, 0), Vector3(0, -0.65, 0), Vector3(-0.5, 0, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _strip(parts: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in parts + 1:
		for side in 2:
			v.append(Vector3(i / float(parts), side, 0))
			uv.append(Vector2(i / float(parts), side))
		if i < parts:
			var b := i * 2
			idx.append_array([b, b + 1, b + 2, b + 2, b + 1, b + 3])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m
