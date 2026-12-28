class_name SpellSim
extends RefCounted
## The laws of magic. No nodes, no graphics, no randomness: the same words at
## the same times always give the same spell. Everything visual reads `events`.
##
## x is forward, y is sideways. Space.UNITS_PER_METRE sets the size of the hall.

enum Word { GATHER, CHILL, KINDLE, SHELL, PUSH, SPLIT }

const WORD_NAMES: Array[String] = ["Gather", "Chill", "Kindle", "Shell", "Push", "Split"]

const HZ := 120
const DT := 1.0 / HZ

# Heat uses whole numbers so every PC agrees. One gather = 1200.
const HEAT_LIMIT := 1800
const HEAT_COOL := 20                      # lost per step (2400 per second)
const HEAT_ADD: Array[int] = [1200, 0, 840, 600, 600, 600]
const HEAT_SHOCK := 840                    # extra, when you add heat too soon after a chill
const CHILL_STEPS := 24                    # a chill cools for 0.20 s
const CHILL_FORGIVE := 3                   # the last 0.03 s are forgiven
const SNUFF_BELOW := 360                   # chilling a spell this cool puts loose fire out

const GATHER_MANA := 4.0
const CHILL_MANA_COST := 0.1
const SHELL_STRENGTH := 3.0
const PUSH_SPEED := 360.0
const SPLIT_SPEED := 18.0

const LOOSE_FIRE_BURN := 3.0               # mana per second
const LOOSE_MANA_LEAK := 0.5
const SEALED_FIRE_BURN := 0.3
const SEALED_PRESSURE := 0.34

const HAND := Vector2(70, 170)
const TARGET_RADIUS := 16.0

var targets: Array[Vector2] = [Vector2(600, 60), Vector2(600, 170), Vector2(600, 280)]
var bounds := Rect2(-20, -20, 720, 380)
var walls_burst := false                   # true: spells burst on the edge instead of vanishing

var step_count := 0
var heat := 0
var chill := 0
var hand: Array[SpellBody] = []
var world: Array[SpellBody] = []
var cast_id := 0                           # given to new bodies, so results can be traced
var broken_by := -1                        # the word that pushed the hand over the limit

## Filled during say(), release() and step(). The view empties it.
var events: Array[Dictionary] = []

var _drop := false


func time() -> float:
	return step_count * DT


func heat_ratio() -> float:
	return float(heat) / HEAT_LIMIT


## True when the hand has burst or been burned and must let everything go.
func must_drop() -> bool:
	return _drop


func say(word: Word) -> void:
	if word == Word.CHILL:
		_say_chill()
		return

	match word:
		Word.GATHER:
			var b := SpellBody.mote(GATHER_MANA)
			b.pos = HAND
			b.cast_id = cast_id
			hand.append(b)
		Word.KINDLE:
			for b in hand:
				if not b.is_shell:
					b.hot = true
		Word.SHELL:
			if not hand.is_empty():
				var b := SpellBody.shell(hand, SHELL_STRENGTH)
				b.pos = HAND
				b.cast_id = cast_id
				hand = [b]
		Word.PUSH:
			for b in hand:
				b.vel.x += PUSH_SPEED
		Word.SPLIT:
			var halves: Array[SpellBody] = []
			for b in hand:
				var speed := SPLIT_SPEED * sqrt(b.total_mana())
				for side: float in [-1.0, 1.0]:
					var h := b.half()
					h.vel.y = b.vel.y + side * speed
					halves.append(h)
			hand = halves

	var shocked := chill > CHILL_FORGIVE and not hand.is_empty()
	if shocked:
		heat += HEAT_SHOCK
	heat += HEAT_ADD[word]
	events.append({type = "word", word = word, shocked = shocked})
	if heat > HEAT_LIMIT:
		_overheat(word, shocked)


func release(aim := 0.0) -> void:
	for b in hand:
		b.vel = b.vel.rotated(aim)
		world.append(b)
	if not hand.is_empty():
		events.append({type = "release"})
	hand = []
	heat = 0
	chill = 0
	_drop = false


func step() -> void:
	step_count += 1
	heat = maxi(0, heat - (HEAT_COOL * 2 if chill > 0 else HEAT_COOL))
	chill = maxi(0, chill - 1)

	_age(hand, true)
	var kept: Array[SpellBody] = []
	var cracked_in_hand: Array[SpellBody] = []
	for b in hand:
		if b.cracked:
			cracked_in_hand.append(b)
		elif not b.dead:
			kept.append(b)
	hand = kept
	for b in cracked_in_hand:
		events.append({type = "crack", pos = b.pos, in_hand = true, cast_id = b.cast_id})
		_spill(b, false)

	_age(world, false)
	_move_world()
	_spread_fire()


func _say_chill() -> void:
	var snuffed := false
	if heat < SNUFF_BELOW:
		for b in hand:
			if not b.is_shell and b.hot:
				b.hot = false
				snuffed = true
	chill = CHILL_STEPS
	for b in hand:
		if not b.is_shell:
			b.mana -= CHILL_MANA_COST
	events.append({type = "word", word = Word.CHILL, shocked = false})
	if snuffed:
		events.append({type = "snuffed"})


func _overheat(word: Word, shocked: bool) -> void:
	broken_by = word
	var power := 0.0
	for b in hand:
		power += b.total_mana()
	hand = []
	events.append({type = "overheat", word = word, shocked = shocked})
	_blast(HAND, power, cast_id)
	_drop = true


func _age(list: Array[SpellBody], held: bool) -> void:
	for b in list:
		if b.is_shell:
			_age_shell(b)
			if b.pressure > b.strength:
				b.cracked = true
		else:
			b.mana -= (LOOSE_FIRE_BURN if b.hot else LOOSE_MANA_LEAK) * DT
			if b.mana <= 0.0:
				b.dead = true
				events.append({type = "faded", pos = b.pos, hot = b.hot, held = held, cast_id = b.cast_id})


func _age_shell(s: SpellBody) -> void:
	var fire := false
	for k in s.kids:
		if not k.is_shell and k.hot:
			fire = true
			break
	var spilled: Array[SpellBody] = []
	for k in s.kids:
		if k.is_shell:
			_age_shell(k)
			if k.pressure > k.strength:
				k.dead = true
				spilled.append_array(k.kids)
				events.append({type = "inner_crack", id = s.id})
		elif fire:
			k.hot = true
			k.mana -= SEALED_FIRE_BURN * DT
			s.pressure += SEALED_PRESSURE * k.mana * DT
			if k.mana <= 0.0:
				k.dead = true
				events.append({type = "starved", cast_id = s.cast_id})
	var alive: Array[SpellBody] = []
	for k in s.kids:
		if not k.dead:
			alive.append(k)
	alive.append_array(spilled)
	s.kids = alive


func _move_world() -> void:
	var moving := world
	world = []
	var breaking: Array[Array] = []
	for b in moving:
		if b.dead:
			continue
		if b.cracked:
			breaking.append([b, false])
			continue
		b.pos += b.vel * DT
		var struck := false
		for t in targets:
			if t.distance_to(b.pos) < TARGET_RADIUS + 8.0:
				struck = true
				break
		if not struck and not bounds.has_point(b.pos):
			if not walls_burst:
				events.append({type = "gone", cast_id = b.cast_id})
				continue
			struck = true
		if struck:
			breaking.append([b, true])
		else:
			world.append(b)
	for entry in breaking:
		var b: SpellBody = entry[0]
		var impact: bool = entry[1]
		if b.is_shell:
			events.append({type = "impact" if impact else "crack", pos = b.pos, in_hand = false, cast_id = b.cast_id})
			_spill(b, impact)
		elif b.hot:
			_blast(b.pos, b.mana, b.cast_id)


## A shell opens: loose fire explodes, everything else is thrown outward.
func _spill(s: SpellBody, impact: bool) -> void:
	var n := s.kids.size()
	var kick := 40.0 + 90.0 * minf(1.0, s.pressure / s.strength) if n > 1 else 0.0
	var power := 0.0
	for i in n:
		var k := s.kids[i]
		if not k.is_shell and k.hot:
			power += k.mana
			continue
		var angle := (i + 0.5) / n * TAU - PI / 2.0
		k.pos = s.pos
		k.vel += Vector2.from_angle(angle) * kick
		if not impact:
			k.vel += s.vel
		world.append(k)
	if power > 0.0:
		_blast(s.pos, power, s.cast_id)


func _blast(at: Vector2, power: float, from_cast: int) -> void:
	var radius := 16.0 + 13.0 * sqrt(power)
	var hit: Array[int] = []
	for i in targets.size():
		if targets[i].distance_to(at) < radius + TARGET_RADIUS:
			hit.append(i)
	var burned := HAND.distance_to(at) < radius + 8.0
	if burned:
		_drop = true
	events.append({type = "blast", pos = at, power = power, radius = radius, hit = hit, burned = burned, cast_id = from_cast})
	for b in world:
		var away := b.pos - at
		var dist := away.length()
		if dist < radius:
			if b.is_shell:
				b.pressure += power * 0.12
			else:
				b.hot = true
			if dist > 1.0:
				b.vel += away / dist * 50.0


func _spread_fire() -> void:
	for b in world:
		if b.is_shell or b.hot:
			continue
		for other in world:
			if not other.is_shell and other.hot and other.pos.distance_to(b.pos) < 14.0:
				b.hot = true
				break
