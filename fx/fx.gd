class_name Fx
extends Node3D
## Every effect that happens and is over. Each one is a whole mesh that moves by itself on
## the graphics card, so it costs one draw call and the processor does nothing. There is
## a fixed number of each; the one that has shown longest makes room for a new one.
## What magic looks like while it exists is in spell_painter.gd.

enum Look { FLAME, WISP }

const GLOW: Array[Color] = [Color(0.22, 0.50, 1.0), Color(1.0, 0.46, 0.13), Color(0.36, 0.80, 1.0), Color(0.62, 0.38, 1.0), Color(0.75, 0.80, 0.95), Color(0.20, 0.60, 1.0), Color(1.0, 0.33, 0.70), Color(0.50, 0.42, 1.0)]

const PUFFS := 300
const DEBRIS := 150
const FULL_BLASTS := 3.0                    # after this many at once, blasts get simpler
const PULL := 0.045                         # seconds in which an explosion draws in first, as in the shaders
const STANDS := 0.34                        # how long the crystals of an ice blast stand, as in shards.gdshader
const GREAT := 8.0                          # from this power on, a fire blast is a great one

const F := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR

static var density := 1.0

var _puffs: GPUParticles3D
var _debris: GPUParticles3D
var _shapes := {}                           # name -> {nodes, left, seconds, all}
var _soon: Array[Array] = []                # [seconds left, what to do]
var _streams: Array[MeshInstance3D] = []    # mana flowing into each mage's hands
var scars := FloorMemory.new()              # what the floor remembers
var lights: LightDirector
var _busy := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_puffs = _system("Puffs", PUFFS, QuadMesh.new(), "puff", {})
	_debris = _system("Debris", DEBRIS, BoxMesh.new(), "debris", {tumble = true})
	var square := QuadMesh.new()
	square.size = Vector2(2, 2)
	var flat := PlaneMesh.new()
	flat.size = Vector2(2, 2)
	_shape("flash", square, "flash", 8, 0.3)
	_shape("ring", flat, "shockwave", 8, 0.5)
	_shape("burst", _ball_twice(40, 24), "burst", 7, 0.6)
	_shape("nova", _nova(18), "nova", 5, 0.42)
	_shape("fork", _forks(), "fork", 26, 0.34)
	_shape("spray", sparks(150), "spray", 26, 1.2)
	_shape("shards", _needles(54), "shards", 6, 2.6)
	_shape("spikes", _spikes(20), "spikes", 14, 3.0)
	_shape("plume", _open_tube(36, 12), "plume", 6, 0.6)
	var flow := ShaderMaterial.new()
	flow.shader = load("res://shaders/stream.gdshader")
	var thread := strips(12, 12)
	for i in 2:
		var n := MeshInstance3D.new()
		n.mesh = thread
		n.material_override = flow
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb = AABB(Vector3(-3, -3, -3), Vector3(6, 6, 6))
		n.visible = false
		add_child(n)
		_streams.append(n)
	add_child(scars)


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
		if key != "ring" and key != "spikes":        # these move where the engine cannot see it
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
	n.set_instance_shader_parameter("seconds", s.left[pick])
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
	if _soon.size() < 80:
		_soon.append([seconds, what])


# --- single particles ------------------------------------------------------

func puff(at: Vector3, speed: Vector3, size: float, life: float, look: Look, rise := 0.0, drag := 0.0, grow := Vector2(0.7, 1.0), tint := Color.WHITE) -> void:
	var angle := _rng.randf_range(-0.7, 0.7) if look == Look.FLAME else _rng.randf() * TAU
	_puffs.emit_particle(Transform3D(Vector3(size, life, look), Vector3(rise, drag, angle), Vector3(grow.x, grow.y, 0.0), at), speed, tint, Color.BLACK, F)


func chunk(at: Vector3, speed: Vector3, size: float, life: float, color: Color, gravity := -11.0, drag := 0.0, page := false) -> void:
	_debris.emit_particle(Transform3D(Vector3(size, life, float(page)), Vector3(gravity, drag, _rng.randf() * TAU), Vector3(1.0, 1.0, _rng.randf_range(-9, 9)), at), speed, color, Color.BLACK, F)


func any_way() -> Vector3:
	var z := _rng.randf_range(-1.0, 1.0)
	var a := _rng.randf() * TAU
	var r := sqrt(1.0 - z * z)
	return Vector3(cos(a) * r, z, sin(a) * r)


func _n(count: float) -> int:
	return maxi(1, roundi(count * density))


# --- single shapes ----------------------------------------------------------

## A shower of sparks. `share` is how many of them, `lean` where they go, `together` how
## much they agree about it.
func spray(at: Vector3, state: int, force: float, seconds := 1.2, share := 1.0, big := 1.0, lean := Vector3.UP, together := 0.35, fall := 9.0) -> MeshInstance3D:
	var n := _show("spray", seconds)
	n.position = at
	n.set_instance_shader_parameter("magic", float(state))
	n.set_instance_shader_parameter("tint", Vector4(1, 1, 1, -1))
	n.set_instance_shader_parameter("inward", 0.0)
	n.set_instance_shader_parameter("lean", Vector4(lean.x, lean.y, lean.z, together))
	n.set_instance_shader_parameter("force", force)
	n.set_instance_shader_parameter("fall", fall)
	n.set_instance_shader_parameter("big", big)
	n.set_instance_shader_parameter("share", share * density)
	return n


## The same in a colour of its own, for words.
func spray_in(at: Vector3, color: Color, force: float, seconds := 0.45, share := 0.3, big := 0.7, fall := 2.0) -> void:
	var n := spray(at, 0, force, seconds, share, big, Vector3.UP, 0.1, fall)
	n.set_instance_shader_parameter("tint", Vector4(color.r, color.g, color.b, 1.0))


## Sparks from all round that come together.
func pull_in(at: Vector3, state: int, from: float, seconds := 0.34, share := 0.4, big := 0.7) -> void:
	var n := spray(at, state, 1.0, seconds, share, big)
	n.set_instance_shader_parameter("inward", from)


## The same in the colour of a word: quick, and all of it at once.
func draw_together(at: Vector3, color: Color) -> void:
	var n := spray(at, 0, 1.0, 0.22, 0.55, 0.9)
	n.set_instance_shader_parameter("inward", 1.5)
	n.set_instance_shader_parameter("tint", Vector4(color.r, color.g, color.b, 1.0))


## The first instants of an explosion: dark, then white with rays.
func flash(at: Vector3, state: int, size: float, seconds := 0.26, hold := 0.0) -> void:
	var n := _show("flash", seconds + hold)
	n.position = at
	n.scale = Vector3.ONE * size
	n.set_instance_shader_parameter("magic", float(state))
	n.set_instance_shader_parameter("hold", hold)
	n.set_instance_shader_parameter("soft", 1.0 if lights != null and lights.gentle else 0.0)


## The shell of an explosion.
func burst(at: Vector3, state: int, radius: float, seconds: float) -> void:
	var n := _show("burst", seconds)
	n.position = at
	n.scale = Vector3.ONE * radius
	n.set_instance_shader_parameter("magic", float(state))


## The blow that runs over the floor.
func ring(at: Vector3, state: int, radius: float, strength := 1.0, seconds := 0.5) -> void:
	var n := _show("ring", seconds)
	n.position = Vector3(at.x, 0.035, at.z)
	n.scale = Vector3(radius, 1.0, radius)
	n.set_instance_shader_parameter("magic", float(state))
	n.set_instance_shader_parameter("strength", strength)


## A star of ice that stands for an instant and breaks.
func splinters(at: Vector3, force: float, star: float, big := 1.0) -> void:
	var n := _show("shards")
	n.position = at
	n.set_instance_shader_parameter("force", force)
	n.set_instance_shader_parameter("star", star)
	n.set_instance_shader_parameter("big", big)


## Ice breaks out of the floor.
func spikes(at: Vector3, radius: float, tall: float, seconds := 3.0) -> void:
	var n := _show("spikes", seconds)
	n.position = Vector3(at.x, 0.0, at.z)
	n.basis = Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(radius, tall, radius))


## A crown of water, or a pillar that breaks through the floor: see plume.gdshader.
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
	var root := sqrt(power)
	var foot := Vector3(at.x, 0.03, at.z)
	var top := Vector3(clampf(at.x + _rng.randf_range(-3.0, 3.0), -9.0, 9.0), 11.5, at.z + _rng.randf_range(-3.0, 3.0))
	fork(top, foot, 0.085 + 0.018 * root, 1.0, 0.55)
	flash(foot + Vector3(0, 0.15, 0), 3, 0.7 + 0.15 * root, 0.2)
	ring(foot, 3, 1.1 + 0.25 * root, 0.8, 0.4)
	spray(foot, 3, 5.0 + root * 1.6, 1.0, 0.6, 1.0, Vector3.UP, 0.7)
	scars.mark(at, 2.2 + 0.5 * root, Color(0.55, 0.0, 1.0))
	if lights != null:
		lights.burst(at + Vector3(0, 3.0, 0), GLOW[3], 4.5, 16.0, 0.3)
		lights.burst(foot + Vector3(0, 0.5, 0), Color(0.80, 0.68, 1.0), 2.4, 9.0, 0.4)


## Charge that finds its way out all at once.
func thunder(at: Vector3, power: float, to := Vector3.INF) -> void:
	blast(at, power, 0.55 + 0.25 * sqrt(power), SpellBody.State.BOLT)
	if to != Vector3.INF and power > 1.6:        # and the sky answers
		later(0.06, strike.bind(to, power))


## Lightning at your own feet would be a white scribble across the picture.
func too_near(at: Vector3) -> bool:
	var eye := get_viewport().get_camera_3d()
	return eye != null and eye.global_position.distance_to(at) < 5.0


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
		if too_near(to):
			continue
		later(_rng.randf() * 0.26, func() -> void:
			fork(at, to, 0.024, 0.45, 0.26)
			if to.y < 1.0:
				scars.mark(to, 0.9, Color(0.2, 0.0, 0.9)))


# --- mages -----------------------------------------------------------------

## A lot of mana in somebody's hands pulls more after it. Call every frame.
func draw_in(who: int, hands: Vector3, state: int, mana: float, delta: float) -> void:
	var n := _streams[who]
	var want := smoothstep(5.0, 26.0, mana)
	var now: float = n.get_meta("strength", 0.0)
	now = lerpf(now, want, 1.0 - exp(-delta * (5.0 if want > now else 14.0)))
	n.set_meta("strength", now)
	n.visible = now > 0.03
	if not n.visible:
		return
	n.position = hands
	n.set_instance_shader_parameter("magic", float(state))
	n.set_instance_shader_parameter("strength", now)


## A spell leaves the hands.
func let_go(at: Vector3, feet: Vector3, way: Vector3, state: int, mana: float) -> void:
	var hard := clampf(sqrt(mana) * 0.28, 0.35, 1.6)
	flash(at + way * 0.4, state, 0.55 + 0.5 * hard, 0.17)
	spray(at + way * 0.3, state, 8.0 * hard + 3.0, 0.7, 0.30 + 0.30 * hard, 0.75, way, 1.7, 5.0)
	if mana > 9.0:
		ring(feet, state, 1.2 + 0.9 * hard, 0.45, 0.4)


# --- words -----------------------------------------------------------------

func gather(at: Vector3) -> void:
	pull_in(at, 0, 1.05, 0.32, 0.35, 0.6)


func chill(at: Vector3) -> void:
	spray(at, 2, 2.6, 0.55, 0.35, 0.55, Vector3.UP, 0.0, 2.0)


## Mana turning into fire, ice or lightning.
func change(at: Vector3, state: SpellBody.State) -> void:
	flash(at, state, 0.62, 0.2)
	spray(at, state, 4.5, 0.6, 0.35, 0.65, Vector3.UP, 0.3, 6.0)


func snap(at: Vector3, color: Color, size := 1.0) -> void:
	spray_in(at, color, 2.6 * size, 0.38, 0.22, 0.6)


func shards(at: Vector3) -> void:
	spray(at, 2, 5.0, 0.9, 0.40 * _room(), 0.8, Vector3.UP, 0.1, 9.8)


func fizzle(at: Vector3, size := 1.0) -> void:
	for i in _n(4 * _room()):
		puff(at + any_way() * 0.1, any_way() * 0.35 * size, _rng.randf_range(0.25, 0.45) * size, 0.7, Look.WISP, 1.4, 0.5, Vector2(0.6, 1.2), Color(0.55, 0.5, 0.8, 0.8))


func dash(at: Vector3, way: Vector3) -> void:
	var n := spray(at + Vector3(0, 0.8, 0), 0, 7.0, 0.42, 0.22, 0.9, -way, 1.6, 0.0)
	n.set_instance_shader_parameter("tint", Vector4(0.55, 0.42, 1.15, 1.0))
	ring(at, 0, 1.0, 0.35, 0.32)


# --- blasts ----------------------------------------------------------------

## How much room is left for new effects right now, 1 when quiet.
func _room() -> float:
	return clampf(1.25 - _busy / FULL_BLASTS, 0.12, 1.0)


## An explosion: PULL seconds in, a white instant, a shell that you can see through soon,
## and sparks that rain down. No smoke: whoever stands behind it stays in view.
func blast(at: Vector3, power: float, radius: float, state: SpellBody.State) -> void:
	var room := _room()
	var full := room > 0.45 and power > 0.5      # a swarm shares its big shapes
	_busy += clampf(power * 0.35, 0.35, 1.0)
	var root := sqrt(maxf(power, 0.0))
	var wide := radius * 1.2
	var low := clampf(1.0 - (at.y - 0.6) / (1.2 + radius), 0.0, 1.0)      # how much the floor gets
	var foot := Vector3(at.x, 0.02, at.z)
	var seconds := 0.42 + 0.07 * root
	var great := smoothstep(GREAT * 0.7, GREAT * 1.15, power) if state == SpellBody.State.FIRE or state == SpellBody.State.PLASMA else 0.0
	wide *= 1.0 + 0.5 * great
	var soft := state == SpellBody.State.STEAM or state == SpellBody.State.WATER or state == SpellBody.State.RAW
	flash(at, state, wide * (1.0 if soft else 1.9), 0.15 if state == SpellBody.State.ICE else 0.2 + 0.015 * root, 0.0 if power < 9.0 else 0.035)
	if at.y < 3.0 and state != SpellBody.State.STEAM:
		ring(at, state, wide * (1.7 + 0.12 * root), 0.5 + 0.5 * low, 0.42 + 0.03 * root)
	if low > 0.0 and state != SpellBody.State.STEAM:
		later(PULL, scars.mark.bind(at, radius * (3.0 if state == SpellBody.State.ICE else 2.3 + 0.7 * great) + 0.6, FloorMemory.trace(state), low * clampf(0.55 + power * 0.12, 0.6, 1.0)))
	match state:
		SpellBody.State.FIRE, SpellBody.State.PLASMA:
			burst(at, state, wide, seconds)
			later(PULL, spray.bind(at, state, 5.5 + 1.9 * root, 1.1 + 0.12 * root, room * clampf(0.35 + power * 0.05, 0.4, 1.0), 1.0 + 0.04 * root))
			if great > 0.5 and full:             # a fountain, and it goes on raining for a while
				later(PULL, spray.bind(at, state, 9.0 + 1.6 * root, 1.7, 1.0, 1.25, Vector3.UP, 1.5, 11.0))
				later(0.12, spray.bind(at + Vector3(0, 0.5, 0), state, 3.0 + 1.1 * root, 2.0, 0.6, 1.1, Vector3.UP, 1.5, 6.0))
			if state == SpellBody.State.PLASMA and full:
				crawl(at, 3, radius + 2.0)
		SpellBody.State.ICE:
			splinters(at, 3.0 + 1.1 * root, wide * 1.45, 0.85 + 0.10 * root)
			later(PULL + STANDS, spray.bind(at, state, 4.5 + 1.7 * root, 1.2, room, 1.0, Vector3.UP, 0.15))      # as it shatters
			later(PULL + STANDS, ring.bind(at, state, wide * 1.5, 0.5, 0.35))
			if full and low > 0.2 and power > 2.0:
				later(PULL, spikes.bind(at, 0.4 + radius * 0.8, 0.30 + 0.05 * root, 2.6))
		SpellBody.State.BOLT, SpellBody.State.STORM:
			burst(at, state, wide * 1.1, 0.34)
			if full:
				var n := _show("nova", 0.42)
				n.position = at
				n.scale = Vector3.ONE * wide * 1.7
			spray(at, 3, 7.0 + 1.8 * root, 0.8, room * 0.8, 0.95, Vector3.UP, 0.15, 7.0)
			crawl(at, 1 + int(root * 0.6), 1.4 + radius + root * 0.35)
			if power > 5.0 and room > 0.3:
				later(PULL, strike.bind(at, power))
				for i in _n(minf(power * 0.3, 3.0)):
					var a := _rng.randf() * TAU
					var there := foot + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(1.8, 3.6)
					later(0.2 + 0.16 * i + _rng.randf() * 0.1, strike.bind(there, 1.0))
		SpellBody.State.WATER:
			burst(at, state, wide, seconds)
			if full and low > 0.2:
				plume(foot, 2, state, radius * 1.1 + 0.3, 0.55 + 0.22 * root, 0.6)
			later(PULL, spray.bind(at, state, 4.0 + 1.5 * root, 1.0, room, 1.1, Vector3.UP, 0.9, 12.0))
		SpellBody.State.STEAM:
			burst(at, state, wide * 1.3, 0.6)
			for i in _n(4 * room):
				puff(at + any_way() * 0.3 * radius, any_way() * 0.7 + Vector3(0, 0.8, 0), _rng.randf_range(0.8, 1.3) * radius, _rng.randf_range(0.6, 1.0), Look.WISP, 1.2, 1.5, Vector2(0.6, 1.4))
		_:
			burst(at, state, wide, 0.4)
			spray(at, 0, 3.5 + root, 0.7, 0.5 * room, 0.8)


func pages(at: Vector3, count: float) -> void:
	for i in _n(count * _room()):
		var d := any_way()
		chunk(at + d * 0.6, Vector3(d.x, absf(d.y) + 0.4, d.z) * _rng.randf_range(1.5, 4.0), _rng.randf_range(0.2, 0.3), 3.2, Color(0.80, 0.66, 0.40), -0.6, 1.8, true)


func arc(from: Vector3, to: Vector3, power: float) -> void:
	if power < 0.55:                              # between two orbs, again and again: a thin thread
		fork(from, to, 0.020, 0.25, 0.2)
		return
	var wide := 0.040 + 0.022 * sqrt(power)
	fork(from, to, wide, clampf(power * 0.5, 0.25, 1.0))
	if power > 1.5 and _busy < 2.0:
		fork(from, to, wide * 0.45, 0.4, 0.26)
	_busy += 0.2
	if power > 0.8 and _room() > 0.5:
		flash(to, 3, 0.7 + 0.12 * sqrt(power), 0.18)
		spray(to, 3, 4.5 + sqrt(power), 0.6, 0.5, 0.8, (from - to).normalized(), 0.5, 8.0)
		crawl(to, 1 + int(sqrt(power) * 0.5), 1.6)
	else:
		spray(to, 3, 3.5, 0.4, 0.15 * _room() + 0.03, 0.6)
	scars.mark(to, 1.3, Color(0.15, 0.0, 1.0), clampf(1.4 - to.y * 0.5, 0.0, 1.0))


## Someone burning, dripping or frozen. Returns the colour to light them with; its
## alpha is how much.
func wear(t: Target, at: Transform3D, delta: float) -> Color:
	if t.burning > 0.0:
		var n := delta * 15.0 * density
		while randf() < n:
			n -= 1.0
			puff(at * Vector3(randf_range(-0.32, 0.32), randf_range(0.3, 1.6), randf_range(-0.2, 0.32)), Vector3(0, 0.6, 0), randf_range(0.22, 0.45), 0.45, Look.FLAME, 2.6, 0.0, Vector2(0.9, 0.3))
		return Color(1.0, 0.45, 0.16, minf(t.burning, 1.0) * 0.22)
	if t.frozen > 0.0:
		return Color(0.25, 0.75, 1.0, minf(t.frozen, 1.0) * 0.55)
	if t.wet > 0.02:
		return Color(0.08, 0.36, 0.95, minf(t.wet, 1.0) * 0.30)
	return Color(1, 1, 1, 0)


## Shows everything once, out of sight, so no shader has to load in a fight.
func warm_up(at: Vector3) -> void:
	for state in 8:
		blast(at, 0.1, 0.05, state)
	arc(at, at + Vector3.UP * 0.1, 0.1)
	pages(at, 1)
	fizzle(at, 0.1)
	pull_in(at, 0, 0.1)
	splinters(at, 0.1, 0.01, 0.01)
	spikes(at, 0.01, 0.01, 0.2)
	plume(at, 2, 5, 0.01, 0.01, 0.2)
	fork(at, at + Vector3.UP * 0.1, 0.01)
	var n := _show("nova")
	n.position = at
	n.scale = Vector3.ONE * 0.01
	for s in _streams:
		s.position = at
		s.set_meta("strength", 0.05)
		s.visible = true
	_busy = 0.0
	_soon.clear()
	scars.wipe()


# --- meshes ----------------------------------------------------------------

## Flat strips, `parts` long: UV along and across, UV2.x which one, 0 to 1.
static func strips(count: int, parts: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var which := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in count:
		_strip(v, uv, which, idx, parts, Vector2(i / float(count), 0.0))
	return _mesh(v, PackedVector3Array(), uv, which, PackedColorArray(), idx)


static func _strip(v: PackedVector3Array, uv: PackedVector2Array, which: PackedVector2Array, idx: PackedInt32Array, parts: int, tag: Vector2) -> void:
	var first := v.size()
	for i in parts + 1:
		for side in 2:
			v.append(Vector3(i / float(parts), side, 0))
			uv.append(Vector2(i / float(parts), side))
			which.append(tag)
		if i < parts:
			var b := first + i * 2
			idx.append_array([b, b + 1, b + 2, b + 2, b + 1, b + 3])


## Many small pointed strips in one mesh, each with a way to go and its own luck.
static func sparks(count: int) -> ArrayMesh:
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
		for corner: Vector3 in [Vector3(0, 0.30, 0), Vector3(0.5, 0.05, 0), Vector3(0, -0.70, 0), Vector3(-0.5, 0.05, 0)]:
			v.append(corner)
			n.append(way)
			c.append(luck)
		var b := i * 4
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	return _mesh(v, n, PackedVector2Array(), PackedVector2Array(), c, idx)


## Thin crystals, one high along y with their foot at 0, all in one place. The shader
## turns and moves them.
func _needles(count: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var u := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in count:
		var luck := Color(rng.randf(), rng.randf(), rng.randf(), rng.randf())
		var y := 1.0 - 1.5 * (i + 0.5) / count       # few of them go down into the floor
		var way := Vector2(fposmod(i * 0.381966, 1.0), y)
		var wide := rng.randf_range(0.028, 0.048)
		var tip := Vector3(0, 0.17, 0)
		var end := Vector3(0, -0.11, 0)
		var ring_: Array[Vector3] = []
		for k in 4:
			ring_.append(Vector3(cos(k * TAU / 4.0), 0, sin(k * TAU / 4.0)) * wide)
		for k in 4:
			for tri: Array in [[ring_[k], ring_[(k + 1) % 4], tip], [ring_[(k + 1) % 4], ring_[k], end]]:
				var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				if normal.dot(tri[0] + tri[1] + tri[2]) < 0.0:
					normal = -normal
				for x: Vector3 in tri:
					v.append(x)
					n.append(normal)
					c.append(luck)
					u.append(way)
					uv.append(Vector2(clampf((x.y + 0.11) / 0.28, 0.0, 1.0), 1.0 if i % 3 == 0 else 0.0))      # every third is a great one
	return _mesh(v, n, uv, u, c, PackedInt32Array())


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


## The main stroke, nine branches and a wide strip for the light round it.
func _forks() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var which := PackedVector2Array()
	var idx := PackedInt32Array()
	_strip(v, uv, which, idx, 16, Vector2(10, 0))
	for branch in 10:
		_strip(v, uv, which, idx, 40 if branch == 0 else 11, Vector2(branch, 0.0 if branch == 0 else 0.08 + 0.80 * fposmod(branch * 0.618, 1.0)))
	return _mesh(v, PackedVector3Array(), uv, which, PackedColorArray(), idx)


## Strokes from one point, each with a branch.
func _nova(count: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var which := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in count:
		_strip(v, uv, which, idx, 16, Vector2(i / float(count), 0))
		_strip(v, uv, which, idx, 8, Vector2(i / float(count), 1))
	return _mesh(v, PackedVector3Array(), uv, which, PackedColorArray(), idx)


## A ball that is in the mesh twice, so that one draw call can show its far side first.
func _ball_twice(around: int, rings: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var which := PackedVector2Array()
	var idx := PackedInt32Array()
	for near in 2:
		var first := v.size()
		for j in rings + 1:
			for i in around + 1:
				var a := i * TAU / around
				var b := j * PI / rings
				v.append(Vector3(cos(a) * sin(b), cos(b), sin(a) * sin(b)))
				which.append(Vector2(near, 0))
				if i < around and j < rings:
					var k := first + j * (around + 1) + i
					idx.append_array([k, k + 1, k + around + 1, k + around + 1, k + 1, k + around + 2])
	return _mesh(v, v, PackedVector2Array(), which, PackedColorArray(), idx)


static func _mesh(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, uv2: PackedVector2Array, c: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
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
