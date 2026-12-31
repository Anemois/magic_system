class_name AirMotes
extends MultiMeshInstance3D
## The mana in the air as drifting sparks: many where there is a lot, none where
## it has been used up. One draw call; the shader reads the amounts from a small
## picture that the floor uses too.

const COUNT := 520
const LOW := 0.25
const HIGH := 3.4
const EVERY := 0.1                          # seconds between looks at the air

var _image: Image
var _picture: ImageTexture
var _wait := 0.0


func _ready() -> void:
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(0.15, 0.15)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/mote.gdshader")
	quad.material = m
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = COUNT


## Scatters the sparks for this room, more of them where it is rich.
func fill(air: Air) -> void:
	visible = air != null
	RenderingServer.global_shader_parameter_set("air_shown", 1.0 if visible else 0.0)
	if air == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var most := 0.0
	for c in air.rest:
		most = maxf(most, c)
	for i in COUNT:
		var p := Vector2.ZERO
		for n in 30:
			p = air.from + Vector2(rng.randf() * air.wide, rng.randf() * air.long) * Air.CELL
			var here := air.rest[mini(int((p.y - air.from.y) / Air.CELL), air.long - 1) * air.wide + mini(int((p.x - air.from.x) / Air.CELL), air.wide - 1)]
			if rng.randf() < here / most:
				break
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, lerpf(LOW, HIGH, pow(rng.randf(), 1.5)), p.y)))
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	custom_aabb = AABB(Vector3(air.from.x, 0, air.from.y), Vector3(air.wide, 4.0, air.long) * Vector3(Air.CELL, 1, Air.CELL))
	_image = Image.create_empty(air.wide, air.long, false, Image.FORMAT_RF)
	_picture = ImageTexture.create_from_image(_image)
	RenderingServer.global_shader_parameter_set("air_map", _picture)
	RenderingServer.global_shader_parameter_set("air_room", Vector4(air.from.x, air.from.y, 1.0 / (air.wide * Air.CELL), 1.0 / (air.long * Air.CELL)))
	_wait = 0.0
	update(air, 0.0)


func update(air: Air, delta: float) -> void:
	_wait -= delta
	if air == null or _wait > 0.0:
		return
	_wait = EVERY
	var per := PackedFloat32Array()             # mana per square metre
	per.resize(air.cells.size())
	for i in per.size():
		per[i] = air.cells[i] / (Air.CELL * Air.CELL)
	_image.set_data(air.wide, air.long, false, Image.FORMAT_RF, per.to_byte_array())
	_picture.update(_image)
