class_name Fx
extends Node3D
## Every effect in the game. Single particles live in three shared systems, so a
## screen full of spells costs the same number of draw calls as one spell. Showers of
## sparks, ice, flames and lightning are whole meshes that move by themselves on the
## graphics card: one draw call each, and nothing to do for the processor.

enum Look { FLAME, SMOKE, FROST, STEAM, MANA, VIOLET, WATER, PLASMA, CLOUD }

const LOOK_OF: Array[Look] = [Look.MANA, Look.FLAME, Look.FROST, Look.VIOLET, Look.STEAM, Look.WATER, Look.PLASMA, Look.CLOUD]   # by SpellBody.State
const GLOW: Array[Color] = [Color(0.25, 0.55, 1.0), Color(1.0, 0.50, 0.17), Color(0.45, 0.92, 1.0), Color(0.70, 0.45, 1.0), Color(0.75, 0.80, 0.95), Color(0.22, 0.62, 1.0), Color(1.0, 0.36, 0.72), Color(0.56, 0.50, 1.0)]
const SPARK: Array[Color] = [Color(0.9, 2.0, 3.4), Color(5.0, 3.0, 1.0), Color(1.3, 2.7, 2.8), Color(3.2, 2.2, 5.0), Color(1.6, 1.7, 2.0), Color(0.7, 1.7, 2.8), Color(5.0, 1.9, 3.8), Color(2.6, 2.2, 5.0)]

const PUFFS := 1400
const STREAKS := 1300
const DEBRIS := 260
const FULL_BLASTS := 3.0                    # after this many at once, blasts get simpler

const F := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR

static var density := 1.0

var _puffs: GPUParticles3D
var _streaks: GPUParticles3D
var _debris: GPUParticles3D
var _shapes := {}                           # name -> {nodes, left, seconds, all}
var _soon: Array[Array] = []                # [seconds left, what to do]
var _streams: Array[MeshInstance3D] = []    # mana flowing into each mage's hands
var _stones := 0.0
var scars := FloorMemory.new()              # what the floor remembers
var storm := Storm.new()                    # and what the air does
var lights: LightDirector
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
	_shape("fork", _forks(), "fork", 28, 0.34)
	_shape("spray", _sparks(180), "spray", 18, 1.5)
	_shape("shards", _splinters(46), "shards", 6, 3.4)
	_shape("spikes", _spikes(20), "spikes", 16, 5.0)
	_shape("plume", _open_tube(36, 12), "plume", 14, 0.8)
	var thread := _sparks(120)
	var flow := ShaderMaterial.new()
	flow.shader = load("res://shaders/stream.gdshader")
	for i in 2:
		var n := MeshInstance3D.new()
		n.mesh = thread
		n.material_override = flow
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb = AABB(Vector3(-5, -4, -5), Vector3(10, 8, 10))
		n.visible = false
		add_child(n)
		_streams.append(n)
	add_child(scars)
	add_child(storm)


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
		if key in ["fork", "spray", "shards", "plume"]:
			n.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 40, 80))
		add_child(n)
		nodes.append(n)
		left.append(0.0)
	_shapes[key] = {nodes = nodes, left = left, seconds = seconds, all = left.duplicate()}


## Takes the shape that has been showing longest.
func _show(key: String, seconds := 0.0) -> MeshInstance3D:
	var s: Dictionary = _shapes[key]
	var pick := 0
	for i in s.left.size():
		if s.left[i] < s.left[pick]:
			pick = i
	s.left[pick] = seconds if seconds > 0.0 else s.seconds
	s.all[pick] = s.left[pick]
	var n: MeshInstance3D = s.nodes[pick]
	n.visible = true
	n.set_instance_shader_parameter("seed", _rng.randf() * 50.0)
	n.set_instance_shader_parameter("progress", 0.0)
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
				n.set_instance_shader_parameter("progress", 1.0 - s.left[i] / s.all[i])
	for i in range(_soon.size() - 1, -1, -1):
		_soon[i][0] -= delta
		if _soon[i][0] <= 0.0:
			var what: Callable = _soon[i][1]
			_soon.remove_at(i)
			what.call()


## Does something a moment from now.
func later(seconds: float, what: Callable) -> void:
	if _soon.size() < 60:
		_soon.append([seconds, what])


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


# --- whole showers ---------------------------------------------------------

## Many sparks at once. `lean` is where they go, `together` how much they agree.
func spray(at: Vector3, color: Color, force: float, fall := 9.0, lean := Vector3.UP, together := 0.35, big := 1.0, seconds := 1.5) -> void:
	var n := _show("spray", seconds)
	n.position = at
	n.set_instance_shader_parameter("tint", Vector4(color.r, color.g, color.b, 1.0))
	n.set_instance_shader_parameter("lean", Vector4(lean.x, lean.y, lean.z, together))
	n.set_instance_shader_parameter("seconds", seconds)
	n.set_instance_shader_parameter("force", force)
	n.set_instance_shader_parameter("fall", fall)
	n.set_instance_shader_parameter("big", big * (0.8 + 0.2 * density))


## Splinters of ice that lie about afterwards.
func splinters(at: Vector3, force: float, big := 1.0) -> void:
	var n := _show("shards")
	n.position = at
	n.set_instance_shader_parameter("seconds", 3.4)
	n.set_instance_shader_parameter("force", force)
	n.set_instance_shader_parameter("big", big)


## Ice breaks out of the floor.
func spikes(at: Vector3, radius: float, tall: float, seconds := 5.0) -> void:
	var n := _show("spikes", seconds)
	n.position = Vector3(at.x, 0.0, at.z)
	n.basis = Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(radius, tall, radius))


## Pillar, ring or crown: see plume.gdshader.
func plume(at: Vector3, kind: int, state: int, wide: float, tall: float, seconds: float) -> void:
	var n := _show("plume", seconds)
	n.position = at
	n.scale = Vector3(wide, tall, wide)
	n.set_instance_shader_parameter("kind", float(kind))
	n.set_instance_shader_parameter("magic", float(state))


## One stroke of lightning, with branches if there is power for them.
func fork(from: Vector3, to: Vector3, width: float, branches := 1.0, seconds := 0.34) -> void:
	var n := _show("fork", seconds * _rng.randf_range(0.8, 1.2))
	n.set_instance_shader_parameter("from", from)
	n.set_instance_shader_parameter("to", to)
	n.set_instance_shader_parameter("width", width)
	n.set_instance_shader_parameter("forks", branches)


## Lightning out of the ceiling.
func strike(at: Vector3, power: float) -> void:
	var foot := Vector3(at.x, 0.03, at.z)
	var top := Vector3(clampf(at.x + _rng.randf_range(-3.0, 3.0), -9.0, 9.0), 11.5, at.z + _rng.randf_range(-3.0, 3.0))
	fork(top, foot, 0.13 + 0.02 * sqrt(power), 1.0, 0.5)
	fork(top, foot, 0.07, 0.6, 0.36)
	spray(foot, SPARK[3], 6.0 + sqrt(power) * 2.0, 10.0, Vector3.UP, 0.6, 1.2)
	scars.mark(at, 2.6 + 0.6 * sqrt(power), Color(0.55, 0.0, 1.0))
	crawl(foot, 3, 2.0 + sqrt(power))
	if lights != null:
		lights.burst(at + Vector3(0, 3.0, 0), GLOW[3], 4.5, 16.0, 0.3)
		lights.burst(foot + Vector3(0, 0.5, 0), Color(0.85, 0.75, 1.0), 2.6, 9.0, 0.4)


## Charge that finds its way out all at once.
func thunder(at: Vector3, power: float, to := Vector3.INF) -> void:
	blast(at, power, 0.55 + 0.25 * sqrt(power), SpellBody.State.BOLT)
	if to != Vector3.INF and power > 1.6:        # and the sky answers
		later(0.05, strike.bind(to, power))


## Charge runs over the floor and up the columns.
func crawl(at: Vector3, count: int, reach: float) -> void:
	for i in _n(count * _room()):
		var a := _rng.randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a)) * reach * _rng.randf_range(0.45, 1.0)
		var to := Vector3(at.x + out.x, 0.03, at.z + out.z)
		for p in HallPlan.pillars():                # it likes what is tall
			var there := Vector3(p.x, 0.0, p.y)
			if Vector2(there.x - at.x, there.z - at.z).length() < reach + p.z and _rng.randf() < 0.5:
				to = there + (Vector3(at.x, 0, at.z) - there).normalized() * p.z + Vector3(0, _rng.randf_range(0.8, 4.0), 0)
		later(_rng.randf() * 0.28, func() -> void:
			fork(at, to, 0.045, 0.45, 0.22)
			if to.y < 1.0:
				scars.mark(to, 0.9, Color(0.2, 0.0, 0.9))
			for j in _n(4):
				streak(to, any_way() * _rng.randf_range(1.0, 4.5), 0.5, 0.35, SPARK[3], -7.0, 1.0))


# --- mages -----------------------------------------------------------------

## The mana in somebody's hands pulls more after it. Call every frame.
func draw_in(who: int, hands: Vector3, state: int, mana: float, delta: float) -> void:
	var n := _streams[who]
	var want := clampf(mana / 20.0, 0.0, 1.0)
	var now: float = n.get_meta("strength", 0.0)
	now = lerpf(now, sqrt(want), 1.0 - exp(-delta * (5.0 if want > 0.0 else 14.0)))
	n.set_meta("strength", now)
	n.visible = now > 0.03
	if not n.visible:
		return
	n.position = hands
	var c := SPARK[state]
	n.set_instance_shader_parameter("tint", Vector4(c.r, c.g, c.b, 1.0) * 0.42)
	n.set_instance_shader_parameter("strength", now * (0.55 + 0.45 * density))
	n.set_instance_shader_parameter("floor_y", -hands.y)
	if now < 0.55:
		return
	_stones += delta * (now - 0.45) * 26.0 * density       # small stones leave the floor
	while _stones >= 1.0:
		_stones -= 1.0
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(0.9, 1.0 + 2.4 * now)
		chunk(Vector3(hands.x + cos(a) * r, 0.05, hands.z + sin(a) * r), Vector3(0, _rng.randf_range(0.4, 1.3), 0), _rng.randf_range(0.02, 0.07), 1.7, Color(0.17, 0.14, 0.23).lerp(GLOW[state], 0.12), 0.7, 0.5)


## A spell leaves the hands.
func let_go(at: Vector3, feet: Vector3, way: Vector3, state: int, mana: float) -> void:
	var hard := clampf(sqrt(mana) * 0.28, 0.35, 1.6)
	spray(at + way * 0.3, SPARK[state], 9.0 * hard + 3.0, 6.0, way, 1.5, 0.8 * hard, 0.8)
	var ring := _show("ring")
	ring.position = Vector3(feet.x, 0.03, feet.z)
	ring.scale = Vector3.ONE * (0.35 + 0.45 * hard)
	ring.set_instance_shader_parameter("tint", GLOW[state].lerp(Color(0.6, 0.55, 0.8), 0.5) * 0.6)
	for i in _n(9 * hard):
		var a := _rng.randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		puff(feet + out * 0.4 + Vector3(0, 0.1, 0), (out - way * Vector3(0.8, 0, 0.8)) * _rng.randf_range(1.5, 3.5) * hard, _rng.randf_range(0.4, 0.8), 0.6, Look.STEAM, 0.5, 3.0, Vector2(0.6, 1.3), Color(0.55, 0.5, 0.72, 0.6))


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
	var root := sqrt(maxf(power, 0.0))
	var low := clampf(1.0 - (at.y - 0.6) / (1.2 + radius), 0.0, 1.0)      # how much the floor gets
	var foot := Vector3(at.x, 0.02, at.z)
	var full := room > 0.45 and power > 0.5      # a swarm shares its big shapes
	storm.shock(state, power)
	var star := _show("star")
	star.position = at
	star.scale = Vector3.ONE * size * (0.75 if state == SpellBody.State.STEAM or state == SpellBody.State.WATER else 1.15)
	star.set_instance_shader_parameter("tint", Color(glow.r, glow.g * 0.9, glow.b * 0.75))
	if at.y < 3.0:
		var ring := _show("ring")
		ring.position = Vector3(at.x, 0.035, at.z)
		ring.scale = Vector3.ONE * size * (0.9 + 0.2 * size)
		ring.set_instance_shader_parameter("tint", glow)
	if low > 0.0 and state != SpellBody.State.STEAM:
		scars.mark(at, radius * (3.4 if state == SpellBody.State.ICE else 2.5) + 0.8, FloorMemory.trace(state), low * clampf(0.55 + power * 0.12, 0.6, 1.0))
	match state:
		SpellBody.State.FIRE, SpellBody.State.PLASMA:
			_fire(at, size, room, LOOK_OF[state], SPARK[state])
			if full:
				spray(at, SPARK[state], 7.0 + 2.6 * root, 9.0, Vector3.UP, 0.45, 1.1)
				if low > 0.2:
					plume(foot, 1, state, radius * 1.9 + 0.5, 0.7 + 0.35 * root, 0.55)
					if power > 1.6:
						plume(foot, 0, state, 0.55 + radius * 0.55, 1.6 + 1.05 * root, 0.75 + 0.05 * root)
			if power > 4.0 and full:                 # and it keeps raining embers
				later(0.10, spray.bind(at + Vector3(0, 0.6, 0), SPARK[state], 4.0 + 2.0 * root, 5.0, Vector3.UP, 1.3, 1.0, 2.2))
			if power > 3.5 and full and low > 0.2:   # the floor breaks open round it
				for i in _n(minf(power * 0.7, 6.0)):
					_break_out(foot, radius, state, 0.6 + 0.16 * root)
			if state == SpellBody.State.PLASMA:
				crawl(at, 4, radius + 2.0)
		SpellBody.State.WATER:
			if full and low > 0.2:
				plume(foot, 2, state, radius * 1.1 + 0.3, 0.8 + 0.5 * root, 0.6)
				spray(at, SPARK[5], 5.0 + 1.8 * root, 12.0, Vector3.UP, 0.9, 1.1, 1.3)
			for i in _n(18 * room):
				var d := any_way()
				puff(at + d * 0.2 * size, Vector3(d.x, absf(d.y) * 1.3 + 0.3, d.z) * _rng.randf_range(1.2, 3.6) * size, _rng.randf_range(0.4, 0.9) * size, _rng.randf_range(0.45, 0.8), Look.WATER, -8.0, 1.0, Vector2(0.6, 1.1))
		SpellBody.State.STEAM:
			for i in _n(26 * room):
				var d := any_way()
				puff(at + d * 0.3 * size, d * _rng.randf_range(2.0, 5.5) * size, _rng.randf_range(0.8, 1.6) * size, _rng.randf_range(0.8, 1.5), Look.STEAM, 0.8, 3.2, Vector2(0.5, 1.3))
		SpellBody.State.ICE:
			if full:
				splinters(at, 3.5 + 1.3 * root, 0.75 + 0.12 * root)
				spray(at, SPARK[2], 7.0 + 2.2 * root, 8.0, Vector3.UP, 0.3, 1.2)
				if low > 0.2:
					spikes(at, 0.45 + radius * 0.75, 0.55 + 0.26 * root)
					if power > 2.5:              # it runs on through the floor
						for i in _n(minf(power * 0.9, 8.0)):
							_break_out(foot, radius, state, 0.35 + 0.12 * root)
			for i in _n(12 * room):
				puff(at + any_way() * 0.3 * size, any_way() * _rng.randf_range(0.8, 3.0) * size, _rng.randf_range(0.7, 1.3) * size, 0.8, Look.FROST, -0.6, 3.0, Vector2(0.6, 1.2))
			for i in _n(14 * room * low):              # mist runs out over the floor
				var a := _rng.randf() * TAU
				puff(foot + Vector3(cos(a), 0.2, sin(a)) * 0.4, Vector3(cos(a), 0.05, sin(a)) * _rng.randf_range(3.0, 6.5) * minf(size, 1.8), _rng.randf_range(0.7, 1.3), _rng.randf_range(0.9, 1.6), Look.FROST, 0.05, 2.0, Vector2(0.5, 1.4), Color(1, 1, 1, 0.6))
		SpellBody.State.BOLT, SpellBody.State.STORM:
			if full:
				spray(at, SPARK[3], 8.0 + 2.4 * root, 7.0, Vector3.UP, 0.2, 1.0, 0.9)
			crawl(at, 2 + int(1.5 * root), 1.6 + radius + root * 0.6)
			if power > 5.0 and room > 0.3:
				strike(at, power)
			if power > 3.0 and full:                 # the storm goes on for a moment
				for i in _n(minf(power * 0.5, 4.0)):
					var a := _rng.randf() * TAU
					var there := foot + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(2.0, 5.5)
					later(0.15 + 0.16 * i + _rng.randf() * 0.1, func() -> void: strike(there, 1.0))
			for i in _n(14 * room):
				puff(at, any_way() * _rng.randf_range(1.0, 3.5) * size, _rng.randf_range(0.4, 0.8) * size, 0.4, LOOK_OF[state], 0.0, 4.0)
		_:
			for i in _n(20 * room):
				puff(at, any_way() * _rng.randf_range(1.0, 3.5) * size, _rng.randf_range(0.4, 0.8) * size, 0.5, LOOK_OF[state], 0.0, 4.0)


## Spikes or flames somewhere near a blast, a moment later the further away they are.
func _break_out(foot: Vector3, radius: float, state: int, tall: float) -> void:
	var a := _rng.randf() * TAU
	var far := _rng.randf_range(0.9, 2.1) * radius + 0.8
	var there := HallPlan.keep_inside(foot + Vector3(cos(a), 0, sin(a)) * far, 0.3)
	there.y = 0.02
	later(far * 0.055, func() -> void:
		if state == SpellBody.State.ICE:
			spikes(there, _rng.randf_range(0.35, 0.65), tall * _rng.randf_range(0.7, 1.3), _rng.randf_range(3.0, 4.6))
			for i in _n(3):
				streak(there, Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(2.0, 5.0), _rng.randf_range(-1.5, 1.5)), 0.8, 0.7, SPARK[2], -9.0, 0.5)
		else:
			plume(there, 0, state, _rng.randf_range(0.25, 0.42), tall * _rng.randf_range(1.0, 1.9), 0.6)
			for i in _n(4):
				streak(there, Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(3.0, 7.0), _rng.randf_range(-1.5, 1.5)), 1.0, 0.9, SPARK[state], -7.0, 0.5)
		scars.mark(there, 1.4, FloorMemory.trace(state), 0.9))


func _fire(at: Vector3, size: float, room: float, flame: Look, spark: Color) -> void:
	for i in _n(12 * room):
		var d := any_way()
		puff(at + d * 0.35 * size, d * _rng.randf_range(0.7, 2.7) * size + Vector3(0, 1.6, 0), _rng.randf_range(0.9, 1.8) * size, _rng.randf_range(1.2, 1.9), Look.SMOKE, 1.4 * size, 1.9, Vector2(0.45, 1.35))
	for i in _n(26 * room):
		var d := any_way()
		puff(at + d * 0.25 * size, d * _rng.randf_range(1.6, 5.4) * size, _rng.randf_range(0.65, 1.4) * size, _rng.randf_range(0.42, 0.66), flame, 2.4 * size, 6.5, Vector2(0.75, 1.1))
	for i in _n(12 * room):
		var d := any_way()
		d.y = absf(d.y) + 0.1
		streak(at + d * 0.15, d * _rng.randf_range(3.5, 11.0) * minf(size, 1.7), _rng.randf_range(0.9, 1.8), _rng.randf_range(0.6, 1.1), spark, -9.0, 1.1)
	for i in _n(12 * room):
		var d := any_way()
		d.y = absf(d.y)
		chunk(at, d * _rng.randf_range(2.0, 6.5) * minf(size, 1.7), _rng.randf_range(0.04, 0.13), 1.5, Color(0.035, 0.022, 0.07))


func pages(at: Vector3, count: float) -> void:
	for i in _n(count * _room()):
		var d := any_way()
		chunk(at + d * 0.6, Vector3(d.x, absf(d.y) + 0.4, d.z) * _rng.randf_range(1.5, 4.0), _rng.randf_range(0.2, 0.3), 3.6, Color(0.80, 0.66, 0.40), -0.6, 1.8, true)


func arc(from: Vector3, to: Vector3, power: float) -> void:
	var wide := 0.05 + 0.030 * sqrt(power)
	fork(from, to, wide, clampf(power * 0.5, 0.25, 1.0))
	if power > 1.5 and _busy < 2.0:
		fork(from, to, wide * 0.55, 0.5, 0.26)
	_busy += 0.2
	storm.shock(SpellBody.State.BOLT, power * 0.4)
	if power > 0.8 and _room() > 0.5:
		spray(to, SPARK[3], 5.0 + sqrt(power), 8.0, (from - to).normalized(), 0.5, 0.85, 0.7)
		crawl(to, 1 + int(sqrt(power)), 1.6)
	else:
		for i in _n(12 * _room()):
			streak(to, any_way() * _rng.randf_range(1.5, 6.0), 0.6, 0.4, SPARK[3], -8.0, 1.0)
	scars.mark(to, 1.3, Color(0.15, 0.0, 1.0), clampf(1.4 - to.y * 0.5, 0.0, 1.0))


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
	spray(at, Color.BLACK, 0.1)
	splinters(at, 0.1, 0.01)
	spikes(at, 0.01, 0.01, 0.2)
	plume(at, 0, 1, 0.01, 0.01, 0.2)
	fork(at, at + Vector3.UP * 0.1, 0.01)
	_busy = 0.0
	_soon.clear()
	scars.wipe()
	storm.clear()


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


## Many small diamonds in one mesh, each with a way to go and its own luck.
func _sparks(count: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in count:
		var y := 1.0 - 2.0 * (i + 0.5) / count
		var a := i * 2.39996
		var way := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		var luck := Color(rng.randf(), rng.randf(), rng.randf(), rng.randf())
		for corner: Vector3 in [Vector3(0, 0.35, 0), Vector3(0.5, 0, 0), Vector3(0, -0.65, 0), Vector3(-0.5, 0, 0)]:
			v.append(corner)
			n.append(way)
			c.append(luck)
		var b := i * 4
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	return _mesh(v, n, PackedVector2Array(), PackedVector2Array(), c, idx)


func _splinters(count: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in count:
		var luck := Color(rng.randf(), rng.randf(), rng.randf(), rng.randf())
		var way := Vector2(rng.randf(), rng.randf_range(0.1, 0.95))
		var wide := rng.randf_range(0.03, 0.07)
		var tip := Vector3(0, rng.randf_range(0.10, 0.24), 0)
		var end := Vector3(0, -rng.randf_range(0.05, 0.14), 0)
		var ring: Array[Vector3] = []
		for k in 3:
			ring.append(Vector3(cos(k * TAU / 3.0), 0, sin(k * TAU / 3.0)) * wide)
		for k in 3:
			for tri: Array in [[ring[k], ring[(k + 1) % 3], tip], [ring[(k + 1) % 3], ring[k], end]]:
				var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				if normal.dot(tri[0] + tri[1] + tri[2]) < 0.0:
					normal = -normal
				for x: Vector3 in tri:
					v.append(x)
					n.append(normal)
					c.append(luck)
					u.append(way)
	return _mesh(v, n, PackedVector2Array(), u, c, PackedInt32Array())


func _spikes(count: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var feet := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in count:
		var a := i * 2.39996
		var r := sqrt((i + 0.3) / count)
		var foot := Vector3(cos(a) * r, 0, sin(a) * r)
		var tall := (1.25 - 0.75 * r) * rng.randf_range(0.6, 1.2)
		var top := foot + Vector3(foot.x * 0.55 + rng.randf_range(-0.12, 0.12), tall, foot.z * 0.55 + rng.randf_range(-0.12, 0.12))
		var wide := rng.randf_range(0.09, 0.17)
		var turn := rng.randf() * TAU
		for k in 5:
			var p := foot + Vector3(cos(turn + k * TAU / 5.0), 0, sin(turn + k * TAU / 5.0)) * wide
			var q := foot + Vector3(cos(turn + (k + 1) * TAU / 5.0), 0, sin(turn + (k + 1) * TAU / 5.0)) * wide
			var p2 := foot.lerp(top, 0.62) + (p - foot) * 0.72
			var q2 := foot.lerp(top, 0.62) + (q - foot) * 0.72
			for tri: Array in [[p, q, q2], [p, q2, p2], [p2, q2, top]]:
				var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				var order := [0, 1, 2]
				if normal.dot((tri[0] + tri[1]) * 0.5 - foot.lerp(top, 0.3)) < 0.0:
					normal = -normal
					order = [0, 2, 1]
				order.reverse()                       # Godot's front faces are clockwise
				for o: int in order:
					v.append(tri[o])
					n.append(normal)
					uv.append(Vector2(r, clampf(tri[o].y / tall, 0.0, 1.0)))
					feet.append(Vector2(foot.x, foot.z))
	return _mesh(v, n, uv, feet, PackedColorArray(), PackedInt32Array())


func _open_tube(around: int, rings: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in rings + 1:
		for i in around + 1:
			var a := i * TAU / around
			v.append(Vector3(cos(a), j / float(rings), sin(a)))
			n.append(Vector3(cos(a), 0, sin(a)))
			uv.append(Vector2(i / float(around), j / float(rings)))
			if i < around and j < rings:
				var b := j * (around + 1) + i
				idx.append_array([b, b + 1, b + around + 1, b + around + 1, b + 1, b + around + 2])
	return _mesh(v, n, uv, PackedVector2Array(), PackedColorArray(), idx)


## The main stroke and nine branches, as flat strips.
func _forks() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var which := PackedVector2Array()
	var idx := PackedInt32Array()
	for branch in 10:
		var parts := 34 if branch == 0 else 11
		var first := v.size()
		for i in parts + 1:
			for side in 2:
				v.append(Vector3(i / float(parts), side, 0))
				uv.append(Vector2(i / float(parts), side))
				which.append(Vector2(branch, 0.0 if branch == 0 else 0.08 + 0.80 * fposmod(branch * 0.618, 1.0)))
			if i < parts:
				var b := first + i * 2
				idx.append_array([b, b + 1, b + 2, b + 2, b + 1, b + 3])
	return _mesh(v, PackedVector3Array(), uv, which, PackedColorArray(), idx)


func _mesh(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, uv2: PackedVector2Array, c: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	if not n.is_empty():
		a[Mesh.ARRAY_NORMAL] = n
	if not uv.is_empty():
		a[Mesh.ARRAY_TEX_UV] = uv
	if not uv2.is_empty():
		a[Mesh.ARRAY_TEX_UV2] = uv2
	if not c.is_empty():
		a[Mesh.ARRAY_COLOR] = c
	if not idx.is_empty():
		a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m
