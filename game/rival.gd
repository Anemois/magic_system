class_name Rival
extends RefCounted
## The opponent. It has the same words, the same heat, the same laws and the same
## thin air as you. It sees what is in the room, decides, and says words one at a
## time. The stronger ones are quicker, aim better and dodge more, nothing else.

const LEVELS: Array[Dictionary] = [
	{name = "Apprentice", gap = 0.62, wobble = 0.16, rest = Vector2(1.6, 2.9), aim = 0.10, lead = 0.3, sees = 0.58, dodges = 0.25, counters = 0.15, slips = 0.05, pace = 0.72, tricks = 0, learns = false},
	{name = "Adept", gap = 0.45, wobble = 0.07, rest = Vector2(0.6, 1.4), aim = 0.045, lead = 0.75, sees = 0.34, dodges = 0.60, counters = 0.60, slips = 0.01, pace = 0.88, tricks = 1, learns = false},
	{name = "Master", gap = 0.37, wobble = 0.04, rest = Vector2(0.25, 0.8), aim = 0.022, lead = 1.0, sees = 0.22, dodges = 0.72, counters = 0.90, slips = 0.0, pace = 1.0, tricks = 2, learns = true},
]

## What it knows. `from` and `to` are the distances it is good at, `wants` what
## it is good against, `level` who may use it. `free` ones need no aim.
const SPELLS: Array[Dictionary] = [
	{spell = "GKSP", from = 3.0, to = 12.0, worth = 1.0, level = 0},
	{spell = "GZSP", from = 2.5, to = 10.0, worth = 1.0, wants = "wet", level = 0},
	{spell = "GFSP", from = 3.0, to = 11.0, worth = 0.9, level = 0},
	{spell = "GGKSP", from = 4.0, to = 10.0, worth = 1.2, level = 0},
	{spell = "GGKP", from = 2.0, to = 7.0, worth = 0.8, level = 0},
	{spell = "GGFKSSP", from = 4.0, to = 10.0, worth = 0.9, sets = "wet", level = 1},
	{spell = "GGZSSP", from = 3.0, to = 11.0, worth = 1.3, wants = "wet", level = 1},
	{spell = "GGKJPP", from = 3.0, to = 12.0, worth = 1.3, level = 1},
	{spell = "GGFJPP", from = 3.0, to = 12.0, worth = 0.9, wants = "wet", level = 1},
	{spell = "GGKSXP", from = 3.5, to = 10.0, worth = 1.2, level = 1},
	{spell = "GGKOP", from = 3.0, to = 9.0, worth = 0.9, level = 1},
	{spell = "GKSVP", from = 5.0, to = 12.0, worth = 0.8, level = 1},
	{spell = "GGZVOX", from = 0.0, to = 9.0, worth = 1.1, free = "orbs", level = 1},
	{spell = "GGKSJV", from = 0.0, to = 12.0, worth = 0.9, free = "spirit", level = 1},
	{spell = "GKSJVP", from = 4.0, to = 20.0, worth = 0.7, free = "spirit", level = 1},
	{spell = "GGFKP", from = 3.0, to = 9.0, worth = 0.9, sets = "wet", level = 1},
	{spell = "GGKSSVP", from = 4.0, to = 12.0, worth = 1.0, level = 2},
	{spell = "GGKKSSP", from = 5.0, to = 10.0, worth = 1.7, wants = "frozen", level = 2},
	{spell = "GGZJPP", from = 3.0, to = 13.0, worth = 1.5, wants = "wet", level = 2},
	{spell = "GGFKZSSP", from = 4.0, to = 9.0, worth = 1.3, level = 2},
	{spell = "GGZSJV", from = 0.0, to = 20.0, worth = 1.0, free = "spirit", level = 2},
	{spell = "GGZSJVP", from = 4.0, to = 20.0, worth = 0.9, free = "spirit", level = 2},
	{spell = "GGKSJVRP", from = 4.0, to = 9.0, worth = 0.8, free = "spirit", level = 2},
	{spell = "GKSXGKOP", from = 3.0, to = 9.0, worth = 1.0, level = 2},
	{spell = "GGFFSVP", from = 4.0, to = 12.0, worth = 0.9, level = 2},
]

const BODY := 0.4
const MOST_LEARNED := 4
const LONGEST_LEARNED := 14

var sim: SpellSim
var me: Caster
var foe: Caster
var level: Dictionary = LEVELS[0]
var awake := false                          # false between rounds
var velocity := Vector3.ZERO
var learned: Array[String] = []             # recipes that hurt it, at the highest level
var dashed := false                         # for the view, which clears it
var plan := ""                              # the words it is saying

var _rng := RandomNumberGenerator.new()
var _said := 0
var _next_word := 0.0
var _shoot_at := 0.0
var _goal := Vector3.ZERO
var _look_again := 0.0
var _dashes := float(Player.DASHES)
var _beamed := {}                           # beams it has made up its mind about
var _dash_left := 0.0
var _carried := 0.0                         # how long a whirlwind has had it in the air
var _dash_way := Vector3.ZERO
var _answered := {}                         # and how it will meet them: Pulls on its shield, or -1
var _guarded: SpellBody                     # the one it looks at behind its shield
var _guard_until := 0.0
var _next_guard := 0.0
var _noticed := {}                          # spells in the air it has made up its mind about
var _dodge := Vector3.ZERO
var _dodge_until := 0.0
var _error := Vector2.ZERO
var _foe_was := Vector3.ZERO
var _foe_pace := Vector3.ZERO
var _casts := 0
var _ids: Callable                          # gives each cast its number


func _init(room: SpellSim, own: Caster, other: Caster, strength: int, luck: int, ids: Callable) -> void:
	sim = room
	me = own
	foe = other
	level = LEVELS[strength]
	_rng.seed = luck
	_ids = ids


func ready_for_round() -> void:
	velocity = Vector3.ZERO
	plan = ""
	_said = 0
	_noticed.clear()
	_answered.clear()
	_guard_until = 0.0
	_dash_left = 0.0
	_dashes = Player.DASHES
	_beamed.clear()
	_dodge_until = 0.0
	_goal = me.pos
	_foe_was = foe.pos
	_next_word = sim.time() + _rng.randf_range(0.1, 0.6)


## Something of yours that hurt it is worth knowing.
func study(spell: String) -> bool:
	if not level.learns or learned.has(spell) or spell.length() > LONGEST_LEARNED or not (spell.contains("P") or _stays(spell)):
		return false
	if SPELLS.any(func(s: Dictionary) -> bool: return s.spell == spell):
		return false
	learned.push_front(spell)
	learned.resize(mini(learned.size(), MOST_LEARNED))
	return true


## Call once per frame, or per step in tests.
func update(dt: float) -> void:
	_foe_pace = _foe_pace.lerp((foe.pos - _foe_was) / maxf(dt, 0.001), 1.0 - exp(-8.0 * dt))
	_foe_was = foe.pos
	_dashes = minf(Player.DASHES, _dashes + dt / Player.DASH_REST)
	if awake and not me.body.beaten():
		_watch()
		_break_free(dt)
		_cast()
	_walk(dt)
	_aim(dt)


# --- moving ----------------------------------------------------------------

func _walk(dt: float) -> void:
	var now := sim.time()
	var wish := Vector3.ZERO
	if awake and not me.stuck():
		if now >= _look_again:
			_look_again = now + _rng.randf_range(0.35, 0.8)
			_goal = _good_spot()
		var way := _dodge if now < _dodge_until else _goal - me.pos
		way.y = 0.0
		if way.length() > 0.25 or now < _dodge_until:
			wish = way.normalized() * Player.pace_of(me) * float(level.pace) * me.tempo
	if _dash_left > 0.0 and me.can_dash():
		_dash_left -= dt
		velocity = _dash_way * Player.DASH_SPEED
	else:
		velocity = velocity.lerp(wish, 1.0 - exp(-14.0 * dt))
	var before := me.pos
	me.pos = HallPlan.keep_inside(me.pos + velocity * dt, BODY)
	velocity = ((me.pos - before) / maxf(dt, 0.0001)).limit_length(Player.DASH_SPEED)
	me.moving = velocity.length() > 0.6


## Tries a few spots around it: the right distance, good air, no fire on the
## floor, a clear line, and not up against a wall.
func _good_spot() -> Vector3:
	var best := me.pos
	var most := -INF
	var like := 6.5 if plan != "" else 8.0
	for i in 9:
		var spot := me.pos
		if i > 0:
			spot += Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + _rng.randf()) / 8.0) * _rng.randf_range(2.0, 4.0)
			spot = HallPlan.keep_inside(spot, BODY)
		var d := spot.distance_to(foe.pos)
		var score := -0.35 * absf(d - like) - (2.0 if d < 3.0 else 0.0)
		if sim.air != null:
			score += 0.55 * sim.air.offer(spot, SpellSim.GATHER_MANA) * (1.5 if plan == "" else 0.6)
		score -= 1.2 if i == 0 else 0.0            # standing still gets you hit
		score -= 0.5 * maxf(0.0, absf(spot.x) - 9.0) + 0.5 * maxf(0.0, absf(spot.z) - 14.0)
		if not _clear(spot, foe.pos):
			score -= 0.8
		for b in sim.world:
			if b.caster != me.index and b.wills() and not b.bound():      # a spirit: not near it
				score -= 3.0 * clampf(1.0 - b.pos.distance_to(spot) / Forms.THROW_REACH, 0.0, 1.0)
			elif b.caster != me.index and (b.planted or b.is_whirl()):
				score -= 5.0 * clampf(b.reach() + 1.6 - b.pos.distance_to(spot), 0.0, 1.0)
		score += _rng.randf() * 0.8
		if score > most:
			most = score
			best = spot
	return best


func _clear(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var way := Vector2(to.x, to.z) - a
	var long := maxf(way.length_squared(), 0.01)
	for p in sim.pillars:
		var c := Vector2(p.x, p.y) - a
		var t := clampf(c.dot(way) / long, 0.0, 1.0)
		if (c - way * t).length() < p.z + 0.3:
			return false
	return true


## Sees what comes flying, after a moment, and steps aside if it decides to.
func _watch() -> void:
	var now := sim.time()
	for b in sim.world:
		if b.streams and b.caster != me.index and not b.dead:
			_face_beam(b)
			continue
		if b.caster == me.index or b.planted or b.bound() or b.roams() or b.age < float(level.sees):
			continue
		var pace := b.vel * b.tempo * b.here
		if pace.length() < 1.0:
			continue
		var to := me.pos + Vector3(0, 1.0, 0) - b.pos
		var soon := to.dot(pace) / pace.length_squared()
		if soon < 0.0 or soon > 1.0:
			continue
		var off := to - pace * soon
		off.y = 0.0
		var wide := 0.7 + 0.6 * SpellSim.blast_radius(b.total_mana(), b.size)
		if off.length() > wide:
			continue
		if _guard(b, soon):
			continue
		if not _noticed.has(b.id):
			_noticed[b.id] = _rng.randf() < float(level.dodges)
		if not _noticed[b.id]:
			continue
		var side := off.normalized() if off.length() > 0.12 else Vector3(-pace.z, 0, pace.x).normalized() * (1.0 if _rng.randf() < 0.5 else -1.0)
		if HallPlan.keep_inside(me.pos + side * 1.5, BODY).distance_to(me.pos) < 0.9:
			side = -side
		if now >= _dodge_until:
			_dodge = side
		_dodge_until = now + 0.3
		if b.hunts() and soon > 0.45:
			continue                                 # walking will not lose it, so wait for the dash
		var walked := wide - off.length() + (9.0 if b.hunts() else 0.0)
		if soon < walked / Player.PACE_CASTING and _dashes >= 1.0 and _dash_left <= 0.0 and not me.stuck() and (me.hand.is_empty() or me.heat + sim.dash_cost(me.index) < me.limit()):
			_dash()
	if _noticed.size() > 200:
		_noticed.clear()
		_answered.clear()


## A whirlwind that carries it lasts longer than it does, so it dashes out.
func _break_free(dt: float) -> void:
	var wind: SpellBody = null
	for b in sim.world:
		if b.is_whirl() and b.caster != me.index and not b.dead and me.pos.distance_to(b.pos) < b.reach() * 1.6 + 1.0:
			wind = b
	_carried = _carried + dt if wind != null and me.pos.y > 0.15 else 0.0
	if _carried < 3.0 * float(level.sees) or _dashes < 1.0 or _dash_left > 0.0 or not me.can_dash():
		return
	if not me.hand.is_empty() and me.heat + sim.dash_cost(me.index) >= me.limit():
		return
	_dodge = ((me.pos - wind.pos) * Vector3(1, 0, 1)).normalized()
	if _dodge == Vector3.ZERO or HallPlan.keep_inside(me.pos + _dodge * 3.0, BODY).distance_to(me.pos) < 1.5:
		_dodge = Vector3(-me.pos.x, 0, -me.pos.z).normalized()
	_dash()


func _dash() -> void:
	_dash_way = _dodge
	_dash_left = Player.DASH_TIME
	_dashes -= 1.0
	dashed = true
	sim.dash(me.index)


## A beam: out of its line with a dash, and then a shield between them. It gives up
## a spell it has hardly begun for that.
func _face_beam(b: SpellBody) -> void:
	var now := sim.time()
	if b.age < float(level.sees) or me.stuck():
		return
	if not _beamed.has(b.id):
		_beamed[b.id] = {shield = _rng.randf() < float(level.counters), dash = _rng.randf() < float(level.dodges), side = 1.0 if _rng.randf() < 0.5 else -1.0}
	var mind: Dictionary = _beamed[b.id]
	var line := b.facing * Vector3(1, 0, 1)
	var to := me.pos - b.pos
	to.y = 0.0
	var off := to - line.normalized() * to.dot(line.normalized())
	if to.dot(line) < 0.0 or off.length() > 1.6:
		return
	var side: Vector3 = Vector3(-line.z, 0, line.x).normalized() * float(mind.side)
	if HallPlan.keep_inside(me.pos + side * 1.5, BODY).distance_to(me.pos) < 0.9:
		mind.side = -mind.side
		side = -side
	_dodge = side
	_dodge_until = now + 0.25
	if mind.dash and _dashes >= 1.0 and _dash_left <= 0.0 and me.shield == null and (me.hand.is_empty() or me.heat + sim.dash_cost(me.index) < me.limit()):
		mind.dash = false
		_dash()
	if not mind.shield:
		return
	if not me.hand.is_empty():
		if _said > 2 or me.heat > me.limit() * 0.7:
			return                                    # nearly done: better to answer with it
		_let_go()
	_guarded = b
	_guard_until = now + 0.25
	if now < _next_guard:
		return
	if me.shield == null or me.shield.share() < 0.35:
		if me.heat + sim.cost(Words.Id.SHELL, me.index) <= me.limit():
			me.cast_id = _ids.call()
			sim.say(Words.Id.SHELL, me.index)
			_next_guard = now + 0.2 + _rng.randf_range(0.0, float(level.wobble))


## Raises a shield before a spell that is about to arrive, drawn together as much as
## that spell needs, and as late as it dares.
func _guard(b: SpellBody, soon: float) -> bool:
	if b.splinter or b.is_field() or not me.hand.is_empty() or me.stuck():
		return false
	if not _answered.has(b.id):
		var pulls := 0
		var force := Shield.force_of(b) * 1.3
		while pulls < level.tricks and Shield.HOLDS * pow(2.0, pulls) < force:
			pulls += 1
		_answered[b.id] = pulls if _rng.randf() < float(level.counters) else -1
	var pulls: int = _answered[b.id]
	if pulls < 0:
		return false
	var now := sim.time()
	_guarded = b
	_guard_until = now + soon + 0.08
	if soon > 0.26 + 0.17 * pulls or now < _next_guard:
		return true
	var word := -1
	if me.shield == null:
		word = Words.Id.SHELL
	elif me.shield.focus < pulls:
		word = Words.Id.PULL
	elif me.shield.share() < 0.4 and level.tricks > 1:
		word = Words.Id.SHELL
	if word >= 0 and me.heat + sim.cost(word, me.index) <= me.limit():
		me.cast_id = _ids.call()
		sim.say(word, me.index)
		_next_guard = now + 0.13 + _rng.randf_range(0.0, float(level.wobble))
	return true


# --- casting ---------------------------------------------------------------

func _cast() -> void:
	var now := sim.time()
	if me.drop:                                   # it blew up or a fire took it
		_let_go()
		_next_word = now + 0.45 + _rng.randf_range(level.rest.x, level.rest.y)
		return
	if plan == "":
		if now < _guard_until or _pours():
			return                                    # both hands are on the shield, or on the beam
		if _orbs_ready() and _clear(me.pos, foe.pos) and me.pos.distance_to(foe.pos) < 11.0:
			_let_go()                                # all its charge at once
			return
		if now >= _next_word or level.tricks > 0 and foe.carries() > SpellSim.LIGHT - 1.0 and now >= _next_word - level.rest.x - 0.4:
			plan = _choose()
			_said = 0
			_casts += 1
			me.cast_id = _ids.call()
			_error = Vector2(_rng.randfn(), _rng.randfn()) * float(level.aim)
		return
	if _said < plan.length():
		if now < _next_word:
			return
		var word := Words.from_letter(plan[_said])
		var careless := _rng.randf() < float(level.slips)
		if not careless and me.heat + sim.cost(word, me.index) > me.limit():
			return                                    # a moment more, or it bursts
		sim.say(word, me.index)
		_said += 1
		_next_word = now + float(level.gap) + _rng.randf_range(-1.0, 1.0) * float(level.wobble)
		if word == Words.Id.GATHER and me.hand.is_empty():      # no mana here: walk on and try again
			plan = ""
			_look_again = 0.0
			_next_word = now + 0.5
		_shoot_at = now + _rng.randf_range(0.12, 0.45)
		return
	if me.hand.is_empty():                        # it cracked or leaked away
		_rest()
		return
	var strained := me.hand.any(func(b: SpellBody) -> bool: return b.stress() > 0.8)
	var in_reach := me.pos.distance_to(foe.pos) < _range_of(plan) + 1.5 and _clear(me.pos, foe.pos)
	if strained or (now >= _shoot_at and (in_reach or _is_free(plan))) or now > _shoot_at + 3.0:
		_let_go()


func _is_free(spell: String) -> bool:
	return SPELLS.any(func(s: Dictionary) -> bool: return s.spell == spell and s.has("free")) or learned.has(spell) and _stays(spell)


## True for a spell that stays with its mage, so it needs no aim.
static func _stays(spell: String) -> bool:
	var hand := CastRecord.said(spell)
	return not hand.is_empty() and (hand[-1].bound() or hand[-1].wills())


## Charge has circled long enough, and most of it is still there.
func _orbs_ready() -> bool:
	return level.tricks > 0 and sim.world.any(func(b: SpellBody) -> bool: return b.circles() and not b.is_shell and b.holder == null and b.caster == me.index and b.volts() > 0.35 and b.age > 3.0)


## It already has one of these.
func _has(what: String) -> bool:
	return sim.world.any(func(b: SpellBody) -> bool: return b.caster == me.index and not b.dead \
		and (what == "orbs" and b.circles() or what == "spirit" and b.lives()))


func _let_go() -> void:
	sim.release(me.index)
	me.drop = false
	_rest()


## Its beam still runs. The next word would end it.
func _pours() -> bool:
	return sim.world.any(func(b: SpellBody) -> bool: return b.streams and b.caster == me.index and not b.dead)


func _rest() -> void:
	plan = ""
	_next_word = sim.time() + _rng.randf_range(level.rest.x, level.rest.y)


func _range_of(spell: String) -> float:
	for s in SPELLS:
		if s.spell == spell:
			return s.to
	return 5.0 if spell.contains("R") else 11.0


func _choose() -> String:
	var d := me.pos.distance_to(foe.pos)
	var there := sim.air.offer(me.pos, SpellSim.GATHER_MANA) if sim.air != null else SpellSim.GATHER_MANA
	var names: Array[String] = []
	var weights: Array[float] = []
	for s in SPELLS:
		if s.level > level.tricks:
			continue
		if s.has("free") and _has(s.free):
			continue
		var w: float = s.worth * (0.6 if s.level < level.tricks - 1 else 1.0)
		if d < s.from:
			w *= 0.2
		elif d > s.to + 3.0:
			w *= 0.15
		if level.tricks > 0:
			var wants: String = s.get("wants", "")
			if wants == "wet" and foe.body.wet > 0.3 or wants == "frozen" and foe.body.frozen > 1.2:
				w *= 5.0
			if s.spell.contains("K") and not s.spell.contains("F") and foe.body.wet > 0.3:
				w *= 0.3
			if s.get("sets", "") == "wet" and foe.body.wet > 0.3:
				w *= 0.1
			if foe.body.frozen > 0.8 and s.spell.length() <= 6:
				w *= 2.5
			if foe.carries() > SpellSim.LIGHT - 1.0:      # hands full: hit them now, quickly
				w *= 4.0 if s.spell.length() <= 5 and not s.has("free") else 0.3
		if there < 2.0 and s.spell.count("G") > 1:
			w *= 0.4
		names.append(s.spell)
		weights.append(w)
	for spell in learned:
		names.append(spell)
		weights.append(3.0 if d < _range_of(spell) + 2.0 else 0.4)
	var sum := 0.0
	for w in weights:
		sum += w
	var pick := _rng.randf() * sum
	for i in names.size():
		pick -= weights[i]
		if pick <= 0.0:
			return names[i]
	return "GKSP"


# --- aiming ----------------------------------------------------------------

## Points at where you will be. Thrown things need an arc.
func _aim(dt: float) -> void:
	if sim.time() < _guard_until and _guarded != null and not _guarded.dead:      # looks at what it wants to stop
		me.aim = (_guarded.pos - me.pos - Vector3(0, Shield.HIGH, 0)).normalized()      # for a beam that is where it starts
		me.yaw = lerp_angle(me.yaw, atan2(-me.aim.x, -me.aim.z), 1.0 - exp(-14.0 * dt))
		return
	var from := me.hand_pos()
	var to := foe.pos + Vector3(0, 1.15, 0)
	var falls := plan.contains("R") and not plan.contains("JV")
	var pace := SpellSim.PUSH_SPEED * maxf(1.0, plan.count("P"))
	var soon := from.distance_to(to) / pace * (0.0 if _pours() or plan.contains("J") and not plan.contains("S") else 1.0)      # a beam is there at once
	var ahead := Vector3(_foe_pace.x, 0.0, _foe_pace.z).limit_length(Player.PACE) * soon * float(level.lead)
	to += ahead
	var way := to - from
	if falls:
		var flat := Vector2(way.x, way.z).length()
		var t := flat / pace
		way.y += 0.5 * SpellSim.GRAVITY * t * t
	way = way.normalized()
	way = way.rotated(Vector3.UP, _error.x).rotated(way.cross(Vector3.UP).normalized(), _error.y * 0.6)
	me.aim = way.normalized()
	me.aim_distance = from.distance_to(to)
	var facing := atan2(-(foe.pos.x - me.pos.x), -(foe.pos.z - me.pos.z))
	if me.body == null or not me.body.beaten():
		me.yaw = lerp_angle(me.yaw, facing, 1.0 - exp(-9.0 * dt))
