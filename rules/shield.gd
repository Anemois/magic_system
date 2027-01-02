class_name Shield
extends RefCounted
## The one way to stop a spell that is already on its way. With empty hands, Shell
## raises a shield where you look. It has its own health:
##
##   Every Pull makes it half as big, twice as strong, and gone twice as fast.
##
## So a wide one covers you and breaks, and a small one stops nearly anything if it
## is in the right place at the right moment. It covers one side only: what comes
## from elsewhere, bursts beside you or is all round you goes past it. Your hands
## have to be empty, and the next Gather takes it down.

const HOLDS := 6.0                         # harm that a fresh one takes
const WIDE := 1.0                          # radius, before it is drawn together
const AWAY := 1.15                         # how far before you it stands
const HIGH := 1.3
const FADES := 0.22                        # share of its health lost per second
const MOST := 3                            # Pulls that still do something

var focus := 0
var health := HOLDS
var age := 0.0


func most() -> float:
	return HOLDS * pow(2.0, focus)


## Half the area for each Pull.
func radius() -> float:
	return WIDE * pow(0.5, focus * 0.5)


## What it will still hold after this many seconds: a small one is gone in no time.
func health_in(seconds: float) -> float:
	return maxf(0.0, health - HOLDS * FADES * pow(4.0, focus) * seconds)


func share() -> float:
	return clampf(health / most(), 0.0, 1.0)


static func middle(c: Caster) -> Vector3:
	return c.pos + Vector3(0, HIGH, 0) + c.aim * AWAY


# --- words -----------------------------------------------------------------

## A word said with nothing in the hands. Only these three mean something to it.
static func hear(sim: SpellSim, word: int, c: Caster) -> void:
	if not c.hand.is_empty():
		return
	match word:
		Words.Id.SHELL:
			if c.shield == null:
				c.shield = Shield.new()
				sim.events.append({type = "shield", what = "raised", caster = c.index})
			else:                                     # said again, it is mended
				c.shield.health = c.shield.most()
				c.shield.age = 0.0
				sim.events.append({type = "shield", what = "mended", caster = c.index})
		Words.Id.PULL:
			if c.shield != null and c.shield.focus < MOST:
				c.shield.focus += 1
				c.shield.health *= 2.0
				sim.events.append({type = "shield", what = "drawn", caster = c.index, focus = c.shield.focus})


static func lower(sim: SpellSim, c: Caster) -> void:
	if c.shield != null:
		c.shield = null
		sim.events.append({type = "shield", what = "lowered", caster = c.index})


static func step(sim: SpellSim, c: Caster, dt: float) -> void:
	var s := c.shield
	if s == null:
		return
	s.age += dt
	s.health = s.health_in(dt)
	if s.health <= 0.0 or c.body != null and (c.body.beaten() or c.body.frozen > 0.0):
		lower(sim, c)


# --- blows -----------------------------------------------------------------

## True if a straight line from there to here goes through it.
static func between(c: Caster, from: Vector3, to: Vector3) -> bool:
	if c.shield == null:
		return false
	var m := middle(c)
	var before := (from - m).dot(c.aim)
	var after := (to - m).dot(c.aim)
	if before < -0.05 or after > 0.0:
		return false
	var cross := from.lerp(to, clampf(before / maxf(before - after, 0.001), 0.0, 1.0))
	return cross.distance_to(m) < c.shield.radius()


## Takes a blow. Returns what comes through.
static func take(sim: SpellSim, c: Caster, power: float, at: Vector3, cast: int, state: int) -> float:
	var s := c.shield
	var held := minf(power, s.health)
	s.health -= held
	sim.events.append({type = "warded", pos = at, power = held, caster = c.index, cast_id = cast, state = state, left = s.share()})
	if s.health <= 0.02:
		c.shield = null
		sim.events.append({type = "broken", pos = middle(c), what = "shield", cast_id = cast, caster = c.index})
	return power - held


## What is left of a blow at somebody, once their shield has had its part.
static func shelter(sim: SpellSim, t: Target, from: Vector3, power: float, cast: int, state: int) -> float:
	if t.owner < 0 or power <= 0.0 or not between(sim.casters[t.owner], from, t.center()):
		return power
	var c := sim.casters[t.owner]
	return take(sim, c, power, middle(c) + (from - middle(c)).limit_length(0.1), cast, state)


## A spell in the air that reaches a shield. If the shield holds, nothing is left of
## the spell. If not, the shield is gone and the rest of the spell goes on.
static func catch_spell(sim: SpellSim, b: SpellBody) -> bool:
	for c in sim.casters:
		if c.shield == null or c.index == b.caster:
			continue
		var m := middle(c)
		var to := b.pos - m
		var ahead := to.dot(c.aim)
		var inwards := -b.vel.dot(c.aim)
		if ahead > 0.25 or ahead < -0.3 or inwards <= 0.0:
			continue
		if (to + b.vel * (ahead / inwards)).length() > c.shield.radius() + Counter.girth(b) * 0.25:
			continue                                 # it goes past the edge
		var force := force_of(b)
		var through := take(sim, c, force, b.pos, b.cast_id, b.main_state())
		if through <= 0.01:
			b.dead = true
			sim._give_back(c.pos, b.total_mana())
			b.kids = []
			return true
		var gone := b.slice(1.0 - through / force, true)
		sim._give_back(c.pos, gone.total_mana())
	return false


## The harm it would do to somebody it hits.
static func force_of(b: SpellBody) -> float:
	var sum := 0.0
	if not b.is_shell:
		var p := Laws.powers(b)
		sum = p[SpellBody.State.FIRE] + 0.6 * (p[SpellBody.State.BOLT] + p[SpellBody.State.ICE]) \
			+ 0.25 * (p[SpellBody.State.STEAM] + p[SpellBody.State.WATER]) + 0.15 * p[SpellBody.State.RAW]
		sum *= 1.3 if b.splinter else 1.0
	for k in b.kids:
		sum += force_of(k)
	return maxf(sum, 0.05)
