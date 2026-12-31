class_name LightDirector
extends Node3D
## Decides who gets a real light. Spells ask; the brightest few are granted.
## Close neighbours, such as a fresh swarm, share one light.

const MERGE_DISTANCE := 1.3
const FADE := 9.0                           # how fast lights change, per second

@export var plain_lights := 5

var shadow_lights := 2:
	set(value):
		shadow_lights = value
		for i in _lights.size():
			_lights[i].shadow_enabled = i < shadow_lights

var _lights: Array[OmniLight3D] = []
var _owner: Array[Variant] = []             # which source each light follows
var _bounce: OmniLight3D
var _asked: Array[Dictionary] = []
var _bursts: Array[Dictionary] = []


func _ready() -> void:
	for i in 2 + plain_lights:
		var l := OmniLight3D.new()
		l.light_energy = 0.0
		l.omni_attenuation = 1.1
		l.shadow_enabled = i < shadow_lights
		l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		l.shadow_bias = 0.06
		l.shadow_normal_bias = 1.2
		l.visible = false
		add_child(l)
		_lights.append(l)
		_owner.append(null)
	# One wide, dim light fakes the glow that would bounce around the room.
	_bounce = OmniLight3D.new()
	_bounce.omni_range = 17.0
	_bounce.omni_attenuation = 0.7
	_bounce.light_energy = 0.0
	add_child(_bounce)


## Call every frame for anything that glows.
func ask(source: Variant, at: Vector3, color: Color, energy: float, reach: float) -> void:
	_asked.append({key = source, at = at, color = color, energy = energy, reach = reach})


const BRIGHTEST := 10.0                     # or the floor turns white

var gentle := false                         # softer flashes, if the option is off


## A short flash that fades by itself.
func burst(at: Vector3, color: Color, energy: float, reach: float, seconds: float) -> void:
	_bursts.append({at = at, color = color, energy = energy * (0.5 if gentle else 1.0), reach = reach, seconds = seconds, left = seconds})


func active_count() -> int:
	var n := 0
	for l in _lights:
		if l.visible:
			n += 1
	return n


func _process(delta: float) -> void:
	for b in _bursts:
		b.left -= delta
		var t := clampf(b.left / b.seconds, 0.0, 1.0)
		ask(b, b.at, b.color, b.energy * t * t, b.reach)
	_bursts = _bursts.filter(func(b: Dictionary) -> bool: return b.left > 0.0)

	var groups := _merge(_asked)
	_asked = []
	groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.energy * a.reach > b.energy * b.reach)
	groups.resize(mini(groups.size(), _lights.size()))

	var blend := 1.0 - exp(-FADE * 3.0 * delta)
	var waiting: Array[Dictionary] = []
	var used: Array[bool] = []
	used.resize(_lights.size())
	for g in groups:
		var i := _owner.find(g.key)
		if i >= 0 and not used[i]:
			_follow(i, g, blend)
			used[i] = true
		else:
			waiting.append(g)
	for g in waiting:
		for i in _lights.size():
			if not used[i] and (_owner[i] == null or _lights[i].light_energy < 0.05):
				_owner[i] = g.key
				_lights[i].position = g.at
				_follow(i, g, 1.0)
				used[i] = true
				break
	for i in _lights.size():
		if not used[i]:
			_lights[i].light_energy = lerpf(_lights[i].light_energy, 0.0, blend)
			if _lights[i].light_energy < 0.02:
				_lights[i].visible = false
				_owner[i] = null

	if groups.is_empty():
		_bounce.light_energy = lerpf(_bounce.light_energy, 0.0, blend)
	else:
		var top: Dictionary = groups[0]
		_bounce.position = _bounce.position.lerp(top.at + Vector3.UP * 1.5, blend)
		_bounce.light_color = _bounce.light_color.lerp(top.color, blend)
		_bounce.light_energy = lerpf(_bounce.light_energy, minf(top.energy * 0.09, 1.2), blend)
	_bounce.visible = _bounce.light_energy > 0.02


func _follow(i: int, g: Dictionary, blend: float) -> void:
	var l := _lights[i]
	l.visible = true
	l.position = g.at
	l.light_color = l.light_color.lerp(g.color, blend)
	l.omni_range = lerpf(l.omni_range, g.reach, blend)
	l.light_energy = lerpf(l.light_energy, g.energy, blend)


func _merge(list: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for a in list:
		var joined := false
		for g in out:
			if g.at.distance_to(a.at) < MERGE_DISTANCE:
				var total: float = g.energy + a.energy
				if total > 0.0:
					g.at = g.at.lerp(a.at, a.energy / total)
					g.color = g.color.lerp(a.color, a.energy / total)
				g.energy = minf(maxf(g.energy, a.energy) + minf(g.energy, a.energy) * 0.35, BRIGHTEST)
				g.reach = maxf(g.reach, a.reach)
				joined = true
				break
		if not joined:
			out.append(a.duplicate())
	return out
