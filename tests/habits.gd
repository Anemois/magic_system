extends SceneTree
## Ways to win without thinking, played against every opponent. None of them should
## beat the Master most of the time.
## Run: godot --headless -s tests/habits.gd -- 10

const Fights := preload("res://tests/duels.gd")
const HABITS: Array[Dictionary] = [
	{name = "a fireball, over and over", spell = "GKSP"},
	{name = "the same, dashing out of everything", spell = "GKSP", dash = true},
	{name = "six Gathers and a fire beam", spell = "GGGGGGKKJPP"},
	{name = "six Gathers and a charge beam", spell = "GGGGGGZZJPP"},
	{name = "the same, dashing out of everything", spell = "GGGGGGZZJPP", dash = true},
	{name = "a fire spirit sent away", spell = "GGKSJVP"},
	{name = "three shocks in one shell", spell = "GGZSSP"},
	{name = "a fire tornado, over and over", spell = "GGKOP"},
]


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 10
	for h in HABITS:
		if a.size() > 1 and not a.slice(1).has(str(HABITS.find(h))):
			continue
		var line := ""
		for strength in 3:
			var wins := 0
			var long := 0.0
			var hits := 0.0
			for i in n:
				var r := play(h, strength, i * 13 + 5)
				wins += int(r.won)
				long += r.time
				hits += r.taken
			line += "   %s %d of %d (%.0f s, %.1f harm taken a minute)" % [Rival.LEVELS[strength].name, wins, n, long / n, hits / long * 60.0]
		print("%-34s%s" % [h.name, line])
	quit()


## Somebody who only knows this one thing, but aims like a good player.
static func play(habit: Dictionary, strength: int, luck: int) -> Dictionary:
	var sim := Fights.room()
	var next := [1]
	var ids := func() -> int:
		next[0] += 1
		return next[0]
	var me := sim.casters[0]
	var foe := sim.casters[1]
	var rival := Rival.new(sim, foe, me, strength, luck, ids)
	rival.awake = true
	rival.ready_for_round()
	var rng := RandomNumberGenerator.new()
	rng.seed = luck
	var spell: String = habit.spell
	var said := 0
	var wait := 0.5
	var side := 1.0
	var turn := 0.0
	var dash := 0.0
	var ready := 2.0
	var velocity := Vector3.ZERO
	var dt := 1.0 / 60.0
	var out := {won = false, time = 120.0, taken = 0.0}
	var limited: bool = (Player as Script).get_script_constant_map().has("DASHES")
	for n in 120 * 60:
		rival.update(dt)
		var to := foe.pos + Vector3(0, 1.15, 0) - me.hand_pos()
		var pace := SpellSim.PUSH_SPEED * maxf(1.0, spell.count("P"))
		var beam := spell.contains("J") and not spell.contains("S")
		to += rival.velocity.limit_length(5.2) * (0.0 if beam else to.length() / pace)
		var want := to.normalized()
		me.aim = me.aim.slerp(want, 1.0 - exp(-12.0 * dt)).normalized()
		me.yaw = atan2(-me.aim.x, -me.aim.z)
		me.aim_distance = to.length()
		turn -= dt
		if turn <= 0.0:
			turn = rng.randf_range(0.5, 1.4)
			side = -side
		var flat := Vector3(to.x, 0, to.z).normalized()
		var walk := (Vector3(-flat.z, 0, flat.x) * side + flat * clampf((to.length() - 8.0) * 0.4, -1.0, 1.0)).normalized()
		dash -= dt
		ready = minf(2.0, ready + dt / Player.DASH_REST) if limited else (2.0 if dash < -(Player.DASH_REST - Player.DASH_TIME) else 0.0)
		if habit.has("dash") and dash <= 0.0 and ready >= 1.0 and not me.stuck() and _in_danger(sim, me) and (me.hand.is_empty() or me.heat + sim.dash_cost(0) < me.limit()):
			dash = Player.DASH_TIME
			ready -= 1.0
			sim.dash(0)
		if me.stuck():
			velocity = Vector3.ZERO
		elif dash > 0.0:
			velocity = walk * Player.DASH_SPEED
		else:
			velocity = velocity.lerp(walk * (Player.PACE if me.hand.is_empty() else Player.PACE_CASTING), 1.0 - exp(-14.0 * dt))
		me.pos = HallPlan.keep_inside(me.pos + velocity * dt, 0.4)
		me.moving = true
		wait -= dt
		var streaming := sim.world.any(func(b: SpellBody) -> bool: return b.streams and b.caster == 0)
		if me.drop:
			sim.release(0)
			said = 0
			wait = 0.6
		elif wait <= 0.0 and not streaming:
			if said < spell.length():
				var word := Words.from_letter(spell[said])
				if said == 0:
					me.cast_id = ids.call()
				if me.heat + sim.cost(word) <= me.limit():
					sim.say(word)
					said += 1
					wait = 0.24
			else:
				sim.release(0)
				said = 0
				wait = 0.35
		sim.step()
		sim.step()
		for e in sim.events:
			if e.type == "hurt" and e.target == 0:
				out.taken += e.power
			elif e.type == "beaten":
				out.won = e.target == 1
				out.time = sim.time()
				return out
		sim.events.clear()
	return out


## Something will arrive within a fifth of a second.
static func _in_danger(sim: SpellSim, me: Caster) -> bool:
	for b in sim.world:
		if b.caster == me.index or b.planted or b.bound() or b.age < 0.2:
			continue
		if b.streams:
			return true
		var pace := b.vel * b.tempo * b.here
		var to := me.pos + Vector3(0, 1, 0) - b.pos
		if pace.length() > 1.0 and to.dot(pace) > 0.0 and to.length() < pace.length() * 0.3 + 0.6:
			return true
	return false
