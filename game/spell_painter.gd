class_name SpellPainter
extends Node3D
## Draws every spell with twelve MultiMeshes, one for each shape that magic can
## take. A hundred spells cost the same twelve draw calls as one, and a shape that
## nobody has cast costs nothing.

const FLAMES_PER_SECOND := 850.0            # shared by everything that burns
const RING := 8                             # the looks after the eight states in ground.gdshader
const SLOW_TIME := 9
const MOST := {"core": 260, "crystal": 160, "shell": 300, "funnel": 40, "ground": 110, "bead": 260, "beam": 12, "ribbon": 60, "wave": 24, "veil": 24, "spirit": 40, "pane": 4}

## What the picture remembers about one body between frames.
class Look:
	var size := 0.02
	var offset := Vector3.ZERO
	var last := Vector3.ZERO
	var facing := Basis.IDENTITY
	var shell_age: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var shells := 0
	var owed := 0.0
	var turn := 0.0
	var seen := 0
	var age := 0.0
	var way := Vector3.FORWARD             # where the last blow came from, or a spirit looks
	var struck := 0.0
	var spark := 0.0                       # until the next bit of lightning or shower

var fx: Fx
var lights: LightDirector

var _multi := {}
var _count := {}
var _looks := {}
var _frame := 0
var _crowd := 1
var _burning := 1


func _ready() -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 24
	ball.rings = 14
	var bead := SphereMesh.new()
	bead.radius = 1.0
	bead.height = 2.0
	bead.radial_segments = 10
	bead.rings = 6
	var flat := PlaneMesh.new()
	flat.size = Vector2(2, 2)
	_layer("core", ball, "core")
	_layer("crystal", _crystal(), "crystal")
	_layer("ground", flat, "ground")
	_layer("funnel", _funnel(), "whirl")
	_layer("bead", bead, "bead")
	_layer("shell", ball, "shell")
	_layer("beam", _tube(1.0, Vector3.FORWARD, 14, 30), "beam")
	_layer("ribbon", _threads(), "ribbon")
	_layer("wave", _sheet(), "wave")
	_layer("veil", _tube(1.0, Vector3.UP, 30, 10), "veil")
	_layer("spirit", _hood(), "spirit")
	_layer("pane", _pane(), "pane")


func _layer(key: String, mesh: Mesh, shader: String) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % shader)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = key == "bead"
	mm.use_custom_data = key != "bead"
	mm.mesh = mesh
	mm.instance_count = MOST[key]
	mm.visible_instance_count = 0
	var n := MultiMeshInstance3D.new()
	n.name = key.capitalize()
	n.multimesh = mm
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 40, 80))
	add_child(n)
	_multi[key] = mm
	_count[key] = 0


func _put(key: String, basis_at: Transform3D, data: Color) -> void:
	var i: int = _count[key]
	if i >= MOST[key]:
		return
	var mm: MultiMesh = _multi[key]
	mm.set_instance_transform(i, basis_at)
	if key == "bead":
		mm.set_instance_color(i, data)
	else:
		mm.set_instance_custom_data(i, data)
	_count[key] = i + 1


## `crowd` is how many bodies there are. More bodies means less detail on each.
func begin(crowd: int, burning: int) -> void:
	_frame += 1
	_crowd = crowd
	_burning = maxi(burning, 1)
	for key: String in _count:
		_count[key] = 0


func finish() -> void:
	for key: String in _multi:
		_multi[key].visible_instance_count = _count[key]
	for id: int in _looks.keys():
		if _looks[id].seen != _frame:
			_looks.erase(id)


static func radius_of(mana: float) -> float:
	return 0.055 + 0.078 * sqrt(maxf(mana, 0.0))


func paint(b: SpellBody, at: Vector3, drift: Vector3, held: bool, delta: float) -> void:
	var k: Look = _looks.get(b.id)
	var total := b.total_mana()
	if k == null:
		k = Look.new()
		k.offset = drift
		k.last = at + drift
		if b.is_shell or not held:
			k.size = radius_of(total) * 0.8
		k.shells = 0 if held else 9            # shells close only in the hand
		k.shell_age.fill(0.0 if held else 1.0)
		_looks[b.id] = k
	k.seen = _frame
	k.age += delta
	k.offset = drift if b.streams else k.offset.lerp(drift, 1.0 - exp(-(16.0 if held else 7.0) * delta))
	var p := at + k.offset
	var speed := (p - k.last) / maxf(delta, 0.001)
	k.last = p
	var fast := speed.length()
	if fast > 1.0 and not held:
		k.facing = Basis.looking_at(speed / fast, Vector3.UP if absf(speed.y / fast) < 0.95 else Vector3.RIGHT)
	var wide := radius_of(total) * (1.0 if held else 1.45) * (1.0 + (b.size - 1.0) * 0.35)
	if held:
		wide = 0.24 * (1.0 - exp(-wide / 0.24)) * 1.12      # a lot of it must not hide the fight
		if _crowd > 8:
			wide *= 0.75
	if b.bound() and not b.lives() and not held:
		wide *= 0.72
	k.size = lerpf(k.size, wide, 1.0 - exp(-18.0 * delta))
	k.turn += delta * (1.0 + b.spin * 5.0) * b.tempo * b.here
	k.struck = move_toward(k.struck, 0.0, delta * 1.8)

	if b.streams and not held:
		_paint_beam(b, p, k, delta)
		return
	if b.stands():
		_paint_veil(b, p, k, delta)
	elif b.lives():
		_paint_spirit(b, p, k, held, speed, delta)
	elif b.is_wave() and not held:
		_paint_wave(b, p, k, delta)
	elif b.planted and not b.is_shell:
		_paint_patch(b, p, k, delta)
	elif b.is_whirl():
		_paint_whirl(b, p, k, held, delta)
	else:
		_paint_body(b, p, k, held, speed, delta)
	if not held and b.pull > 0 and b.is_field():     # time drags round a strong pull
		var r := b.reach() * clampf(k.age * 2.5, 0.0, 1.0) * 1.1
		_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r)), Vector3(p.x, 0.035, p.z)), Color(SLOW_TIME, 0.9, 0, b.id % 7))
	if not b.is_shell and not b.kids.is_empty():
		_paint_held(b, p, k, held, delta)
	if b.planted and b.is_shell and not held:
		var r := SpellSim.trap_reach(b) + Target.RADIUS
		_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r)), Vector3(p.x, 0.03, p.z)), Color(RING, clampf(k.age * 2.0, 0.0, 1.0), 0, b.id % 17 * 0.13))
	if b.pull > 0:
		_trickle_in(b, p, k, held, delta)
	if held or _crowd <= 12:
		_paint_beads(b, p, k, held)
	_ask_light(b, p, held, total)


# --- the shapes of loose magic ---------------------------------------------

var aims := {}                              # mage -> where they aim, for beams


var _panes := {}                             # mage -> {age, struck, size}


## A blow on this mage's shield.
func strike(who: int, hard: float) -> void:
	if _panes.has(who):
		_panes[who].struck = maxf(_panes[who].struck, clampf(0.35 + hard * 0.12, 0.0, 1.0))


func paint_shield(who: int, s: Shield, at: Vector3, way: Vector3, delta: float) -> void:
	var k: Dictionary = _panes.get_or_add(who, {age = 0.0, struck = 0.0, size = s.radius()})
	k.age += delta
	k.struck = move_toward(k.struck, 0.0, delta * 3.0)
	k.size = lerpf(k.size, s.radius(), 1.0 - exp(-22.0 * delta))
	var flat := Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT)
	_put("pane", Transform3D(flat.scaled(Vector3.ONE * k.size), at), Color(1.0 - s.share(), k.struck, clampf(k.age / 0.10, 0.1, 1.05), s.focus + 0.13 + who * 0.4))
	lights.ask(-900 - who, at, Color(0.45, 0.7, 1.0).lerp(Color(1.0, 0.75, 0.4), s.focus / 3.0), 0.7 + 0.5 * s.focus + 2.0 * k.struck, 4.5)


func forget_shield(who: int) -> void:
	_panes.erase(who)


## What a spell does to the floor below it. The mark grows while it stays.
func _touch_floor(state: int, at: Vector3, radius: float, delta: float, fast := 9.0) -> void:
	var what := FloorMemory.trace(state)
	if what.r + what.g + what.b > 0.0:
		fx.scars.mark(at, radius, what, 1.0 - exp(-fast * delta))


## True every now and then, so that lightning comes in jumps.
func _again(k: Look, every: float, delta: float) -> bool:
	k.spark -= delta
	if k.spark > 0.0:
		return false
	k.spark = every * randf_range(0.6, 1.4)
	return true


## Charge reaches for the floor and for the columns.
func _reach_out(p: Vector3, far: float, width: float) -> void:
	var a := randf() * TAU
	var to := Vector3(p.x + cos(a) * far * randf(), 0.03, p.z + sin(a) * far * randf())
	for c in HallPlan.pillars():
		var way := Vector2(p.x - c.x, p.z - c.y)
		if way.length() < far * 1.6 + c.z and randf() < 0.7:
			way = way.normalized() * c.z
			to = Vector3(c.x + way.x, randf_range(0.5, 4.0), c.y + way.y)
	fx.fork(p, to, width, 0.4, 0.18)
	if to.y < 0.5:
		fx.scars.mark(to, 0.8, Color(0.15, 0.0, 0.9))
	fx.streak(to, Vector3(randf_range(-2, 2), randf_range(1, 4), randf_range(-2, 2)), 0.6, 0.35, Fx.SPARK[SpellBody.State.BOLT], -8.0, 0.6)


func _zaps(state: int) -> bool:
	return state == SpellBody.State.BOLT or state == SpellBody.State.STORM or state == SpellBody.State.PLASMA


func _paint_beam(b: SpellBody, p: Vector3, k: Look, delta: float) -> void:
	var state := int(b.state)
	var end: Vector3 = b.pos + aims.get(b.caster, b.facing) * b.line
	var way := end - p
	var long := way.length()
	if long < 0.2:
		return
	way /= long
	var flat := Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT)
	var grown := clampf(k.age * 14.0, 0.1, 1.0)
	var last := clampf(b.bulk() / maxf(b.flow * 0.18, 0.01), 0.15, 1.0)      # it thins out at the end
	var r := (0.12 + 0.022 * sqrt(b.flow) + 0.012 * sqrt(b.bulk())) * b.size * last
	_put("beam", Transform3D(flat.scaled_local(Vector3(r, r, long * grown)), p), Color(long * grown, 1.15, state, b.id % 17))
	if not _zaps(state):                          # lightning has its own threads, below
		_put("ribbon", Transform3D((flat * Basis(Vector3.UP, PI)).scaled_local(Vector3(r * 2.4, r * 2.4, long * grown)), p), Color(long * 0.55, 1.1, state, b.id % 23))
	_put("core", Transform3D(flat.scaled(Vector3.ONE * r * 1.15), p), Color(0.0, 0.6 if _zaps(state) else 1.0, state, b.id % 11))
	k.owed = minf(k.owed + 90.0 * Fx.density * delta, 8.0)
	var tip := p + way * long * grown
	if _zaps(state) and randf() < delta * 40.0:
		fx.fork(p + way * 0.3, tip, 0.05 + r * 0.14, 0.9, 0.13)
	var on := randf()                            # it marks the floor all along, most where it ends
	_touch_floor(state, p + way * long * on, 1.3 * on + 0.5, delta * 3.0)
	if tip.y < 1.8:
		_touch_floor(state, tip, 2.2, delta)
	if _again(k, 0.13, delta):
		fx.spray(tip - way * 0.1, Fx.SPARK[state], 7.0, 8.0, -way + Vector3(0, 0.5, 0), 0.9, 0.95, 0.6)
		if _zaps(state):
			_reach_out(tip - way * 0.2, 2.6, 0.05)
			_reach_out(p + way * long * randf_range(0.3, 0.9), 2.2, 0.035)
		elif state == SpellBody.State.ICE and tip.y < 1.6 and randf() < 0.35:
			fx.spikes(tip - way * 0.4, 0.5, 0.45, 2.6)
	while k.owed >= 1.0:
		k.owed -= 1.0
		var out := fx.any_way()
		if randf() < 0.4:                          # where it ends, and along the way
			fx.puff(tip + out * 0.15, out * 1.6 - way * 0.8, randf_range(0.5, 1.0) * b.size, 0.4, Fx.LOOK_OF[state], 1.0, 1.5, Vector2(0.7, 1.0))
		elif randf() < 0.6:
			fx.streak(tip, (out * 1.2 - way).normalized() * randf_range(2.0, 7.0), 0.7, 0.32, Fx.SPARK[state], -6.0, 0.8)
		else:
			fx.puff(p + way * long * randf() + out * r, way * 4.0 + out * 0.5, r * randf_range(2.5, 4.5), 0.3, Fx.LOOK_OF[state], 0.6, 1.0, Vector2(0.8, 0.4))
	lights.ask(b.id, tip - way * 0.4, Fx.GLOW[state], 3.0 * last, 6.5)
	lights.ask(-b.id, p + way * long * 0.4, Fx.GLOW[state], 1.6 * last, 6.0)


func _paint_wave(b: SpellBody, p: Vector3, k: Look, delta: float) -> void:
	var state := int(b.state)
	var way := Vector3(b.vel.x, 0, b.vel.z).normalized()
	if way == Vector3.ZERO:
		way = Vector3.FORWARD
	var half := Forms.wave_half(b)
	var high := 0.9 + 0.35 * sqrt(b.bulk()) * clampf(b.size - 0.6, 1.0, 1.6)
	var flat := Basis.looking_at(way, Vector3.UP)
	_put("wave", Transform3D(flat.scaled_local(Vector3(half, high, 1.0)), Vector3(p.x, 0.0, p.z)), Color(k.age, clampf(0.6 + b.bulk() * 0.1, 0.6, 1.1), state, b.id % 19))
	_put("ground", Transform3D(flat.scaled_local(Vector3(half * 1.05, 1, 0.9)), Vector3(p.x, 0.024, p.z) - way * 0.5), Color(state, 0.6, 0, b.id % 13))
	for i in 2:
		_touch_floor(state, Vector3(p.x, 0.0, p.z) + flat * Vector3(randf_range(-0.8, 0.8) * half, 0, 0), 1.6, delta * 3.0)
	if _again(k, 0.12, delta):
		if _zaps(state):
			_reach_out(Vector3(p.x, high * 0.8, p.z) + flat * Vector3(randf_range(-0.7, 0.7) * half, 0, 0), 2.0, 0.045)
		elif state == SpellBody.State.ICE:
			fx.spikes(Vector3(p.x, 0, p.z) + flat * Vector3(randf_range(-0.7, 0.7) * half, 0, 0.4), 0.55, 0.5, 2.4)
	k.owed = minf(k.owed + minf(FLAMES_PER_SECOND / _burning, 130.0) * Fx.density * delta, 8.0)
	while k.owed >= 1.0:
		k.owed -= 1.0
		var x := randf_range(-1.0, 1.0)
		var top := sqrt(1.0 - x * x) * high
		var at := Vector3(p.x, 0.0, p.z) + flat * Vector3(x * half, top * randf_range(0.5, 1.0), x * x * 0.75 - 0.35)
		if randf() < 0.5:
			fx.puff(at, way * 3.0 + Vector3.UP * 0.8, randf_range(0.4, 0.8), 0.45, Fx.LOOK_OF[state], 0.8 if state != SpellBody.State.WATER else -5.0, 1.0, Vector2(0.9, 0.5))
		else:
			fx.streak(at, way * randf_range(4.0, 8.0) + Vector3.UP * randf_range(0.5, 2.5), 0.6, 0.4, Fx.SPARK[state], -7.0, 0.5)


func _paint_veil(b: SpellBody, p: Vector3, k: Look, delta: float) -> void:
	var state := int(b.state)
	var flat := Basis.looking_at(Vector3(b.facing.x, 0, b.facing.z).normalized() if absf(b.facing.x) + absf(b.facing.z) > 0.01 else Vector3.FORWARD, Vector3.UP)
	var born := clampf(k.age * 4.0, 0.05, 1.0)
	born += 0.2 * sin(born * PI)
	var wide := b.breadth()
	var deep := b.depth()
	var foot := Vector3(p.x, 0.0, p.z)
	_touch_floor(state, foot + flat * Vector3(randf_range(-0.8, 0.8) * wide, 0, 0), 1.5, delta * 2.0)
	if _zaps(state) and _again(k, 0.2, delta):
		_reach_out(foot + flat * Vector3(randf_range(-0.8, 0.8) * wide, b.tall() * randf_range(0.4, 1.0), 0), 2.0, 0.04)
	_put("ground", Transform3D(flat.scaled_local(Vector3(wide + 0.5, 1, deep + 0.5)), foot + Vector3(0, 0.023, 0)), Color(state, 0.9, 0, b.id % 31))
	if state == SpellBody.State.ICE:
		var left := clampf(b.bulk() / 4.0, 0.45, 1.0)
		var n := clampi(roundi(wide / 0.24), 4, 13)
		for i in n:                                  # tall blades, side by side
			var x := (i + 0.5) / n * 2.0 - 1.0
			var odd := sin(i * 12.9 + b.id)
			var lean := Basis(Vector3.BACK, x * 0.16 + odd * 0.07) * Basis(Vector3.RIGHT, odd * 0.12)
			var tall := b.tall() * (0.62 + 0.18 * absf(sin(i * 2.4 + b.id))) * born * left * (1.0 - 0.25 * x * x)
			_put("crystal", Transform3D((flat * lean).scaled_local(Vector3(0.24, tall, 0.24 + deep * 0.4)), foot + flat * Vector3(x * wide, tall * 0.35, odd * deep * 0.35)), Color(0, 1.0, 0, 0))
		if randf() < delta * 10.0:
			fx.puff(foot + flat * Vector3(randf_range(-wide, wide), randf_range(0.2, b.tall()), 0), Vector3(0, -0.3, 0), 0.6, 0.9, Fx.Look.FROST)
		lights.ask(b.id, foot + Vector3(0, 1.0, 0), Fx.GLOW[state], 1.0, 4.5)
		return
	var full := clampf(0.35 + b.bulk() * 0.08, 0.35, 1.0)
	_put("veil", Transform3D(flat.scaled_local(Vector3(wide, b.tall() * 1.25, deep)), foot), Color(k.age, full, state, b.id % 23))
	if b.size < 1.3:
		_put("veil", Transform3D(flat.scaled_local(Vector3(wide * 0.55, b.tall() * 1.45, deep * 0.55)), foot), Color(k.age, full * 0.9, state, b.id % 23 + 5))
	k.owed = minf(k.owed + minf(FLAMES_PER_SECOND / _burning, 80.0) * Fx.density * delta, 8.0)
	while k.owed >= 1.0:
		k.owed -= 1.0
		var a := randf() * TAU
		var at := foot + flat * Vector3(cos(a) * wide, randf() * 0.5, sin(a) * deep)
		if randf() < 0.55:
			fx.puff(at, Vector3(0, randf_range(1.5, 3.0), 0), randf_range(0.4, 0.8), 0.6, Fx.LOOK_OF[state], 1.5 if state != SpellBody.State.WATER else -4.0, 0.3, Vector2(0.9, 0.4))
		else:
			fx.streak(at, Vector3(cos(a) * 0.6, randf_range(3.0, 6.0), sin(a) * 0.6), 0.6, 0.5, Fx.SPARK[state], -5.0 if state == SpellBody.State.WATER else 0.0, 0.5)
	lights.ask(b.id, foot + Vector3(0, b.tall() * 0.6, 0), Fx.GLOW[state], 1.6 * full + 0.5, 6.0)


func _paint_spirit(b: SpellBody, p: Vector3, k: Look, held: bool, speed: Vector3, delta: float) -> void:
	var state := int(b.main_state())
	if state == SpellBody.State.RAW and not b.kids.is_empty():
		state = int(b.kids[0].main_state())
	var s := (0.13 + 0.075 * sqrt(maxf(b.total_mana(), 0.0))) * (0.55 if held else (1.0 if b.bound() else 1.25)) * lerpf(1.0, b.size, 0.5) * clampf(k.age * 3.0, 0.2, 1.0)
	var eye := get_viewport().get_camera_3d()
	if eye != null and not held:                  # small while it goes past your eyes
		s *= clampf(eye.global_position.distance_to(p) / 2.8, 0.3, 1.0)
	var look := b.facing if not held else Vector3(0, 0, -1)
	k.way = k.way.lerp(look, 1.0 - exp(-10.0 * delta)).normalized()
	var flat := Basis.looking_at(Vector3(k.way.x, k.way.y * 0.4, k.way.z).normalized(), Vector3.UP) if Vector2(k.way.x, k.way.z).length() > 0.05 else Basis.IDENTITY
	var fast := clampf(speed.length() / 6.0, 0.0, 1.0) if not held else 0.0
	var eager := 0.0 if held else clampf(b.throw_clock / Forms.THROW_BEAT, 0.0, 0.95) * (1.0 if b.prey != null else 0.0)
	var at := p + Vector3(0, sin(k.age * 2.6 + b.id) * 0.07, 0)
	_put("spirit", Transform3D(flat * Basis(Vector3.RIGHT, -0.25 * fast) * Basis.from_scale(Vector3.ONE * s), at), Color(fast, clampf(b.total_mana() / 3.0, 0.2, 1.0), state, b.id % 40 + eager))
	for side: float in [-1.0, 1.0]:              # hands that lift before it acts
		var hand := at + flat * Vector3(side * (1.15 + 0.1 * sin(k.age * 3.0 + side)), -0.25 + 0.7 * eager + 0.12 * sin(k.age * 2.2 + side * 2.0), -0.45 - 0.3 * eager) * s
		if state == SpellBody.State.ICE:
			_put("crystal", Transform3D((flat * Basis(Vector3.BACK, side * 0.5)).scaled(Vector3.ONE * s * 0.42), hand), Color(0, 1.0, 0, 0))
		else:
			_put("core", Transform3D(flat.scaled(Vector3.ONE * s * (0.22 + 0.10 * eager)), hand), Color(0.6, 1.0, state, b.id % 9 + side))
	if state == SpellBody.State.ICE:              # and a crown of splinters
		for i in 5:
			var a := k.age * 0.8 + TAU * i / 5.0
			_put("crystal", Transform3D(Basis(Vector3.UP, a).scaled(Vector3(0.16, 0.45, 0.16) * s), at + Vector3(cos(a) * 0.9, 1.15, sin(a) * 0.9) * s), Color(0, 1.0, 0, 0))
	if not held:
		_touch_floor(state, p, 1.3 + s, delta, 3.0)
		if _zaps(state) and _again(k, 0.35, delta):
			_reach_out(at, 2.0, 0.03)
	_shed(state, at - Vector3(0, s * 0.5, 0), s * 0.6, k, true, speed.limit_length(6.0) * 0.4, delta, 2 if held else 1)


## Threads of light that wind round the path of something flying.
func _trail(state: int, p: Vector3, k: Look, fast: float, wide: float) -> void:
	var long := clampf(minf(fast * 0.30, k.age * fast), 0.0, 3.4)
	if long < 0.35:
		return
	_put("ribbon", Transform3D(k.facing.scaled_local(Vector3(wide, wide, long)), p), Color(long, clampf(fast / 8.0, 0.3, 1.0), state, k.turn * 0.0 + wide * 40.0))


## Ice growing round the feet of something frozen.
func freeze(at: Vector3, amount: float, seed_from: int) -> void:
	for i in 7:
		var a := i * 0.9 + seed_from
		var tooth := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.32)
		var tall := (0.55 + 0.35 * absf(sin(i * 2.7 + seed_from))) * amount
		_put("crystal", Transform3D(tooth.scaled(Vector3(0.17, tall, 0.17)), at + Vector3(cos(a) * 0.42, 0.12, sin(a) * 0.42)), Color(0, 1.0, 0, 0))


## A ring on the floor where something will land.
func mark(at: Vector3, r: float) -> void:
	_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r)), Vector3(at.x, 0.03, at.z)), Color(RING, 0.9, 0, 0))


func _paint_body(b: SpellBody, p: Vector3, k: Look, held: bool, speed: Vector3, delta: float) -> void:
	var fast := speed.length()
	var tail := 0.0 if held else clampf(fast * 0.24, 0.0, 3.2)
	var carried := speed.limit_length(20.0) * 0.5
	var layers := b.layers()
	layers = layers.filter(func(l: Dictionary) -> bool: return not l.things.is_empty())
	if layers.is_empty():
		if b.is_shell:
			_paint_shells(b, p, k, held, delta)
		return
	if _crowd > 24:
		layers.resize(1)
	var parts := layers.size()
	for i in parts:
		var wall: SpellBody = layers[i].wall
		var big: SpellBody = layers[i].things[0]
		var t := wall.pool.temp() if wall != null and wall.pool != null else big.temp()
		var volts := wall.pool.volts() if wall != null and wall.pool != null else big.volts()
		for x: SpellBody in layers[i].things:
			if x.bulk() > big.bulk():
				big = x
		var state := int(big.state)
		var hot := clampf(0.55 + 0.45 * t, 0.6, 1.8) if state == SpellBody.State.FIRE or state == SpellBody.State.PLASMA else 1.0
		if b.bound() and not held:
			hot *= 0.7
		if i == 0:                                 # the heart sits in the middle
			var s := k.size * (1.0 if parts == 1 else 0.62)
			_paint_core(state, p, s, k, tail, held, hot)
			var j := 0
			for x: SpellBody in layers[0].things:       # and other kinds in the same shell go round it
				if x.state == big.state or j > 1:
					continue
				j += 1
				var a := k.turn * 3.0 + PI * j
				_paint_core(x.state, p + k.facing * Vector3(cos(a), sin(a), 0.0) * k.size * 0.6, s * 0.5, k, tail, held, 1.0)
		else:                                      # a coat is a ring of pieces
			var pieces := 3 if _crowd <= 10 else 2
			for j in pieces:
				var a := k.turn * (2.2 - i * 0.7) + TAU * j / pieces + i
				var spot := p + k.facing * Vector3(cos(a), sin(a), sin(a * 2.0 + i) * 0.35) * k.size * (0.72 + 0.14 * i)
				_paint_core(state, spot, k.size * 0.34, k, tail * 0.6, held, hot)
		_shed(state, p, k.size * (0.8 if parts > 1 else 1.0), k, held, carried, delta, parts, b.is_cloud() and not held and k.age > 0.4)
		if state in [SpellBody.State.RAW, SpellBody.State.ICE, SpellBody.State.WATER] and volts > 0.35 and randf() < delta * 16.0:
			var way := fx.any_way()                     # charge waiting for a way out
			fx.streak(p + way * k.size * 0.7, carried + way * 1.6, 0.35, 0.16, Fx.SPARK[SpellBody.State.BOLT], 0.0, 0.6)
	if b.is_shell:
		_paint_shells(b, p, k, held, delta)
	if not held and p.y < 3.0 and _crowd <= 30:
		var under := int(b.main_state())
		_touch_floor(under, p, 0.7 + k.size * 2.6, delta, 14.0 if fast > 3.0 else 4.0)
		if _zaps(under) and _again(k, 1.4 if b.bound() else (0.10 if fast > 3.0 else 0.5), delta):
			_reach_out(p, 1.8, 0.02 + 0.05 * k.size)
	if not held and _crowd <= 24 and not b.bound():
		_trail(int(layers[0].things[0].state), p, k, fast, k.size * 1.5)
	if b.bound() and not held and layers[0].things[0].volts() > 0.35 and not b.is_shell:
		var way := fx.any_way()                      # it crackles while it waits
		if randf() < delta * 26.0:
			fx.streak(p + way * k.size, way * 2.6, 0.5, 0.14, Fx.SPARK[SpellBody.State.BOLT], 0.0, 0.4)


func _paint_core(state: int, at: Vector3, s: float, k: Look, tail: float, held: bool, hot := 1.0) -> void:
	if state == SpellBody.State.ICE:
		var turned := k.facing * Basis(Vector3.BACK, k.turn * 1.4) * Basis(Vector3.RIGHT, 0.5)
		_put("crystal", Transform3D(turned.scaled(Vector3.ONE * s * 1.15), at), Color(0, 1.0, 0, 0))
		return
	var bright := 0.75 if state == SpellBody.State.RAW else hot
	if held and _zaps(state):
		bright *= 0.55
	var shrink := 0.78 if state == SpellBody.State.RAW else 1.0
	_put("core", Transform3D(k.facing.scaled(Vector3.ONE * s * shrink), at), Color(tail if state != SpellBody.State.RAW else tail * 0.5, bright, state, s))


## Flames, mist and sparks that fall off a spell. The total is shared, so ten
## fireballs each shed a tenth.
func _shed(state: int, at: Vector3, s: float, k: Look, held: bool, carried: Vector3, delta: float, parts: int, roof := false) -> void:
	if state == SpellBody.State.RAW:
		return
	var burns := state == SpellBody.State.FIRE or state == SpellBody.State.PLASMA
	var zaps := state == SpellBody.State.BOLT or state == SpellBody.State.STORM or state == SpellBody.State.PLASMA
	var rate := minf(FLAMES_PER_SECOND / _burning, 130.0) * Fx.density * (0.28 if held else 1.0) / parts
	if not burns:
		rate *= 0.5
	k.owed = minf(k.owed + rate * delta, 8.0)
	while k.owed >= 1.0:
		k.owed -= 1.0
		var way := fx.any_way()
		if randf() < 0.55:
			var spread := at + way * s * 0.6 - carried * randf() * 0.06
			var size := s * (randf_range(1.0, 2.0) if held else randf_range(1.5, 2.9))
			match state:
				SpellBody.State.FIRE, SpellBody.State.PLASMA:
					fx.puff(spread, carried + way * 0.45 + Vector3.UP * 0.2, size, 0.40, Fx.LOOK_OF[state], 1.6, 2.5, Vector2(1.0, 0.3))
				SpellBody.State.ICE:
					fx.puff(spread, carried * 0.6 + way * 0.2, size * 0.7, 0.6, Fx.Look.FROST, -0.8, 1.0, Vector2(0.6, 1.0))
				SpellBody.State.STEAM:
					fx.puff(spread, carried * 0.6 + way * 0.3, size * 0.8, 0.7, Fx.Look.STEAM, 0.8, 1.0, Vector2(0.6, 1.2))
				SpellBody.State.STORM:
					if not roof:                     # in the hands, or flying in a shell
						fx.puff(at + way * s * 0.7, carried * 0.8 + way * 0.2, size * 0.9, 0.8, Fx.Look.CLOUD, 0.3, 1.0, Vector2(0.8, 1.1))
					else:                            # a wide dark roof, with the sparks below it
						fx.puff(at + Vector3(way.x * s * 3.2, 0.95 + way.y * 0.18, way.z * s * 3.2), carried * 0.8 + Vector3(way.x, 0.0, way.z) * 0.25, size * 1.9, 1.1, Fx.Look.CLOUD, 0.1, 1.0, Vector2(0.8, 1.15))
				SpellBody.State.WATER:
					fx.puff(spread, carried * 0.7 + way * 0.3, size * 0.45, 0.4, Fx.Look.WATER, -5.0, 0.5, Vector2(0.9, 0.4))
				_:
					fx.puff(spread, carried + way * 0.8, size * 0.7, 0.2, Fx.Look.VIOLET)
		else:
			var fall := 0.9 if burns else (-9.0 if state == SpellBody.State.WATER else -2.0)
			fx.streak(at + way * s * 0.6, carried * 0.5 + way * randf_range(0.4, 1.7) * (3.0 if zaps else 1.0), randf_range(0.25, 0.5), 0.22 if zaps else 0.8, Fx.SPARK[state], fall, 0.6)


func _paint_shells(b: SpellBody, p: Vector3, k: Look, held: bool, delta: float) -> void:
	var most := 4 if _crowd <= 12 else (2 if _crowd <= 30 else 1)
	var stress: Array[float] = []
	var layer := b
	while layer != null and layer.is_shell and stress.size() < most:
		stress.append(layer.stress())
		var next: SpellBody = null
		for kid in layer.kids:
			if kid.is_shell:
				next = kid
				break
		layer = next
	var n := stress.size()
	for i in range(k.shells, n):
		k.shell_age[i] = 0.0
	k.shells = n
	for i in n:
		k.shell_age[i] += delta
		var closing := clampf(k.shell_age[i] / 0.16, 0.0, 1.0)
		var pop := 1.0 + 0.35 * (1.0 - closing) * (1.0 - closing)
		var r := (k.size * 1.22 + 0.045 + i * 0.055) * pop
		var turned := Basis(Vector3.UP, k.turn * (0.7 + i * 0.5) * (1.0 if i % 2 == 0 else -1.0))
		# stress[0] is the outermost shell, which is the last one said.
		_put("shell", Transform3D(turned.scaled(Vector3.ONE * r), p), Color(stress[n - 1 - i], 1.0 if held else 0.45, closing, 1.0 if b.holes > 0 and i == n - 1 else 0.0))


func _paint_whirl(b: SpellBody, p: Vector3, k: Look, held: bool, delta: float) -> void:
	var state := int(b.state)
	var reach := b.reach()
	var high := (1.0 + 0.28 * sqrt(b.bulk()) + 0.35 * absf(b.spin)) * 1.9
	var solid := clampf(0.45 + b.bulk() * 0.06, 0.45, 1.0)
	if held:
		var small := 0.30 / maxf(reach, 0.3) * clampf(k.age * 5.0, 0.2, 1.0) * (0.75 if _crowd > 8 else 1.0)
		_put("funnel", Transform3D(Basis.from_scale(Vector3(reach * small, 0.62, reach * small)), p - Vector3(0, 0.28, 0)), Color(b.spin, solid, state, b.id % 23))
		_shed(state, p, k.size * 0.7, k, true, Vector3.ZERO, delta, 1)
		return
	var grown := clampf(k.age * 1.5, 0.12, 1.0)
	_put("funnel", Transform3D(Basis.from_scale(Vector3(reach * grown, high * grown, reach * grown)), Vector3(p.x, 0.0, p.z)), Color(b.spin, solid, state, b.id % 23))
	_put("ground", Transform3D(Basis.from_scale(Vector3(reach, 1, reach) * 0.9 * grown), Vector3(p.x, 0.025, p.z)), Color(state, 0.55, 0, b.id % 13))
	_touch_floor(state, p, reach * 1.5 + 0.4, delta)
	if _zaps(state) and _again(k, 0.16, delta):     # lightning lives in it
		var top := Vector3(p.x, high * 0.9, p.z) + fx.any_way() * reach * 0.6
		if randf() < 0.5:
			fx.fork(top, Vector3(p.x + randf_range(-1, 1) * reach, 0.03, p.z + randf_range(-1, 1) * reach), 0.05, 0.8, 0.2)
		else:
			_reach_out(Vector3(p.x, high * randf_range(0.3, 0.9), p.z), reach + 2.2, 0.045)
	elif state == SpellBody.State.ICE and _again(k, 0.35, delta):
		fx.spikes(p + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * reach * 0.6, 0.45, 0.4, 2.2)
	if randf() < delta * 14.0 * Fx.density:         # and stones fly round it
		var turn := randf() * TAU
		var from := Vector3(cos(turn), 0.0, sin(turn))
		fx.chunk(Vector3(p.x, 0.1, p.z) + from * reach * 0.8, Vector3(-from.z, 0, from.x) * signf(b.spin) * randf_range(3.0, 6.0) + Vector3(0, randf_range(2.5, 6.0), 0), randf_range(0.05, 0.16), 1.6, Color(0.24, 0.20, 0.30), -5.0, 0.4)
	# Things thrown round by the wind
	k.owed = minf(k.owed + minf(FLAMES_PER_SECOND / _burning, 110.0) * Fx.density * delta, 8.0)
	while k.owed >= 1.0:
		k.owed -= 1.0
		var y := randf()
		var r := reach * lerpf(0.35, 1.0, y) * randf_range(0.8, 1.15)
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x) * signf(b.spin)
		var at := Vector3(p.x, y * high * 0.85 + 0.1, p.z) + out * r
		if randf() < 0.45:
			fx.puff(at, side * 2.6 + Vector3.UP * 1.3, reach * randf_range(0.35, 0.65), 0.45, Fx.LOOK_OF[state], 1.0, 0.5, Vector2(0.8, 0.5))
		else:
			fx.streak(at, side * randf_range(4.0, 7.0) - out * 2.0 + Vector3.UP * 1.8, 0.7, 0.35, Fx.SPARK[state], 0.0, 0.8)


func _paint_patch(b: SpellBody, p: Vector3, k: Look, delta: float) -> void:
	var r := b.reach() * clampf(k.age * 3.0 + 0.2, 0.0, 1.0)
	var state := int(b.state)
	_touch_floor(state, p, r * 1.7 + 0.3, delta, 4.0)
	if _zaps(state) and _again(k, 0.3, delta):
		_reach_out(p + Vector3(randf_range(-0.6, 0.6) * r, 0.05, randf_range(-0.6, 0.6) * r), r + 1.6, 0.035)
	_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r) * 1.15), Vector3(p.x, 0.022 + b.id % 7 * 0.0015, p.z)), Color(state, clampf(b.bulk(), 0.25, 1.0), 0, b.id % 31))
	if state == SpellBody.State.ICE:
		for i in 5:                                # a ring of ice teeth
			var a := i * 2.4 + b.id
			var tooth := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.35)
			_put("crystal", Transform3D(tooth.scaled(Vector3(0.11, 0.30, 0.11) * r), p * Vector3(1, 0, 1) + Vector3(cos(a), 0.05, sin(a)) * r * 0.72), Color(0, 0.9, 0, 0))
	k.owed = minf(k.owed + minf(FLAMES_PER_SECOND / _burning, 60.0 * r) * Fx.density * delta, 8.0)
	while k.owed >= 1.0:
		k.owed -= 1.0
		var a := randf() * TAU
		var d := sqrt(randf()) * r * 0.85
		var at := Vector3(p.x + cos(a) * d, 0.12, p.z + sin(a) * d)
		match state:
			SpellBody.State.FIRE:
				fx.puff(at, Vector3(0, 0.7, 0), randf_range(0.45, 0.8), 0.5, Fx.Look.FLAME, 1.5, 0.0, Vector2(0.9, 0.4))
			SpellBody.State.PLASMA:
				fx.puff(at, Vector3(0, 0.8, 0), randf_range(0.4, 0.75), 0.45, Fx.Look.PLASMA, 1.5, 0.0, Vector2(0.9, 0.4))
			SpellBody.State.WATER:
				if randf() < 0.12:
					fx.streak(at, Vector3(0, 1.6, 0), 0.3, 0.4, Fx.SPARK[5], -8.0)
			SpellBody.State.STEAM:
				fx.puff(at, Vector3(0, 2.6, 0), randf_range(0.5, 0.9), 0.8, Fx.Look.STEAM, 1.0, 0.8, Vector2(0.6, 1.4))
			SpellBody.State.STORM:
				if randf() < 0.4:
					fx.streak(at, Vector3(cos(a) * 2.5, randf_range(0.5, 3.0), sin(a) * 2.5), 0.5, 0.2, Fx.SPARK[7])
			SpellBody.State.BOLT:
				fx.streak(at, Vector3(cos(a) * 2.0, randf_range(1.0, 4.0), sin(a) * 2.0), 0.5, 0.2, Fx.SPARK[3])
			_:
				if randf() < 0.35:
					fx.puff(at, Vector3(0, 0.25, 0), 0.5, 0.8, Fx.LOOK_OF[state], 0.1)


func _trickle_in(b: SpellBody, p: Vector3, k: Look, held: bool, delta: float) -> void:
	if randf() > delta * (14.0 if held else 34.0) / maxf(1.0, _crowd / 6.0):
		return
	var d := fx.any_way()
	var r := 0.6 if held else (1.6 + 0.3 * sqrt(b.total_mana())) * b.size
	fx.streak(p + d * r, -d * r * 2.6, 0.55 if held else 1.1, 0.34, Color(1.6, 0.8, 3.2))


## What a loose thing carries, going round inside it until it is let go.
func _paint_held(b: SpellBody, p: Vector3, k: Look, held: bool, delta: float) -> void:
	var ring := 0.34 if held else (b.reach() * 0.55 if b.is_field() else k.size * 1.1)
	var middle := p + Vector3(0, 0.0 if held or not b.is_field() else 1.2, 0)
	for i in mini(b.kids.size(), 4):
		var kid := b.kids[i]
		var a := k.age * (2.6 + absf(b.spin)) + TAU * i / mini(b.kids.size(), 4)
		var s := radius_of(kid.total_mana()) * (0.6 if held else 0.95)
		var at := middle + Vector3(cos(a), sin(a * 1.7) * 0.25, sin(a)) * ring
		_paint_core(int(kid.main_state()), at, s, k, 0.0, held)
		if kid.is_shell:
			_put("shell", Transform3D(Basis.from_scale(Vector3.ONE * (s * 1.22 + 0.03)), at), Color(kid.stress(), 0.8, 1.0, 1.0 if kid.holes > 0 else 0.0))


## Every word that changed this body, as a bead circling it.
func _paint_beads(b: SpellBody, p: Vector3, k: Look, held: bool) -> void:
	var words: Array[int] = []
	for i in b.pull: words.append(Words.Id.PULL)
	for i in b.holes: words.append(Words.Id.PIERCE)
	if b.roots: words.append(Words.Id.ROOT)
	if b.is_shell:
		for i in int(absf(b.spin)): words.append(Words.Id.SPIN)
	if held:
		for i in b.pushed + b.rise: words.append(Words.Id.PUSH)
	if words.is_empty():
		return
	var r := k.size * 1.35 + (0.20 if held else 0.26)
	var dot := (0.026 if held else 0.04) * (0.8 if _crowd > 8 else 1.0)
	for i in mini(words.size(), 10):
		var a := k.turn * 1.6 + TAU * i / words.size()
		var c := Words.COLORS[words[i]].srgb_to_linear()
		_put("bead", Transform3D(Basis.from_scale(Vector3.ONE * dot), p + Vector3(cos(a) * r, sin(a * 2.0) * 0.05, sin(a) * r)), c * 1.5)


func _ask_light(b: SpellBody, p: Vector3, held: bool, total: float) -> void:
	var state := b.main_state()
	var flicker := 1.0 + 0.10 * sin(Time.get_ticks_msec() * 0.031 + b.id) + 0.07 * sin(Time.get_ticks_msec() * 0.053)
	if state == SpellBody.State.RAW:
		lights.ask(b.id, p, Fx.GLOW[0], 0.55 + 0.25 * sqrt(total), 3.2 + 0.5 * sqrt(total))
	else:
		var high := Vector3(0, 0.9, 0) if b.is_whirl() and not held else (Vector3(0, 0.5, 0) if b.planted else Vector3.ZERO)
		var strength := 0.62 if state in [SpellBody.State.ICE, SpellBody.State.STEAM] else (0.35 if state == SpellBody.State.WATER else 1.0)
		lights.ask(b.id, p + high, Fx.GLOW[state], (1.5 + 0.85 * sqrt(total)) * flicker * (0.9 if held else 1.25) * strength, 4.5 + 1.9 * sqrt(total))


# --- meshes ----------------------------------------------------------------

## A cluster of six-sided needles with flat faces.
func _crystal() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ways: Array[Vector3] = [Vector3.UP, Vector3.DOWN]
	for i in 6:
		ways.append(Vector3(cos(i * TAU / 6.0), rng.randf_range(-0.5, 0.6), sin(i * TAU / 6.0)).normalized())
	for d in ways:
		var side := d.cross(Vector3(0.3, 0.2, 0.9)).normalized()
		var up := side.cross(d)
		var long := rng.randf_range(0.85, 1.35)
		var ring: Array[Vector3] = []
		for k in 5:
			ring.append(d * long * 0.45 + (side * cos(k * TAU / 5.0) + up * sin(k * TAU / 5.0)) * 0.27)
		for k in 5:
			var a := ring[k]
			var b := ring[(k + 1) % 5]
			for tri: Array in [[a, b, d * long], [b, a, d * -0.05]]:
				var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				if normal.dot((tri[0] + tri[1] + tri[2]) / 3.0 - d * long * 0.3) < 0.0:
					normal = -normal
					tri = [tri[1], tri[0], tri[2]]
				# Godot's front faces are clockwise.
				v.append_array(PackedVector3Array([tri[0], tri[2], tri[1]]))
				n.append_array(PackedVector3Array([normal, normal, normal]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## Radius 1 at the top, narrow at the foot, one unit high. Two layers deep.
## Shows every shape once, out of sight, so no shader has to load in a fight.
func warm_up(at: Vector3) -> void:
	for key: String in _multi:
		_put(key, Transform3D(Basis.from_scale(Vector3.ONE * 0.02), at), Color(1, 1, 1, 0))


## An open tube from the origin along `way`, one metre long and wide `r`.
func _tube(r: float, way: Vector3, sides: int, rows: int) -> ArrayMesh:
	var x := Vector3.RIGHT
	var z := way.cross(x).normalized()
	return _grid(sides, rows, func(u: float, v: float) -> Array:
		var a := u * TAU
		var out := x * cos(a) + z * sin(a)
		return [out * r + way * v, out])


## The crest of a wave: x across from -1 to 1, y up from 0 to 1.
func _sheet() -> ArrayMesh:
	return _grid(26, 9, func(u: float, v: float) -> Array: return [Vector3(u * 2.0 - 1.0, v, 0.0), Vector3.BACK])


## A round pane that bulges away from its mage.
func _pane() -> ArrayMesh:
	return _grid(48, 10, func(u: float, v: float) -> Array:
		var a := u * TAU
		return [Vector3(cos(a) * v, sin(a) * v, -0.16 * (1.0 - v * v)), Vector3.FORWARD])


## Two flat strips. The shader winds them.
func _threads() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var parts := 34
	for which in 2:
		var base := v.size()
		for i in parts + 1:
			for side in 2:
				v.append(Vector3(0, side, i / float(parts)))
				uv.append(Vector2(i / float(parts), side))
				uv2.append(Vector2(which, 0))
		for i in parts:
			var a := base + i * 2
			idx.append_array([a, a + 1, a + 2, a + 2, a + 1, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


## A hooded drop with a long tail.
func _hood() -> ArrayMesh:
	var line: Array[Vector2] = [Vector2(0.0, 1.35), Vector2(0.10, 1.12), Vector2(0.26, 0.90), Vector2(0.47, 0.66), Vector2(0.60, 0.40), Vector2(0.64, 0.15),
		Vector2(0.60, -0.12), Vector2(0.52, -0.40), Vector2(0.42, -0.70), Vector2(0.30, -1.02), Vector2(0.17, -1.35), Vector2(0.0, -1.7)]
	var last := line.size() - 1
	return _grid(20, 22, func(u: float, v: float) -> Array:
		var at := v * last
		var i := mini(int(at), last - 1)
		var p := line[i].lerp(line[i + 1], at - i)
		var slope := line[i + 1] - line[i]
		var a := -u * TAU
		return [Vector3(cos(a) * p.x, p.y, sin(a) * p.x), Vector3(cos(a) * -slope.y, slope.x, sin(a) * -slope.y).normalized()])


## `place` gives a position and a normal for u and v from 0 to 1.
func _grid(across: int, up: int, place: Callable) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for r in up + 1:
		for s in across + 1:
			var at: Array = place.call(s / float(across), r / float(up))
			v.append(at[0])
			n.append(at[1])
			uv.append(Vector2(s / float(across), r / float(up)))
	for r in up:
		for s in across:
			var a := r * (across + 1) + s
			var b := a + across + 1
			idx.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _funnel() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var sides := 28
	var rows := 12
	for skin in 2:
		var base := v.size()
		for r in rows + 1:
			var y := r / float(rows)
			var wide := (0.16 + 0.84 * pow(y, 1.35)) * (1.0 if skin == 0 else 0.62)
			for s in sides + 1:
				var a := TAU * s / sides
				v.append(Vector3(cos(a) * wide, y * (1.0 if skin == 0 else 0.9), sin(a) * wide))
				n.append(Vector3(cos(a), 0.0, sin(a)))
				uv.append(Vector2(s / float(sides) + skin * 0.37, y))
		for r in rows:
			for s in sides:
				var a := base + r * (sides + 1) + s
				var b := a + sides + 1
				idx.append_array([a, a + 1, b, b, a + 1, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
