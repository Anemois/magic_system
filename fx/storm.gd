class_name Storm
extends Node3D
## The hall feels strong magic. What is in the air and in your hands becomes weather:
## snow, embers, sparks or rain fill the room, the lanterns sink, the mist takes its
## colour, and lightning stands in the window. Nearly all of it is one draw call.

const FLAKES := 3600
const COLORS: Array[Color] = [Color(0.60, 0.20, 0.07), Color(0.20, 0.42, 0.62), Color(0.30, 0.16, 0.62), Color(0.10, 0.26, 0.48)]      # mist: fire, ice, charge, water
const RISES := 2.2                          # per second
const SINKS := 0.16

static var share := 1.0                     # how many of the flakes, by quality

var amount := Vector4.ZERO                  # fire, ice, charge, water: 0 to 1
var held := 0.0                             # how much one mage has in their hands, 0 to 1
var flash := 0.0
var flashes := true                         # the option for them

var hall: Node3D
var sounds: Sounds

var _felt := Vector4.ZERO
var _kick := Vector4.ZERO                   # from blasts, runs out
var _drift := Vector3.ZERO
var _next_flash := 2.0
var _second := 0.0
var _gloom := 0.0
var _flakes: MultiMeshInstance3D
var _lamps: Array[OmniLight3D] = []
var _lamp_was: Array[float] = []
var _moon: DirectionalLight3D
var _moon_was := 1.0
var _window: ShaderMaterial
var _air: Environment
var _mist := Color.BLACK
var _thick := 0.0
var _light := 0.0


func setup(room: Node3D) -> void:
	hall = room
	for n in hall.get_children():
		if n is OmniLight3D:
			_lamps.append(n)
			_lamp_was.append(n.light_energy)
	_moon = hall.get_node("Moon")
	_moon_was = _moon.light_energy
	_window = hall.get_node("Window").material_override
	_air = hall.get_node("World").environment
	_mist = _air.fog_light_color
	_thick = _air.fog_density
	_light = _air.ambient_light_energy
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/weather.gdshader")
	quad.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = FLAKES
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in FLAKES:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	_flakes = MultiMeshInstance3D.new()
	_flakes.multimesh = mm
	_flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flakes.custom_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 40, 80))
	add_child(_flakes)


static func _kind(state: int) -> Vector4:
	match state:
		SpellBody.State.FIRE: return Vector4(1, 0, 0, 0)
		SpellBody.State.PLASMA: return Vector4(0.8, 0, 0.6, 0)
		SpellBody.State.ICE: return Vector4(0, 1, 0, 0)
		SpellBody.State.BOLT: return Vector4(0, 0, 1, 0)
		SpellBody.State.STORM: return Vector4(0, 0, 0.8, 0.8)
		SpellBody.State.WATER: return Vector4(0, 0, 0, 0.8)
		SpellBody.State.STEAM: return Vector4(0, 0, 0, 0.3)
	return Vector4.ZERO


## Call every frame for each kind of magic that is about.
func feel(state: int, mana: float) -> void:
	_felt += _kind(state) * mana


## Something went off.
func shock(state: int, power: float) -> void:
	_kick += _kind(state) * (0.22 + power * 0.07)
	_kick = _kick.clamp(Vector4.ZERO, Vector4.ONE)
	if state == SpellBody.State.BOLT and power > 2.0:
		strike(minf(0.4 + power * 0.08, 1.0))


## Lightning outside: the window and the moonlight jump.
func strike(hard := 1.0) -> void:
	if flashes:
		flash = maxf(flash, hard)
		_second = 0.09


func clear() -> void:
	_kick = Vector4.ZERO
	amount = Vector4.ZERO
	flash = 0.0


func update(delta: float) -> void:
	_kick *= exp(-delta * 0.30)
	var want := (_felt * 0.075 + _kick).clamp(Vector4.ZERO, Vector4.ONE)
	_felt = Vector4.ZERO
	for i in 4:
		amount[i] = move_toward(amount[i], want[i], delta * (RISES if want[i] > amount[i] else SINKS))
	var most := maxf(maxf(amount.x, amount.y), maxf(amount.z, amount.w))
	_gloom = lerpf(_gloom, clampf(most * 0.75 + held * 0.55, 0.0, 1.0), 1.0 - exp(-delta * 3.0))
	var t := Time.get_ticks_msec() * 0.001 if not OS.has_feature("movie") else float(Engine.get_process_frames()) * delta
	_drift += Vector3(1.4 + 1.0 * sin(t * 0.31), 0.0, 0.9 * sin(t * 0.23 + 1.0)) * delta * (0.4 + 3.4 * amount.y + 1.5 * amount.w)

	if _second > 0.0:                            # it always strikes twice
		_second -= delta
		if _second <= 0.0:
			flash = maxf(flash, 0.7)
	flash = move_toward(flash, 0.0, delta * 5.5)
	if amount.z > 0.25:
		_next_flash -= delta * amount.z
		if _next_flash <= 0.0:
			_next_flash = randf_range(0.5, 1.9)
			strike(randf_range(0.35, 0.8))
			if sounds != null:
				sounds.play("boom_big", randf_range(0.32, 0.45), -9.0)

	_flakes.multimesh.visible_instance_count = int(FLAKES * share)
	_flakes.visible = most > 0.01
	RenderingServer.global_shader_parameter_set("storm", amount)
	RenderingServer.global_shader_parameter_set("storm_drift", Vector4(_drift.x, _drift.y, _drift.z, 0.0))
	RenderingServer.global_shader_parameter_set("storm_flash", flash)
	for i in _lamps.size():                      # the lanterns cower
		var shiver := 1.0 - _gloom * (0.10 + 0.22 * (0.5 + 0.5 * sin(t * (9.0 + i * 1.7) + i * 2.0)))
		_lamps[i].light_energy = _lamp_was[i] * (1.0 - 0.62 * _gloom * (1.0 - 0.6 * amount.x)) * shiver
	_moon.light_energy = _moon_was * (1.0 - 0.25 * _gloom) + flash * 3.4
	_window.set_shader_parameter("brightness", 1.0 + flash * 2.6)
	var tint := Color(0, 0, 0)
	var sum := amount.x + amount.y + amount.z + amount.w
	if sum > 0.001:
		for i in 4:
			tint += COLORS[i] * (amount[i] / sum)
	_air.fog_light_color = _mist.lerp(tint, clampf(most, 0.0, 1.0) * 0.85) + Color(0.25, 0.25, 0.45) * flash
	_air.fog_density = _thick * (1.0 + 1.5 * amount.y + 0.7 * amount.w + 0.5 * amount.x)
	_air.ambient_light_energy = _light * (1.0 - 0.35 * _gloom) + flash * 0.9
	if hall != null:
		hall.stir = lerpf(hall.stir, 1.0 + 7.0 * clampf(most + held * 0.6, 0.0, 1.0), 1.0 - exp(-delta * 1.5))
