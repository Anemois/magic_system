class_name Duel
extends RefCounted
## The course of a duel: a countdown, a round, a pause, and whoever wins two
## rounds wins. main.gd asks it every frame and does what it says.

enum Phase { COUNT, FIGHT, PAUSE, OVER }

const HEALTH := 25.0
const TO_WIN := 2
const COUNTDOWN := 3.0
const PAUSE := 3.4
const PLACES: Array[Vector3] = [Vector3(0, 0, 7.0), Vector3(0, 0, -7.0)]

var level := 0
var phase := Phase.COUNT
var round_number := 0
var wins: Array[int] = [0, 0]
var until := 0.0                           # when this phase ends
var last_winner := -1                      # -1 is a draw
var _counted := 0


func _init(strength: int) -> void:
	level = strength


## Heals both, puts them in their places and settles the air.
func start_round(sim: SpellSim) -> void:
	round_number += 1
	phase = Phase.COUNT
	until = sim.time() + COUNTDOWN
	_counted = 0
	sim.world.clear()
	sim.air.settle()
	for c in sim.casters:
		c.hand.clear()
		c.shield = null
		c.heat = 0
		c.chill = 0
		c.drop = false
		c.moving = false
		c.pos = PLACES[c.index]
		c.yaw = 0.0 if c.index == 0 else PI
		c.body.heal(HEALTH)
		c.body.pos = c.pos


## What just began: "3", "2", "1", "fight", "round" when one has fallen, "next"
## for another round, "over" at the end, or nothing.
func update(sim: SpellSim) -> String:
	var now := sim.time()
	match phase:
		Phase.COUNT:
			if now >= until:
				phase = Phase.FIGHT
				return "fight"
			var left := ceili(until - now)
			if left != _counted:
				_counted = left
				return str(left)
		Phase.FIGHT:
			var down: Array[int] = []
			for c in sim.casters:
				if c.body.beaten():
					down.append(c.index)
			if not down.is_empty():
				last_winner = -1 if down.size() > 1 else 1 - down[0]
				if last_winner >= 0:
					wins[last_winner] += 1
				phase = Phase.PAUSE
				until = now + PAUSE
				_stop(sim)
				return "round"
		Phase.PAUSE:
			if now >= until:
				if wins.max() >= TO_WIN:
					phase = Phase.OVER
					return "over"
				return "next"
		Phase.OVER:                              # there is no going back into the hall
			return "over"
	return ""


## The round is decided: hands are empty, and what still flies cannot change it.
func _stop(sim: SpellSim) -> void:
	for c in sim.casters:
		for b in c.hand:
			sim.air.give(c.pos, b.total_mana())
		c.hand.clear()
		c.shield = null
		c.drop = false
		if not c.body.beaten():
			c.body.most_health = 0.0


func fighting() -> bool:
	return phase == Phase.FIGHT
