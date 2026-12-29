class_name Spring
extends RefCounted
## A springy point. It moves in small steps of its own, so a slow frame cannot
## make it fly off.

const STEP := 1.0 / 120.0

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var stiffness := 100.0
var damping := 10.0


func _init(stiff: float, damp: float, start := Vector3.ZERO) -> void:
	stiffness = stiff
	damping = damp
	pos = start


func follow(target: Vector3, delta: float) -> Vector3:
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, STEP)
		vel += ((target - pos) * stiffness - vel * damping) * dt
		pos += vel * dt
		left -= dt
	return pos
