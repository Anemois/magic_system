class_name SpellSim
extends RefCounted
## The laws of magic. No nodes, no graphics, no randomness: the same words at
## the same times always give the same spell. Everything visual reads `events`.
##
## Units are metres and seconds. -Z is forward for things held in the hand.

const HZ := 120
const DT := 1.0 / HZ
const FIELD_EVERY := 4                     # steps between checks of things on each other

# Heat uses whole numbers so every PC agrees. See Words.HEAT for what words add.
const HEAT_LIMIT := 1800
const HEAT_COOL := 20                      # lost per step while standing
const HEAT_COOL_MOVING := 15
const HEAT_SHOCK := 840                    # extra, when you add heat too soon after a chill
const HEAT_PER_PIECE := 40                 # splitting into many pieces is harder
const HEAT_DASH := 300
const CHILL_STEPS := 24                    # a chill cools for 0.20 s
const CHILL_FORGIVE := 3                   # the last 0.03 s are forgiven
const SNUFF_BELOW := 360                   # chilling a spell this cool puts loose fire out
const BRACE_BONUS: Array[int] = [360, 240, 160, 100, 60]

const HELD_CALM := 0.25                    # hands steady a spell: everything in them ages this fast
const GATHER_MANA := 4.0
const CHILL_MANA_COST := 0.1
const SHELL_STRENGTH := 3.0
const BRACE_STRENGTH := 1.0                # Brace thickens the outer shells
const CHILL_RELIEF := 0.4                  # Chill lets this much pressure out
const PUSH_SPEED := 7.5
const LIFT_SPEED := 6.4
const SPLIT_SPEED := 0.375
const ECHO_GAP := 0.3
const SMALLEST := 0.25                     # nothing splits below this much mana
const GRAVITY := 9.8

# Mana lost per second when loose, by state: raw, fire, ice, lightning, steam
const LOOSE_DRAIN: Array[float] = [0.5, 3.0, 0.2, 1.6, 2.0]
const WHIRL_DRAIN := 0.22                  # a whirl keeps itself together
const PLANTED_DRAIN := 0.25
const WHIRL_LEAST_DRAIN := 0.35            # even ice cannot spin for ever
const FIELD_COST := 0.22                   # whirls and patches spend this much mana per harm done
const FALL_BONUS := 0.11                   # extra force per m/s of falling speed
const WHIRL_SPEED := 0.45                  # and drags along the floor
const SEALED_BURN := 0.3
const SEALED_PRESSURE: Array[float] = [0.0, 0.34, 0.0, 0.12, 0.5]
const STEAM_PRESSURE := 0.9                # at once, per mana, when fire and ice meet in a shell

const LEAP_REACH := 4.5
const LEAP_NEAR := 2.8                     # how close flying lightning must pass
const SENSE_REACH := 1.8
const ARMING := 0.25                       # seconds before a sensing thing is awake
const JET_EVERY := 0.10
const JET_MANA := 0.5
const JET_SPEED := 6.0
const ORBIT_RADIUS := 1.35
const MAX_HAND := 32
const MAX_WORLD := 72                      # keeps every PC smooth; the thinnest pieces go first

var casters: Array[Caster] = [Caster.new()]
var targets: Array[Target] = []
var pillars: Array[Vector3] = []           # x, z and radius: things break on them
var bounds := AABB(Vector3(-13, -1, -23), Vector3(26, 30, 46))
var world: Array[SpellBody] = []
var step_count := 0

## Filled during say(), release() and step(). The view empties it.
var events: Array[Dictionary] = []

## Switches off the newer balance rules, to compare with the first prototype.
var classic := false


func time() -> float:
	return step_count * DT


# --- casting ---------------------------------------------------------------

func say(word: Words.Id, who := 0) -> void:
	var c := casters[who]
	if word == Words.Id.CHILL:
		_say_chill(c)
		return
	_apply(word, c)
	var shocked := c.chill > CHILL_FORGIVE and not c.hand.is_empty()
	if shocked:
		c.heat += HEAT_SHOCK
	c.heat += Words.HEAT[word]
	if word == Words.Id.SPLIT and not classic:
		c.heat += HEAT_PER_PIECE * c.hand.size()
	events.append({type = "word", word = word, shocked = shocked, caster = who})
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


## Lets the spell go. With empty hands, sends off whatever circles the caster.
func release(who := 0) -> void:
	var c := casters[who]
	if c.hand.is_empty():
		_send_orbiting(c)
	else:
		events.append({type = "release", caster = who})
	var n := 0
	for b in c.hand:
		if b.orbits:
			b.angle = n * TAU / maxi(c.hand.size(), 1)
			n += 1
		if b.wait > 0.0:
			c.waiting.append(b)
		else:
			_launch(b, c)
	c.hand = []
	c.heat = 0
	c.chill = 0
	c.braces = 0
	c.bonus = 0
	c.drop = false


func dash(who := 0) -> void:
	casters[who].heat += HEAT_DASH
	if casters[who].heat > casters[who].limit() and not casters[who].hand.is_empty():
		_overheat(casters[who], -1, false)


func _launch(b: SpellBody, c: Caster) -> void:
	var turn := Basis.looking_at(c.aim, Vector3.UP if absf(c.aim.y) < 0.99 else Vector3.RIGHT)
	_turn_all(b, turn)
	b.facing = c.aim
	b.pos = c.hand_pos() if not classic else b.pos
	b.caster = c.index
	b.age = 0.0
	world.append(b)
	_make_room()


## Contents keep their own speeds, so they must turn with the aim too.
func _turn_all(b: SpellBody, turn: Basis) -> void:
	b.vel = turn * b.vel
	b.facing = turn * Vector3.FORWARD
	for k in b.kids:
		_turn_all(k, turn)


func _send_orbiting(c: Caster) -> void:
	var sent := false
	for b in world:
		if b.orbits and b.caster == c.index:
			b.orbits = false
			b.age = 0.0
			b.facing = (c.hand_pos() + c.aim * c.aim_distance - b.pos).normalized()
			b.vel = b.facing * maxf(b.vel.length(), PUSH_SPEED)
			sent = true
	if sent:
		events.append({type = "release", caster = c.index})


func _apply(word: Words.Id, c: Caster) -> void:
	var hand := c.hand
	match word:
		Words.Id.GATHER:
			if hand.size() < MAX_HAND:
				var b := SpellBody.mote(GATHER_MANA)
				b.pos = c.hand_pos()
				b.cast_id = c.cast_id
				b.caster = c.index
				hand.append(b)
		Words.Id.KINDLE:
			_change_state(hand, SpellBody.State.FIRE, SpellBody.State.ICE)
		Words.Id.FREEZE:
			_change_state(hand, SpellBody.State.ICE, SpellBody.State.FIRE)
		Words.Id.CHARGE:
			_change_state(hand, SpellBody.State.BOLT, SpellBody.State.STEAM)
		Words.Id.BRACE:
			c.bonus += BRACE_BONUS[mini(c.braces, BRACE_BONUS.size() - 1)]
			c.braces += 1
			for b in hand:
				if b.is_shell:
					b.strength += BRACE_STRENGTH
		Words.Id.FUSE:
			c.hand = _fuse(hand)
		Words.Id.SLOW:
			for b in hand:
				b.tempo = maxf(b.tempo * 0.6, 0.13)
		Words.Id.HASTE:
			for b in hand:
				b.tempo = minf(b.tempo * 1.5, 3.4)
		Words.Id.SHELL:
			if not hand.is_empty():
				var b := SpellBody.shell(hand, SHELL_STRENGTH)
				b.pos = c.hand_pos()
				b.cast_id = c.cast_id
				b.caster = c.index
				b.wait = hand[0].wait
				c.hand = [b]
		Words.Id.PIERCE:
			for b in hand:
				b.holes = mini(b.holes + 1, 4)
		Words.Id.SENSE:
			for b in hand:
				b.senses = true
		Words.Id.DELAY:
			for b in hand:
				b.bounce_time += 1.0
		Words.Id.DRINK:
			for b in hand:
				b.drinks = true
		Words.Id.PUSH:
			for b in hand:
				b.vel.z -= PUSH_SPEED
		Words.Id.LIFT:
			for b in hand:
				b.vel.y += LIFT_SPEED
				b.falls = true
		Words.Id.SPIN:
			for b in hand:
				b.spin += 1.0
		Words.Id.SEEK:
			for b in hand:
				b.seek = minf(b.seek + 1.0, 4.0)
		Words.Id.ROOT:
			for b in hand:
				b.roots = true
				b.falls = true
		Words.Id.ORBIT:
			for b in hand:
				b.orbits = true
		Words.Id.PULL:
			for b in hand:
				b.pull = minf(b.pull + 1.0, 4.0)
		Words.Id.SPLIT:
			c.hand = _halve(hand, false)
		Words.Id.ECHO:
			c.hand = _halve(hand, true)
		Words.Id.WIDEN:
			for b in hand:
				b.size = minf(b.size * 1.6, 3.4)


## `melts` is the opposite state, which turns back into plain mana.
func _change_state(hand: Array[SpellBody], to: SpellBody.State, melts: SpellBody.State) -> void:
	for b in hand:
		if b.is_shell:
			continue
		if b.state == melts:
			b.state = SpellBody.State.RAW
		else:
			b.state = to


func _halve(hand: Array[SpellBody], in_time: bool) -> Array[SpellBody]:
	var out: Array[SpellBody] = []
	var latest := 0.0
	for b in hand:
		latest = maxf(latest, b.wait)
	var room := MAX_HAND - hand.size()
	var refused := false
	for b in hand:
		var mana := b.total_mana()
		if not classic and (mana * 0.5 < SMALLEST or room <= 0):
			out.append(b)
			refused = true
			continue
		room -= 1
		var first := b.half()
		var second := b.half()
		if in_time:
			second.wait += latest + ECHO_GAP
		else:
			var speed := SPLIT_SPEED * sqrt(mana)
			first.vel.x -= speed
			second.vel.x += speed
		out.append(first)
		out.append(second)
	if refused:
		events.append({type = "too_small"})
	return out


## Loose things melt together by state, and shells into one shell.
func _fuse(hand: Array[SpellBody]) -> Array[SpellBody]:
	var out: Array[SpellBody] = []
	for b in hand:
		var joined := false
		for o in out:
			if o.is_shell == b.is_shell and (b.is_shell or o.state == b.state):
				o.blend(b)
				joined = true
				break
		if not joined:
			out.append(b)
	return out


func _say_chill(c: Caster) -> void:
	var snuffed := false
	if c.heat < SNUFF_BELOW:
		for b in c.hand:
			if not b.is_shell and b.state == SpellBody.State.FIRE:
				b.state = SpellBody.State.RAW
				snuffed = true
	c.chill = CHILL_STEPS
	for b in c.hand:
		if not b.is_shell:
			b.mana -= CHILL_MANA_COST
		elif not classic:
			b.pressure = maxf(0.0, b.pressure - CHILL_RELIEF)
	events.append({type = "word", word = Words.Id.CHILL, shocked = false, caster = c.index})
	if snuffed:
		events.append({type = "snuffed", cast_id = c.cast_id})


func _overheat(c: Caster, word: int, shocked: bool) -> void:
	c.broken_by = word
	var power := 0.0
	for b in c.hand:
		power += b.total_mana()
	c.hand = []
	events.append({type = "overheat", word = word, shocked = shocked, caster = c.index})
	_blast(SpellBody.State.FIRE, c.hand_pos(), power, 1.0, c.cast_id)
	c.drop = true


# --- time ------------------------------------------------------------------

func step() -> void:
	step_count += 1
	for c in casters:
		var cool := HEAT_COOL_MOVING if c.moving else HEAT_COOL
		c.heat = maxi(0, c.heat - (cool * 2 if c.chill > 0 else cool))
		c.chill = maxi(0, c.chill - 1)
		_step_hand(c)
		_step_waiting(c)
	if not classic:
		for t in targets:
			t.step(DT)
			_keep_inside(t)
	_step_world()
	if step_count % FIELD_EVERY == 0:
		_step_fields(DT * FIELD_EVERY)


func _keep_inside(t: Target) -> void:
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
	var calm := 1.0 if classic else HELD_CALM
	var kept: Array[SpellBody] = []
	var burst: Array[SpellBody] = []
	for b in c.hand:
		b.pos = c.hand_pos()
		_age(b, DT * calm, true)
		if b.opened:
			burst.append(b)
		elif not b.dead:
			kept.append(b)
	c.hand = kept
	for b in burst:
		events.append({type = "crack", pos = b.pos, in_hand = true, cast_id = b.cast_id})
		_open(b, false)


func _step_waiting(c: Caster) -> void:
	if c.waiting.is_empty():
		return
	var still: Array[SpellBody] = []
	for b in c.waiting:
		b.pos = c.hand_pos()
		b.wait -= DT
		_age(b, DT * HELD_CALM, true)
		if b.dead:
			continue
		if b.wait <= 0.0 or b.opened:
			b.wait = 0.0
			_launch(b, c)
			events.append({type = "echo", caster = c.index, pos = b.pos})
		else:
			still.append(b)
	c.waiting = still


## Loose things drain and sealed fire builds pressure.
func _age(b: SpellBody, dt: float, held := false) -> void:
	dt *= b.tempo
	if b.is_shell:
		_age_shell(b, dt)
		if b.pressure > b.strength:
			b.opened = true
		return
	var drain := LOOSE_DRAIN[b.state]
	if b.spin != 0.0:
		drain *= WHIRL_DRAIN
	elif b.planted:
		drain *= PLANTED_DRAIN
	b.mana -= (maxf(drain, WHIRL_LEAST_DRAIN) if b.spin != 0.0 else drain) * dt
	if b.mana <= 0.0:
		b.dead = true
		events.append({type = "faded", pos = b.pos, state = b.state, held = held, cast_id = b.cast_id})


func _age_shell(s: SpellBody, dt: float) -> void:
	_mix(s)
	var spilled: Array[SpellBody] = []
	var lost := false
	for k in s.kids:
		if k.is_shell:
			_age_shell(k, dt * k.tempo)
			if k.pressure > k.strength:
				k.dead = true
				lost = true
				spilled.append_array(k.kids)
				events.append({type = "inner_crack", id = s.id})
		else:
			var push := SEALED_PRESSURE[k.state]
			if push > 0.0:
				if k.state == SpellBody.State.FIRE:
					# A tiny sealed flame burns slowly, so a swarm of them can fly far.
					k.mana -= SEALED_BURN * dt * k.tempo * (1.0 if classic else minf(1.0, k.mana))
				if s.holes == 0:
					s.pressure += push * k.mana * dt * k.tempo
				if k.mana <= (0.0 if classic else 0.01):
					k.dead = true
					lost = true
					events.append({type = "starved", cast_id = s.cast_id})
	if lost:
		var alive: Array[SpellBody] = []
		for k in s.kids:
			if not k.dead:
				alive.append(k)
		alive.append_array(spilled)
		s.kids = alive


## Inside a shell, plain mana takes on what it touches, and fire and ice make steam.
func _mix(s: SpellBody) -> void:
	if s.kids.size() < 2:
		return
	var fire := 0.0
	var ice := 0.0
	var bolt := false
	var raw := false
	for k in s.kids:
		if k.is_shell:
			continue
		match k.state:
			SpellBody.State.FIRE: fire += k.mana
			SpellBody.State.ICE: ice += k.mana
			SpellBody.State.BOLT: bolt = true
			SpellBody.State.RAW: raw = true
	if raw and (fire > 0.0 or ice > 0.0 or bolt):
		var takes := SpellBody.State.FIRE if fire > 0.0 else (SpellBody.State.BOLT if bolt else SpellBody.State.ICE)
		for k in s.kids:
			if not k.is_shell and k.state == SpellBody.State.RAW:
				k.state = takes
	if fire > 0.0 and ice > 0.0:
		var both := minf(fire, ice)
		for k in s.kids:
			if k.is_shell:
				continue
			if k.state == SpellBody.State.FIRE:
				k.mana -= both * k.mana / fire
			elif k.state == SpellBody.State.ICE:
				k.mana -= both * k.mana / ice
		s.kids = s.kids.filter(func(k: SpellBody) -> bool: return k.is_shell or k.mana > 0.01)
		var steam := SpellBody.mote(both * 2.0)
		steam.state = SpellBody.State.STEAM
		steam.cast_id = s.cast_id
		steam.caster = s.caster
		s.kids.append(steam)
		if s.holes == 0:
			s.pressure += both * 2.0 * STEAM_PRESSURE
		events.append({type = "steam", pos = s.pos})


func _step_world() -> void:
	var moving := world
	world = []
	var breaking: Array[Array] = []
	for b in moving:
		if b.dead:
			continue
		b.age += DT
		var steady := b.orbits or (b.planted and b.is_shell)      # near you, or held by the ground
		_age(b, DT * HELD_CALM if steady else DT)
		if b.dead:
			continue
		if b.opened:
			breaking.append([b, false])
			continue
		_move(b)
		var touched := _touch(b)
		if b.bounce_time > 0.0:
			b.bounce_time -= DT * b.tempo
			if b.bounce_time <= 0.0:
				b.bounce_time = 0.0
				b.opened = true
		if b.opened:
			breaking.append([b, touched])
		elif not b.dead:
			world.append(b)
	for entry in breaking:
		var b: SpellBody = entry[0]
		var impact: bool = entry[1]
		if b.is_shell:
			events.append({type = "impact" if impact else "crack", pos = b.pos, in_hand = false, cast_id = b.cast_id})
		_open(b, impact)
	if world.size() > MAX_WORLD:
		_make_room()


func _move(b: SpellBody) -> void:
	var dt := DT * b.tempo
	if b.orbits:
		var c := casters[b.caster]
		b.angle += 2.7 * dt
		var ring := ORBIT_RADIUS * maxf(1.0, b.size * 0.8)
		b.pos = c.pos + Vector3(cos(b.angle) * ring, 1.15 + 0.12 * sin(b.angle * 2.0), sin(b.angle) * ring)
		return
	if b.planted:
		return
	if b.seek > 0.0:
		var t := _nearest(b.pos, 40.0, b.pierced)
		if t != null:
			var pace := maxf(b.vel.length(), 6.0)
			b.vel = b.vel.lerp((t.center() - b.pos).normalized() * pace, 1.0 - exp(-1.7 * b.seek * dt))
	if b.is_shell and b.spin != 0.0:
		b.vel = b.vel.rotated(Vector3.UP, b.spin * 0.38 * dt)
	if b.falls:
		b.vel.y -= GRAVITY * dt
	b.pos += b.vel * dt * (WHIRL_SPEED if b.is_whirl() else 1.0)
	b.angle += b.spin * 6.0 * dt


## Checks walls, pillars, the floor and targets. True if it struck something.
func _touch(b: SpellBody) -> bool:
	var whirl := b.is_whirl()
	var wide := 0.167 + 0.22 * (b.size - 1.0)

	if not b.orbits and not b.planted:
		var normal := Vector3.ZERO
		if b.pos.y < 0.2 and not classic:
			b.pos.y = 0.2
			if b.roots:
				b.planted = true
				b.vel = Vector3.ZERO
				events.append({type = "planted", pos = b.pos, id = b.id})
				return false
			if whirl:
				b.vel.y = 0.0
			elif b.falls or b.vel.y < 0.0:
				normal = Vector3.UP
		if normal == Vector3.ZERO and not bounds.has_point(b.pos):
			if classic:
				b.dead = true
				events.append({type = "gone", cast_id = b.cast_id})
				return false
			normal = _wall_normal(b.pos)
		if normal == Vector3.ZERO:
			for p in pillars:
				var away := Vector3(b.pos.x - p.x, 0.0, b.pos.z - p.y)
				if away.length() < p.z + wide * 0.6:
					normal = away.normalized()
					break
		if normal != Vector3.ZERO:
			if b.bounce_time > 0.0 or whirl:
				_bounce(b, normal)
			else:
				b.opened = true
				return true

	if whirl:
		return false
	for t in targets:
		if b.pierced.has(t.index) or t.distance(b.pos) >= wide:
			continue
		if b.bounce_time > 0.0:
			_bounce(b, Vector3(b.pos.x - t.pos.x, 0.1, b.pos.z - t.pos.z).normalized())
			if b.age > b.clock:                      # a knock, not a drill
				b.clock = b.age + 0.4
				_hurt(t, 0.15, b.pos, SpellBody.State.RAW, b.cast_id)
			return false
		if not b.is_shell and b.holes > 0:
			b.pierced[t.index] = true
			_strike(t, b.state, b.mana * 0.5 / b.size, b.pos, b.cast_id)
			b.mana *= 0.7
			continue
		if b.planted and not b.is_shell:
			continue                             # patches work through _step_fields
		b.opened = true
		return true
	return false


func _bounce(b: SpellBody, normal: Vector3) -> void:
	if b.vel.dot(normal) < 0.0:
		b.vel = b.vel.bounce(normal) * (0.72 if not b.is_whirl() else 1.0)
		b.pos += normal * 0.05
		if b.is_shell:
			events.append({type = "bounce", pos = b.pos})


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
	for b in world:
		if b.dead:
			continue
		var t := dt * b.tempo
		if b.pull > 0.0:
			_draw_in(b, t)
		if b.is_whirl():
			_whirl(b, t)
		elif b.planted and not b.is_shell:
			_patch(b, t)
		if b.is_shell and b.holes > 0:
			_jet(b, t, made)
		if b.state == SpellBody.State.BOLT and not b.is_shell and b.bounce_time <= 0.0 and not b.is_whirl() and not b.planted:
			if _nearest(b.pos, LEAP_NEAR * b.size, {}) != null:
				b.dead = true
				_leap(b.pos, b.mana, b.size, b.cast_id)
		if b.senses and b.age > ARMING and _nearest(b.pos, sense_reach(b), {}) != null:
			b.opened = true
	if made.size() > 0:
		world.append_array(made)
	_contacts()


## Loose magic that meets: it ignites, melts, cancels, merges or is swallowed.
func _contacts() -> void:
	var n := world.size()
	for i in n:
		var a := world[i]
		if a.dead:
			continue
		for j in range(i + 1, n):
			var b := world[j]
			if b.dead or (a.is_shell and b.is_shell and not a.drinks and not b.drinks):
				continue
			var gap := a.pos.distance_squared_to(b.pos)
			var near := 0.29
			if a.is_whirl():
				near = maxf(near, a.reach() * 0.5)
			if b.is_whirl():
				near = maxf(near, b.reach() * 0.5)
			if gap > near * near:
				continue
			if a.drinks or a.is_whirl() and not b.is_shell:
				if _swallow(a, b):
					continue
			if b.drinks or b.is_whirl() and not a.is_shell:
				if _swallow(b, a):
					break
			if a.is_shell or b.is_shell:
				continue
			if a.state == b.state:
				continue
			if a.state == SpellBody.State.RAW:
				a.state = b.state
			elif b.state == SpellBody.State.RAW:
				b.state = a.state
			elif (a.state == SpellBody.State.FIRE and b.state == SpellBody.State.ICE) or (a.state == SpellBody.State.ICE and b.state == SpellBody.State.FIRE):
				var both := minf(a.mana, b.mana)
				a.mana -= both
				b.mana -= both
				a.dead = a.mana <= 0.01
				b.dead = b.mana <= 0.01
				_blast(SpellBody.State.STEAM, a.pos.lerp(b.pos, 0.5), both * 2.0, 1.0, a.cast_id)


func _swallow(eater: SpellBody, food: SpellBody) -> bool:
	if food.orbits or (food.is_whirl() and not eater.drinks) or eater.total_mana() > 40.0:
		return false
	if eater.is_shell:
		food.vel = Vector3.ZERO
		var copy := food.half()
		copy.mana = food.mana
		copy.kids = food.kids
		copy.strength = food.strength
		copy.pressure = food.pressure
		eater.kids.append(copy)
	else:
		if food.is_shell:
			return false
		if eater.state == SpellBody.State.RAW:
			eater.state = food.state
		eater.mana += food.mana
	food.dead = true
	events.append({type = "swallowed", pos = food.pos})
	return true


## A whirl carries targets round and up with it, and does to them what it is made of.
func _whirl(b: SpellBody, dt: float) -> void:
	var r := b.reach()
	var turn := signf(b.spin) * (2.6 + 1.4 * absf(b.spin))
	var high := 1.0 + 0.28 * sqrt(b.mana) + 0.35 * absf(b.spin)
	var travel := b.vel * WHIRL_SPEED * b.tempo
	for t in targets:
		var to := Vector3(t.pos.x - b.pos.x, 0.0, t.pos.z - b.pos.z)
		var d := to.length()
		if d > r * 1.6 or t.pos.y > high + 1.5:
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
	var r := b.reach()
	b.clock += dt
	for t in targets:
		if Vector2(t.pos.x - b.pos.x, t.pos.z - b.pos.z).length() < r and t.pos.y < 0.4:
			_touch_field(t, b, dt)
	if b.state == SpellBody.State.BOLT and b.clock > 0.7:
		b.clock = 0.0
		var t := _nearest(b.pos, LEAP_REACH * 0.8 * b.size, {})
		if t != null:
			var spent := minf(b.mana, 0.8)
			b.mana -= spent
			_leap(b.pos + Vector3(0, 0.5, 0), spent * 2.0, b.size, b.cast_id)


## What a whirl or a patch does to a target inside it. Harm uses up its mana.
func _touch_field(t: Target, b: SpellBody, dt: float) -> void:
	var bite := (0.8 + 0.22 * b.mana) / b.size * dt
	match b.state:
		SpellBody.State.FIRE:
			bite *= 1.4
		SpellBody.State.ICE:
			t.frozen = maxf(t.frozen, 0.6)
			bite *= 0.45
		SpellBody.State.BOLT:
			bite = 0.0
			b.clock += dt
			if b.is_whirl() and b.clock > 0.45:
				b.clock = 0.0
				var spent := minf(b.mana, 0.6)
				b.mana -= spent
				_leap(b.pos + Vector3(0, 1.0, 0), spent * 2.0, b.size, b.cast_id)
		_:
			bite *= 0.06
	if bite > 0.0:
		b.mana -= bite * FIELD_COST
		_hurt(t, bite, b.pos, b.state, b.cast_id, true)


func _draw_in(b: SpellBody, dt: float) -> void:
	var r := (2.4 + 0.45 * sqrt(b.total_mana())) * b.size
	var force := 20.0 * b.pull
	for t in targets:
		var to := b.pos - t.pos
		to.y = 0.0
		var d := to.length()
		if d < r and d > 0.45:
			t.shove(to / d * force * (1.0 - d / r * 0.6) * dt)
	for o in world:
		if o == b or o.planted or o.orbits or o.dead:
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
		if not k.is_shell and (source == null or k.mana > source.mana):
			source = k
	if b.kids.is_empty():
		b.opened = true
		return
	if world.size() + made.size() >= MAX_WORLD:
		return
	var flying := b.vel.length() > 0.8 and not b.planted and not b.orbits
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
		made.append(whole)
		events.append({type = "echo", caster = b.caster, pos = whole.pos})
		return
	var drop := SpellBody.mote(minf(source.mana, JET_MANA))
	drop.state = source.state
	drop.cast_id = b.cast_id
	drop.caster = b.caster
	drop.size = b.size
	drop.tempo = 0.55
	drop.vel = dir * JET_SPEED / drop.tempo + (b.vel * 0.4 if flying else Vector3.ZERO)
	drop.pos = b.pos + dir * 0.35
	made.append(drop)
	source.mana -= JET_MANA
	if flying:
		b.vel -= dir * 0.75
	if source.mana <= 0.05:
		b.kids.erase(source)
		if b.kids.is_empty():
			b.opened = true


# --- opening ---------------------------------------------------------------

func _open(b: SpellBody, impact: bool) -> void:
	if b.is_shell:
		_spill(b, impact)
	elif not classic or b.state != SpellBody.State.RAW:
		_burst(b.state, b.pos, b.mana * _fall_force(b, impact), b.size, b.cast_id)


static func blast_radius(power: float, size: float) -> float:
	return (0.333 + 0.27 * sqrt(power)) * size


## A sensing thing waits until what it holds will reach.
static func sense_reach(b: SpellBody) -> float:
	var loose := b.mana
	for k in b.kids:
		if not k.is_shell and not k.holds_together():
			loose += k.mana
	return SENSE_REACH * b.size if loose <= 0.0 else minf(SENSE_REACH * b.size, blast_radius(loose, b.size) * 0.85)


## Things that drop on you from a height hit harder.
func _fall_force(b: SpellBody, impact: bool) -> float:
	return 1.0 + maxf(0.0, -b.vel.y) * FALL_BONUS if impact and b.falls else 1.0


## A shell opens: loose magic goes off, everything else is thrown outward.
func _spill(s: SpellBody, impact: bool) -> void:
	var n := s.kids.size()
	var kick := 0.833 + 1.875 * minf(1.0, s.pressure / s.strength) if n > 1 else 0.0
	var side := s.facing.cross(Vector3.UP).normalized()
	if side == Vector3.ZERO:
		side = Vector3.RIGHT
	var power: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
	var width := 0.0
	for i in n:
		var k := s.kids[i]
		if not k.is_shell and k.state != SpellBody.State.RAW and not k.holds_together():
			power[k.state] += k.mana
			width = maxf(width, k.size)
			continue
		var a := (i + 0.5) / n * TAU - PI / 2.0
		var out := s.facing * cos(a) + side * sin(a)
		k.pos = s.pos
		k.age = 0.0
		k.vel += out * kick * s.size
		if s.spin != 0.0:
			k.vel += Vector3(-out.z, 0.0, out.x) * s.spin * 3.0
		if not impact:
			k.vel += s.vel
		elif s.falls and k.falls:
			k.vel.y = maxf(k.vel.y, 2.0)
		if s.falls and not s.roots and not classic:
			k.falls = true                       # what falls out of a falling thing falls too
		world.append(k)
	for state in 5:
		if power[state] > 0.0:
			_burst(state, s.pos, power[state] * _fall_force(s, impact), maxf(width, 1.0) * s.size, s.cast_id)


func _burst(state: SpellBody.State, at: Vector3, power: float, size: float, cast: int) -> void:
	if state == SpellBody.State.BOLT:
		_leap(at, power, size, cast)
	else:
		_blast(state, at, power, size, cast)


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
		SpellBody.State.RAW:
			radius *= 0.7
	var hit: Array[int] = []
	for t in targets:
		var d := t.distance(at)
		if d < radius:
			hit.append(t.index)
			var away := t.center() - at
			away.y = 0.0
			t.shove((away.normalized() * force + Vector3(0, force * 0.55, 0)) * (1.0 - 0.5 * maxf(d, 0.0) / radius))
			_strike(t, state, power / size, at, cast)
	var burned: Array[int] = []
	if state != SpellBody.State.RAW:
		for c in casters:
			if c.hand_pos().distance_to(at) < radius + 0.167:
				burned.append(c.index)
				if state == SpellBody.State.FIRE:
					c.drop = true
	events.append({type = "blast", state = state, pos = at, power = power, radius = radius, hit = hit, burned = burned, cast_id = cast})
	for b in world:
		if b.dead:
			continue
		var away := b.pos - at
		var dist := away.length()
		if dist >= radius:
			continue
		if b.drinks:
			b.strength += power * 0.3
		elif b.is_shell:
			if state == SpellBody.State.ICE:
				b.pressure = maxf(0.0, b.pressure - power * 0.3)
			else:
				b.pressure += power * 0.12
		elif b.state == SpellBody.State.RAW and state != SpellBody.State.STEAM:
			b.state = state
		if dist > 0.02 and not b.planted and not b.orbits:
			b.vel += away / dist * 1.04 * (2.0 if state == SpellBody.State.STEAM else 1.0)


## Lightning jumps from target to target, losing half each time.
func _leap(at: Vector3, power: float, size: float, cast: int) -> void:
	var from := at
	var seen := {}
	var jumps := 0
	while power >= 0.2 and jumps < 8:
		var t := _nearest(from, LEAP_REACH * size, seen)
		if t == null:
			break
		seen[t.index] = true
		var to := t.center() + Vector3(0, 0.1, 0)
		events.append({type = "arc", from = from, to = to, power = power})
		_strike(t, SpellBody.State.BOLT, power * 0.6, from, cast)
		t.shove(Vector3(0, 1.6, 0))
		from = to
		power *= 0.5
		jumps += 1
	# Loose plain mana near the path becomes lightning too.
	for b in world:
		if not b.dead and not b.is_shell and b.state == SpellBody.State.RAW and b.pos.distance_to(at) < LEAP_NEAR * size:
			b.state = SpellBody.State.BOLT
	if jumps == 0:
		events.append({type = "spark", pos = at, power = power})


func _strike(t: Target, state: SpellBody.State, power: float, from: Vector3, cast: int) -> void:
	if state == SpellBody.State.ICE:
		t.frozen = maxf(t.frozen, 1.2 + power * 0.35)
		power *= 0.6
	elif state == SpellBody.State.STEAM:
		power *= 0.25
	elif state == SpellBody.State.RAW:
		power *= 0.15
	elif state == SpellBody.State.FIRE and t.frozen > 0.0:
		t.frozen = 0.0
	_hurt(t, power, from, state, cast)


func _hurt(t: Target, power: float, from: Vector3, state: SpellBody.State, cast: int, slow := false) -> void:
	events.append({type = "hurt", target = t.index, power = power, from = from, state = state, cast_id = cast, slow = slow})


func _nearest(p: Vector3, within: float, skip: Dictionary) -> Target:
	var best: Target = null
	for t in targets:
		if skip.has(t.index):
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
		events.append({type = "faded", pos = world[least].pos, state = SpellBody.State.RAW, held = false, cast_id = world[least].cast_id, crowded = true})
		world.remove_at(least)
