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
var heat := 0
var chill := 0
var cast_id := 0
var broken_by := 0                          # the last thing that burst a spell in their hands: a word,
const BY_HIT := -1                         # or one of these
const BY_DASH := -2
var drop := false                          # burst or burned: must let go
var shield: Shield                         # up while the hands are empty
var body: Target                           # what others can hit, in a duel
var tempo := 1.0                           # how fast time runs for them
var spirits := 0                           # how many share your will: the more, the slower each acts
var touch := 0.0                           # how hot the things in their hands are

const HAND_OFFSET := Vector3(0.55, 1.25, -0.5)


## Mana in the hands.
func carries() -> float:
	var sum := 0.0
	for b in hand:
		sum += b.total_mana()
	return sum


func hand_pos() -> Vector3:
	return pos + HAND_OFFSET.rotated(Vector3.UP, yaw)


## Frozen legs do not walk.
func stuck() -> bool:
	return body != null and (body.frozen > 0.0 or body.pos.y > 0.15 or body.beaten())


## A dash still takes you out of a whirlwind that has lifted you: otherwise it would
## hold you for as long as it lasts.
func can_dash() -> bool:
	return body == null or not (body.frozen > 0.0 or body.beaten())


func limit() -> int:
	return SpellSim.HEAT_LIMIT


func heat_ratio() -> float:
	return float(heat) / limit()
