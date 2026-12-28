class_name Effect
extends Node3D
## A one-shot effect. All its particle systems start together, then it waits
## in the pool to be used again.

@export var seconds := 1.0

var _left := 0.0
var _particles: Array[GPUParticles3D] = []


func _ready() -> void:
	for c in get_children():
		if c is GPUParticles3D:
			_particles.append(c)
	visible = false


func is_free() -> bool:
	return _left <= 0.0


## amount 0 to 1 is how many of the particles are used.
func play(at: Vector3, size := 1.0, amount := 1.0) -> void:
	position = at
	scale = Vector3.ONE * size
	visible = true
	_left = seconds
	for p in _particles:
		p.amount_ratio = clampf(amount * EffectPool.density, 0.05, 1.0)
		p.restart()
	_started(size)


func _started(_size: float) -> void:
	pass


func _process(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			visible = false
