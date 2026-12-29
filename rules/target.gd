class_name Target
extends RefCounted
## Something that can be hit. It can be thrown, dragged, frozen, soaked and set
## alight, and those change what the next spell does to it.

const RADIUS := 0.333
const HEIGHT := 1.9

var index := 0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var home := Vector3.ZERO
var path := Vector3.ZERO                   # slides back and forth along this
var path_time := 0.0
var frozen := 0.0                          # seconds left
var wet := 0.0
var burning := 0.0
var burn_clock := 0.0
var lit_by := 0                            # the cast that set it alight
var slip := 0.0                            # standing on an ice floor
var restless := 0.0                        # seconds since it was last disturbed


func step(dt: float) -> void:
	frozen = maxf(0.0, frozen - dt)
	restless += dt
	if path != Vector3.ZERO and frozen <= 0.0:
		path_time += dt
	var goal := home + path * sin(path_time * 0.9)
	if pos.y > 0.0 or vel.y > 0.0:
		vel.y -= 9.8 * dt
	elif frozen > 0.0 or (slip > 0.0 and restless < 2.5):
		vel *= exp(-0.6 * dt)              # ice makes it slide
	elif restless < 0.8:
		vel *= exp(-5.0 * dt)
	else:
		var back := goal - pos
		back.y = 0.0
		var pace := 1.4 if path == Vector3.ZERO else 3.0
		vel = vel.lerp(back.limit_length(1.0) * pace, 1.0 - exp(-6.0 * dt))
	pos += vel * dt
	if pos.y < 0.0:
		pos.y = 0.0
		vel.y = 0.0


func shove(push: Vector3) -> void:
	vel = (vel + push).limit_length(16.0)
	restless = 0.0


func center() -> Vector3:
	return pos + Vector3(0, 1.25, 0)


## Distance from a point to the target's surface.
func distance(p: Vector3) -> float:
	var low := pos + Vector3(0, 0.3, 0)
	var y := clampf(p.y, low.y, low.y + HEIGHT - 0.6)
	return Vector3(pos.x, y, pos.z).distance_to(p) - RADIUS
