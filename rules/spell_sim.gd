class_name SpellSim
extends RefCounted
## Casting, flying and hitting. What loose magic does by itself is in laws.gd. No
## nodes, no graphics, no randomness: the same words at the same times always give
## the same spell. Everything visual reads `events`.
##
## Units are metres and seconds. -Z is forward for things held in the hand.

const HZ := 120
const DT := 1.0 / HZ
const AIR_EVERY := 12
const FIELD_EVERY := 4                     # steps between checks of things on each other

# Heat uses whole numbers so every PC agrees. See Words.HEAT for what words add.
const HEAT_LIMIT := 1800
const HEAT_COOL := 20                      # lost per step while standing
const HEAT_COOL_MOVING := 15
const FROZEN_HANDS := 10                   # cold hands cool this much faster
const BURNING_HANDS := -7                  # and burning ones slower
const HEAT_SHOCK := 840                    # extra, when you add heat too soon after a chill
const HEAT_PER_PIECE := 40                 # splitting into many pieces is harder
const HEAT_DASH := 300
const JOLT := 40                           # heat for each harm you take, times how much you carry
const BREAKS := 1.2                        # a harder hit than this breaks your beam
const LIGHT := 12.0                         # more mana than this in your hands is heavy, and they
const HEAVY := 16.0                        # cool slower the more there is
const SHAKE_OFF := 6.0
const CHILL_STEPS := 24                    # a chill cools for 0.20 s
const CHILL_FORGIVE := 3                   # the last 0.03 s are forgiven
const SNUFF_BELOW := 360                   # chilling a spell this cool puts loose fire out

const HELD_CALM := 0.25                    # hands steady a spell: everything in them ages this fast
const ROAM_CALM := 1.0                      # what you send away wears out faster than what stays
const BOUND_CALM := 0.3                    # and so does whatever draws it to you
const STREAM_CALM := 0.15
const HOLD_COLD := 5.0                     # hand heat per step and degree that a cold thing takes away
const HOLD_STIR := 0.12                    # how much things held side by side even out, against a shell
const GROUND_CALM := 0.5                   # and the ground does it half as well
const GATHER_MANA := 4.0
const KINDLE_WARMTH := 1.0                 # degrees
const FREEZE_COLD := 0.6
const FREEZE_WATER := 0.5                  # per mana, drawn from the air
const CHARGE_VOLTS := 1.0
const CHILL_COLD := 0.8                    # heat that a chill takes out of the outer layer
const SHELL_STRENGTH := 3.0
const PUSH_SPEED := 12.0
const SPLIT_SPEED := 0.375 * 1.6
const SMALLEST := 0.25                     # nothing splits below this much mana
const GRAVITY := 9.8

const WHIRL_DRAIN := 0.25                  # a whirl keeps itself together
const PLANTED_DRAIN := 0.25
const WHIRL_LEAST_DRAIN := 0.35            # even ice cannot spin for ever
const FIELD_COST := 0.22                   # whirls and patches spend this much mana per harm done
const FALL_BONUS := 0.11                   # extra force per m/s of falling speed
const WHIRL_SPEED := 0.45                  # and drags along the floor
const LEAP_REACH := 4.5
const LEAP_FADES := 0.65                   # share of a strike that is lost over its whole reach
const LEAP_NEAR := 2.8                     # how close flying lightning must pass
const TRAP_REACH := 1.6
const ARMING := 0.25                       # seconds before a trap is set
const JET_EVERY := 0.10
const JET_MANA := 0.5
const JET_SPEED := 6.0
const SQUEEZE := 0.35                      # what is drawn together presses this much harder, for each Pull,
const SMALLER := 0.88                      # and its blast is this much smaller
const TURNING := 1.7                       # how fast a hunting spell turns, for each Pull
const SPREADING := 0.22                    # how much wider a wave gets with every metre
const CLOUD_SPEED := 0.5                   # a loose storm drifts and strikes
const CLOUD_REACH := 3.8
const CLOUD_BEAT := 0.6                    # seconds between its strikes
const CLOUD_BITE := 0.6                    # charge per strike
const SPLINTER_SPEED := 12.0
const PUDDLE_SHARE := 0.6                  # of the water that splashes stays on the floor
const ENOUGH := 0.5                        # how unlike two loose things must be to melt together
const BURN_BEAT := 0.5
const BURN_BITE := 0.22                    # harm per beat to someone burning
const OWN_BLAST := 0.5                     # your own explosions hurt you half as much
const CHILL_SELF := 0.2                    # Chill cools you when you burn,
const KINDLE_SELF := 0.3                   # and Kindle warms you when you are frozen
const MAX_HAND := 32
const MAX_WORLD := 72                      # keeps every PC smooth; the thinnest pieces go first

var casters: Array[Caster] = [Caster.new()]
var targets: Array[Target] = []
var pillars: Array[Vector3] = []           # x, z and radius: things break on them
var bounds := AABB(Vector3(-13, -1, -23), Vector3(26, 30, 46))
var world: Array[SpellBody] = []
var solids: Array[SpellBody] = []          # ice walls
var air: Air                               # null means there is always enough mana
var owners := {}                           # which mage each cast belongs to
var step_count := 0
var _let_go := 0
var _made: Array[SpellBody] = []           # things born during a step join the world at its end

## Filled during say(), release() and step(). The view empties it.
var events: Array[Dictionary] = []


func time() -> float:
	return step_count * DT


# --- casting ---------------------------------------------------------------

func say(word: Words.Id, who := 0) -> void:
	var c := casters[who]
	owners[c.cast_id] = who
	Forms.stop_beams(self, c)                   # your hands were holding it
	if word == Words.Id.CHILL:
		_say_chill(c)
		return
	var share := _apply(word, c)
	Shield.hear(self, word, c)
	if c.body != null and word == Words.Id.KINDLE and c.body.temp < 0.0:
		c.body.temp = minf(0.0, c.body.temp + KINDLE_SELF)
	var shocked := c.chill > CHILL_FORGIVE and not c.hand.is_empty()
	if shocked:
		c.heat += HEAT_SHOCK
	c.heat += Words.HEAT[word]
	if word == Words.Id.SPLIT:
		c.heat += HEAT_PER_PIECE * c.hand.size()
	events.append({type = "word", word = word, shocked = shocked, caster = who, share = share})
	if c.heat > c.limit():
		_overheat(c, word, shocked)


## How much heat a word would add right now.
func cost(word: Words.Id, who := 0) -> int:
	if word == Words.Id.CHILL:
		return 0
	var c := casters[who]
	var h := Words.HEAT[word]
	if word == Words.Id.SPLIT:
		h += HEAT_PER_PIECE * mini(c.hand.size() * 2, MAX_HAND)
	if c.chill > CHILL_FORGIVE and not c.hand.is_empty():
		h += HEAT_SHOCK
	return h


## Lets the spell go. With empty hands, sends off whatever stays with the caster,
## but not when it just burst in their hands or a fire took it: they meant no shot.
func release(who := 0) -> void:
	var c := casters[who]
	if c.hand.is_empty():
		if not c.drop:
			Shield.lower(self, c)
			Forms.send_off(self, c)
	else:
		events.append({type = "release", caster = who})
	var all := nest(c.hand)
	for i in all.size():
		if all[i].circles():
			all[i].angle = i * TAU / all.size()
		else:                                    # so that two of them do not want the same place
			_let_go += 1
			all[i].angle = _let_go * 2.4
		_launch(all[i], c)
	c.hand = []
	c.heat = 0
	c.chill = 0
	c.drop = false


## Layers: what was finished first goes inside what was made after it, if that can
## hold something.
static func nest(hand: Array[SpellBody]) -> Array[SpellBody]:
	var outer := hand.filter(func(b: SpellBody) -> bool: return not b.done and b.can_hold())
	var inner := hand.filter(func(b: SpellBody) -> bool: return b.done)
	if outer.is_empty() or inner.is_empty():
		return hand
	var left := hand.filter(func(b: SpellBody) -> bool: return not b.done)
	for i in outer.size():
		for k: SpellBody in inner:               # if there are two outside, each gets half
			var part: SpellBody = k if outer.size() == 1 else k.slice(1.0 / (outer.size() - i))
			part.done = false
			outer[i].kids.append(part)
	return left


## Heat for a dash: more with full hands.
func dash_cost(who := 0) -> int:
	return roundi(HEAT_DASH * (1.0 + maxf(0.0, casters[who].carries() - LIGHT) / HEAVY))


## A dash also shakes off whatever was turning towards you, lets go of a beam, and
## leaves whatever wind was carrying you.
func dash(who := 0) -> void:
	Forms.stop_beams(self, casters[who])
	if casters[who].body != null:
		casters[who].body.vel *= 0.2
	for b in world:
		if b.hunts() and b.free and b.caster != who and b.pos.distance_to(casters[who].pos) < SHAKE_OFF:
			b.pull = 0
			events.append({type = "shaken", pos = b.pos})
	casters[who].heat += dash_cost(who)
	if casters[who].heat > casters[who].limit() and not casters[who].hand.is_empty():
		_overheat(casters[who], Caster.BY_DASH, false)


func _launch(b: SpellBody, c: Caster) -> void:
	_turn_all(b, Basis.looking_at(c.aim, Vector3.UP if absf(c.aim.y) < 0.99 else Vector3.RIGHT))
	b.facing = c.aim
	b.pos = c.hand_pos()
	b.caster = c.index
	b.age = 0.0
	b.free = true
	Forms.let_out(self, b, c)
	world.append(b)
	_make_room()


## Contents keep their own speeds, so they must turn with the aim too.
func _turn_all(b: SpellBody, turn: Basis) -> void:
	b.vel = turn * b.vel
	b.facing = turn * Vector3.FORWARD
	for k in b.kids:
		_turn_all(k, turn)


## Does what the word says to the newest layer. Returns how much of a Gather there
## was: less than 1 where the air is thin.
func _apply(word: Words.Id, c: Caster) -> float:
	if word == Words.Id.GATHER:
		return _gather(c)
	if word == Words.Id.SHELL:
		_seal(c)
		return 1.0
	var aside := c.hand.filter(func(b: SpellBody) -> bool: return b.done)
	var hand := c.hand.filter(func(b: SpellBody) -> bool: return not b.done)
	match word:
		Words.Id.KINDLE, Words.Id.FREEZE, Words.Id.CHARGE:
			for b in hand:
				if not b.is_shell:
					alter(b, word)
					Laws.note(b, [])
		Words.Id.PIERCE:
			for b in hand:
				b.holes = mini(b.holes + 1, 4)
		Words.Id.SPLIT:
			hand = _halve(hand, MAX_HAND - c.hand.size())
		Words.Id.PUSH:
			for b in hand:
				if b.roots and (not b.is_shell or b.wills()):
					b.rise = mini(b.rise + 1, 4)         # it cannot fly, so it grows
				else:
					b.vel.z -= PUSH_SPEED
					b.pushed += 1
		Words.Id.PULL:
			hand = _draw_together(hand)
		Words.Id.SPIN:
			for b in hand:
				b.spin += 1.0
		Words.Id.ROOT:
			for b in hand:
				b.roots = true
	for b in hand:
		b.plain = false
	aside.append_array(hand)
	c.hand = aside
	return 1.0


## Heat, cold with water, or charge.
static func alter(b: SpellBody, word: int) -> void:
	match word:
		Words.Id.KINDLE:
			b.heat += KINDLE_WARMTH * b.holds()
		Words.Id.FREEZE:
			b.water += FREEZE_WATER * b.bulk()
			b.heat -= FREEZE_COLD * b.holds()
		Words.Id.CHARGE:
			b.charge += CHARGE_VOLTS * b.bulk()


## Gathers one after another make one big thing. After a finished thing, a Gather
## starts the next layer.
func _gather(c: Caster) -> float:
	for b in c.hand:
		if b.plain:
			var more := GATHER_MANA if air == null else air.take(c.pos, GATHER_MANA)
			b.mana += more
			return more / GATHER_MANA
	if c.hand.size() >= MAX_HAND:
		return 0.0
	var mana := GATHER_MANA if air == null else air.take(c.pos, GATHER_MANA)
	if mana <= 0.0:
		return 0.0
	Shield.lower(self, c)
	for b in c.hand:
		b.done = b.done or b.is_shell or b.bound()
	var b := SpellBody.mote(mana)
	b.plain = true
	b.pos = c.hand_pos()
	b.cast_id = c.cast_id
	b.caster = c.index
	c.hand.append(b)
	return mana / GATHER_MANA


## One wall round all layers. With empty hands it is a shield: see Shield.hear().
func _seal(c: Caster) -> void:
	if c.hand.is_empty():
		return
	var hand := nest(c.hand)
	var b := SpellBody.shell(hand, SHELL_STRENGTH)
	for k in hand:
		k.done = false
		k.plain = false
		if k.is_shell:
			b.room = maxf(b.room, k.room + 1.0)
	b.pos = c.hand_pos()
	b.cast_id = c.cast_id
	b.caster = c.index
	c.hand = [b]


func _halve(hand: Array[SpellBody], room: int) -> Array[SpellBody]:
	var out: Array[SpellBody] = []
	var refused := false
	for b in hand:
		var mana := b.total_mana()
		out.append(b)
		if mana * 0.5 < SMALLEST or room <= 0:
			refused = true
			continue
		room -= 1
		var other := b.slice(0.5)
		var speed := SPLIT_SPEED * sqrt(mana)
		b.vel.x -= speed
		other.vel.x += speed
		out.append(other)
	if refused:
		events.append({type = "too_small"})
	return out


## Loose pieces melt into one. Sealed ones cannot, but they stop drifting apart.
func _draw_together(hand: Array[SpellBody]) -> Array[SpellBody]:
	var out: Array[SpellBody] = []
	var loose: SpellBody = null
	for b in hand:
		b.vel.x = 0.0
		if not b.is_shell and loose != null:
			loose.blend(b)
			Laws.note(loose, [])
			continue
		if not b.is_shell:
			loose = b
		out.append(b)
	for b in out:
		b.pull = mini(b.pull + 1, 4)
	return out


func _say_chill(c: Caster) -> void:
	var snuffed := false
	if c.heat < SNUFF_BELOW:
		for b in c.hand:
			if not b.is_shell and b.lit:
				b.heat = 0.5 * Laws.IGNITE * b.holds()
				snuffed = true
	c.chill = CHILL_STEPS
	for b in c.hand:
		_cool(b, CHILL_COLD)
	if c.body != null and c.body.temp > 0.0:
		_warm(c.body, -minf(CHILL_SELF, c.body.temp), c.cast_id)
	events.append({type = "word", word = Words.Id.CHILL, shocked = false, caster = c.index, share = 1.0})
	if snuffed:
		events.append({type = "snuffed", cast_id = c.cast_id, caster = c.index})


## Takes heat out of the outer layer. It cools hot things, it does not freeze them.
func _cool(b: SpellBody, amount: float) -> void:
	if not b.is_shell:
		b.heat -= clampf(b.heat, 0.0, amount)
	else:
		var p := Laws.Pool.new(b.kids)
		if p.heat > 0.0:
			p.add_heat(-minf(amount, p.heat))
			b.pressure = _press(b, p)


func _overheat(c: Caster, word: int, shocked: bool) -> void:
	c.broken_by = word
	var power := 0.0
	for b in c.hand:
		power += b.total_mana()
	c.hand = []
	Shield.lower(self, c)
	events.append({type = "overheat", word = word, shocked = shocked, caster = c.index})
	_blast(SpellBody.State.FIRE, c.hand_pos(), power, 1.0, c.cast_id)
	_give_back(c.pos, power)
	c.drop = true


# --- time ------------------------------------------------------------------

func step() -> void:
	step_count += 1
	for c in casters:
		var cool := HEAT_COOL_MOVING if c.moving else HEAT_COOL
		if c.body != null:
			cool += FROZEN_HANDS if c.body.frozen > 0.0 else (BURNING_HANDS if c.body.burning > 0.0 else 0)
		cool -= clampi(roundi(c.touch * HOLD_COLD), -7, 8)       # law 1 goes for your hands too
		cool = maxi(1, roundi(cool * c.tempo * HEAVY / (HEAVY + maxf(0.0, c.carries() - LIGHT))))      # never so heavy that they stay hot
		if c.shield != null:                         # holding it up keeps them busy
			cool = maxi(1, cool / 2)
			Shield.step(self, c, DT)
		c.heat = maxi(0, c.heat - (cool * 2 if c.chill > 0 else cool))
		c.chill = maxi(0, c.chill - 1)
		_step_hand(c)
	for t in targets:
		if t.owner >= 0:                           # the mage walks, the rules only push
			t.pos = casters[t.owner].pos
		t.step(DT)
		_keep_inside(t)
		if t.owner >= 0:
			casters[t.owner].pos = t.pos
	_step_world()
	if step_count % FIELD_EVERY == 0:
		_step_fields(DT * FIELD_EVERY)
		_step_targets(DT * FIELD_EVERY)
	if air != null and step_count % AIR_EVERY == 0:
		air.step(DT * AIR_EVERY)
	if not _made.is_empty():
		world.append_array(_made)
		_made.clear()
		_make_room()


## Moves a place on the floor out of ice walls.
func out_of_walls(at: Vector3, wide: float) -> Vector3:
	for w in solids:
		if not w.dead and w.covers(at, wide):
			var to := at - w.pos
			var ahead := to.dot(w.facing)
			at += w.facing * ((w.depth() + wide) * (1.0 if ahead >= 0.0 else -1.0) - ahead)
	return at


func _keep_inside(t: Target) -> void:
	if not solids.is_empty():
		t.pos = out_of_walls(t.pos, Target.RADIUS)
	var low := bounds.position + Vector3(0.5, 0, 0.5)
	var high := bounds.end - Vector3(0.5, 0, 0.5)
	if t.pos.x < low.x or t.pos.x > high.x:
		t.pos.x = clampf(t.pos.x, low.x, high.x)
		t.vel.x *= -0.4
	if t.pos.z < low.z or t.pos.z > high.z:
		t.pos.z = clampf(t.pos.z, low.z, high.z)
		t.vel.z *= -0.4
	for p in pillars:
		var away := Vector2(t.pos.x - p.x, t.pos.z - p.y)
		var gap := p.z + Target.RADIUS
		if away.length_squared() < gap * gap:
			var n := away.normalized()
			t.pos.x = p.x + n.x * gap
			t.pos.z = p.y + n.y * gap


func _step_hand(c: Caster) -> void:
	var kept: Array[SpellBody] = []
	var burst: Array[SpellBody] = []
	if step_count % FIELD_EVERY == 0:
		_touch_in_hand(c)
	for b in c.hand:
		b.pos = c.hand_pos()
		_age(b, DT * HELD_CALM * c.tempo, true)
		if b.opened:
			burst.append(b)
		elif not b.dead:
			kept.append(b)
	c.hand = kept
	for b in burst:
		events.append({type = "crack", pos = b.pos, in_hand = true, cast_id = b.cast_id})
		_open(b, false)


## What you hold side by side touches: heat and charge pass across, slowly. And it
## touches your hands, so ice cools them and fire keeps them hot.
func _touch_in_hand(c: Caster) -> void:
	c.touch = 0.0
	if c.hand.is_empty():
		return
	var p := Laws.Pool.new(c.hand)
	if p.things.is_empty():
		var outer := 0.0
		for b in c.hand:
			outer += b.skin()
		c.touch = outer / c.hand.size() * 0.4        # through the wall
		return
	c.touch = p.temp()
	if p.things.size() > 1:
		var log: Array[String] = []
		Laws.stir(p, DT * FIELD_EVERY * HOLD_STIR * c.tempo, log)
		_tell(log, c.hand_pos(), c.cast_id)
	if c.touch < 0.0 and c.heat > 0:                 # the ice takes that heat, so it melts
		p.add_heat(-c.touch * 0.25 * p.holds * DT * FIELD_EVERY)


## The laws at work inside something, and loose things leaking away. The laws take
## a bigger step every few steps, which looks the same and costs a quarter.
func _age(b: SpellBody, dt: float, held := false) -> void:
	dt *= b.tempo * b.here * b.hurry()
	b.beat = (b.beat + 1) % FIELD_EVERY
	var due := b.beat == 0
	if b.is_shell:
		if due:
			_age_shell(b, dt * FIELD_EVERY, b.pos)
		if b.pressure > b.strength:
			b.opened = true
		return
	if due:
		var log: Array[String] = []
		Laws.age(b, dt * FIELD_EVERY, true, log)
		_tell(log, b.pos, b.cast_id)
		if not b.kids.is_empty():
			_age_held(b, dt * FIELD_EVERY)
	var drain := _leak(b)
	if b.spin != 0.0:
		drain = maxf(drain * WHIRL_DRAIN, WHIRL_LEAST_DRAIN)
	elif b.planted:
		drain *= PLANTED_DRAIN * (0.5 if b.stands() else 1.0)
	if b.bulk() <= maxf(drain * dt, 0.004):
		b.dead = true
		_give_back(b.pos, b.bulk())
		events.append({type = "faded", pos = b.pos, state = b.state, held = held, cast_id = b.cast_id})
		return
	b.spend(drain * dt)
	_give_back(b.pos, drain * dt)


## What a loose thing holds feels the heat of what is round it. If its wall gives
## way, it falls out.
func _age_held(b: SpellBody, dt: float) -> void:
	for k in b.kids:
		k.pos = b.pos
		if k.is_shell:
			_age_shell(k, dt * 0.5 * k.hurry(), b.pos)
			_warm_through(k, b, dt)
			if k.pressure > k.strength:
				k.opened = true
	for i in range(b.kids.size() - 1, -1, -1):
		if b.kids[i].opened:
			var k := b.kids[i]
			b.kids.remove_at(i)
			events.append({type = "crack", pos = b.pos, in_hand = false, cast_id = b.cast_id})
			k.caster = b.caster
			k.cast_id = b.cast_id
			k.free = true
			_made.append(k)


## Mana that leaves a spell goes back into the air.
func _give_back(at: Vector3, amount: float) -> void:
	if air != null:
		air.give(at, amount)


## How much a loose thing loses to the air each second. Fire goes fastest, and wet
## things cling together.
func _leak(b: SpellBody) -> float:
	var live := minf(b.volts(), 1.5)
	if b.water + b.steam > 0.12 * b.bulk() and not b.lit:
		if b.steam > b.water:
			return 2.0 * (1.0 - 0.7 * minf(live, 1.0))
		return 0.2 if b.heat < 0.0 else 0.4
	return (3.0 if b.lit else 0.5) + 1.1 * live


## Everything in a shell touches everything next to it: loose things touch each
## other and the shells beside them. Then the pressure decides which walls hold.
func _age_shell(s: SpellBody, dt: float, at: Vector3) -> void:
	var log: Array[String] = []
	for k in s.kids:
		if k.is_shell:
			_age_shell(k, dt * k.hurry(), at)
		elif not k.splinter:
			Laws.age(k, dt * k.hurry(), false, log)
	var p := Laws.Pool.new(s.kids)
	s.pool = p
	if not p.things.is_empty():
		if p.things.size() > 1:
			Laws.stir(p, dt, log)
		for k in s.kids:
			if k.is_shell:                         # its own turn has just added it up
				Laws.through_wall(k.pool, p, dt, log)
				k.pressure = _press(k, k.pool)
	s.pressure = _press(s, p)
	var lost := false
	for k in s.kids:
		if not k.is_shell:
			continue
		var difference := k.pressure - s.pressure
		if absf(difference) > k.strength:
			k.dead = true
			lost = true
			log.append("Breaks inside" if difference > 0.0 else "Caves in")
			events.append({type = "inner_crack", id = s.id})
	if lost:
		var rest: Array[SpellBody] = []
		for k in s.kids:
			if k.dead:
				rest.append_array(k.kids)
			else:
				rest.append(k)
		s.kids = rest
		s.pressure = _press(s, Laws.Pool.new(s.kids))
	_tell(log, at, s.cast_id)


## A hole lets everything out before it can press, and what is drawn together
## presses harder.
func _press(s: SpellBody, p: Laws.Pool) -> float:
	return 0.0 if s.holes > 0 or p.things.is_empty() else Laws.push(p) / s.room * (1.0 + SQUEEZE * s.pull)


## Ice flying apart. The pieces go through what they hit.
func _splinters(from: SpellBody, pieces: int, turn := 0.0) -> Array[SpellBody]:
	var out: Array[SpellBody] = []
	for k in pieces:
		var b := from.take_out(1.0 / (pieces - k))
		b.splinter = true
		b.holes = 1
		b.pos = from.pos
		b.size = from.size
		b.free = true
		var a := TAU * (k + 0.5) / pieces + turn
		b.vel = Vector3(cos(a), 0.05, sin(a)) * SPLINTER_SPEED
		out.append(b)
	return out


## Reports what the laws just did.
func _tell(log: Array[String], at: Vector3, cast: int) -> void:
	for name in log:
		events.append({type = "change", name = name, pos = at, cast_id = cast})


func _react(name: String, at: Vector3, cast: int) -> void:
	events.append({type = "change", name = name, pos = at, cast_id = cast})


func _step_world() -> void:
	var kept: Array[SpellBody] = []
	var breaking: Array[Array] = []
	for b in world:
		if b.dead:
			_drop_held(b, kept)
			continue
		if not b.kids.is_empty() and not b.is_shell:
			_free_bound(b, kept)
		b.age += DT
		var calm := 1.0
		if b.streams:
			calm = STREAM_CALM
		elif b.bound():
			calm = BOUND_CALM
		elif b.wills():
			calm = ROAM_CALM
		elif b.planted and b.is_shell:
			calm = GROUND_CALM
		_age(b, DT * calm)
		if b.dead:
			_drop_held(b, kept)
			continue
		if b.opened:
			breaking.append([b, b.is_shell and b.kids.is_empty()])      # an empty one did not crack, it is used up
			continue
		_move(b)
		var touched := _touch(b)
		if b.opened:
			breaking.append([b, touched])
		elif not b.dead:
			kept.append(b)
	world = kept
	for entry in breaking:
		var b: SpellBody = entry[0]
		var impact: bool = entry[1]
		if b.is_shell:
			events.append({type = "impact" if impact else "crack", pos = b.pos, in_hand = false, cast_id = b.cast_id})
		_drop_held(b, world)
		_open(b, impact)
	if world.size() > MAX_WORLD:
		_make_room()


## What a loose thing holds and is drawn to it comes out at once and stays with it.
func _free_bound(b: SpellBody, into: Array[SpellBody]) -> void:
	var out := b.kids.filter(func(k: SpellBody) -> bool: return k.bound())
	for i in out.size():
		var k: SpellBody = out[i]
		b.kids.erase(k)
		k.holder = b
		k.angle = i * TAU / out.size()
		k.give_to(b.caster, b.cast_id)
		k.pos = b.pos
		k.free = true
		into.append(k)


## When a holder is gone, the rest falls out.
func _drop_held(b: SpellBody, into: Array[SpellBody]) -> void:
	b.prey = null                                # two that hunted each other would stay in memory for ever
	if b.is_shell or b.kids.is_empty():
		return
	for k in b.kids:
		k.pos = b.pos + Vector3(0, 0.3, 0)
		k.vel = Vector3.ZERO
		k.falls = true
		k.free = true
		k.give_to(b.caster, b.cast_id)
		into.append(k)
	b.kids = []


func _move(b: SpellBody) -> void:
	var dt := DT * b.tempo * b.here
	if b.streams:
		b.pos = casters[b.caster].hand_pos()
		return
	if b.planted:
		return
	if b.bound():
		Forms.follow(self, b, dt)
		return
	if b.roams():
		Forms.roam(self, b, dt)
		return
	if b.is_wave():
		b.vel.y = 0.0                              # it rolls along the floor and gets wider
		b.pos.y = lerpf(b.pos.y, 0.8, 1.0 - exp(-6.0 * dt))
		b.size = minf(b.size + SPREADING * b.vel.length() * dt, 3.4)
	if b.hunts():
		if b.beat == 0 or b.prey == null:
			b.prey = Forms.prey(self, b, 40.0)
		if b.prey != null:
			var pace := maxf(b.vel.length(), 6.0)
			b.vel = b.vel.lerp((Forms.place(b.prey) - b.pos).normalized() * pace, 1.0 - exp(-TURNING * b.pull * dt))
	if b.is_shell and b.spin != 0.0:
		b.vel = b.vel.rotated(Vector3.UP, b.spin * 0.38 * dt)
	if b.falls or b.roots:
		b.vel.y -= GRAVITY * dt
	b.pos += b.vel * dt * (WHIRL_SPEED if b.is_whirl() else (CLOUD_SPEED if b.is_cloud() else 1.0))
	b.angle += b.spin * 6.0 * dt


## Checks walls, pillars, the floor and targets. True if it struck something.
func _touch(b: SpellBody) -> bool:
	if b.streams or b.wills() and not b.roots:      # a spirit keeps out of the way
		return false
	var whirl := b.is_whirl() or b.is_cloud()
	var wide := 0.167 + 0.22 * (b.size - 1.0)
	if not b.planted and not b.bound():
		var normal := Vector3.ZERO
		if b.pos.y < 0.2:
			b.pos.y = 0.2
			if b.roots:
				b.planted = true
				b.vel = Vector3.ZERO
				if b.wills():
					b.pos.y = Forms.STANDS_AT
				events.append({type = "planted", pos = b.pos, id = b.id})
				if b.stands():
					Forms.erupt(self, b)
				return false
			if whirl:
				b.vel.y = 0.0
			elif b.falls or b.vel.y < 0.0:
				normal = Vector3.UP
		if normal == Vector3.ZERO and not bounds.has_point(b.pos):
			normal = _wall_normal(b.pos)
		if normal == Vector3.ZERO:
			for p in pillars:
				var away := Vector3(b.pos.x - p.x, 0.0, b.pos.z - p.y)
				if away.length() < p.z + wide * 0.6:
					normal = away.normalized()
					break
		if normal == Vector3.ZERO and not whirl:
			for w in solids:
				if not w.dead and w != b and w.covers(b.pos, wide * 0.6) and b.pos.y < w.tall():
					normal = w.facing * (1.0 if (b.pos - w.pos).dot(w.facing) > 0.0 else -1.0)
					Forms.chip(self, w, b.total_mana() * 0.3)
					break
		if normal != Vector3.ZERO:
			if whirl:
				if b.vel.dot(normal) < 0.0:
					b.vel = b.vel.bounce(normal)
				b.pos += normal * 0.05
			else:
				b.opened = true
				return true
	if whirl or b.planted:
		return false                                 # these work through _step_fields
	if b.is_wave():
		Forms.sweep(self, b)
		return false
	if not b.bound() and Shield.catch_spell(self, b):
		return false
	for t in targets:
		if t.owner == b.caster or b.pierced.has(t.index) or t.distance(b.pos) >= wide:
			continue                             # your own spells pass you by
		if not b.is_shell and b.holes > 0:
			b.pierced[t.index] = true
			_strike_all(t, Laws.powers(b), (1.3 if b.splinter else 0.5) / b.size, b.pos, b.cast_id, b.splinter)
			_give_back(b.pos, b.bulk() * 0.3)
			b.scale_by(0.7)
			continue
		if not b.is_shell and b.roots:
			continue                             # it lands at their feet
		b.opened = true
		return true
	return false


func _wall_normal(p: Vector3) -> Vector3:
	var end := bounds.end
	if p.x < bounds.position.x: return Vector3.RIGHT
	if p.x > end.x: return Vector3.LEFT
	if p.z < bounds.position.z: return Vector3.BACK
	if p.z > end.z: return Vector3.FORWARD
	return Vector3.DOWN if p.y > end.y else Vector3.UP


# --- things acting on each other -------------------------------------------

func _step_fields(dt: float) -> void:
	var made: Array[SpellBody] = []
	Forms.bend_time(self, dt)
	solids.clear()
	for c in casters:
		c.spirits = 0
	for b in world:
		if b.lives() and b.holder == null and not b.dead:
			casters[b.caster].spirits += 1
	for b in world:
		if b.dead:
			continue
		var t := dt * b.tempo * b.here
		if b.pull > 0:
			_draw_in(b, t)
		if b.streams:
			Forms.stream(self, b, t)
			continue
		if b.is_wave() and casters.size() > 1:
			Forms.sweep_magic(self, b)
		if b.is_solid():
			solids.append(b)
		if b.is_whirl():
			_whirl(b, t)
		elif b.planted and not b.is_shell:
			_patch(b, t)
		if b.is_cloud() and b.age > ARMING:
			_cloud(b, t)
		# Three ways out of a holder: through a hole, out of something loose, and at once.
		if b.is_shell and b.holes > 0 and b.pull == 0 and not b.kids.is_empty():
			_jet(b, t, made)
		elif not b.kids.is_empty() and (not b.is_shell or b.holes > 0):
			Forms.let_go(self, b, t)
		elif b.planted and b.is_shell and b.age > ARMING and _nearest(b.pos, trap_reach(b), {}, b.caster) != null:
			b.opened = true
		# Law 4: charge that is near enough jumps.
		if not b.is_shell and b.state == SpellBody.State.BOLT and not (b.is_whirl() or b.planted or b.is_wave()):
			if b.bound():
				Forms.crackle(self, b, t)
			elif _nearest(b.pos, LEAP_NEAR * b.size, {}, b.caster) != null:
				b.dead = true
				_give_back(b.pos, b.bulk())
				_leap(b.pos, b.charge, b.size, b.cast_id)
	if made.size() > 0:
		world.append_array(made)
	_contacts(dt)


## Things that meet. Loose magic melts together, hungry things swallow, shells warm
## up in a fire, and shells from different spells break on each other.
func _contacts(dt: float) -> void:
	var n := world.size()
	for i in n:
		var a := world[i]
		if a.dead:
			continue
		for j in range(i + 1, n):
			var b := world[j]
			if b.dead or a.streams or b.streams:
				continue
			if a.caster != b.caster:
				if Counter.meet(self, a, b) or a.dead:
					break
				continue
			if a.bound() and b.bound() or a.holder == b or b.holder == a:
				continue
			var near := 0.29
			if a.planted and b.planted:
				if a.is_shell or b.is_shell:
					continue
				near = (a.reach() + b.reach()) * 0.55
			elif a.is_shell and b.is_shell:
				near = 0.36
			else:
				if a.is_whirl():
					near = maxf(near, a.reach() * 0.5)
				if b.is_whirl():
					near = maxf(near, b.reach() * 0.5)
			if a.pos.distance_squared_to(b.pos) > near * near:
				continue
			if a.is_shell and b.is_shell and not a.swallows() and not b.swallows():
				_clash(a, b)
				continue
			if a.swallows() and _swallow(a, b):
				continue
			if b.swallows() and _swallow(b, a):
				break
			if a.is_shell != b.is_shell:
				_warm_through(a if a.is_shell else b, b if a.is_shell else a, dt)
				continue
			if a.is_shell or a.splinter or b.splinter:
				continue
			if a.planted and b.planted or a.is_whirl() != b.is_whirl() or _unlike(a, b):
				_join(a, b)
			if a.dead:
				break


## Two shells from different spells. What is left of the stronger one flies on.
func _clash(a: SpellBody, b: SpellBody) -> void:
	if a.cast_id == b.cast_id or a.opened or b.opened or (a.caster == b.caster and (a.bound() or b.bound())):
		return
	var left_a := a.strength - a.pressure
	var left_b := b.strength - b.pressure
	_crack(a, left_b)
	_crack(b, left_a)
	_react("Clash", a.pos.lerp(b.pos, 0.5), a.cast_id)


## A knock from outside weakens a shell for good.
func _crack(b: SpellBody, by: float) -> void:
	b.strength -= by
	if b.pressure >= b.strength:
		b.opened = true


## Law 1 again, for a shell lying in something loose.
func _warm_through(shell: SpellBody, loose: SpellBody, dt: float) -> void:
	var inside := Laws.Pool.new(shell.kids)
	if inside.things.is_empty():
		return
	var flow := Laws.WALL_FLOW * sqrt(minf(inside.holds, loose.holds())) * (loose.temp() - inside.temp()) * dt
	inside.add_heat(flow)
	loose.heat -= flow


func _unlike(a: SpellBody, b: SpellBody) -> bool:
	return absf(a.temp() - b.temp()) > ENOUGH or absf(a.volts() - b.volts()) > ENOUGH \
		or absf((a.water + a.steam) / a.bulk() - (b.water + b.steam) / b.bulk()) > ENOUGH * 0.5


## Two loose things become one, and the laws decide what that is.
func _join(a: SpellBody, b: SpellBody) -> void:
	var big := a if a.bulk() >= b.bulk() else b
	if a.planted != b.planted:
		big = a if a.planted else b
	elif a.is_whirl() != b.is_whirl():
		big = a if a.is_whirl() else b
	var small := b if big == a else a
	if big.bulk() > 40.0:
		return
	var share := small.bulk() / (big.bulk() + small.bulk())
	if big.planted:
		if small.planted:
			big.pos = big.pos.lerp(small.pos, share)
	elif not big.is_whirl():
		big.vel = big.vel.lerp(small.vel, share)
	Laws.pour(big, small)
	small.dead = true
	events.append({type = "swallowed", pos = small.pos})
	# With no shell round it, water that boils all at once goes off with a bang.
	var flash := minf(big.water, maxf(0.0, (big.temp() - Laws.BOIL) * big.holds() / Laws.LATENT))
	var log: Array[String] = []
	if flash > 0.25:
		big.water -= flash
		big.heat -= flash * Laws.LATENT
		log.append("Boils")
		_blast(SpellBody.State.STEAM, big.pos, flash * 2.0, 1.0, big.cast_id)
	Laws.note(big, log)
	_tell(log, big.pos, big.cast_id)


## A loose storm hangs in the air and strikes whoever is near.
func _cloud(b: SpellBody, dt: float) -> void:
	b.clock += dt
	if b.clock < CLOUD_BEAT or _nearest(b.pos, CLOUD_REACH * b.size, {}, b.caster) == null:
		return
	b.clock = 0.0
	_discharge(b, CLOUD_BITE, b.pos)


## Sends off a little of its charge, which bites a bit more than its share.
func _discharge(b: SpellBody, amount: float, from: Vector3) -> void:
	var spent := minf(b.charge, amount)
	b.charge -= spent
	_leap(from, spent * 1.3, b.size, b.cast_id)


# --- targets ---------------------------------------------------------------

## Burning, drying, thawing, and heat passing from one to the next.
func _step_targets(dt: float) -> void:
	for t in targets:
		var was_wet := t.water > 0.02
		var was_frozen := t.frozen > 0.0
		t.settle(dt)
		if was_frozen and t.frozen <= 0.0:
			t.water = maxf(t.water, 0.1)
		if t.burning <= 0.0:
			t.burn_clock = 0.0
			continue
		if was_wet:
			_react("Dries and burns", t.center(), t.lit_by)
		for o in targets:                          # law 1 between two who stand too close
			if o != t and o.pos.distance_to(t.pos) < 1.25 and o.temp < t.temp:
				var lit := o.burning > 0.0
				o.temp += (t.temp - o.temp) * 1.6 * dt
				o.boil(2.0 * dt)
				if not lit and o.burning > 0.0:
					o.lit_by = t.lit_by
					_react("Fire spreads", o.center(), t.lit_by)
		t.burn_clock += dt * t.tempo
		if t.burn_clock >= BURN_BEAT:
			t.burn_clock = 0.0
			_hurt(t, BURN_BITE * clampf(t.temp, 0.7, 2.0), t.center(), SpellBody.State.FIRE, t.lit_by, true)


## Warms or cools a target, and says so if that changed something.
func _warm(t: Target, by: float, cast: int) -> void:
	var burning := t.burning > 0.0
	var frozen := t.frozen > 0.0
	t.temp = clampf(t.temp + by, -1.7, 2.7)
	var gone := t.boil()
	if by > 0.0:
		if t.burning > 0.0 and not burning:
			t.lit_by = cast
		if frozen and t.temp >= 0.0:
			_react("Thaws", t.center(), cast)
		if gone > 0.4:
			_react("Boils off", t.center(), cast)
			events.append({type = "steam", pos = t.center()})
	elif burning and t.burning <= 0.0:
		_react("Puts out", t.center(), cast)


## Lightning or a hard knock breaks ice off someone, and it flies apart. Returns
## how much harder the hit is.
func _break_ice(t: Target, power: float, cast: int) -> float:
	t.temp = 0.0
	t.water = 0.0
	_react("Shatters", t.center(), cast)
	var mana := 1.2 + power * 0.25
	if air != null:                              # the ice was made of what is in the air
		mana = air.take(t.pos, mana)
		if mana <= 0.0:
			return power * 1.8
	var from := SpellBody.mote(mana)
	from.caster = owners.get(cast, 0)
	from.water = 0.5 * from.mana
	from.heat = -FREEZE_COLD * from.holds()
	from.pos = t.center()
	from.cast_id = cast
	Laws.note(from, [])
	for b in _splinters(from, 4, t.index + power):
		b.pierced[t.index] = true
		_made.append(b)
	return power * 1.8


## Something with a hole that pulls takes in what touches it.
func _swallow(eater: SpellBody, food: SpellBody) -> bool:
	if food.caster != eater.caster and food.is_shell or food.cast_id == eater.cast_id or food.bound() or food.planted or eater.total_mana() > 40.0:
		return false
	var whole := food.slice(1.0, true)
	whole.vel = Vector3.ZERO
	whole.free = false
	whole.pushed = 0
	eater.kids.append(whole)
	food.kids = []
	food.dead = true
	events.append({type = "swallowed", pos = food.pos})
	return true


## A whirl carries targets round and up with it, and does to them what it is made of.
func _whirl(b: SpellBody, dt: float) -> void:
	var r := b.reach()
	var turn := signf(b.spin) * (2.6 + 1.4 * absf(b.spin))
	var high := 1.0 + 0.28 * sqrt(b.bulk()) + 0.35 * absf(b.spin)
	var travel := b.vel * WHIRL_SPEED * b.tempo
	for t in targets:
		var to := Vector3(t.pos.x - b.pos.x, 0.0, t.pos.z - b.pos.z)
		var d := to.length()
		if t.owner == b.caster or d > r * 1.6 or t.pos.y > high + 1.5:
			continue
		var out := to / maxf(d, 0.05)
		var side := Vector3(-out.z, 0.0, out.x) * turn
		var grip := clampf(2.2 - d / r, 0.4, 1.0)
		var wish := travel + side + out * (r * 0.55 - d) * 3.0 + Vector3(0, (high - t.pos.y) * 2.5, 0)
		t.vel = t.vel.lerp(wish, 1.0 - exp(-7.0 * grip * dt))
		t.vel.y += GRAVITY * grip * dt
		t.restless = 0.0
		if d < r * 1.4:
			_touch_field(t, b, dt)


## Loose magic lying on the ground.
func _patch(b: SpellBody, dt: float) -> void:
	b.clock += dt
	var beat := b.clock > 0.7
	var tall := b.tall() if b.stands() else 0.4
	for t in targets:
		if t.owner != b.caster and b.covers(t.pos) and t.pos.y < tall:
			_touch_field(t, b, dt)
			if beat and b.state == SpellBody.State.STORM:      # live water shocks everyone in it
				b.charge = maxf(0.0, b.charge - 0.3)
				events.append({type = "arc", from = b.pos, to = t.center(), power = 0.6})
				_strike(t, SpellBody.State.BOLT, 0.7 / b.size, b.pos, b.cast_id)
				t.shove(Vector3(0, 1.4, 0))
	if b.stands():
		Forms.veil(self, b, dt)
	if beat:
		b.clock = 0.0
		Forms.link(self, b)
		if b.state == SpellBody.State.BOLT:
			var t := _nearest(b.pos, LEAP_REACH * 0.8 * b.size, {}, b.caster)
			if t != null:
				_discharge(b, 0.8, b.pos + Vector3(0, 0.5, 0))


## What a whirl or a pool does to someone inside it. Heat and water go across, and
## harm uses it up.
func _touch_field(t: Target, b: SpellBody, dt: float) -> void:
	var hot := b.temp()
	var flow := (hot - t.temp) * (0.2 if t.frozen > 0.0 and hot < Laws.BOIL else 1.2) * dt      # ice keeps itself cold
	if t.burning > 0.0 and flow < 0.0:
		b.heat -= flow * 2.0                       # someone burning heats whatever wraps round them
	else:
		_warm(t, flow, b.cast_id)
		b.heat -= flow * 0.4
	if b.water > 0.0 and t.water < 1.0:
		t.water = minf(1.0, t.water + minf(b.water, 2.0 * dt))
		b.water -= minf(b.water, 0.1 * dt)
	var bite := (0.1 + (0.36 if b.is_whirl() else 0.8) * sqrt(b.bulk())) / b.size * dt      # twice the mana is not twice the storm
	match b.state:
		SpellBody.State.FIRE:
			bite *= 1.4 * clampf(hot, 0.7, 1.5) * (0.4 if t.water > 0.02 else 1.0)
		SpellBody.State.PLASMA:
			bite *= 2.0
		SpellBody.State.ICE:
			t.slip = 0.3
			bite *= 0.45
		SpellBody.State.BOLT, SpellBody.State.STORM:
			bite = 0.0
			b.clock += dt
			if b.is_whirl() and b.clock > 0.45:
				b.clock = 0.0
				_discharge(b, 0.6, b.pos + Vector3(0, 1.0, 0))
		SpellBody.State.WATER:
			bite = 0.0
		SpellBody.State.STEAM:
			bite *= 0.06
			if b.planted:
				t.shove(Vector3(0, 22.0, 0) * dt)          # a vent blows you upwards
		_:
			bite *= 0.06
	if bite > 0.0:
		_give_back(b.pos, minf(bite * FIELD_COST, b.bulk()))
		b.spend(bite * FIELD_COST)
		_hurt(t, bite, b.pos, b.state, b.cast_id, true)


func _draw_in(b: SpellBody, dt: float) -> void:
	var r := pull_reach(b)
	var force := 20.0 * b.pull * (0.3 if b.bound() or b.wills() else 1.0)
	for t in targets:
		if t.owner == b.caster:
			continue
		var to := b.pos - t.pos
		to.y = 0.0
		var d := to.length()
		if d < r and d > 0.45:
			t.shove(to / d * force * (1.0 - d / r * 0.6) * dt)
	for o in world:
		if o == b or o.planted or o.bound() or o.dead or o.streams or o.caster == b.caster and (o.is_shell or b.bound()) or (b.bound() or b.wills()) and o.is_shell:
			continue
		var to := b.pos - o.pos
		var d := to.length()
		if d < r and d > 0.2:
			o.vel += to / d * force * (1.0 - d / r * 0.6) * dt


## A pierced shell leaks. Flying ones are pushed along; still ones spray forward.
func _jet(b: SpellBody, dt: float, made: Array[SpellBody]) -> void:
	b.clock += dt * b.holes
	if b.clock < JET_EVERY:
		return
	b.clock = 0.0
	var source: SpellBody = null
	for k in b.kids:
		if not k.is_shell and (source == null or k.bulk() > source.bulk()):
			source = k
	if world.size() + made.size() >= MAX_WORLD:
		return
	var flying := b.vel.length() > 0.8 and not b.planted
	var dir := (-b.vel.normalized() if flying else b.facing).rotated(Vector3.UP, b.angle if b.spin != 0.0 else 0.0)
	if b.spin != 0.0 and not flying:
		b.angle += b.spin * 0.9
	if source == null:                           # only shells inside: they leave one at a time
		b.clock = -JET_EVERY * 1.5
		var whole: SpellBody = b.kids.pop_front()
		whole.pos = b.pos + dir * 0.45
		whole.vel = dir * PUSH_SPEED + whole.vel * 0.3
		whole.facing = dir
		whole.age = 0.0
		whole.free = true
		made.append(whole)
		b.opened = b.kids.is_empty()
		events.append({type = "acts", from = b.pos, to = whole.pos, state = whole.main_state(), caster = b.caster})
		return
	var drop := source.take_out(minf(1.0, JET_MANA / maxf(source.bulk(), 0.001)))
	drop.cast_id = b.cast_id
	drop.caster = b.caster
	drop.free = true
	drop.holes = 1
	drop.tempo = 0.55
	drop.vel = dir * JET_SPEED / drop.tempo + (b.vel * 0.4 if flying else Vector3.ZERO)
	drop.pos = b.pos + dir * 0.35
	made.append(drop)
	if flying:
		b.vel -= dir * 0.75
	if source.bulk() <= 0.05:
		_give_back(b.pos, source.bulk())
		b.kids.erase(source)
		b.kids.append_array(source.kids)
		if b.kids.is_empty():
			b.opened = true


# --- opening ---------------------------------------------------------------

func _open(b: SpellBody, impact: bool) -> void:
	if b.is_shell:
		_spill(b, impact)
	else:
		_burst(Laws.powers(b), b, b.pos, _fall_force(b, impact), b.size * pow(SMALLER, b.pull))


static func blast_radius(power: float, size: float) -> float:
	return (0.333 + 0.27 * sqrt(power)) * size


## A trap waits until what it holds will reach.
static func trap_reach(b: SpellBody) -> float:
	var loose := 0.0
	for k in b.kids:
		if not k.is_shell and not k.holds_together():
			loose += k.bulk()
	return TRAP_REACH if loose <= 0.0 else minf(TRAP_REACH, blast_radius(loose, 1.0) * 0.85)


## How far its pull is felt.
static func pull_reach(b: SpellBody) -> float:
	return 2.4 + 0.45 * sqrt(b.total_mana())


## Things that drop on you from a height hit harder.
func _fall_force(b: SpellBody, impact: bool) -> float:
	return 1.0 + maxf(0.0, -b.vel.y) * FALL_BONUS if impact else 1.0


## A shell opens: loose magic goes off, everything else is thrown outward. If it
## was forced open from inside, ice comes out as splinters.
func _spill(s: SpellBody, impact: bool) -> void:
	var n := s.kids.size()
	var forced := clampf(s.pressure / maxf(s.strength, 0.1), 0.0, 1.0)
	var kick := 0.833 + 1.875 * forced if n > 1 else 0.0
	var side := s.facing.cross(Vector3.UP).normalized()
	if side == Vector3.ZERO:
		side = Vector3.RIGHT
	var power: Array[float] = [0, 0, 0, 0, 0, 0, 0, 0]
	var rest := SpellBody.new()
	rest.cast_id = s.cast_id
	rest.caster = s.caster
	var width := 0.0
	for i in n:
		var k := s.kids[i]
		if not k.is_shell and not k.holds_together():
			if k.state == SpellBody.State.ICE and forced > 0.6:
				k.pos = s.pos
				k.cast_id = s.cast_id
				_react("Splinters", s.pos, s.cast_id)
				_made.append_array(_splinters(k, clampi(roundi(k.bulk()), 3, 6), s.pos.x * 3.0))
				width = maxf(width, k.size)
				continue
			if k.state != SpellBody.State.RAW:
				var own := Laws.powers(k)
				for x in 8:
					power[x] += own[x]
				Laws.pour(rest, k)
				width = maxf(width, k.size)
				continue
		var a := (i + 0.5) / n * TAU - PI / 2.0
		var out := s.facing * cos(a) + side * sin(a)
		k.pos = s.pos
		k.age = 0.0
		k.free = true
		k.give_to(s.caster, s.cast_id)
		if k.bound():
			k.angle = a + s.angle
		k.vel += out * kick
		if s.spin != 0.0:
			k.vel += Vector3(-out.z, 0.0, out.x) * s.spin * 3.0
		if not impact:
			k.vel += s.vel
		if k.pushed == 0 and k.is_shell and not k.bound() and not k.roots:
			k.falls = true                       # nothing holds it up
		world.append(k)
	if rest.bulk() > 0.0:
		_burst(power, rest, s.pos, _fall_force(s, impact), maxf(width, 1.0) * pow(SMALLER, s.pull))


## Lets go of everything in `power`, by kind. Lightning is first, so it meets
## people as they were before this.
func _burst(power: Array[float], from: SpellBody, at: Vector3, force: float, size: float) -> void:
	var cast := from.cast_id
	var kept := 0.0
	var spent := from.bulk()
	if power[SpellBody.State.BOLT] > 0.0 and _leap(at, power[SpellBody.State.BOLT] * force, size, cast) == 0:
		kept = power[SpellBody.State.BOLT]            # it found nobody and stays in the water
	for state: int in [SpellBody.State.WATER, SpellBody.State.STEAM, SpellBody.State.ICE, SpellBody.State.FIRE, SpellBody.State.RAW]:
		if power[state] > 0.0:
			var live := state == SpellBody.State.FIRE and power[SpellBody.State.BOLT] > power[state] * 0.4
			_blast(SpellBody.State.PLASMA if live else state, at, power[state] * force, size, cast)
	if power[SpellBody.State.WATER] * PUDDLE_SHARE > 0.3 and at.y < 2.0:
		var pool := SpellBody.mote(from.bulk() * PUDDLE_SHARE)
		pool.water = from.water * PUDDLE_SHARE
		pool.heat = clampf(from.temp(), 0.0, Laws.BOIL) * 0.3 * pool.holds()      # the floor takes most of it
		pool.charge = kept * PUDDLE_SHARE
		pool.roots = true
		pool.planted = true
		pool.size = size
		pool.cast_id = cast
		pool.caster = from.caster
		spent -= pool.bulk()
		pool.pos = Vector3(at.x, 0.2, at.z)
		Laws.note(pool, [])
		_made.append(pool)
	_give_back(at, spent)


func _blast(state: SpellBody.State, at: Vector3, power: float, size: float, cast: int) -> void:
	var radius := blast_radius(power, size)
	var force := 1.2 + 0.9 * sqrt(power)
	match state:
		SpellBody.State.STEAM:
			radius *= 1.9
			force *= 2.6
		SpellBody.State.ICE:
			radius *= 1.15
			force *= 0.5
		SpellBody.State.WATER:
			radius *= 1.25
			force *= 1.1
		SpellBody.State.RAW:
			radius *= 0.7
	var hit: Array[int] = []
	var by: int = owners.get(cast, 0)
	for t in targets:
		var d := t.distance(at)
		if d < radius:
			hit.append(t.index)
			var away := t.center() - at
			away.y = 0.0
			var through := _strike(t, state, power / maxf(size, 1.0) * (OWN_BLAST if t.owner == by else 1.0), at, cast)
			t.shove((away.normalized() * force + Vector3(0, force * 0.55, 0)) * (1.0 - 0.5 * maxf(d, 0.0) / radius) * through)
	var burned: Array[int] = []
	if state != SpellBody.State.RAW:
		for c in casters:
			if c.hand_pos().distance_to(at) < radius + 0.167:
				burned.append(c.index)
				if state == SpellBody.State.FIRE or state == SpellBody.State.PLASMA:
					c.drop = true
	events.append({type = "blast", state = state, pos = at, power = power, radius = radius, hit = hit, burned = burned, cast_id = cast})
	for b in world:
		if b.dead:
			continue
		var away := b.pos - at
		if b.planted and not b.is_shell:
			away.y = 0.0                             # the edge of a pool counts as the pool
			away *= maxf(0.0, 1.0 - b.reach() / maxf(away.length(), 0.01))
		var dist := away.length()
		if dist >= radius:
			continue
		if b.is_shell and state != SpellBody.State.RAW and state != SpellBody.State.ICE:
			_crack(b, power * 0.12)
		_wash(b, state, power * (1.0 - 0.5 * dist / radius))
		if dist > 0.02 and not b.planted and not b.bound():
			b.vel += away / dist * 1.04 * (2.0 if state == SpellBody.State.STEAM else 1.0)


## Lightning jumps from target to target, losing half each time. People who are
## soaked pass on most of it. Returns how many it hit.
func _leap(at: Vector3, power: float, size: float, cast: int, seen := {}) -> int:
	var from := at
	var jumps := 0
	var reach := LEAP_REACH * size
	var by: int = owners.get(cast, 0)
	seen = seen.duplicate()
	while power >= 0.2 and jumps < 8:
		var t := _nearest(from, reach, seen, by)
		if t == null:
			break
		seen[t.index] = true
		var to := t.center() + Vector3(0, 0.1, 0)
		var soaked := t.wet > 0.05
		events.append({type = "arc", from = from, to = to, power = power, first = jumps == 0})
		_strike(t, SpellBody.State.BOLT, power * 0.6 * _over(from, t, reach), from, cast)
		t.shove(Vector3(0, 1.6, 0))
		from = to
		power *= 0.8 if soaked else 0.5
		reach = LEAP_REACH * size * (1.4 if soaked else 1.0)
		jumps += 1
		for b in world:                              # a puddle at their feet comes alive
			if b.planted and not b.dead and b.state == SpellBody.State.WATER and Vector2(b.pos.x - t.pos.x, b.pos.z - t.pos.z).length() < b.reach():
				_wash(b, SpellBody.State.BOLT, power)
	# Loose magic near the start of the strike is charged too.
	for b in world:
		if not b.dead and not b.is_shell and b.pos.distance_to(at) < LEAP_NEAR * size:
			_wash(b, SpellBody.State.BOLT, power * 0.5)
	if jumps == 0:
		events.append({type = "spark", pos = at, power = power})
	return jumps


## Lightning weakens on its way through the air.
static func _over(from: Vector3, t: Target, reach: float) -> float:
	return 1.0 - LEAP_FADES * clampf(t.distance(from) / reach, 0.0, 1.0)


## A blast or a strike passes over something and leaves some of what it is made of.
## A shell takes it on its outer layer.
func _wash(b: SpellBody, with: SpellBody.State, power: float) -> void:
	if b.splinter:
		return
	if b.is_shell:
		var p := Laws.Pool.new(b.kids)
		if not p.things.is_empty():
			match with:
				SpellBody.State.FIRE, SpellBody.State.PLASMA:
					p.add_heat(minf(power * 0.25, 0.4 * p.holds))
				SpellBody.State.ICE, SpellBody.State.WATER:
					p.add_heat(-minf(power * 0.3, maxf(p.heat, 0.0) * 0.5))
				SpellBody.State.BOLT:
					p.add_charge(minf(power * 0.1, 0.3 * p.bulk))
		return
	match with:
		SpellBody.State.FIRE, SpellBody.State.PLASMA:
			b.heat += minf(power * 0.8, 0.9 * b.holds())
		SpellBody.State.ICE:
			b.water += minf(power * 0.2, 0.4 * b.bulk())
			b.heat -= minf(power * 0.8, 0.8 * b.holds())
		SpellBody.State.WATER:
			b.water += minf(power * 0.3, 0.4 * b.bulk())
		SpellBody.State.STEAM:
			b.heat += minf(power * 0.2, 0.3 * b.holds())
		SpellBody.State.BOLT:
			b.charge += minf(power * 0.6, 0.8 * b.bulk())
	var log: Array[String] = []
	Laws.note(b, log)
	_tell(log, b.pos, b.cast_id)


## Everything one thing does to a target, by kind.
func _strike_all(t: Target, power: Array[float], share: float, from: Vector3, cast: int, light := false, slow := false) -> void:
	for state: int in [SpellBody.State.BOLT, SpellBody.State.WATER, SpellBody.State.STEAM, SpellBody.State.ICE, SpellBody.State.FIRE, SpellBody.State.RAW]:
		if power[state] > 0.0:
			_strike(t, state, power[state] * share, from, cast, light, slow)


## A hit on a target. It leaves heat, cold or water behind, so the next hit finds
## them changed.
func _strike(t: Target, state: SpellBody.State, power: float, from: Vector3, cast: int, light := false, slow := false) -> float:
	var whole := power
	power = Shield.shelter(self, t, from, power, cast, state)
	var share := power / maxf(whole, 0.0001)
	if power <= 0.0:
		return 0.0
	match state:
		SpellBody.State.RAW:
			power *= 0.15
		SpellBody.State.FIRE, SpellBody.State.PLASMA:
			if t.water > 0.02:
				power *= 0.6
			_warm(t, minf(0.9 + power * 0.15, 2.2) if not slow else minf(0.15 + power * 0.25, 0.6), cast)      # a beam takes a moment
		SpellBody.State.ICE:
			_warm(t, -((0.25 if light else 0.55) + minf(power, 8.0) * 0.13), cast)
			var was := t.water
			t.water = minf(1.5, t.water + 0.3)
			if was > 0.4 and t.frozen > 0.0:
				_react("Freezes solid", t.center(), cast)
			power *= 0.6
		SpellBody.State.BOLT, SpellBody.State.STORM:
			if t.frozen > 0.0:
				power = _break_ice(t, power, cast)
			elif t.wet > 0.05:
				power *= 1.6
				_react("Conducts", t.center(), cast)
			else:
				_warm(t, power * 0.06, cast)
		SpellBody.State.STEAM:
			power *= 0.25
			t.water = minf(1.5, t.water + 0.35)
			_warm(t, 0.25, cast)
		SpellBody.State.WATER:
			power *= 0.2
			var lit := t.burning > 0.0
			t.water = minf(1.5, t.water + 1.0)
			t.boil()
			if lit:
				_react("Puts out", t.center(), cast)
	_hurt(t, power, from, state, cast, slow)
	return share


func _hurt(t: Target, power: float, from: Vector3, state: SpellBody.State, cast: int, slow := false) -> void:
	if t.beaten():
		return
	if t.most_health > 0.0:
		t.health = maxf(0.0, t.health - power)
	events.append({type = "hurt", target = t.index, power = power, from = from, state = state, cast_id = cast, slow = slow})
	if t.beaten():
		events.append({type = "beaten", target = t.index, cast_id = cast})
	elif t.owner >= 0 and not slow:                # it shakes what you are holding
		var c := casters[t.owner]
		if power > BREAKS:
			Forms.stop_beams(self, c)
		if not c.hand.is_empty():
			c.heat += roundi(JOLT * power * c.carries() / LIGHT)
			if c.heat > c.limit():
				_overheat(c, Caster.BY_HIT, false)


## `mine` is the mage whose spell is looking: it leaves them alone.
func _nearest(p: Vector3, within: float, skip: Dictionary, mine := -2) -> Target:
	var best: Target = null
	for t in targets:
		if t.owner == mine or skip.has(t.index):
			continue
		var d := t.distance(p)
		if d < within:
			within = d
			best = t
	return best


## Too many things in the air: the thinnest fade first.
func _make_room() -> void:
	while world.size() > MAX_WORLD:
		var least := 0
		for i in world.size():
			if world[i].total_mana() < world[least].total_mana():
				least = i
		var gone := world[least]
		events.append({type = "faded", pos = gone.pos, state = SpellBody.State.RAW, held = false, cast_id = gone.cast_id, crowded = true})
		_give_back(gone.pos, gone.total_mana())
		gone.dead = true                         # whatever stayed with it must know
		gone.kids = []
		world.remove_at(least)
