class_name Trainer
extends RefCounted
## A mage in the practice hall who throws one simple spell after another at you,
## slowly, so that you can learn to use a shield. Nobody can be beaten here.

const PLACE := Vector3(0, 0, 5.6)
const SPELLS: Array[String] = ["GKSP", "GFSP", "GZSP", "GKSP", "GGKP", "GGKSP", "GGKOP", "GKKSP"]
const GAP := 0.34
const REST := 1.9

var sim: SpellSim
var me: Caster
var foe: Caster

var _next := 2.0
var _spell := 0
var _said := 0
var _ids: Callable


func _init(room: SpellSim, own: Caster, other: Caster, ids: Callable) -> void:
	sim = room
	me = own
	foe = other
	_ids = ids
	_next = sim.time() + 2.0
	me.pos = PLACE


func update() -> void:
	me.pos = me.pos.lerp(Vector3(PLACE.x, me.pos.y, PLACE.z), 0.02)
	var from := me.hand_pos()
	var to := foe.pos + Vector3(0, 1.15, 0)
	me.aim = (to - from).normalized()
	me.aim_distance = from.distance_to(to)
	me.yaw = atan2(-(foe.pos.x - me.pos.x), -(foe.pos.z - me.pos.z))
	if sim.time() < _next or me.stuck():
		return
	var spell := SPELLS[_spell % SPELLS.size()]
	if _said < spell.length() and not (me.hand.is_empty() and _said > 0):
		if _said == 0:
			me.cast_id = _ids.call()
		sim.say(Words.from_letter(spell[_said]), me.index)
		me.heat = 0
		_said += 1
		_next = sim.time() + GAP
		return
	sim.release(me.index)
	me.drop = false
	_spell += 1
	_said = 0
	_next = sim.time() + REST
