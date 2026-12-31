class_name Target
extends RefCounted
## Something that can be hit. It has a temperature and can be wet, and the same
## laws hold for it: wet and cold means frozen, hot and dry means burning. A
## training dummy is one, and so is the body of a mage in a duel.

const RADIUS := 0.333
const HEIGHT := 1.9
const COOLS := 0.35                        # degrees per second back to normal
const THAWS := 0.45
const WET_HOLDS := 0.5                     # how much longer ice holds on someone soaked
const DRIES := 0.14                        # water per second

var index := 0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var home := Vector3.ZERO
var path := Vector3.ZERO                   # slides back and forth along this
var path_time := 0.0
var temp := 0.0
var water := 0.0                           # 1 is soaked
var burn_clock := 0.0
var lit_by := 0                            # the cast that heated it last
var slip := 0.0                            # standing on an ice floor
var restless := 0.0                        # seconds since it was last disturbed
var tempo := 1.0                           # how fast time runs for it
var owner := -1                            # which mage this is the body of
var most_health := 0.0                     # 0 cannot be beaten
var health := 0.0

## Seconds left, as things are now
var frozen: float:
	get: return -temp / THAWS * (1.0 + WET_HOLDS * water) if temp < 0.0 and water > 0.02 else 0.0
var wet: float:
	get: return water if temp >= 0.0 else 0.0
var burning: float:
	get: return (temp - Laws.IGNITE) / COOLS if temp > Laws.IGNITE and water <= 0.02 else 0.0


func step(dt: float) -> void:
	restless += dt
	var stiff := temp < 0.0 and water > 0.02
	if path != Vector3.ZERO and not stiff:
		path_time += dt * tempo
	var goal := home + path * sin(path_time * 0.9)
	if pos.y > 0.0 or vel.y > 0.0:
		vel.y -= 9.8 * dt
	elif owner >= 0:                       # legs stop a push, unless they are frozen or on ice
		vel *= exp(-(0.9 if stiff or slip > 0.0 else 6.0) * dt)
	elif stiff or (slip > 0.0 and restless < 2.5):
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


## Drying, cooling and boiling dry.
func settle(dt: float) -> void:
	tempo = move_toward(tempo, 1.0, dt * 0.2)
	dt *= tempo
	slip = maxf(0.0, slip - dt)
	if temp < 0.0:
		temp = minf(0.0, temp + THAWS / (1.0 + WET_HOLDS * water) * dt)
		return
	water = maxf(0.0, water - DRIES * dt)
	if water > 0.0 and temp > Laws.BOIL:
		boil(2.0 * dt)
	temp = maxf(0.0, temp - COOLS * dt)


## Returns how much water went up in steam.
func boil(most := 9.0) -> float:
	var d := minf(minf(water, most), maxf(0.0, temp - Laws.BOIL))
	water -= d
	temp -= d
	return d


## As good as new, for the next round.
func heal(most: float) -> void:
	most_health = most
	health = most
	temp = 0.0
	water = 0.0
	slip = 0.0
	tempo = 1.0
	burn_clock = 0.0
	vel = Vector3.ZERO


func beaten() -> bool:
	return most_health > 0.0 and health <= 0.0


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
