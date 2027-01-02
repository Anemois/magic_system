class_name SpellPainter
extends Node3D
## Draws every spell that exists right now with a fixed number of MultiMeshes, one for
## each layer. A hundred spells cost the same draw calls as one, and a layer that nobody
## needs costs nothing. A spell is a heart (core or frost star), what licks round it
## (corona), what lives round it (strand), the sparks it flings off (ember) and, when it
## flies, its tail (trail). All of them move by themselves on the graphics card.

const RING := 8                             # the looks after the eight states in ground.gdshader
const SLOW_TIME := 9
const MOST := {"core": 260, "star": 140, "crystal": 160, "corona": 320, "strand": 130, "ember": 110, "trail": 110, "shell": 300, "funnel": 40, "ground": 110, "bead": 260, "beam": 12, "wave": 24, "veil": 24, "spirit": 40, "pane": 4}
const RAW_DATA := ["corona", "ember", "trail", "beam"]      # their transforms are not places but numbers
const TAIL_LAG := 0.085                     # seconds between the three points of a tail
const TAIL_DIES := 0.22                     # how long a tail stays when its spell is gone

enum Sparks { BALL, WHIRL, AREA, CREST }    # the patterns in ember.gdshader

## What the picture remembers about one body between frames.
class Look:
	var size := 0.02
	var offset := Vector3.ZERO
	var last := Vector3.ZERO
	var facing := Basis.IDENTITY
	var shell_age: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var shells := 0
	var turn := 0.0
	var seen := 0
	var age := 0.0
	var way := Vector3.FORWARD             # where a spirit looks
	var spark := 0.0                       # until the next bit of lightning or shower
	var tail: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var wide := 0.0                        # of its tail; 0 when it has none
	var power := 0.0
	var state := 0
	var speed := 0.0
	var dying := 0.0

var fx: Fx
var lights: LightDirector

var _multi := {}
var _count := {}
var _looks := {}
var _ghosts: Array[Look] = []               # tails of things that are gone
var _frame := 0
var _crowd := 1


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
	_layer("star", _star(), "frost_star")
	_layer("crystal", _blade(), "crystal")
	_layer("ground", flat, "ground")
	_layer("funnel", _funnel(), "whirl")
	_layer("bead", bead, "bead")
	_layer("trail", Fx.strips(3, 26), "trail")
	_layer("corona", QuadMesh.new(), "corona")
	_layer("strand", Fx.strips(18, 14), "strand")
	_layer("ember", Fx.sparks(64), "ember")
	_layer("shell", ball, "shell")
	_layer("beam", Fx.strips(11, 56), "beam")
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
func begin(crowd: int, _burning: int) -> void:
	_frame += 1
	_crowd = crowd
	for key: String in _count:
		_count[key] = 0


func finish() -> void:
	var delta := get_process_delta_time()
	for id: int in _looks.keys():
		if _looks[id].seen != _frame:
			if _looks[id].wide > 0.0 and _ghosts.size() < 24:      # the tail runs on into the blast
				_ghosts.append(_looks[id])
			_looks.erase(id)
	for k in _ghosts:
		k.dying += delta / TAIL_DIES
		_drag_tail(k, k.last, delta)
		_put_tail(k, 1.0 - k.dying)
	_ghosts = _ghosts.filter(func(k: Look) -> bool: return k.dying < 1.0)
	for key: String in _multi:
		_multi[key].visible_instance_count = _count[key]


static func radius_of(mana: float) -> float:
	return 0.055 + 0.078 * sqrt(maxf(mana, 0.0))


## How awesome that much mana is, 0 to 1: one Gather 0.2, three 0.5, six 0.8.
static func power_of(mana: float) -> float:
	return 1.0 - exp(-maxf(mana, 0.0) / 16.0)


## Pull: for a moment it is drawn together.
func squeeze(id: int) -> void:
	if _looks.has(id):
		(_looks[id] as Look).size *= 0.55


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
		k.tail.fill(k.last)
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
		wide = 0.22 * (1.0 - exp(-wide / 0.22))      # a lot of it must not hide the fight
		if _crowd > 8:
			wide *= 0.75
	if b.bound() and not b.lives() and not held:
		wide *= 0.72
	var eye := get_viewport().get_camera_3d()
	if eye != null and not held:                  # it leaves your hands small, or you would not see where it goes
		wide *= clampf(eye.global_position.distance_to(p) / 5.5, 0.40, 1.0)
	k.size = lerpf(k.size, wide, 1.0 - exp(-18.0 * delta))
	k.turn += delta * (1.0 + b.spin * 5.0) * b.tempo * b.here
	k.power = power_of(total)
	_drag_tail(k, p, delta)
	k.wide = 0.0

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
		_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r)), Vector3(p.x, 0.035, p.z)), Color(SLOW_TIME, 0.45 if b.bound() else 0.9, 0, b.id % 7))
	if not b.is_shell and not b.kids.is_empty():
		_paint_held(b, p, k, held, delta)
	if b.planted and b.is_shell and not held:
		var r := SpellSim.trap_reach(b) + Target.RADIUS
		_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r)), Vector3(p.x, 0.03, p.z)), Color(RING, clampf(k.age * 2.0, 0.0, 1.0), 0, b.id % 17 * 0.13))
	if held or _crowd <= 12:
		_paint_beads(b, p, k, held)
	_ask_light(b, p, held, total)


# --- one piece of magic -----------------------------------------------------

## The heart and what licks round it.
func _paint_heart(state: int, at: Vector3, s: float, k: Look, power: float, moves: Vector3, tail := 0.0) -> void:
	if state == SpellBody.State.ICE:
		var turned := k.facing * Basis(Vector3.BACK, k.turn * 1.2) * Basis(Vector3.RIGHT, 0.35)
		_put("star", Transform3D(turned.scaled(Vector3.ONE * s * 1.05), at), Color(0, power, 0, 0))
	else:
		_put("core", Transform3D(k.facing.scaled(Vector3.ONE * s * 0.92), at), Color(tail, power, state, s * 31.0))
	_put_corona(state, at, s, power, moves, s * 47.0)


## Flames go up, and backwards when it flies.
func _put_corona(state: int, at: Vector3, s: float, power: float, moves: Vector3, odd: float, closed := 0.0) -> void:
	var lean := (Vector3.UP - moves * 0.22).limit_length(1.3)
	_put("corona", Transform3D(Vector3(s, 0, 0), lean, Vector3.ZERO, at), Color(closed, power, state, odd))


## Ribbons, loops of fire, snapping lightning; `share` is how much of it.
func _put_strands(state: int, at: Vector3, s: float, power: float, odd: float, share := 1.0) -> void:
	_put("strand", Transform3D(Basis.from_scale(Vector3.ONE * s), at), Color(share * lerpf(0.5, 1.0, Fx.density), power, state, odd))


## Sparks that it flings off all by itself.
func _put_sparks(kind: Sparks, state: int, at: Vector3, extent: Vector3, moves: Vector3, share: float, hard: float, big: float, turn := 1.0, odd := 0.0) -> void:
	_put("ember", Transform3D(extent, moves, Vector3(clampf(share * Fx.density, 0.0, 1.0), hard, kind), at), Color(turn, big, state, odd))


func _drag_tail(k: Look, head: Vector3, delta: float) -> void:
	var near := 1.0 - exp(-delta / TAIL_LAG)
	k.tail[0] = k.tail[0].lerp(head, near)
	k.tail[1] = k.tail[1].lerp(k.tail[0], near)
	k.tail[2] = k.tail[2].lerp(k.tail[1], near)


func _put_tail(k: Look, left: float) -> void:
	if k.last.distance_to(k.tail[2]) > 0.25:
		_put("trail", Transform3D(k.tail[0], k.tail[1], k.tail[2], k.last), Color(k.wide * left, k.power, k.state, k.speed))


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
	if fx.too_near(to):
		return
	fx.fork(p, to, width, 0.4, 0.2)
	if to.y < 0.5:
		fx.scars.mark(to, 0.8, Color(0.15, 0.0, 0.9))


func _zaps(state: int) -> bool:
	return state == SpellBody.State.BOLT or state == SpellBody.State.STORM or state == SpellBody.State.PLASMA


func _paint_beam(b: SpellBody, p: Vector3, k: Look, delta: float) -> void:
	var state := int(b.state)
	var end: Vector3 = b.pos + aims.get(b.caster, b.facing) * b.line
	var way := end - p
	var long := way.length()
	if long < 0.2 or b.line < 0.6:               # the rules have not looked yet how far it goes
		return
	way /= long
	var grown := clampf(k.age * 14.0, 0.1, 1.0)
	var last := clampf(b.bulk() / maxf(b.flow * 0.18, 0.01), 0.15, 1.0)      # it thins out at the end
	var r := (0.10 + 0.020 * sqrt(b.flow) + 0.012 * sqrt(b.bulk())) * b.size * last
	var tip := p + way * long * grown
	_put("beam", Transform3D(Vector3.ZERO, Vector3.ZERO, tip - p, p), Color(r, 1.0, state, b.id % 17))
	_put_corona(state, p, r * 0.9, 0.4, way * -4.0, b.id % 11, 1.0)
	_put_corona(state, tip - way * r, r * (2.3 + 0.4 * sin(k.age * 31.0)) * clampf(k.age * 9.0 - 0.1, 0.05, 1.0), 1.0, way * 3.0, b.id % 13, 1.0)      # the violent end
	_put_strands(state, tip - way * r, r * (3.4 if _zaps(state) else 2.0), 1.0, b.id % 19)
	if _zaps(state):                              # the hands cannot hold it back
		_put_strands(state, p, r * 1.5, 0.6, b.id % 23)
	var on := randf_range(0.3, 1.0)              # it marks the floor all along, most where it ends
	_touch_floor(state, p + way * long * on, 1.3 * on + 0.5, delta * 3.0)
	if tip.y < 1.8:
		_touch_floor(state, tip, 2.2, delta)
	if _again(k, 0.15, delta):
		fx.spray(tip - way * 0.1, state, 7.5, 0.7, 0.55, 0.95, -way + Vector3(0, 0.6, 0), 0.9, 9.0)
		if _zaps(state):
			_reach_out(tip - way * 0.2, 2.4, 0.040)
		elif state == SpellBody.State.ICE and tip.y < 1.6 and randf() < 0.35:
			fx.spikes(tip - way * 0.4, 0.5, 0.35, 2.4)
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
	var foot := Vector3(p.x, 0.0, p.z)
	_put("wave", Transform3D(flat.scaled_local(Vector3(half, high, 1.0)), foot), Color(k.age, clampf(0.6 + b.bulk() * 0.1, 0.6, 1.1), state, b.id % 19))
	_put("ground", Transform3D(flat.scaled_local(Vector3(half * 1.05, 1, 0.9)), foot + Vector3(0, 0.024, 0) - way * 0.5), Color(state, 0.6, 0, b.id % 13))
	_put_sparks(Sparks.CREST, state, foot, Vector3(half, high, 0), way * b.vel.length(), 0.5 + 0.5 * k.power, 2.4, 1.2, 1.0, b.id % 7)
	for i in 2:
		_touch_floor(state, foot + flat * Vector3(randf_range(-0.8, 0.8) * half, 0, 0), 1.2, delta * 2.0)
	if _again(k, 0.12, delta):
		if _zaps(state):
			_reach_out(Vector3(p.x, high * 0.8, p.z) + flat * Vector3(randf_range(-0.7, 0.7) * half, 0, 0), 2.0, 0.035)
		elif state == SpellBody.State.ICE:
			fx.spikes(foot + flat * Vector3(randf_range(-0.7, 0.7) * half, 0, 0.4), 0.55, 0.40, 1.8)


func _paint_veil(b: SpellBody, p: Vector3, k: Look, delta: float) -> void:
	var state := int(b.state)
	var front := Vector3(b.facing.x, 0, b.facing.z).normalized() if absf(b.facing.x) + absf(b.facing.z) > 0.01 else Vector3.FORWARD
	var flat := Basis.looking_at(front, Vector3.UP)
	var born := clampf(k.age * 4.0, 0.05, 1.0)
	born += 0.2 * sin(born * PI)
	var wide := b.breadth()
	var deep := b.depth()
	var foot := Vector3(p.x, 0.0, p.z)
	_touch_floor(state, foot + flat * Vector3(randf_range(-0.8, 0.8) * wide, 0, 0), 1.5, delta * 2.0)
	if _zaps(state) and _again(k, 0.25, delta):
		_reach_out(foot + flat * Vector3(randf_range(-0.8, 0.8) * wide, b.tall() * randf_range(0.4, 1.0), 0), 2.0, 0.032)
	_put("ground", Transform3D(flat.scaled_local(Vector3(wide + 0.5, 1, deep + 0.5)), foot + Vector3(0, 0.023, 0)), Color(state, 0.9, 0, b.id % 31))
	if state == SpellBody.State.ICE:
		var left := clampf(b.bulk() / 4.0, 0.45, 1.0)
		var n := clampi(roundi(wide / 0.17), 5, 19)
		for i in n:                                  # tall blades, side by side
			var x := (i + 0.5) / n * 2.0 - 1.0
			var odd := sin(i * 12.9 + b.id)
			var lean := Basis(Vector3.UP, odd * 2.0) * Basis(Vector3.BACK, 0.05 * odd) * Basis(Vector3.RIGHT, odd * 0.10)
			var tall := b.tall() * (0.68 + 0.42 * absf(sin(i * 2.4 + b.id))) * born * left * (1.0 - 0.30 * x * x)
			var thick := (0.30 + 0.12 * absf(odd)) * (0.6 + 0.4 * born)
			_put("crystal", Transform3D((flat * Basis(Vector3.BACK, x * 0.14) * lean).scaled_local(Vector3(thick, tall, thick * 0.8 + deep * 0.3)), foot + flat * Vector3(x * wide, 0.0, odd * deep * 0.35)), Color(clampf(1.0 - k.age * 1.4, 0.0, 1.0), 1.0, 0, 0))
		lights.ask(b.id, foot + Vector3(0, 1.0, 0), Fx.GLOW[state], 1.0, 4.5)
		return
	var full := clampf(0.35 + b.bulk() * 0.08, 0.35, 1.0)
	_put("veil", Transform3D(flat.scaled_local(Vector3(wide, b.tall() * 1.25, deep)), foot), Color(k.age, full, state, b.id % 23))
	if b.size < 1.3:
		_put("veil", Transform3D(flat.scaled_local(Vector3(wide * 0.55, b.tall() * 1.45, deep * 0.55)), foot), Color(k.age, full * 0.9, state, b.id % 23 + 5))
	_put_sparks(Sparks.AREA, state, foot, Vector3(wide, b.tall() * 0.5, deep), front, 0.3 + 0.5 * full, 3.0, 1.1, 1.0, b.id % 7)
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
			_put("star", Transform3D((flat * Basis(Vector3.BACK, side * 0.5)).scaled(Vector3.ONE * s * 0.26), hand), Color(0, 0.5 + 0.5 * eager, 0, 0))
		else:
			_put("core", Transform3D(flat.scaled(Vector3.ONE * s * (0.20 + 0.10 * eager)), hand), Color(0.6, 1.0, state, b.id % 9 + side))
			_put_corona(state, hand, s * (0.20 + 0.14 * eager), 0.4 + 0.6 * eager, Vector3.ZERO, b.id % 9 + side)
	if state == SpellBody.State.ICE:              # and a crown of splinters
		for i in 5:
			var a := k.age * 0.8 + TAU * i / 5.0
			_put("crystal", Transform3D(Basis(Vector3.UP, a).scaled(Vector3(0.20, 0.55, 0.20) * s), at + Vector3(cos(a) * 0.8, 1.0, sin(a) * 0.8) * s), Color(0, 1.0, 0, 0))
	if not held:
		_touch_floor(state, p, 1.3 + s, delta, 3.0)
		if _zaps(state) and _again(k, 0.6, delta):
			_reach_out(at, 1.8, 0.025)
	_put_sparks(Sparks.BALL, state, at, Vector3(s * 0.6, 0, 0), speed.limit_length(6.0), 0.25 + 0.4 * k.power, 1.3, 0.9, 1.0, b.id % 7)
	if _zaps(state):
		_put_strands(state, at, s * 0.9, k.power, b.id % 19, 0.6)


## Ice growing round the feet of something frozen.
func freeze(at: Vector3, amount: float, seed_from: int) -> void:
	for i in 9:
		var a := i * 0.7 + seed_from
		var tooth := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.30)
		var tall := (0.45 + 0.55 * absf(sin(i * 2.7 + seed_from))) * amount
		_put("crystal", Transform3D(tooth.scaled_local(Vector3(0.20, tall, 0.20)), at + Vector3(sin(a) * 0.36, -0.02, cos(a) * 0.36)), Color(0, 1.0, 0, 0))


## A ring on the floor where something will land.
func mark(at: Vector3, r: float) -> void:
	_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r)), Vector3(at.x, 0.03, at.z)), Color(RING, 0.9, 0, 0))


func _paint_body(b: SpellBody, p: Vector3, k: Look, held: bool, speed: Vector3, delta: float) -> void:
	var fast := speed.length()
	var flies := not held and not b.bound() and fast > 1.5
	var moves := speed.limit_length(20.0) if not held else Vector3.ZERO
	var layers := b.layers()
	layers = layers.filter(func(l: Dictionary) -> bool: return not l.things.is_empty())
	if layers.is_empty():
		if b.is_shell:
			_paint_shells(b, p, k, held, delta)
		return
	if _crowd > 24:
		layers.resize(1)
	var parts := layers.size()
	var power := k.power
	for i in parts:
		var wall: SpellBody = layers[i].wall
		var big: SpellBody = layers[i].things[0]
		for x: SpellBody in layers[i].things:
			if x.bulk() > big.bulk():
				big = x
		var volts := wall.pool.volts() if wall != null and wall.pool != null else big.volts()
		var state := int(big.state)
		if i == 0:                                 # the heart sits in the middle
			var s := k.size * (1.0 if parts == 1 else 0.62)
			k.state = state
			_paint_heart(state, p, s, k, power, moves, clampf(fast * 0.05, 0.0, 0.7) if flies else 0.0)
			if _crowd <= 24:
				_put_strands(state, p, s, power, b.id % 19, 1.0 if not flies else 0.6)
			var j := 0
			for x: SpellBody in layers[0].things:       # and other kinds in the same shell go round it
				if x.state == big.state or j > 1:
					continue
				j += 1
				var a := k.turn * 3.0 + PI * j
				_paint_heart(int(x.state), p + k.facing * Vector3(cos(a), sin(a), 0.0) * k.size * 0.6, s * 0.5, k, power * 0.6, moves)
		else:                                      # a coat is a ring of pieces
			var pieces := 3 if _crowd <= 10 else 2
			for j in pieces:
				var a := k.turn * (2.2 - i * 0.7) + TAU * j / pieces + i
				var spot := p + k.facing * Vector3(cos(a), sin(a), sin(a * 2.0 + i) * 0.35) * k.size * (0.78 + 0.14 * i)
				_paint_heart(state, spot, k.size * 0.32, k, 0.5, moves)
		if _crowd <= 30 and i < 2:
			var sparks := (0.18 + 0.62 * power) * (1.0 if flies or held else 0.5) / parts
			if state == SpellBody.State.RAW or state == SpellBody.State.STEAM:
				sparks *= 0.35                     # mana is calm
			_put_sparks(Sparks.BALL, state, p, Vector3(k.size, 0, 0), moves, sparks, (0.7 + 0.8 * power) * (1.0 if held else 1.8), 0.60 if held else 1.25, 1.0 + b.spin, b.id % 7 + i)
		if volts > 0.35 and not _zaps(state):      # charge waiting for a way out
			_put_strands(SpellBody.State.BOLT, p, k.size * 0.9, clampf(volts * 0.3, 0.1, 0.5), b.id % 23, 0.45)
	if b.is_cloud() and not held:                  # a wide dark roof, with the sparks below it
		var r := k.size * 2.6 * clampf(k.age * 2.5, 0.1, 1.0)
		for i in 5:
			var a := TAU * i / 5.0 + k.age * 0.25
			_put_corona(SpellBody.State.STORM, p + Vector3(cos(a) * r * 1.3, 0.95 + 0.08 * sin(a * 3.0), sin(a) * r * 1.3), r * 0.62, power, Vector3.UP * 4.0, i * 3.0)
	if b.is_shell:
		_paint_shells(b, p, k, held, delta)
	if not held and p.y < 3.0 and _crowd <= 30 and not b.bound():
		var under := int(b.main_state())
		_touch_floor(under, p, 0.4 + k.size * 1.4, delta, 3.5)
		if _zaps(under) and _again(k, 0.16 if fast > 3.0 else 0.7, delta):
			_reach_out(p, 1.6, 0.018 + 0.035 * k.size)
	if flies:
		k.wide = k.size * (1.0 if not b.is_shell else 1.1)
		k.speed = fast
		_put_tail(k, 1.0)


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
		_put("funnel", Transform3D(Basis.from_scale(Vector3(reach * small, 0.62, reach * small)), p - Vector3(0, 0.28, 0)), Color(b.spin, -solid, state, b.id % 23))
		_put_corona(state, p - Vector3(0, 0.10, 0), k.size * 0.45, k.power, Vector3.ZERO, b.id % 11, 1.0)
		_put_sparks(Sparks.BALL, state, p, Vector3(k.size, 0, 0), Vector3.ZERO, 0.3 + 0.4 * k.power, 1.3, 0.65, b.spin, b.id % 7)
		return
	var grown := clampf(k.age * 1.5, 0.12, 1.0)
	var foot := Vector3(p.x, 0.0, p.z)
	_put("funnel", Transform3D(Basis.from_scale(Vector3(reach * grown, high * grown, reach * grown)), foot), Color(b.spin, solid, state, b.id % 23))
	_put("ground", Transform3D(Basis.from_scale(Vector3(reach, 1, reach) * 0.9 * grown), foot + Vector3(0, 0.025, 0)), Color(state, 0.55, 0, b.id % 13))
	_put_sparks(Sparks.WHIRL, state, foot, Vector3(reach * grown, high * grown, 0), Vector3.ZERO, 0.45 + 0.5 * k.power, 2.6, 1.25, b.spin, b.id % 7)
	_touch_floor(state, p, reach * 1.0 + 0.3, delta, 3.5)
	if _zaps(state) and _again(k, 0.16, delta):     # lightning lives in it
		var top := Vector3(p.x, high * 0.9, p.z) + fx.any_way() * reach * 0.6
		if randf() < 0.6:
			fx.fork(top, Vector3(p.x + randf_range(-1, 1) * reach, 0.03, p.z + randf_range(-1, 1) * reach), 0.045, 0.8, 0.22)
		else:
			_reach_out(Vector3(p.x, high * randf_range(0.3, 0.9), p.z), reach + 2.0, 0.035)
	elif state == SpellBody.State.ICE and _again(k, 0.45, delta):
		fx.spikes(p + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * reach * 0.6, 0.45, 0.35, 1.8)


func _paint_patch(b: SpellBody, p: Vector3, k: Look, delta: float) -> void:
	var r := b.reach() * clampf(k.age * 3.0 + 0.2, 0.0, 1.0)
	var state := int(b.state)
	_touch_floor(state, p, r * 1.7 + 0.3, delta, 4.0)
	if _zaps(state) and _again(k, 0.4, delta):
		_reach_out(p + Vector3(randf_range(-0.6, 0.6) * r, 0.05, randf_range(-0.6, 0.6) * r), r + 1.4, 0.028)
	_put("ground", Transform3D(Basis.from_scale(Vector3(r, 1, r) * 1.15), Vector3(p.x, 0.022 + b.id % 7 * 0.0015, p.z)), Color(state, clampf(b.bulk(), 0.25, 1.0), 0, b.id % 31))
	var foot := Vector3(p.x, 0.0, p.z)
	if state == SpellBody.State.ICE:
		for i in 7:                                # a ring of ice teeth
			var a := i * TAU / 7.0 + b.id
			var tooth := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.45)
			_put("crystal", Transform3D(tooth.scaled_local(Vector3(0.16, 0.30 + 0.12 * sin(i * 5.0), 0.16) * r), foot + Vector3(sin(a), -0.01, cos(a)) * r * 0.72), Color(0, 0.9, 0, 0))
	elif state == SpellBody.State.FIRE or state == SpellBody.State.PLASMA:
		for i in 5:                                # low flames all over it
			var a := i * 2.4 + b.id
			var far := r * 0.62 * sqrt((i + 0.4) / 5.0)
			_put_corona(state, foot + Vector3(cos(a) * far, 0.10, sin(a) * far), 0.17 + 0.05 * sin(i * 3.0), 0.5, Vector3.ZERO, i * 5.0 + b.id % 9, 1.0)
	if state != SpellBody.State.RAW:
		_put_sparks(Sparks.AREA, state, foot, Vector3(r * 0.8, 0.1, r * 0.8), Vector3.FORWARD, 0.16 * r, 1.7, 1.0, 1.0, b.id % 7)


## What a loose thing carries, going round inside it until it is let go.
func _paint_held(b: SpellBody, p: Vector3, k: Look, held: bool, delta: float) -> void:
	var ring := 0.34 if held else (b.reach() * 0.55 if b.is_field() else k.size * 1.1)
	var middle := p + Vector3(0, 0.0 if held or not b.is_field() else 1.2, 0)
	for i in mini(b.kids.size(), 4):
		var kid := b.kids[i]
		var a := k.age * (2.6 + absf(b.spin)) + TAU * i / mini(b.kids.size(), 4)
		var s := radius_of(kid.total_mana()) * (0.6 if held else 0.95)
		var at := middle + Vector3(cos(a), sin(a * 1.7) * 0.25, sin(a)) * ring
		_paint_heart(int(kid.main_state()), at, s * 0.85, k, 0.4, Vector3.ZERO)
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
	var root := sqrt(total)
	if state == SpellBody.State.RAW:
		lights.ask(b.id, p + Vector3(0, 0.25, 0), Fx.GLOW[0], 0.4 + 0.30 * root, 3.0 + 0.9 * root)
		return
	var high := Vector3(0, 0.9, 0) if b.is_whirl() and not held else (Vector3(0, 0.5, 0) if b.planted else (Vector3(0, 0.35, 0) if held else Vector3.ZERO))
	var strength := 0.62 if state in [SpellBody.State.ICE, SpellBody.State.STEAM] else (0.35 if state == SpellBody.State.WATER else 1.0)
	if held:                                       # the more there is, the further it lights the hall
		lights.ask(b.id, p + high, Fx.GLOW[state], (0.7 + 0.50 * root) * flicker * strength, 3.5 + 2.2 * root)
	else:
		lights.ask(b.id, p + high, Fx.GLOW[state], (1.7 + 1.0 * root) * flicker * strength * (0.5 if b.bound() else 1.0), 4.5 + 1.9 * root)


# --- meshes ----------------------------------------------------------------

## Shows every shape once, out of sight, so no shader has to load in a fight.
func warm_up(at: Vector3) -> void:
	for key: String in _multi:
		if key in RAW_DATA:
			_put(key, Transform3D(at if key == "trail" else Vector3(0.02, 0, 0), at if key == "trail" else Vector3.UP, at if key == "trail" else Vector3(0.1, 0.1, 0), at), Color(0.01, 1, 1, 0))
		else:
			_put(key, Transform3D(Basis.from_scale(Vector3.ONE * 0.02), at), Color(1, 1, 1, 0))


## A star of ice: two long needles up and down, six round the middle, and short ones in
## between. Flat faces; COLOR says where in its triangle a place is, for the edges.
func _star() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var needles: Array[Array] = [[Vector3.UP, 1.75, 0.30], [Vector3.DOWN, 1.60, 0.30]]
	for i in 6:
		var a := i * TAU / 6.0
		needles.append([Vector3(cos(a), 0.10 if i % 2 else -0.12, sin(a)).normalized(), 1.25 if i % 2 else 1.05, 0.25])
	for i in 6:
		var a := (i + 0.5) * TAU / 6.0
		needles.append([Vector3(cos(a), 1.0 if i % 2 else -1.0, sin(a)).normalized(), 0.82, 0.20])
	for needle in needles:
		var d: Vector3 = needle[0]
		var side := d.cross(Vector3(0.3, 0.2, 0.9)).normalized()
		var up := side.cross(d)
		var ring: Array[Vector3] = []
		for k in 4:
			ring.append(d * 0.34 + (side * cos(k * TAU / 4.0) + up * sin(k * TAU / 4.0)) * needle[2])
		for k in 4:
			var a := ring[k]
			var b := ring[(k + 1) % 4]
			for tri: Array in [[a, b, d * needle[1]], [b, a, d * -0.05]]:
				var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				if normal.dot((tri[0] + tri[1] + tri[2]) / 3.0 - d * needle[1] * 0.3) < 0.0:
					normal = -normal
					tri = [tri[1], tri[0], tri[2]]
				v.append_array(PackedVector3Array([tri[0], tri[2], tri[1]]))      # front faces are clockwise
				n.append_array(PackedVector3Array([normal, normal, normal]))
				c.append_array(PackedColorArray([Color(1, 0, 0), Color(0, 0, 1), Color(0, 1, 0)]))
				for x: Vector3 in [tri[0], tri[2], tri[1]]:
					uv.append(Vector2(clampf(x.length() / 1.5, 0.0, 1.0), 0.0))
	return Fx._mesh(v, n, uv, PackedVector2Array(), c, PackedInt32Array())


## One blade of ice, six-sided, one metre high and wide, with a slanting tip.
func _blade() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var tip := Vector3(0.10, 1.0, 0.04)
	for k in 6:
		var a := k * TAU / 6.0
		var b := (k + 1) * TAU / 6.0
		var high_a := 0.74 + 0.07 * sin(k * 2.1)
		var high_b := 0.74 + 0.07 * sin(((k + 1) % 6) * 2.1)
		var p := Vector3(cos(a) * 0.5, 0.0, sin(a) * 0.5)
		var q := Vector3(cos(b) * 0.5, 0.0, sin(b) * 0.5)
		var p2 := Vector3(p.x * 0.72, high_a, p.z * 0.72)
		var q2 := Vector3(q.x * 0.72, high_b, q.z * 0.72)
		for tri: Array in [[p, q, q2, 0.0, 1.0, 1.0], [p, q2, p2, 0.0, 1.0, 0.0], [p2, q2, tip, 0.0, 1.0, 0.5]]:
			var normal: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			var order := [0, 1, 2]
			if normal.dot((tri[0] + tri[1]) * 0.5 * Vector3(1, 0, 1) + Vector3(0, 0.01, 0)) < 0.0:
				normal = -normal
				order = [0, 2, 1]
			order.reverse()
			for o: int in order:
				v.append(tri[o])
				n.append(normal)
				uv.append(Vector2(tri[o].y, tri[o + 3]))
	return Fx._mesh(v, n, uv, PackedVector2Array(), PackedColorArray(), PackedInt32Array())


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
	return Fx._mesh(v, n, uv, PackedVector2Array(), PackedColorArray(), idx)


## The ribbons of a tornado: seven outside and four inside. The shader winds them.
func _funnel() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var which := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in 7:
		Fx._strip(v, uv, which, idx, 44, Vector2(i / 7.0, 0))
	for i in 4:
		Fx._strip(v, uv, which, idx, 36, Vector2(i / 4.0, 1))
	return Fx._mesh(v, v, uv, which, PackedColorArray(), idx)
