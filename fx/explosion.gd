extends Effect
## Star, then a frozen beat, then fire, smoke, sparks and a floor shockwave.

const HOLD := 0.045                         # the picture freezes, the rules never do

var _age := 0.0
var _held := false

@onready var star: MeshInstance3D = $Star
@onready var ring: MeshInstance3D = $Ring


func _started(size: float) -> void:
	_age = 0.0
	_held = false
	star.set_instance_shader_parameter("seed", randf() * 50.0)
	ring.global_position.y = 0.035
	ring.scale = Vector3.ONE * (1.0 + 0.3 * size)


func _process(delta: float) -> void:
	super(delta)
	if not visible:
		return
	_age += delta
	var hold := _age > 0.02 and _age < 0.02 + HOLD
	if hold != _held:
		_held = hold
		for p in _particles:
			p.speed_scale = 0.0 if hold else 1.0
	var t := clampf(_age / 0.16, 0.0, 1.0)
	star.visible = t < 1.0
	star.set_instance_shader_parameter("progress", t)
	ring.set_instance_shader_parameter("progress", clampf(_age / 0.6, 0.0, 1.0))
