class_name SpellPainter
extends Node3D
## Draws every spell with six MultiMeshes: cores, crystals, shells, funnels,
## ground marks and beads. A hundred spells cost the same six draw calls as one.

const FLAMES_PER_SECOND := 850.0            # shared by everything that burns
const RING := 8                             # the look after the eight states in ground.gdshader
const MOST := {"core": 260, "crystal": 160, "shell": 300, "funnel": 40, "ground": 110, "bead": 260}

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
	k.offset = k.offset.lerp(drift, 1.0 - exp(-(16.0 if held else 7.0) * delta))
	var p := at + k.offset
	var speed := (p - k.last) / maxf(delta, 0.001)
	k.last = p
	var fast := speed.length()
	if fast > 1.0 and not held:
		k.facing = Basis.looking_at(speed / fast, Vector3.UP if absf(speed.y / fast) < 0.95 else Vector3.RIGHT)
	var wide := radius_of(total) * (1.0 if held else 1.45) * (1.0 + (b.size - 1.0) * 0.35)
	if held and _crowd > 8:
		wide *= 0.75
	k.size = lerpf(k.size, wide, 1.0 - exp(-18.0 * delta))
	k.turn += delta * (1.0 + b.spin * 5.0) * b.tempo

	if b.planted and not b.is_shell:
		_paint_patch(b, p, k, delta)
	elif b.is_whirl():
		_paint_whirl(b, p, k, held, delta)
	else:
		_paint_body(b, p, k, held, speed, delta)
	if b.senses and not held:
		var r := SpellSim.sense_reach(b) + Target.RADIUS
		_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r)), Vector3(p.x, 0.03, p.z)), Color(RING, clampf(k.age * 2.0, 0.0, 1.0), 0, b.id % 17 * 0.13))
	if b.pull > 0.0:
		_trickle_in(b, p, k, held, delta)
	if held or _crowd <= 12:
		_paint_beads(b, p, k, held)
	_ask_light(b, p, held, total)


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
	var inside: Array[Vector2] = []             # x state, y mana
	for state in 8:
		var m := b.mana_in(state)
		if m > 0.04:
			inside.append(Vector2(state, m))
	inside.sort_custom(func(a: Vector2, c: Vector2) -> bool: return a.y > c.y)
	if _crowd > 24 and inside.size() > 1:
		inside.resize(1)
	var total := maxf(b.total_mana(), 0.01)
	for i in inside.size():
		var state := int(inside[i].x)
		var s := k.size
		var spot := p
		if inside.size() > 1:                      # different states circle each other
			var a := k.turn * 3.0 + TAU * i / inside.size()
			spot += k.facing * Vector3(cos(a), sin(a), 0.0) * k.size * 0.42
			s *= 0.42 + 0.35 * inside[i].y / total
		_paint_core(state, spot, s, k, tail, held)
		_shed(state, spot, s, k, held, speed.limit_length(20.0) * 0.5, delta, inside.size(), b.is_cloud() and not held and k.age > 0.4)
	if b.is_shell:
		_paint_shells(b, p, k, held, delta)


func _paint_core(state: int, at: Vector3, s: float, k: Look, tail: float, held: bool) -> void:
	if state == SpellBody.State.ICE:
		var turned := k.facing * Basis(Vector3.BACK, k.turn * 1.4) * Basis(Vector3.RIGHT, 0.5)
		_put("crystal", Transform3D(turned.scaled(Vector3.ONE * s * 1.15), at), Color(0, 1.0, 0, 0))
		return
	var bright := 0.75 if state == SpellBody.State.RAW else 1.0
	var shrink := 0.78 if state == SpellBody.State.RAW else 1.0
	_put("core", Transform3D(k.facing.scaled(Vector3.ONE * s * shrink), at), Color(tail if state != SpellBody.State.RAW else tail * 0.5, bright, state, at.x * 0.0 + s))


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
	var high := (1.0 + 0.28 * sqrt(b.mana) + 0.35 * absf(b.spin)) * 1.9
	var solid := clampf(0.45 + b.mana * 0.06, 0.45, 1.0)
	if held:
		var small := 0.30 / maxf(reach, 0.3) * clampf(k.age * 5.0, 0.2, 1.0) * (0.75 if _crowd > 8 else 1.0)
		_put("funnel", Transform3D(Basis.from_scale(Vector3(reach * small, 0.62, reach * small)), p - Vector3(0, 0.28, 0)), Color(b.spin, solid, state, b.id % 23))
		_shed(state, p, k.size * 0.7, k, true, Vector3.ZERO, delta, 1)
		return
	var grown := clampf(k.age * 2.2, 0.15, 1.0)
	_put("funnel", Transform3D(Basis.from_scale(Vector3(reach * grown, high * grown, reach * grown)), Vector3(p.x, 0.0 if not b.orbits else p.y - 0.6, p.z)), Color(b.spin, solid, state, b.id % 23))
	_put("ground", Transform3D(Basis.from_scale(Vector3(reach, 1, reach) * 0.9 * grown), Vector3(p.x, 0.025, p.z)), Color(state, 0.55, 0, b.id % 13))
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
	_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r) * 1.15), Vector3(p.x, 0.022 + b.id % 7 * 0.0015, p.z)), Color(state, clampf(b.mana, 0.25, 1.0), 0, b.id % 31))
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


## Every word that changed this body, as a bead circling it.
func _paint_beads(b: SpellBody, p: Vector3, k: Look, held: bool) -> void:
	var words: Array[int] = []
	for i in int(b.seek): words.append(Words.Id.SEEK)
	for i in int(b.pull): words.append(Words.Id.PULL)
	for i in b.holes: words.append(Words.Id.PIERCE)
	for i in ceili(b.bounce_time): words.append(Words.Id.DELAY)
	if b.senses: words.append(Words.Id.SENSE)
	if b.drinks: words.append(Words.Id.DRINK)
	if b.orbits: words.append(Words.Id.ORBIT)
	if b.roots: words.append(Words.Id.ROOT)
	elif b.falls: words.append(Words.Id.LIFT)
	if b.is_shell:
		for i in int(absf(b.spin)): words.append(Words.Id.SPIN)
	if b.size > 1.1: words.append(Words.Id.WIDEN)
	if b.tempo < 0.9: words.append(Words.Id.SLOW)
	elif b.tempo > 1.1: words.append(Words.Id.HASTE)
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
