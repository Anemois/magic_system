class_name Caster
extends RefCounted
## One mage as the rules see them: where they stand, where they aim, and what
## they hold. A duel is simply two of these.

var index := 0
var pos := Vector3.ZERO
var yaw := 0.0
var aim := Vector3.FORWARD                 # unit vector
var aim_distance := 11.0                   # where things circling the mage are sent
var moving := false

var hand: Array[SpellBody] = []
var waiting: Array[SpellBody] = []         # echoes that have not left yet
var heat := 0
var chill := 0
var braces := 0
var bonus := 0                             # extra heat limit from Brace
var cast_id := 0
var broken_by := -1
var drop := false                          # burst or burned: must let go

const HAND_OFFSET := Vector3(0.55, 1.25, -0.5)


func hand_pos() -> Vector3:
	return pos + HAND_OFFSET.rotated(Vector3.UP, yaw)


func limit() -> int:
	return SpellSim.HEAT_LIMIT + bonus


func heat_ratio() -> float:
	return float(heat) / limit()
