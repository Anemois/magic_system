class_name SoundStage
extends RefCounted
## Everything you hear, decided in one place: which sound belongs to which event of
## the rules, how large, where and how high. main.gd shows an event, this makes it
## heard. Sounds (sounds.gd) only plays files and keeps order.
##
## All sounds are in D Dorian. The words of one spell climb a scale, one step for
## each word, and the impact brings it home to D.

const LADDER: Array[int] = [0, 3, 5, 7, 10, 12, 14, 15, 17]      # half tones above D, one step for each word of a spell
const MADE_ON: Array[int] = [0, 5, 12]       # the notes the three versions of a word were made on
const WORDS: Array[String] = ["word_gather", "word_kindle", "word_freeze", "word_charge", "word_chill", "word_shell", "word_pierce", "word_split", "word_push", "word_pull", "word_spin", "word_root"]

const MID := 2.6                             # a blast of this power is more than a pop,
const GREAT := 11.0                          # and from here on it is an event
const HEAVY := 11.0                          # mana that leaves the hands with a roar
const THREAT := 6.5                          # mana from the other mage that deserves a horn
const MOST_LOOPS := 6                        # in the hall at once. The loudest win
const CLOSE := 2.6                           # a spell that misses you by less than this is heard

var sim: SpellSim
var sounds: Sounds
var me: Caster
var foe: Caster                             # null in practice

var _chill_ends := -1.0
var _named := {}                            # what was said lately, and when
var _step: Array[int] = [0, 0]              # how far each mage has climbed
var _hot := false                           # your hands were close to bursting
var _near := {}                             # how far off each of their spells was, one frame ago
var _asked: Array[Dictionary] = []          # loops that would like to be heard


func setup(rules: SpellSim, player: Sounds, mine: Caster) -> void:
	sim = rules
	sounds = player
	me = mine


## Something that is not in the rules: "fight", "round", "count", "start_word",
## "word_made", "came_down", "dash", "rival_dash".
func cue(what: String) -> void:
	match what:
		"fight":
			sounds.dip(6.0)
			sounds.play("fight")
		"round":
			sounds.dip(8.0, 0.8)
			sounds.play("round_lost" if me.body != null and me.body.beaten() else "round_won")
		"count": sounds.play("count")
		"start_word": sounds.play("start_word")
		"word_made": sounds.play("word_made")
		"came_down": sounds.play("land")
		"dash": sounds.play("dash", 0.0, randf_range(0.97, 1.04))
		"rival_dash": sounds.play_at("dash", foe.pos, -1.0, randf_range(0.86, 0.92))


## The hall is empty again: nothing may go on sounding.
func hush() -> void:
	_named.clear()
	_near.clear()
	_step = [0, 0]
	_hot = false
	_chill_ends = -1.0
	sounds.hush()


# --- as long as something is there -----------------------------------------

## Every frame: whatever sounds as long as it is there. What is not asked for again
## fades out, so nothing here ever has to be stopped.
func update(_delta: float) -> void:
	for c: Caster in [me, foe]:
		if c != null and c.hand.is_empty():
			_step[c.index] = 0                 # the next word begins a new phrase
	_my_hands()
	_asked.clear()
	_in_the_hall()
	_their_hands()
	_asked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.heard > b.heard)
	for i in mini(_asked.size(), MOST_LOOPS):
		var l := _asked[i]
		sounds.keep(l.key, l.name, l.volume, l.pitch, l.at, l.reach)
	sounds.end_of_round()
	_passing_by()
	if _chill_ends > 0.0 and sim.time() >= _chill_ends:
		_chill_ends = -1.0
		if not me.hand.is_empty():
			sounds.play("chill_done")


func _my_hands() -> void:
	var heat := me.heat_ratio()
	var mana := me.carries()
	var full := clampf(mana / 14.0, 0.0, 1.0)
	if mana > 0.0:
		sounds.keep("hands", "hum", lerpf(-6.0, 3.0, full), 1.0 + 0.06 * heat)
		var what := _bed(_state_of(me.hand))
		if what.name != "":
			sounds.keep("held", what.name, lerpf(-7.0, 1.0, full), what.pitch)
	# Close to bursting: too much heat in the hands, or too much pressure on the wall.
	var strain := 0.0
	for b in me.hand:
		strain = maxf(strain, b.stress())
	var warn := maxf(smoothstep(0.68, 1.0, heat), 0.8 * smoothstep(0.65, 1.0, strain))
	if warn > 0.02 and (mana > 0.0 or heat > 0.68):
		sounds.keep("warning", "tense", lerpf(-14.0, 2.0, warn), 1.0 + 0.12 * warn)
	if heat > 0.85:
		_hot = true
	elif _hot and heat < 0.2:
		_hot = false
		if not me.hand.is_empty() and _not_lately("cool", 2.0):
			sounds.play("hands_cool")


## What loose magic sounds like while it is there. Raw mana has no sound of its own.
func _bed(state: SpellBody.State) -> Dictionary:
	match state:
		SpellBody.State.FIRE: return {name = "bed_fire", pitch = 1.0}
		SpellBody.State.ICE: return {name = "bed_ice", pitch = 1.0}
		SpellBody.State.BOLT: return {name = "bed_bolt", pitch = 1.0}
		SpellBody.State.STORM: return {name = "bed_bolt", pitch = 0.75}
		SpellBody.State.PLASMA: return {name = "bed_bolt", pitch = 1.5}
		SpellBody.State.WATER: return {name = "bed_water", pitch = 1.0}
		SpellBody.State.STEAM: return {name = "bed_water", pitch = 1.33}
	return {name = "", pitch = 1.0}


func _state_of(things: Array[SpellBody]) -> SpellBody.State:
	var most := 0.0
	var state := SpellBody.State.RAW
	for b in things:
		if b.main_state() != SpellBody.State.RAW and b.total_mana() > most:
			most = b.total_mana()
			state = b.main_state()
	return state


## Notes down a loop. The nearer and louder ones get to play.
func _ask(key: int, name: String, at: Vector3, volume: float, pitch: float, reach: float) -> void:
	if name == "":
		return
	var far := maxf(at.distance_to(me.pos) / reach, 1.0)
	_asked.append({key = key, name = name, at = at, volume = volume, pitch = pitch, reach = reach, heard = volume - 20.0 * log(far) / log(10.0)})


func _in_the_hall() -> void:
	for b in sim.world:
		if b.dead or b.planted or b.splinter:
			continue
		var mana := b.total_mana()
		var key := b.id * 4
		var known := minf(maxf(b.age - 2.0, 0.0) * 1.0, 5.0)      # you have heard it, so it steps back
		var bed := _bed(b.main_state())
		if b.is_whirl():
			var big := clampf(mana / 14.0, 0.0, 1.0)
			_ask(key, "howl", b.pos, lerpf(-8.0, 1.0, big) - known, lerpf(1.18, 0.88, big), 7.0)
			_ask(key + 1, bed.name, b.pos, lerpf(-4.0, 3.0, big) - known, bed.pitch, 6.0)
		elif b.streams:
			_ask(key, "beam", b.pos, lerpf(-5.0, 0.0, clampf(mana / 12.0, 0.0, 1.0)), 1.0, 7.0)
			_ask(key + 1, bed.name, b.pos, 1.0, bed.pitch, 6.0)
		elif b.is_cloud():
			_ask(key, "howl", b.pos, -7.0 - known, 0.8, 7.0)
			_ask(key + 1, bed.name, b.pos, 2.0 - known, bed.pitch, 6.0)
		elif b.bound() or b.wills():
			if b.holder == null and (b.is_shell or not b.circles()):
				_ask(key, "spirit", b.pos, (-3.0 if b.caster == me.index else 1.0) - known, 1.0 if b.caster == me.index else 0.75, 4.0)
			elif b.circles():
				_ask(key + 1, bed.name, b.pos, -5.0 - known, bed.pitch, 4.0)
		elif b.free and mana > 1.0 and b.vel.length() > 2.0:      # on its way
			if b.caster != me.index:
				_ask(key + 1, bed.name, b.pos, 6.0, bed.pitch, 3.5)
			elif mana > 6.0:
				_ask(key + 1, bed.name, b.pos, 0.0, bed.pitch, 4.0)


## You hear when the other mage holds something large.
func _their_hands() -> void:
	if foe == null or foe.hand.is_empty():
		return
	var mana := foe.carries()
	if mana < 3.0:
		return
	var full := clampf(mana / 14.0, 0.0, 1.0)
	var bed := _bed(_state_of(foe.hand))
	_ask(1, "hum", foe.hand_pos(), lerpf(-4.0, 5.0, full), 0.75, 7.0)
	_ask(2, bed.name, foe.hand_pos(), lerpf(-6.0, 3.0, full), bed.pitch * 0.9, 7.0)


## A spell of theirs that flies past you, at the moment it is closest.
func _passing_by() -> void:
	var now := {}
	var head := me.pos + Vector3(0, 1.3, 0)
	for b in sim.world:
		if b.caster == me.index or b.dead or not b.free or b.planted or b.bound() or b.wills() or b.streams or b.is_field() or b.vel.length() < 4.0:
			continue
		var far := b.pos.distance_to(head)
		var was: float = _near.get(b.id, INF)
		if was < 0.0:
			now[b.id] = was                      # once is enough
		elif far > was and was < CLOSE:
			sounds.play_at("pass", b.pos, clampf(-8.0 + 1.1 * b.total_mana(), -8.0, 1.0) - 2.0 * was, randf_range(0.97, 1.03))
			now[b.id] = -1.0
		else:
			now[b.id] = far
	_near = now


# --- one event of the rules ------------------------------------------------

func hear(e: Dictionary) -> void:
	match e.type:
		"word": _hear_word(e)
		"release": _hear_release(sim.casters[e.caster])
		"overheat":
			_step[e.caster] = 0
			if e.caster == me.index:
				sounds.dip(8.0)
				sounds.play("burst")
			else:
				sounds.play_at("burst", foe.hand_pos(), -3.0, 0.92)
		"snuffed": sounds.play_at("fizzle", sim.casters[e.get("caster", 0)].hand_pos())
		"faded":
			if not e.has("crowded"):              # that one only made room
				sounds.play_at("fizzle", e.pos, -3.0, randf_range(0.97, 1.03))
		"crack", "impact": sounds.play_at("shell_crack", e.pos, 0.0, randf_range(0.94, 1.06))
		"inner_crack": sounds.play("shell_crack", -7.0, 1.3)
		"change": _hear_change(e.name, e.pos)
		"planted": sounds.play_at("planted", e.pos)
		"steam": sounds.play_at("steam_small", e.pos, -3.0)
		"swallowed": sounds.play_at("swallowed", e.pos)
		"arc": _hear_arc(e)
		"spark": _bolt(e.pos, e.power, -4.0)        # it found nobody
		"blast": _hear_blast(e)
		"hurt": _hear_hurt(e)
		"beaten": pass                             # the end of the round is heard instead
		"shaken": sounds.play_at("shaken", e.pos)
		"shield": _hear_shield(e)
		"warded": _hear_warded(e)
		"broken":
			if e.what == "shield":
				sounds.dip(6.0)
				sounds.play_at("shield_break", e.pos, 0.0 if e.caster == me.index else -3.0)
			else:
				sounds.play_at("ice_mid", e.pos, -3.0, 0.9)
		"risen":
			sounds.play_at("risen", e.pos)
			sounds.play_at({SpellBody.State.ICE: "freeze_over", SpellBody.State.FIRE: "ignite", SpellBody.State.PLASMA: "ignite", SpellBody.State.BOLT: "bolt_small", SpellBody.State.STORM: "bolt_small"}.get(e.state, "boil"), e.pos)
		"acts":
			if e.state != SpellBody.State.BOLT:    # that one is an arc
				sounds.play_at("release_small", e.from, -7.0, 1.19)
		"too_small": sounds.play("too_small")


func _hear_word(e: Dictionary) -> void:
	var c := sim.casters[e.caster]
	var mine := c == me
	if e.word == Words.Id.GATHER and e.share < 0.6:
		if mine:
			sounds.play("gather_none" if e.share == 0.0 else "gather_thin", 0.0, randf_range(0.98, 1.02))
		elif e.share > 0.0:
			sounds.play_at("gather_thin", c.hand_pos(), -5.0, 0.75)
		_step[c.index] += int(e.share > 0.0)
		return
	if c.hand.is_empty() and c.shield != null and e.word in [Words.Id.SHELL, Words.Id.PULL]:
		return                                     # the shield answers
	if e.word == Words.Id.CHILL:
		if mine:
			sounds.play("word_chill", 0.0, 1.0)       # as long as the danger lasts, so never faster or slower
			_chill_ends = sim.time() + 0.17
		else:
			sounds.play_at("word_chill", c.hand_pos(), -6.0, 0.8)
		return
	var high := LADDER[mini(_step[c.index], LADDER.size() - 1)]
	_step[c.index] += 1
	if not mine:
		high -= 5                                  # the other mage speaks a fourth lower
	var which := 0
	for i in MADE_ON.size():
		if absi(MADE_ON[i] - high) < absi(MADE_ON[which] - high):
			which = i
	var pitch := pow(2.0, (high - MADE_ON[which]) / 12.0) * randf_range(0.996, 1.004)
	var name := WORDS[e.word]
	if mine:
		sounds.play(name, randf_range(-1.0, 0.0) - (7.0 if c.hand.is_empty() else 0.0), pitch, which)
	else:
		sounds.play_at(name, c.hand_pos(), randf_range(-5.0, -4.0), pitch, which)


## What leaves the hands. The event comes first, so the spell is already in the hall.
func _hear_release(c: Caster) -> void:
	_step[c.index] = 0
	var mana := 0.0
	for b in sim.world:
		if b.cast_id == c.cast_id and b.age < 0.1:
			mana += b.total_mana()
	var name := "release_small" if mana < 5.5 else ("release_mid" if mana < HEAVY else "release_great")
	var pitch := randf_range(0.98, 1.02)
	if c == me:
		sounds.play(name, 0.0, pitch)
		return
	sounds.play_at(name, c.hand_pos(), -1.0, pitch * 0.89)
	if mana > THREAT:
		sounds.play_at("foe_great", c.hand_pos(), clampf(lerpf(-8.0, 0.0, (mana - THREAT) / 5.5), -8.0, 1.0))


## Small, large or an event, and within that a little louder and lower with more power.
func _sized(family: String, at: Vector3, power: float, volume := 0.0) -> void:
	var pitch := randf_range(0.985, 1.015)
	if power >= GREAT:
		sounds.dip(11.0, 0.35)
		sounds.play_at(family + "_great", at, volume + clampf(-1.5 + (power - GREAT) * 0.25, -1.5, 1.5), pitch * clampf(1.05 - (power - GREAT) * 0.01, 0.9, 1.05))
	elif power >= MID:
		sounds.dip(4.0)
		sounds.play_at(family + "_mid", at, volume + lerpf(-4.0, 1.5, (power - MID) / (GREAT - MID)), pitch * lerpf(1.1, 0.94, (power - MID) / (GREAT - MID)))
	else:
		sounds.play_at(family + "_small", at, volume + lerpf(-7.0, 0.5, power / MID), pitch * lerpf(1.15, 0.95, power / MID))


func _hear_blast(e: Dictionary) -> void:
	match e.state:
		SpellBody.State.RAW: sounds.play_at("raw", e.pos, clampf(-9.0 + e.power, -9.0, 0.0), randf_range(0.97, 1.03))
		SpellBody.State.ICE: _sized("ice", e.pos, e.power)
		SpellBody.State.STEAM: _sized("steam", e.pos, e.power)
		SpellBody.State.WATER: _sized("water", e.pos, e.power)
		SpellBody.State.PLASMA:
			if e.power >= MID:
				_sized("plasma", e.pos, e.power)
			else:                                  # small ones are a flame and a spark
				_sized("fire", e.pos, e.power)
				sounds.play_at("bolt_small", e.pos, -5.0)
		_: _sized("fire", e.pos, e.power)


func _bolt(at: Vector3, power: float, volume: float) -> void:
	if power >= 8.0:
		sounds.dip(11.0, 0.35)
		sounds.play_at("bolt_great", at, volume + clampf((power - 10.0) * 0.3, -1.0, 1.5), randf_range(0.97, 1.03))
	elif power >= 2.0:
		sounds.dip(4.0)
		sounds.play_at("bolt_mid", at, volume + lerpf(-4.0, 1.5, (power - 2.0) / 6.0), randf_range(0.94, 1.06))
	else:
		sounds.play_at("bolt_small", at, volume + lerpf(-7.0, 0.0, power / 2.0), randf_range(0.94, 1.08))


func _hear_arc(e: Dictionary) -> void:
	if e.has("quiet"):                          # between two charged things, again and again
		if _not_lately("fence", 0.3):
			sounds.play_at("bolt_tiny", e.to, -2.0, randf_range(0.95, 1.05))
	elif e.get("first", true):
		_bolt(e.to, e.power, 0.0)
	else:                                       # it leaps on: one thunder is enough
		sounds.play_at("bolt_small", e.to, clampf(-7.0 + e.power, -7.0, 0.0), randf_range(1.0, 1.12))


func _hear_hurt(e: Dictionary) -> void:
	if e.target >= sim.targets.size():
		return
	var t := sim.targets[e.target]
	if t.owner == 0:
		if e.slow:                                 # burning, or standing in something
			if e.power > 0.004 and _not_lately("sear", 0.5):
				sounds.play("sear", clampf(-6.0 + e.power * 20.0, -6.0, 2.0))
		elif e.power > 5.0:
			sounds.dip(8.0)
			sounds.play("hurt_great")
		elif e.power > 0.8:
			sounds.play("hurt_mid", lerpf(-4.0, 1.0, e.power / 5.0))
		elif e.power > 0.05:
			sounds.play("hurt_small", -3.0)
	elif not e.slow and e.power > 0.15:
		sounds.play_at("strike", t.center(), clampf(-5.0 + e.power, -5.0, 1.0), randf_range(0.97, 1.03))


func _hear_shield(e: Dictionary) -> void:
	var c := sim.casters[e.caster]
	var at := Shield.middle(c)
	var volume := 0.0 if c == me else -3.0
	match e.what:
		"raised": sounds.play_at("shield_raise", at, volume, 1.0 if c == me else 0.89)
		"mended": sounds.play_at("shield_mend", at, volume)
		"drawn": sounds.play_at("shield_draw", at, volume, pow(2.0, LADDER[clampi(e.focus, 1, 4) - 1] / 12.0))
		"lowered": sounds.play_at("shield_lower", at, volume)


func _hear_warded(e: Dictionary) -> void:
	if e.power < 0.15:
		return
	var big := clampf(e.power / 8.0, 0.0, 1.0)
	if e.power < 1.0 and not _not_lately("ward%d" % e.caster, 0.25):      # a beam knocks ten times a second
		return
	sounds.play_at("shield_hit", e.pos, lerpf(-9.0, 1.5, sqrt(big)), lerpf(1.12, 0.89, big))
	if e.left > 0.0 and e.left < 0.35:          # it will not take another
		sounds.play_at("shell_crack", e.pos, 1.0, 0.8)


## What the laws did.
func _hear_change(name: String, at: Vector3) -> void:
	if not _not_lately(name, 0.25):             # a swarm says it once
		return
	var soft := -5.0 if at.distance_to(me.hand_pos()) < 0.3 else 0.0
	match name:
		"Ignites", "Fire spreads", "Dries and burns": sounds.play_at("ignite", at, soft)
		"Goes out", "Burns out": sounds.play_at("fizzle", at, soft, 0.9)
		"Puts out": sounds.play_at("quench", at, soft)
		"Melts", "Rains", "Thaws": sounds.play_at("drip", at, soft)
		"Boils", "Boils off", "Dries": sounds.play_at("boil", at, soft)
		"Freezes", "Freezes solid": sounds.play_at("freeze_over", at, soft)
		"Spark", "Conducts": sounds.play_at("bolt_small", at, soft - 3.0, 1.1)
		"Breaks inside", "Caves in": sounds.play_at("shell_crack", at, soft, 0.8)
		"Shatters", "Splinters": sounds.play_at("ice_small", at, 1.0, randf_range(0.95, 1.1))
		"Clash": sounds.play_at("clash", at, 0.0, randf_range(0.97, 1.03))


func _not_lately(name: String, apart: float) -> bool:
	if sim.time() - _named.get(name, -10.0) < apart:
		return false
	_named[name] = sim.time()
	return true
