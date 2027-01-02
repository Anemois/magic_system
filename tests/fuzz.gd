extends SceneTree
## Two mages say random words at each other, walk, dash and let go, and after every
## step this checks what must always be true: nothing leaves the hall, no mana is
## made or lost, nothing lives on without anything in it. Then both fall silent, and
## whatever is still there after a while is listed.
## Run: godot --headless -s tests/fuzz.gd -- 40        (rooms, then the first seed)

const Duels := preload("res://tests/duels.gd")
const CASTING := 30.0
const QUIET := 60.0

var wrong := {}                             # what -> [how often, where first]
var left := {}                              # what is still there at the end -> how often


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var rooms := int(a[0]) if a.size() > 0 else 40
	var first := int(a[1]) if a.size() > 1 else 1
	for seed in range(first, first + rooms):
		_room(seed)
	for what: String in wrong:
		print("WRONG  %s: %d times, first in room %s" % [what, wrong[what][0], wrong[what][1]])
	var names := left.keys()
	names.sort_custom(func(x: String, y: String) -> bool: return left[x] > left[y])
	for n: String in names:
		print("still there %.0f s after the last word: %s, %d" % [QUIET, n, left[n]])
	print("FAILED: %d" % wrong.size() if wrong.size() > 0 else "%d rooms, all rules pass" % rooms)
	quit(1 if wrong.size() > 0 else 0)


func _tell(what: String, where: String) -> void:
	if not wrong.has(what):
		wrong[what] = [0, where]
	wrong[what][0] += 1


func _room(seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var sim := Duels.room()
	for t in sim.targets:                         # so that they last
		t.heal(1.0e6)
	var start := _all_mana(sim)
	var next := 1
	var wait := [0.0, 0.0]
	var walk := [Vector3.ZERO, Vector3.ZERO]
	var said := ["", ""]
	for n in int((CASTING + QUIET) * SpellSim.HZ):
		for who in 2:
			var c := sim.casters[who]
			if c.drop:
				sim.release(who)
				c.drop = false
			if not c.stuck():
				c.pos = HallPlan.keep_inside(c.pos + walk[who] * SpellSim.DT, 0.4)
			c.moving = walk[who] != Vector3.ZERO
			wait[who] -= SpellSim.DT
			if sim.time() > CASTING or wait[who] > 0.0:
				continue
			wait[who] = rng.randf_range(0.05, 0.6)
			var foe := sim.casters[1 - who]
			if rng.randf() < 0.3:
				walk[who] = Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-5, 5)) if rng.randf() < 0.8 else Vector3.ZERO
			if rng.randf() < 0.6:
				c.aim = (foe.pos + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1.0, 2.0), rng.randf_range(-1, 1)) - c.hand_pos()).normalized()
			elif rng.randf() < 0.3:
				c.aim = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
			c.yaw = atan2(-c.aim.x, -c.aim.z)
			var r := rng.randf()
			if r < 0.05:
				sim.dash(who)
				said[who] += "."
			elif r < 0.17:
				sim.release(who)
				said[who] += "! "
				if rng.randf() < 0.5:
					c.heat = 0
			else:
				if c.hand.is_empty():
					c.cast_id = next
					next += 1
				var letter := "GGGGKFZCSSJJXPPVVOR"[rng.randi_range(0, 18)]
				said[who] += letter
				if c.heat + sim.cost(Words.from_letter(letter), who) > c.limit() and rng.randf() < 0.9:
					c.heat = 0                      # most of the time there was enough of a pause
				sim.say(Words.from_letter(letter), who)
		sim.step()
		sim.events.clear()
		_look(sim, seed, start)
	for b in sim.world:
		var name := CastRecord._called(b, 1) if not b.is_shell or not b.kids.is_empty() else "Empty shell"
		left[name] = left.get(name, 0) + 1


func _all_mana(sim: SpellSim) -> float:
	var sum := sim.air.total()
	for c in sim.casters:
		sum += c.carries()
	for b in sim.world:
		if not b.dead:
			sum += b.total_mana()
		elif not b.is_shell:                       # it is gone, but what it held falls out
			for k in b.kids:
				sum += k.total_mana()
	return sum


func _look(sim: SpellSim, seed: int, start: float) -> void:
	var at := "%d at %.2f s" % [seed, sim.time()]
	if absf(_all_mana(sim) - start) > 0.1:
		_tell("mana was made or lost (%s)" % ("made" if _all_mana(sim) > start else "lost"), at)
	if sim.world.size() > SpellSim.MAX_WORLD:
		_tell("too many things", at)
	var here := AABB(sim.bounds.position, sim.bounds.size).grow(1.0)
	for b in sim.world:
		if not (b.pos.is_finite() and b.vel.is_finite() and b.facing.is_finite()):
			_tell("something is nowhere", at)
		elif not here.has_point(b.pos):
			_tell("something is outside the hall: " + _kind(b), at)
		if b.vel.length() > 80.0:
			_tell("something runs away: " + _kind(b), at)
		if b.dead or b.opened:
			continue
		if b.is_shell and b.kids.is_empty() and b.age > 1.0:
			_tell("an empty shell lives on: " + _kind(b), at)
		if b.holder != null and not (b.holder.dead or b.holder.opened or sim.world.has(b.holder)):
			_tell("it follows something that is gone", at)
		if b.streams and sim.step_count % SpellSim.FIELD_EVERY == 0 and (sim.casters[b.caster].stuck() or not sim.casters[b.caster].hand.is_empty() and b.age > 0.1):
			_tell("a beam out of hands that do something else", at)
		if b.is_shell and b.planted and b.wills() and _in_the_way(sim, b.pos, 0.0):
			_tell("a spirit stands in a column", at)
		_sound(b, at)
	for c in sim.casters:
		if c.hand.size() > SpellSim.MAX_HAND:
			_tell("too much in the hands", at)
		if c.heat < 0 or not is_finite(c.tempo) or c.tempo <= 0.0:
			_tell("hands out of order", at)
		for b in c.hand:
			_sound(b, at)
	for t in sim.targets:
		if not t.pos.is_finite() or not here.has_point(t.pos) or t.pos.y > 12.0:
			_tell("somebody left the hall", at)
		if not (is_finite(t.temp) and is_finite(t.water) and is_finite(t.tempo)) or t.water < 0.0:
			_tell("somebody is out of order", at)


func _in_the_way(sim: SpellSim, p: Vector3, more: float) -> bool:
	return sim.pillars.any(func(c: Vector3) -> bool: return Vector2(p.x - c.x, p.z - c.y).length() < c.z + more)


func _sound(b: SpellBody, at: String) -> void:
	for x: float in [b.mana, b.smoke, b.water, b.steam, b.charge]:
		if not is_finite(x) or x < -1.0e-3:
			_tell("amounts out of order: " + _kind(b), at)
			return
	if not is_finite(b.heat) or not is_finite(b.pressure) or absf(b.temp()) > 60.0 and b.bulk() > 0.05:
		_tell("heat out of order: " + _kind(b), at)
	for k in b.kids:
		_sound(k, at)


func _kind(b: SpellBody) -> String:
	return CastRecord._called(b, 1) if not b.is_shell or not b.kids.is_empty() else "empty shell"
