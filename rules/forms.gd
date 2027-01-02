class_name Forms
## What magic does once it has left the hands. None of these is a spell, and none
## has a word of its own: each follows from a mix of the twelve.
##
##   beam      loose, with a hole              streams out and follows the aim
##   wave      loose and thrown                spreads along the floor
##   wall      loose, rooted, then pushed      solid if it is ice
##   companion pulled but not thrown           stays with whoever holds it
##   spirit    a shell with a hole that pulls  leaks at whoever comes near: beside you,
##                                             rooted where it is, or thrown, far away
##   orbs      the same, and turning           go round them
##   hunter    pulled and thrown               bends towards others
##   fence     two charged things nearby       charge jumps between them
##
## And anything can hold other things. A wall lets go of them all at once when it
## breaks. Loose magic, or a shell with a hole that pulls, lets go of a piece at a
## time, towards whatever comes near. A companion that does so looks alive.

const BEAM_LONG := 4.0
const BEAM_PER_PUSH := 5.0
const BEAM_BEAT := 0.1
const BEAM_FLOW := 5.0                     # mana per second through each hole: a big one lasts, it is not stronger
const BEAM_BITE := 0.6
const WAVE_BITE := 0.9
const AIMED_REACH := 14.0
const CRACKLE_REACH := 4.5
const THROW_REACH := 7.0
const THROW_WASTE := 0.45                   # share of a loose piece that is lost on the way out
const THROW_BEAT := 1.7                    # seconds between pieces, before the hurry of its Pull
const FOLLOW_PACE := 12.6
const FOLLOWS := 3.0                        # how closely it keeps to its place beside its mage
const CARRIED := 9.0                        # and to its place round something that holds it
const RING := 1.7                          # how far from you things circle
const RING_HIGH := 2.05                    # above your eyes, so you can see past them
const BENDS := 0.04                        # how much a pull slows time round it
const STANDS_AT := 1.7                      # how high a spirit on a root hangs
const SHOT_SPEED := 12.0
const ON_ITS_OWN := 0.62                   # away from its mage a spirit is slower to act
const ROAM_PACE := 6.0                     # for each Push
const ROAM_NEAR := 4.6                     # how close it stays to whoever it is after
const WALL_AT := 6.0                       # how far away you can raise a wall
const FENCE_REACH := 5.0
const LINK_EVERY := 104                    # steps between sparks from orb to orb
const LIKES := 1.5                         # how much more it wants what is unlike it


# --- leaving the hands -----------------------------------------------------

static func let_out(sim: SpellSim, b: SpellBody, c: Caster) -> void:
	if not b.is_shell and b.holes > 0 and not (b.splinter or b.spin != 0.0 or b.roots or b.pull > 0):
		b.streams = true
		b.flow = BEAM_FLOW * b.holes
		b.clock = BEAM_BEAT
	elif b.wills() and b.roots and b.pushed == 0:    # it stays here, or stands where you look
		var flat := Vector3(c.aim.x, 0, c.aim.z).normalized()
		var far := 1.3 if b.rise == 0 else WALL_AT + 3.0 * (b.rise - 1)
		if b.rise > 0 and c.aim.y < -0.05:
			far = clampf(-c.hand_pos().y / c.aim.y, 1.8, far)
		b.pos = c.pos + flat * maxf(clear_way(sim, c.pos + Vector3(0, 1, 0), flat, far) - 0.3, 0.5)
		b.pos.y = STANDS_AT
		keep_clear(sim, b)
		b.vel = Vector3.ZERO
		b.planted = true
		sim.events.append({type = "planted", pos = b.pos, id = b.id})
	elif b.rise > 0 and not b.is_shell:              # it comes up where you look
		var far := WALL_AT
		if c.aim.y < -0.05:
			far = clampf(-c.hand_pos().y / c.aim.y, 1.8, WALL_AT)
		var there := aimed_at(sim, c, WALL_AT + 1.5)
		if there != null:                            # or under the feet of somebody near
			far = Vector2(there.pos.x - c.pos.x, there.pos.z - c.pos.z).length()
		var flat := Vector3(c.aim.x, 0, c.aim.z).normalized()
		b.pos = c.pos + flat * clear_way(sim, c.pos + Vector3(0, 1, 0), flat, far)
		b.pos.y = 0.1
		b.vel = Vector3.ZERO
	elif b.pushed == 0 and not (b.bound() or b.roots or b.is_whirl() or b.is_cloud()):
		b.falls = true                             # nothing holds it up


## Shooting with empty hands: charge strikes where you aim, and the rest flies off.
static func send_off(sim: SpellSim, c: Caster) -> void:
	var sent := false
	var at := aimed_at(sim, c, AIMED_REACH)
	for b in sim.world:
		if not b.bound() or b.holder != null or b.caster != c.index or b.dead:
			continue
		sent = true
		if at != null and not b.is_shell and b.volts() > 0.35:
			var charge := b.charge
			b.charge = 0.0
			zap(sim, b, at, charge * 1.2)
			b.pull = 0                               # what is left of it falls
			b.spin = 0.0
			b.falls = true
			continue
		b.age = 0.0
		b.pushed = 1
		b.facing = (c.hand_pos() + c.aim * c.aim_distance - b.pos).normalized()
		b.vel = b.facing * SpellSim.PUSH_SPEED
	if sent:
		sim.events.append({type = "release", caster = c.index})


## Whoever this mage points at.
static func aimed_at(sim: SpellSim, c: Caster, within: float) -> Target:
	var best: Target = null
	var most := 0.985
	for t in sim.targets:
		if t.owner == c.index:
			continue
		var to := t.center() - c.hand_pos()
		var d := to.length()
		if d < within and c.aim.dot(to / maxf(d, 0.01)) > most:
			most = c.aim.dot(to / maxf(d, 0.01))
			best = t
	return best


# --- what it is after ------------------------------------------------------

static func place(it: RefCounted) -> Vector3:
	return it.center() if it is Target else it.pos


## The nearest thing that is not its mage's, and rather what is unlike it: cold
## magic wants something hot, charge wants something wet.
static func prey(sim: SpellSim, b: SpellBody, within: float) -> RefCounted:
	var mage := sim.casters[b.caster].body
	if b.lives() and mage != null and mage.beaten():      # its will was theirs
		return null
	var best: RefCounted = null
	var least := INF
	var own := b.skin()
	var live := b.volts() > 0.35
	for t in sim.targets:
		if t.owner == b.caster or b.pierced.has(t.index) or t.beaten():
			continue
		var d := t.distance(b.pos)
		if d > within:
			continue
		var score := maxf(d, 0.3) / (1.0 + LIKES * (absf(own - t.temp) + (0.6 * t.wet if live else 0.0)))
		if score < least:
			least = score
			best = t
	if sim.casters.size() > 1 and not (b.bound() or b.wills()):      # what stays with you does not guard you
		for o in sim.world:
			if o.caster == b.caster or o.dead or o.planted or o.streams or o.splinter:
				continue
			var d := o.pos.distance_to(b.pos)
			if d > within:
				continue
			var score := maxf(d, 0.3) / (0.6 + LIKES * absf(own - o.skin()))
			if score < least:
				least = score
				best = o
	return best


# --- letting go of what it holds -------------------------------------------

## Lets one piece out towards whatever comes near. Nothing is made here: a piece is
## a part of what is inside.
static func let_go(sim: SpellSim, b: SpellBody, dt: float) -> void:
	b.throw_clock += dt * b.hurry() * (ON_ITS_OWN if b.wills() and not b.bound() else 1.0) / (maxi(1, sim.casters[b.caster].spirits) if b.lives() else 1)
	if b.throw_clock < THROW_BEAT or b.age < SpellSim.ARMING:
		return
	var it := prey(sim, b, THROW_REACH)
	if it == null:
		return
	b.throw_clock = 0.0
	var from := b.pos + Vector3(0, 1.2 if not b.is_shell and b.is_field() else 0.0, 0)
	var to := place(it)
	var k := b.kids[0]
	for o in b.kids:
		if o.total_mana() > k.total_mana():
			k = o
	sim.events.append({type = "acts", from = from, to = to, state = k.main_state(), caster = b.caster})
	if not k.is_shell and k.volts() > 0.35:          # charge does not need to be thrown
		var spent := minf(k.charge, maxf(0.6, k.charge * 0.2))
		k.charge -= spent
		zap(sim, b, it, spent)
		if k.volts() < 0.36:
			b.kids.erase(k)
			b.kids.append_array(k.kids)
			sim._give_back(b.pos, k.bulk())
			b.opened = b.is_shell and b.kids.is_empty()
		return
	var all := k.total_mana()
	var part := maxf(2.0, all * 0.25) if k.is_shell else maxf(0.6, all * 0.17)
	var piece := k
	if part < all * 0.8:
		piece = k.slice(part / all, true)
	else:
		b.kids.erase(k)
		b.opened = b.is_shell and b.kids.is_empty()      # that was the last of it
	var shot := piece
	if not piece.is_shell:                          # loose, it would be gone before it arrives
		sim._give_back(from, piece.bulk() * THROW_WASTE)
		piece.scale_by(1.0 - THROW_WASTE)
		if piece.state == SpellBody.State.ICE:
			piece.splinter = true
			piece.holes = 1
		else:
			var inside: Array[SpellBody] = [piece]
			shot = SpellBody.shell(inside, 1.5)
	shot.give_to(b.caster, b.cast_id)
	shot.free = true
	shot.age = 0.0
	shot.pos = from
	if it is SpellBody:                              # it flies too
		to += it.vel * it.tempo * it.here * minf(to.distance_to(from) / SHOT_SPEED, 0.8)
	shot.facing = (to - from).normalized()
	shot.vel = shot.facing * SHOT_SPEED
	shot.pushed = maxi(shot.pushed, 1)
	sim._made.append(shot)


## Loose charge that stays with someone jumps to whoever comes near, a little at a
## time, and to others of its kind.
static func crackle(sim: SpellSim, b: SpellBody, dt: float) -> void:
	b.clock += dt * b.hurry()
	if sim.step_count % LINK_EVERY == 0:             # its own beat, or it would spark without a pause
		link(sim, b)
	if b.clock < 1.3 or b.age < SpellSim.ARMING:
		return
	var c := sim.casters[b.caster]
	var it: RefCounted = aimed_at(sim, c, CRACKLE_REACH * 1.5) if b.holder == null else null
	if it == null:
		it = prey(sim, b, CRACKLE_REACH)
	if it == null:
		return
	b.clock = 0.0
	var spent := minf(b.charge, maxf(0.6, b.charge * 0.25))
	b.charge -= spent
	zap(sim, b, it, spent)


## Lightning from one thing to another. From a person it leaps on.
static func zap(sim: SpellSim, b: SpellBody, it: RefCounted, power: float) -> void:
	var to := place(it)
	sim.events.append({type = "arc", from = b.pos, to = to, power = power})
	if it is SpellBody:
		sim._wash(it, SpellBody.State.BOLT, power)
		if it.is_shell:
			sim._crack(it, power * 0.6)
		return
	var t: Target = it
	sim._strike(t, SpellBody.State.BOLT, power * 0.6, b.pos, b.cast_id)
	t.shove(Vector3(0, 1.6, 0))
	sim._leap(to, power * (0.8 if t.wet > 0.05 else 0.5), b.size, b.cast_id, {t.index: true})


## Two charged things of one mage near each other: charge jumps between them, and
## whoever stands in the way is struck.
static func link(sim: SpellSim, b: SpellBody) -> void:
	if b.volts() < 0.35:
		return
	for o in sim.world:
		if o.id <= b.id or o.caster != b.caster or o.dead or o.is_shell or o.volts() < 0.35 or not (o.planted or o.bound()):
			continue
		if o.pos.distance_to(b.pos) > FENCE_REACH:
			continue
		var up := Vector3(0, 0.6 if b.planted else 0.0, 0)
		var from := b.pos + up
		var to := o.pos + (Vector3(0, 0.6, 0) if o.planted else Vector3.ZERO)
		sim.events.append({type = "arc", from = from, to = to, power = 0.5, quiet = true})
		for t in sim.targets:
			if t.owner != b.caster and t.distance(on_line(from, to, t.center())) < 0.4:
				b.charge = maxf(0.0, b.charge - 0.25)
				o.charge = maxf(0.0, o.charge - 0.25)
				sim._strike(t, SpellBody.State.BOLT, 0.8, from, b.cast_id)
				t.shove(Vector3(0, 1.4, 0))


static func on_line(from: Vector3, to: Vector3, p: Vector3) -> Vector3:
	var way := to - from
	return from + way * clampf((p - from).dot(way) / maxf(way.length_squared(), 0.0001), 0.0, 1.0)


## What is drawn to someone goes where they go: round them if it turns, beside them
## if not.
static func follow(sim: SpellSim, b: SpellBody, dt: float) -> void:
	if b.holder != null and (b.holder.dead or b.holder.opened):
		b.holder = null                            # then its mage is the next one to draw it
		b.held_at = Vector3.INF
	var c := sim.casters[b.caster]
	var middle := c.pos
	var ring := RING
	var high := RING_HIGH
	var along := Vector3.ZERO
	if b.holder != null:
		middle = b.holder.pos
		if b.held_at != Vector3.INF:               # a whirlwind takes along what it carries
			b.pos += middle - b.held_at
			along = (middle - b.held_at) / maxf(dt, 0.0001)
		b.held_at = middle
		ring = 1.0 if not b.holder.is_field() else b.holder.reach() + 0.45
		high = 0.1 if not b.holder.is_field() else 1.2 - middle.y
	var goal := Vector3.ZERO
	if b.spin != 0.0:
		b.angle += (1.7 + b.spin) * dt
		goal = middle + Vector3(cos(b.angle) * ring, high + 0.12 * sin(b.angle * 2.0), sin(b.angle) * ring)
		b.facing = Vector3(-sin(b.angle), 0, cos(b.angle))
	else:
		if b.beat == 0:
			b.prey = prey(sim, b, THROW_REACH * 1.4)
		var side := (1.0 if absf(fposmod(b.angle, 4.8) - 2.4) > 1.2 else -1.0) * (1.05 + 0.5 * fposmod(b.angle * 0.21, 1.0))
		goal = middle + Vector3(0, high - 0.2, -1.9).rotated(Vector3.UP, (c.yaw if b.holder == null else 0.0) - side)      # not before your eyes
		if b.prey != null:
			var to := place(b.prey) - middle
			to.y = 0.0
			b.facing = b.facing.lerp((place(b.prey) - b.pos).normalized(), 1.0 - exp(-6.0 * dt)).normalized()
		else:
			b.facing = b.facing.lerp(c.aim, 1.0 - exp(-4.0 * dt)).normalized()
	var there := in_hall(sim, goal)                 # with a wall beside you it goes over your head
	var way := there + Vector3(0, 0.7 * there.distance_to(goal), 0) - b.pos
	if b.holder != null:
		b.vel = (way * CARRIED).limit_length(FOLLOW_PACE)
	else:                                          # close by it keeps up, from far away it takes its time
		b.vel = (way * FOLLOWS).limit_length(clampf(way.length(), 5.0, FOLLOW_PACE))
	b.pos += way.limit_length(b.vel.length() * dt)
	b.vel += along
	b.pos.y = clampf(b.pos.y, 0.5, 6.0)
	keep_clear(sim, b)


## Sent away: it flies off, finds somebody and hangs about near them.
static func roam(sim: SpellSim, b: SpellBody, dt: float) -> void:
	if b.beat == 0:
		b.prey = prey(sim, b, 40.0)
	var pace := ROAM_PACE * b.pushed
	var want := Vector3.ZERO
	if b.age < 0.3:
		want = b.facing * pace
	elif b.prey != null:
		var at := place(b.prey)
		var side := b.pos - at
		side.y = 0.0
		side = side.normalized().rotated(Vector3.UP, 0.14 * b.turns) if side.length() > 0.1 else Vector3.RIGHT
		var goal := in_hall(sim, at + side * ROAM_NEAR + Vector3(0, 0.9, 0))
		if Vector2(goal.x - b.pos.x, goal.z - b.pos.z).length() < 0.3:      # the wall is in the way: back again
			b.turns = -b.turns
		want = (goal - b.pos).limit_length(1.0) * pace
		b.facing = b.facing.lerp((at - b.pos).normalized(), 1.0 - exp(-6.0 * dt)).normalized()
	b.vel = b.vel.lerp(want, 1.0 - exp(-4.0 * dt))
	b.pos += b.vel * dt
	b.pos.y = clampf(b.pos.y, 0.5, 4.0)
	keep_clear(sim, b)


## What stays with somebody goes round columns, and does not hide in a wall.
static func keep_clear(sim: SpellSim, b: SpellBody) -> void:
	b.pos = in_hall(sim, b.pos)
	for p in sim.pillars:
		var away := Vector2(b.pos.x - p.x, b.pos.z - p.y)
		if away.length() < p.z + 0.5:
			away = away.normalized() * (p.z + 0.5)
			b.pos.x = p.x + away.x
			b.pos.z = p.y + away.y


static func in_hall(sim: SpellSim, p: Vector3) -> Vector3:
	var low := sim.bounds.position + Vector3(0.6, 0, 0.6)
	var high := sim.bounds.end - Vector3(0.6, 0, 0.6)
	return Vector3(clampf(p.x, low.x, high.x), p.y, clampf(p.z, low.z, high.z))


# --- beams and waves -------------------------------------------------------

## A beam runs through your hands. Whatever you say next, it ends.
static func stop_beams(sim: SpellSim, c: Caster) -> void:
	for b in sim.world:
		if b.streams and b.caster == c.index and not b.dead:
			b.dead = true
			sim._give_back(b.pos, b.bulk())



static func stream(sim: SpellSim, b: SpellBody, dt: float) -> void:
	var c := sim.casters[b.caster]
	if c.body != null and (c.body.beaten() or c.stuck()):      # frozen, or off its feet
		b.dead = true
		sim._give_back(b.pos, b.bulk())
		return
	b.pos = c.hand_pos()
	b.facing = c.aim
	var wide := 0.22 * b.size
	b.line = clear_way(sim, b.pos, c.aim, BEAM_LONG + BEAM_PER_PUSH * b.pushed)
	b.clock += dt
	if b.clock < BEAM_BEAT:
		return
	b.clock -= BEAM_BEAT
	var piece := b.take_out(minf(1.0, b.flow * BEAM_BEAT / maxf(b.bulk(), 0.001)))
	var powers := Laws.powers(piece)
	var sum := 0.0
	for p in powers:
		sum += p
	var end := b.pos + c.aim * b.line
	for o in sim.casters:                          # a shield stops it as long as it lasts
		if o.index != b.caster and Shield.between(o, b.pos, end):
			var at := Shield.middle(o)
			if Shield.take(sim, o, Shield.force_of(piece) * BEAM_BITE, at, b.cast_id, b.state) <= 0.0:
				b.line = b.pos.distance_to(at)
				end = b.pos + c.aim * b.line
	for t in sim.targets:
		if t.owner == b.caster:
			continue
		var at := on_line(b.pos, end, t.center())
		if t.distance(at) < wide:
			sim._strike_all(t, powers, BEAM_BITE / b.size, b.pos, b.cast_id, true, true)
			t.shove(c.aim * Vector3(1, 0.2, 1) * (0.9 if b.water + b.steam > 0.1 * b.bulk() or b.state == SpellBody.State.RAW else 0.3) * sqrt(piece.bulk()) * 1.6)
	for o in sim.world:
		if o.dead or o == b or o.streams or o.caster == b.caster and not o.planted:
			continue
		var at := on_line(b.pos, end, o.pos)
		if at.distance_to(o.pos) > wide + 0.35 + (o.reach() * 0.7 if o.planted else 0.0):
			continue
		sim._wash(o, b.state, sum * 0.8)
		if o.caster != b.caster:
			if o.is_shell:
				sim._crack(o, sum * 0.6)
			if not o.planted and not o.bound():
				o.vel += c.aim * 1.3
	sim._give_back(end, piece.bulk())
	if b.bulk() < 0.05:
		b.dead = true
		sim._give_back(end, b.bulk())


## How far you can see from here before a pillar, a wall or ice is in the way.
static func clear_way(sim: SpellSim, from: Vector3, way: Vector3, most: float) -> float:
	var at := 0.4
	while at < most:
		var p := from + way * at
		if p.y < 0.05 or not sim.bounds.has_point(p):
			return at
		for c in sim.pillars:
			if Vector2(p.x - c.x, p.z - c.y).length_squared() < c.z * c.z:
				return at
		for w in sim.solids:
			if not w.dead and w.covers(p) and p.y < w.tall():
				chip(sim, w, 0.03)
				return at
		at += 0.3
	return most


## A wave goes through everything in its way once, and takes it along.
static func sweep(sim: SpellSim, b: SpellBody) -> void:
	var way := Vector3(b.vel.x, 0, b.vel.z)
	if way.length() < 0.5:
		return
	way = way.normalized()
	b.facing = way
	var half := wave_half(b)
	for t in sim.targets:
		if t.owner == b.caster or b.pierced.has(t.index) or t.pos.y > 1.6 or not _in_wave(b.pos, way, half, t.pos):
			continue
		b.pierced[t.index] = true
		sim._strike_all(t, Laws.powers(b), WAVE_BITE / sqrt(b.size), b.pos, b.cast_id)
		t.shove(way * (4.0 + b.vel.length() * 0.5) + Vector3(0, 2.0, 0))
		sim._give_back(b.pos, b.bulk() * 0.15)
		b.scale_by(0.85)


static func sweep_magic(sim: SpellSim, b: SpellBody) -> void:
	var way := Vector3(b.vel.x, 0, b.vel.z).normalized()
	var half := wave_half(b)
	for o in sim.world:
		if o.caster == b.caster or o.dead or o.streams or b.pierced.has(-o.id) or o.pos.y > 2.4 or not _in_wave(b.pos, way, half, o.pos):
			continue
		b.pierced[-o.id] = true
		sim._wash(o, b.state, b.bulk())
		if o.is_shell:
			sim._crack(o, b.bulk() * 0.5)
		if not (o.planted or o.bound()):
			o.vel = o.vel.lerp(b.vel, clampf(b.bulk() / (b.bulk() + o.total_mana()), 0.0, 0.8))
		sim._give_back(b.pos, b.bulk() * 0.2)
		b.scale_by(0.8)


static func wave_half(b: SpellBody) -> float:
	return (0.30 + 0.14 * sqrt(maxf(b.bulk(), 0.0))) * b.size


static func _in_wave(at: Vector3, way: Vector3, half: float, p: Vector3) -> bool:
	var to := p - at
	return absf(to.x * way.x + to.z * way.z) < 0.5 and absf(to.x * -way.z + to.z * way.x) < half + 0.3


# --- things that stand -----------------------------------------------------

## It comes out of the ground under your feet.
static func erupt(sim: SpellSim, b: SpellBody) -> void:
	sim.events.append({type = "risen", pos = b.pos, id = b.id, state = b.state, tall = b.tall(), cast_id = b.cast_id})
	var flat := Vector3(b.facing.x, 0, b.facing.z)
	b.facing = flat.normalized() if flat.length() > 0.05 else Vector3.FORWARD
	for t in sim.targets:
		if t.owner == b.caster or not b.covers(t.pos, 0.3):
			continue
		sim._strike_all(t, Laws.powers(b), 0.35, b.pos, b.cast_id)
		t.shove(Vector3(0, 3.5 + 1.5 * b.rise, 0) + (t.pos - b.pos) * Vector3(2, 0, 2))


## A standing curtain changes the magic that goes through it.
static func veil(sim: SpellSim, b: SpellBody, dt: float) -> void:
	if b.is_solid() or b.state == SpellBody.State.RAW:
		return
	for o in sim.world:
		if o.dead or o == b or o.planted or o.bound() or o.splinter or o.streams or o.pos.y > b.tall() or not b.covers(o.pos, 0.2):
			continue
		sim._wash(o, b.state, sqrt(b.bulk()) * 30.0 * dt)
		if o.caster != b.caster and o.is_shell:
			sim._crack(o, sqrt(b.bulk()) * 2.0 * dt)


## Takes a piece out of an ice wall.
static func chip(sim: SpellSim, w: SpellBody, by: float) -> void:
	sim._give_back(w.pos, minf(by, w.bulk()))
	w.spend(by)
	if w.bulk() < 0.3:
		sim._give_back(w.pos, w.bulk())
		w.dead = true
		sim.events.append({type = "broken", pos = w.pos + Vector3(0, 0.8, 0), what = "wall", cast_id = w.cast_id})


# --- time ------------------------------------------------------------------

## A pull also bends time: things run slower round it, and faster inside it (see
## SpellBody.hurry). It takes a heavy thing that pulls and turns to feel much of it.
static func slows(b: SpellBody) -> float:
	return 1.0 / (1.0 + BENDS * b.pull * sqrt(b.total_mana()) * (1.0 + absf(b.spin)))


static func bend_time(sim: SpellSim, dt: float) -> void:
	for o in sim.world:
		o.here = 1.0
	for c in sim.casters:
		c.tempo = c.body.tempo if c.body != null else 1.0
	for b in sim.world:
		if b.pull == 0 or b.dead:
			continue
		var slow := slows(b)
		if slow > 0.97:
			continue
		var r := SpellSim.pull_reach(b)
		for o in sim.world:
			if o.cast_id != b.cast_id and not o.dead and o.pos.distance_squared_to(b.pos) < r * r:
				o.here = maxf(o.here * slow, 0.2)
		for t in sim.targets:
			if t.distance(b.pos) < r and t.tempo > slow:
				t.tempo = move_toward(t.tempo, slow, dt * 2.5)
		for c in sim.casters:
			if c.body == null and c.pos.distance_to(b.pos) < r:
				c.tempo *= slow
