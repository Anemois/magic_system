class_name AirGlow
extends Node
## Shows where there is mana, in the hall itself: blue light wells out of the floor,
## up the columns and onto whoever stands there, and the stone is grey and dead where
## it has been used up. When somebody gathers, the light runs to their feet. There
## is nothing to read. The shaders do it all from one small picture of the air
## (air_glow.gdshaderinc).

const EVERY := 0.05                         # seconds between looks at the air
const EASE := 7.0                           # how fast the light follows, per second
const PULL := 0.55                          # seconds a Gather's light takes to arrive

var _image: Image
var _picture: ImageTexture
var _seen := PackedFloat32Array()           # mana per square metre, as it is shown
var _wait := 0.0
var _pulls: Array[Vector4] = [Vector4(0, 0, 1, 0), Vector4(0, 0, 1, 0)]     # x, z, how far it has come, how strong


## A new hall, or none: in the practice hall mana never runs out.
func fill(air: Air) -> void:
	RenderingServer.global_shader_parameter_set("air_shown", 1.0 if air != null else 0.0)
	if air == null:
		return
	_seen.resize(air.cells.size())
	for i in _seen.size():
		_seen[i] = air.cells[i] / (Air.CELL * Air.CELL)
	_image = Image.create_empty(air.wide, air.long, false, Image.FORMAT_RF)
	_picture = ImageTexture.create_from_image(_image)
	RenderingServer.global_shader_parameter_set("air_map", _picture)
	RenderingServer.global_shader_parameter_set("air_room", Vector4(air.from.x, air.from.y, 1.0 / (air.wide * Air.CELL), 1.0 / (air.long * Air.CELL)))
	_wait = 0.0
	update(air, 0.0)


## Somebody gathered here, and got this share of what a Gather can hold.
func pull(who: int, at: Vector3, share: float) -> void:
	if who < _pulls.size():
		_pulls[who] = Vector4(at.x, at.z, 0.0, share)


func update(air: Air, delta: float) -> void:
	if air == null:
		return
	for i in _pulls.size():
		_pulls[i].z = minf(_pulls[i].z + delta / PULL, 1.0)
		RenderingServer.global_shader_parameter_set("air_pull_%d" % i, _pulls[i])
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	var near := 1.0 - exp(-EASE * EVERY)
	for i in _seen.size():
		_seen[i] = lerpf(_seen[i], air.cells[i] / (Air.CELL * Air.CELL), near)
	_image.set_data(air.wide, air.long, false, Image.FORMAT_RF, _seen.to_byte_array())
	_picture.update(_image)
