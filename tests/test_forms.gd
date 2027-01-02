extends "res://tests/test_duel.gd"
## Run: godot --headless -s tests/test_forms.gd
## Time, shields, beams, waves, walls, orbs, fences, companions and
## layers. None of them has a word of its own.


func _init() -> void:
	_time()
	_in_hand()
	_counters()
	_shapes()
	_wills()
	_carried()
	_ends()
	_kept_in_all_forms()
	print("FAILED: %d" % failed if failed else "all forms work")
	quit(1 if failed else 0)


## What a whirlwind carries stays round it while it flies.
func _carried() -> void:
	var sim := Duels.room()
	sim.casters[0].aim = Vector3.FORWARD
	_say(sim, "GSVOGGKOP")
	sim.release(0)
	var most := 0.0
	var seen := 0
	for i in int(2.0 * SpellSim.HZ):
		sim.step()
		for b in sim.world:
			if b.holder != null and i > SpellSim.HZ / 2.0:
				seen += 1
				most = maxf(most, Vector2(b.pos.x - b.holder.pos.x, b.pos.z - b.holder.pos.z).length() - b.holder.reach())
	check("orbs round a tornado keep up with it", seen > 0 and most < 1.2, "%.2f m outside it" % most)


## Two mages, `apart` metres from each other, facing each other.
func _pair(apart := 9.0) -> SpellSim:
	var sim := Duels.room()
	for i in 2:
		var c := sim.casters[i]
		c.pos = Vector3(3.0, 0, 9.0 + (apart / 2.0) * (1.0 if i == 0 else -1.0))
		c.yaw = 0.0 if i == 0 else PI
		c.body.pos = c.pos
		c.cast_id = 100 + i
		c.aim_distance = apart
		c.aim = (sim.casters[1 - i].pos + Vector3(0, 1.15, 0) - c.hand_pos()).normalized() if i == 1 else Vector3.FORWARD
	var a := sim.casters[0]
	a.aim = (sim.casters[1].pos + Vector3(0, 1.15, 0) - a.hand_pos()).normalized()
	return sim


## Casts for the first mage and lets it run. Harm to the second one.
func _shoot(words: String, apart := 9.0, seconds := 6.0) -> Dictionary:
	var sim := _pair(apart)
	_say(sim, words)
	sim.release(0)
	return _watch(sim, seconds)


func _watch(sim: SpellSim, seconds: float) -> Dictionary:
	var out := {sim = sim, harm = [0.0, 0.0], first = -1.0, last = 0.0, events = {}, slowest = 1.0, fastest = 1.0, frozen = 0.0, burning = 0.0, lifted = 0.0, far = 0.0, stories = [], beam = 0.0}
	var from := sim.casters[1].pos
	var start := sim.time()
	for i in int(seconds * SpellSim.HZ):
		sim.step()
		for e in sim.events:
			out.events[e.type] = out.events.get(e.type, 0) + 1
			if e.type == "hurt":
				out.harm[e.target] += e.power
				if e.target == 1:
					out.last = sim.time() - start
					if out.first < 0.0:
						out.first = out.last
			elif e.type == "change":
				out.stories.append(e.name)
		sim.events.clear()
		var t := sim.targets[1]
		if sim.world.any(func(b: SpellBody) -> bool: return b.streams):
			out.beam += SpellSim.DT
		out.slowest = minf(out.slowest, t.tempo)
		out.fastest = maxf(out.fastest, t.tempo)
		out.frozen = maxf(out.frozen, t.frozen)
		out.burning = maxf(out.burning, t.burning)
		out.lifted = maxf(out.lifted, t.pos.y)
		out.far = maxf(out.far, t.pos.distance_to(from))
	return out


func _time() -> void:
	# In the hand: what is drawn together reacts sooner
	var a := _cracks_after("GKKSGFS")
	var b := _cracks_after("GKKSGFSVV")
	check("a spell that is drawn together reacts sooner", b < 0.6 * a, "cracks after %.1f instead of %.1f s" % [b, a])
	# Round a strong pull, time drags
	var harm := []
	for words: String in ["GGGGFO", "GGGGFVO"]:
		var sim := _pair(8.0)
		_say(sim, words)
		var whirl := sim.casters[0].hand[0]
		sim.casters[0].hand = []
		whirl.roots = true
		whirl.planted = true
		whirl.free = true
		whirl.pos = Vector3(3.0, 0.2, 9.0)
		sim.world.append(whirl)
		sim.casters[1].pos = Vector3(3.0, 0, 7.4)
		sim.targets[1].pos = sim.casters[1].pos
		for i in 40:
			sim.step()
		harm.append(sim.targets[1].tempo)
	check("time drags round a strong pull", harm[0] == 1.0 and harm[1] < 0.85, "x%.2f" % harm[1])
	var hot: Array[int] = []
	for tempo: float in [2.0, 1.0]:
		var sim := _pair(6.0)
		sim.casters[0].body.tempo = tempo
		sim.casters[0].heat = 1200
		for i in 20:
			sim.step()
		hot.append(sim.casters[0].heat)
	check("fast hands cool faster", hot[0] < hot[1] - 200, "%d against %d" % hot)


func _cracks_after(words: String) -> float:
	var sim := _pair()
	_say(sim, words)
	for i in 60 * SpellSim.HZ:
		sim.step()
		if sim.casters[0].hand.is_empty():
			return i / float(SpellSim.HZ)
	return 60.0


func _in_hand() -> void:
	# Ice in the hands cools them, fire keeps them hot
	var left := {}
	for words: String in ["G", "GFF", "GKK"]:
		var sim := _pair()
		_say(sim, words)
		sim.casters[0].heat = 1500
		for i in 45:
			sim.step()
		left[words] = sim.casters[0].heat
	check("holding ice cools your hands, holding fire does not", left.GFF < left.G - 60 and left.GKK > left.G + 60, "%d, %d, %d left" % [left.GFF, left.G, left.GKK])
	var sim := _pair()
	_say(sim, "GFF")
	var before := sim.casters[0].hand[0].temp()
	sim.casters[0].heat = 1700
	for i in 60:
		sim.casters[0].heat = 1700
		sim.step()
	check("and the ice pays for it", sim.casters[0].hand[0].temp() > before + 0.03, "%.2f to %.2f" % [before, sim.casters[0].hand[0].temp()])
	# Two loose things side by side
	sim = _pair()
	_say(sim, "GKKG")
	var hand := sim.casters[0].hand
	var gap := hand[0].temp() - hand[1].temp()
	for i in 120:
		sim.step()
	check("what you hold side by side passes heat on", hand[0].temp() - hand[1].temp() < gap * 0.85, "%.2f to %.2f" % [gap, hand[0].temp() - hand[1].temp()])
	sim = _pair()
	_say(sim, "GZZG")
	for i in 30:
		sim.step()
	check("and charge jumps between them", sim.casters[0].hand[1].charge > 0.5 and sim.casters[0].hand[1].heat > 0.1)


func _spirit(sim: SpellSim) -> SpellBody:
	for b in sim.world:
		if b.lives() and not b.dead:
			return b
	return null


## The second mage throws. The first one says these words with empty hands, `early`
## seconds before it arrives, and looks this much to the side.
func _block(spell: String, words: String, early := 0.2, aside := 0.0, seconds := 4.0, before := 0.0) -> Dictionary:
	var sim := _pair()
	if before > 0.0:                              # raised before the other one even throws
		sim.casters[0].aim = (sim.casters[1].pos - sim.casters[0].pos).normalized()
		_say(sim, words)
		words = ""
		for i in int(before * SpellSim.HZ):
			sim.step()
	_say(sim, spell, 1)
	sim.release(1)
	var c := sim.casters[0]
	c.aim = (sim.casters[1].pos - c.pos).normalized().rotated(Vector3.UP, aside)
	var out := {events = {}, up = false}
	for i in int(seconds * SpellSim.HZ):
		if not out.up:
			for b in sim.world:
				var d := b.pos.distance_to(c.pos + Vector3(0, Shield.HIGH, 0)) - Shield.AWAY
				if b.caster == 1 and d < b.vel.length() * early:
					out.up = true
					_say(sim, words)
					break
		sim.step()
		for e in sim.events:
			out.events[e.type] = out.events.get(e.type, 0) + 1
		sim.events.clear()
	out.merge({sim = sim, mine = Duel.HEALTH - sim.targets[0].health, theirs = Duel.HEALTH - sim.targets[1].health})
	return out


func _counters() -> void:
	var none := _block("GKSP", "")
	check("a fireball hurts", none.mine > 2.5, "%.1f" % none.mine)
	for word: String in ["P", "V", "O", "R", "F", "X"]:
		var r := _block("GKSP", word)
		if r.mine < none.mine - 0.01 or r.theirs > 0.0:
			check("no other word stops a spell: " + word, false, "%.1f" % r.mine)
	check("only a shield stops it", _block("GKSP", "S").mine == 0.0 and _block("GKSP", "S").events.get("warded", 0) == 1)
	check("not behind your back", _block("GKSP", "S", 0.2, 2.0).mine > none.mine - 0.5)

	# Bigger spells need a smaller shield
	var plain := _block("GGKKSSP", "S")
	var drawn := _block("GGKKSSP", "SVV")
	check("a wide one breaks under a big spell, and the rest comes through", plain.events.has("broken") and plain.mine > 2.0 and plain.mine < _block("GGKKSSP", "").mine - 2.0, "%.1f instead of %.1f" % [plain.mine, _block("GGKKSSP", "").mine])
	check("a small one holds", drawn.mine == 0.0 and not drawn.events.has("broken"))
	check("but only for a moment", _block("GGKKSSP", "SVV", 0.2, 0.0, 4.0, 0.6).mine > 2.0, "%.1f when it is raised too early" % _block("GGKKSSP", "SVV", 0.2, 0.0, 4.0, 0.6).mine)
	check("and only in the right place", _block("GGKKSSP", "S", 0.2, 0.6).events.has("warded") and not _block("GGKKSSP", "SVV", 0.2, 0.6).events.has("warded"))
	var last := []
	for pulls in 4:
		var sim := _pair()
		_say(sim, "S" + "V".repeat(pulls))
		var c := sim.casters[0]
		last.append([c.shield.radius(), c.shield.health, 0.0])
		while c.shield != null:
			sim.step()
			last[-1][2] += SpellSim.DT
	check("each Pull: half as big, twice as strong, gone twice as fast", range(1, 4).all(func(i: int) -> bool:
		return absf(pow(last[i][0] / last[i - 1][0], 2.0) - 0.5) < 0.01 and absf(last[i][1] / last[i - 1][1] - 2.0) < 0.01 and absf(last[i][2] / last[i - 1][2] - 0.5) < 0.03),
		", ".join(last.map(func(x: Array) -> String: return "%.2f m %.0f for %.1f s" % x)))

	var sim := _pair()
	_say(sim, "SV")
	for i in 60:
		sim.step()
	var worn := sim.casters[0].shield.share()
	_say(sim, "S")
	check("Shell again mends it", worn < 0.8 and sim.casters[0].shield.share() == 1.0)
	_say(sim, "G")
	check("and Gather takes it down", sim.casters[0].shield == null and sim.casters[0].hand.size() == 1)
	_say(sim, "S")
	check("with something in your hands, Shell goes round that", sim.casters[0].shield == null and sim.casters[0].hand[0].is_shell)
	sim = _pair()
	sim.casters[0].heat = 0
	sim.say(Words.Id.SHELL)
	var hot := sim.casters[0].heat
	for i in 24:
		sim.step()
	check("hands cool slower behind it", hot - sim.casters[0].heat < 24 * SpellSim.HEAT_COOL * 0.6)

	# What it does not stop, and what it does
	check("a tornado goes round it", _block("GGKOP", "S", 0.2, 0.0, 6.0).mine > 1.0, "%.1f" % _block("GGKOP", "S", 0.2, 0.0, 6.0).mine)
	sim = _pair(7.0)
	_say(sim, "S")
	sim.casters[0].aim = Vector3.FORWARD
	_say(sim, "GGGGKKJPP", 1)
	sim.release(1)
	var beam := _watch(sim, 2.5)
	sim = _pair(7.0)
	_say(sim, "GGGGKKJPP", 1)
	sim.release(1)
	var bare := _watch(sim, 2.5)
	check("a beam burns through it in the end", beam.harm[0] < bare.harm[0] * 0.7 and beam.events.has("broken"), "%.1f instead of %.1f" % [beam.harm[0], bare.harm[0]])
	check("lightning too", _block("GGZSP", "SV").mine < _block("GGZSP", "").mine * 0.4, "%.1f instead of %.1f" % [_block("GGZSP", "SV").mine, _block("GGZSP", "").mine])
	sim = _pair()
	_say(sim, "GGKSJV")
	sim.release(0)
	_watch(sim, 0.5)
	_say(sim, "GKSP", 1)
	sim.release(1)
	check("a companion does not guard you", _watch(sim, 2.0).harm[0] > 2.5)

	# Spell against spell
	var r := {}
	for pair: Array in [["GKSP", "GKSP"], ["GKSP", "GFSP"], ["GGFSP", "GKSP"]]:
		sim = _pair()
		_say(sim, pair[0], 0)
		_say(sim, pair[1], 1)
		sim.release(0)
		sim.release(1)
		r = _watch(sim, 3.0)
		check("%s meets %s in the air" % pair, "Clash" in r.stories, "%.1f and %.1f harm" % [r.harm[0], r.harm[1]])
	sim = _pair(6.0)
	_say(sim, "GKSSSP", 0)
	_say(sim, "GKSP", 1)
	sim.release(0)
	sim.release(1)
	r = _watch(sim, 3.0)
	check("the thicker shell goes on", r.harm[1] > 2.0 and r.harm[0] < 1.0, "%.1f and %.1f harm" % [r.harm[0], r.harm[1]])
	var turned := []
	for spell: String in ["GKSP", "GGGKSSP"]:
		sim = _pair(9.0)
		_say(sim, "GGFOP", 0)
		sim.release(0)
		_say(sim, spell, 1)
		sim.release(1)
		turned.append(_watch(sim, 2.5).harm[0])
	check("a whirl carries off what is lighter than itself, no more", turned[0] < 1.0 and turned[1] > 2.0, "%.1f and %.1f harm" % turned)


func _shapes() -> void:
	var r := _shoot("GGKJP", 7.0, 0.12)
	check("a pierced flame is a beam, there at once", r.sim.world.size() == 1 and r.sim.world[0].streams and r.first > 0.0 and r.first < 0.12)
	r = _shoot("GGKJP", 7.0)
	check("it burns while it lasts", r.harm[1] > 3.0 and r.burning > 0.0 and r.beam > 0.6, "%.1f harm in %.1f s" % [r.harm[1], r.beam])
	check("out of its reach it does nothing", _shoot("GGKJ", 7.0).harm[1] == 0.0)
	check("half of it is over sooner", _shoot("GKJP", 7.0).beam < r.beam)
	r = _shoot("GGFJP", 7.0)
	check("an ice beam freezes", r.frozen > 1.0, "%.1f harm, %.1f s" % [r.harm[1], r.frozen])
	r = _shoot("GGZJP", 7.0)
	check("a lightning beam hurts", r.harm[1] > 3.0, "%.1f harm" % r.harm[1])
	r = _shoot("GGJP", 7.0)
	check("a beam of plain mana pushes", r.far > 1.0 and r.harm[1] < 2.0, "%.1f m" % r.far)

	r = _shoot("GGFKP", 7.0)
	check("a wave of water carries you off", r.far > 1.0 and r.sim.targets[1].water > 0.1, "%.1f m, %.1f harm" % [r.far, r.harm[1]])
	r = _shoot("GGKP", 7.0)
	check("a wave of fire", r.harm[1] > 2.0 and r.burning > 0.0, "%.1f harm" % r.harm[1])
	var sim := _pair(8.0)
	_say(sim, "GGFKP", 0)
	_say(sim, "GKSP", 1)
	sim.release(0)
	sim.release(1)
	r = _watch(sim, 3.0)
	check("a water wave takes a fireball along", r.harm[0] < 1.0, "%.1f harm" % r.harm[0])

	# Walls
	sim = _pair(7.0)
	_wall(sim, "GGFRPP")
	check("ice that rises from the ground is a wall", sim.solids.size() == 1 and sim.solids[0].breadth() > 1.3, "%.1f m wide" % (sim.solids[0].breadth() * 2.0 if sim.solids.size() > 0 else 0.0))
	_say(sim, "GKSP", 1)
	sim.release(1)
	r = _watch(sim, 2.0)
	check("nothing gets through ice", r.harm[0] == 0.0)
	sim = _pair(7.0)
	_wall(sim, "GGFRPP")
	var at := sim.solids[0].pos + Vector3(0, 0, 0.1)
	check("nor do you", sim.out_of_walls(at, 0.4).distance_to(at) > 0.5)
	for i in 6:
		_say(sim, "GGKSP", 1)
		sim.release(1)
		_watch(sim, 1.5)
	check("but it can be broken", sim.solids.is_empty())
	sim = _pair(7.0)
	_wall(sim, "GGGFKRPP")
	_say(sim, "GKSP", 1)
	sim.release(1)
	r = _watch(sim, 2.0)
	check("a curtain of water damps a fireball", r.harm[0] < _block("GKSP", "").mine * 0.85, "%.1f harm" % r.harm[0])
	r = _shoot("GGKRP", 5.0, 3.0)
	check("a pillar of fire comes up where you look", r.events.has("risen") and r.harm[1] > 1.0, "%.1f harm" % r.harm[1])


func _wall(sim: SpellSim, words: String) -> void:
	_say(sim, words, 0)
	sim.casters[0].aim = Vector3.FORWARD
	sim.release(0)
	for b in sim.world:
		b.pos = Vector3(3.0, 0.4, 9.4)
		b.vel = Vector3(0, -1.0, 0)
	_watch(sim, 0.3)


func _wills() -> void:
	# Charge that floats round you
	var r := _shoot("GGZVOX", 4.0, 5.0)
	check("charge that circles you zaps who comes near", r.harm[1] > 1.0 and r.events.get("arc", 0) >= 3, "%.1f harm, %d arcs" % [r.harm[1], r.events.get("arc", 0)])
	r = _shoot("GGZVOX", 11.0, 1.0)
	check("but not from far away", r.harm[1] == 0.0)
	r = _shoot("GGZVOX", 30.0, 6.0)
	check("two orbs spark now and then, not all the time", r.events.get("arc", 0) > 2 and r.events.arc < 10, "%d arcs in 6 s" % r.events.get("arc", 0))
	r = _shoot("GGZVOX", 11.0, 1.0)
	var sim: SpellSim = r.sim
	sim.release(0)
	r = _watch(sim, 0.2)
	check("shooting with empty hands strikes where you aim", r.harm[1] > 2.0, "%.1f harm" % r.harm[1])

	# A shell with a hole that pulls, and is not thrown: nobody wrote "spirit" anywhere
	var direct: float = _shoot("GGKSP", 7.0, 10.0).harm[1]
	for words: String in ["GGKSJV", "GGFSJV", "GGZSJV"]:
		r = _shoot(words, 6.0, 12.0)
		check("sealed %s that leaks and pulls fights for you" % {K = "fire", F = "ice", Z = "charge"}[words[2]], r.harm[1] > 0.8 and r.harm[0] < 0.5, "%.1f harm over %.1f s" % [r.harm[1], r.last])
		check("but does no more than a shot that hits", r.harm[1] < direct * 1.4, "%.1f against %.1f" % [r.harm[1], direct])
	check("without the hole it only floats", _shoot("GGFSV", 6.0, 4.0).harm[1] == 0.0)
	check("without the Pull it only drops", _shoot("GGFSJ", 6.0, 4.0).harm[1] == 0.0)
	r = _shoot("GGZSJV", 15.0, 6.0)
	check("it stays with you", r.harm[1] == 0.0 and r.sim.world.any(func(b: SpellBody) -> bool: return b.lives() and b.pos.distance_to(r.sim.casters[0].pos) < 4.0))
	r = _shoot("GGZXRPP", 9.0, 4.0)
	check("two charged pools make a fence", r.events.get("arc", 0) >= 2, "%d arcs" % r.events.get("arc", 0))

	# With a Root it stays where it is, and with a Push after that it stands where you look
	r = _shoot("GGKSJVR", 6.0, 8.0)
	var spirit: SpellBody = _spirit(r.sim)
	check("rooted, a spirit stays behind", spirit != null and spirit.planted and spirit.pos.distance_to(r.sim.casters[0].pos) < 2.5 and r.harm[1] > 0.5, "%.1f harm" % r.harm[1])
	r = _shoot("GGKSJVRP", 9.0, 4.0)
	spirit = _spirit(r.sim)
	check("rooted and pushed, it stands further off", spirit != null and spirit.pos.distance_to(r.sim.casters[0].pos) > 4.0)
	# Thrown, it goes off on its own
	r = _shoot("GGKSJVP", 14.0, 9.0)
	spirit = _spirit(r.sim)
	check("thrown, it finds somebody far away", r.harm[1] > 0.5 and spirit != null and spirit.pos.distance_to(r.sim.casters[1].pos) < 7.0, "%.1f harm" % r.harm[1])
	check("but does no more than a shot that hits either", r.harm[1] < direct * 1.4, "%.1f against %.1f" % [r.harm[1], direct])
	sim = _pair(9.0)
	for i in 3:
		_say(sim, "GGKSJVP")
		sim.casters[0].aim = Vector3.FORWARD
		sim.release(0)
	var three: float = _watch(sim, 9.0).harm[1]
	check("three of them share one will", three < r.harm[1] * 2.2, "%.1f against %.1f" % [three, r.harm[1]])
	sim = _pair(9.0)
	_say(sim, "GGKSJVP")
	sim.casters[0].aim = Vector3.FORWARD
	sim.release(0)
	_watch(sim, 1.6)
	spirit = _spirit(sim)
	var gap := spirit.pos - sim.casters[1].hand_pos()
	sim.casters[1].aim = (gap + spirit.vel * gap.length() / SpellSim.PUSH_SPEED).normalized()
	_say(sim, "GGFSSP", 1)
	sim.release(1)
	_watch(sim, 0.6)
	check("and it can be shot down", _spirit(sim) == null)

	# Beams
	var small: Dictionary = _shoot("GGZJPP", 7.0, 8.0)
	var large: Dictionary = _shoot("GGGGGGZZJPP", 7.0, 0.8)
	check("a bigger beam lasts longer, it is not stronger", large.harm[1] < 6.0, "%.1f harm in the first 0.8 s" % large.harm[1])
	sim = _pair(7.0)
	sim.casters[0].aim = Vector3.FORWARD
	_say(sim, "GGGGGGZZJPP")
	sim.release(0)
	_watch(sim, 0.4)
	_say(sim, "G")
	sim.step()
	check("the next word ends it", not sim.world.any(func(b: SpellBody) -> bool: return b.streams and not b.dead))

	sim = _pair(7.0)
	sim.casters[0].aim = Vector3.FORWARD
	_say(sim, "GGGGGGZZJPP")
	sim.release(0)
	_watch(sim, 0.4)
	sim.dash(0)
	sim.step()
	check("and so does a dash", not sim.world.any(func(b: SpellBody) -> bool: return b.streams and not b.dead))

	# Heavy hands
	sim = _pair()
	sim.air = null
	_say(sim, "GGGGGGGG")
	var cold: Array[int] = []
	for i in 2:
		var c := sim.casters[i]
		c.heat = 1500
	for i in 40:
		sim.step()
	cold = [sim.casters[0].heat, sim.casters[1].heat]
	check("full hands cool slower", cold[0] > cold[1] + 100, "%d against %d left" % cold)
	sim.casters[0].heat = 0
	sim._hurt(sim.targets[0], 4.0, Vector3.ZERO, SpellBody.State.FIRE, 0)
	check("and a hit shakes them", sim.casters[0].heat > 200, "%d" % sim.casters[0].heat)

	# Caught by a whirlwind, a dash takes you out
	var caught: Array[float] = []
	for dash: bool in [false, true]:
		sim = _pair(6.0)
		_say(sim, "GGKOP")
		sim.release(0)
		var aloft := 0.0
		for i in 8 * SpellSim.HZ:
			sim.step()
			aloft += SpellSim.DT if sim.casters[1].pos.y > 0.15 else 0.0
			if dash and aloft > 1.0 and aloft < 1.2:      # what the player does for 0.2 s
				if aloft - SpellSim.DT <= 1.0:
					sim.dash(1)
				sim.casters[1].pos = HallPlan.keep_inside(sim.casters[1].pos + Vector3.RIGHT * Player.DASH_SPEED * SpellSim.DT, 0.4)
		caught.append(aloft)
	check("a dash leaves a whirlwind that carries you", caught[0] > 5.0 and caught[1] < 2.6, "%.1f s in the air, %.1f with a dash" % [caught[0], caught[1]])

	# Layers
	r = _shoot("GGZVOXGGFOP", 7.0, 6.0)
	check("a blizzard with sparks round it does both", r.events.get("arc", 0) >= 2 and r.lifted > 0.3 and r.harm[1] > 2.0, "%d arcs, lifted %.1f m, %.1f harm" % [r.events.get("arc", 0), r.lifted, r.harm[1]])
	r = _shoot("GKSXGGKOP", 7.0, 6.0)
	check("a tornado throws what it carries", r.events.get("acts", 0) + r.events.get("impact", 0) >= 1, "%.1f harm" % r.harm[1])
	r = _shoot("GGGKOSJVSP", 9.0, 9.0)
	check("a ball that opens into something that throws", r.events.has("impact") and r.events.get("acts", 0) > 0, "%s" % r.events)

	# What it hunts
	sim = _pair(12.0)
	_say(sim, "GFSVP", 0)
	sim.casters[0].aim = Vector3.FORWARD
	_say(sim, "GKKSP", 1)
	sim.release(1)
	_watch(sim, 0.3)
	sim.release(0)
	sim.step()
	r = _watch(sim, 0.05)
	var hunter := sim.world.filter(func(b: SpellBody) -> bool: return b.caster == 0)
	check("cold hunts the fireball, not the mage", hunter.size() == 1 and hunter[0].prey is SpellBody)


## What stays must also stop, and nothing may be let go that nobody let go.
func _ends() -> void:
	for words: String in ["GGKSJVP", "GGZSJVP", "GGFSJVRP", "GKSSJP", "GKSXGSJRP"]:
		var r := _shoot(words, 6.0, 45.0)
		check("nothing empty is left of " + words, not r.sim.world.any(func(b: SpellBody) -> bool: return b.is_shell and b.kids.is_empty()), "%d things" % r.sim.world.size())
	var sim := _pair()
	sim.casters[0].pos = HallPlan.keep_inside(Vector3(99.0, 0, 3.0), 0.4)
	sim.casters[0].aim = Vector3.FORWARD
	_say(sim, "GKSP")
	sim.release(0)
	_watch(sim, 0.5)
	check("a shot along the wall does not burst in your hand", sim.world.size() == 1 and sim.world[0].pos.z < -1.0)
	sim.world.clear()
	_say(sim, "GGKSJVGGZVOX")
	sim.release(0)
	var out := -9.0
	for i in 600:
		sim.casters[0].yaw = i * 0.01
		sim.step()
		for b in sim.world:
			out = maxf(out, absf(b.pos.x) - HallPlan.SHELF_FACE)
	check("what stays with you does not go into the wall", out < 0.0, "%.2f m" % out)

	sim = _pair()
	sim.air = null
	_say(sim, "GGKSJVP")
	sim.release(0)
	var idle := 0.0
	for i in 12 * SpellSim.HZ:
		sim.casters[1].pos = HallPlan.keep_inside(Vector3(99.0, 0, 3.0), 0.4)
		var roamer := _spirit(sim)
		var was := roamer.pos if roamer != null else Vector3.ZERO
		sim.step()
		idle += SpellSim.DT if i > 3 * SpellSim.HZ and roamer != null and was.distance_to(roamer.pos) < 0.4 * SpellSim.DT else 0.0
	check("a spirit does not get stuck where a wall cuts off its way round somebody", idle < 1.0, "still for %.1f s" % idle)

	sim = _pair()
	_say(sim, "GGKSJV")
	sim.release(0)
	var spirit: SpellBody = _spirit(sim)
	for i in 5:
		sim.say(Words.Id.GATHER, 0)
	check("bursting a spell in your hands does not send off your spirit", sim.casters[0].drop and sim.casters[0].hand.is_empty())
	sim.release(0)
	check("nor does letting go after that", spirit.bound() and not sim.casters[0].drop)
	_say(sim, "S")
	sim.casters[0].drop = true                    # a fire beside you reached your empty hands
	sim.release(0)
	check("and a fire beside you leaves your shield up", sim.casters[0].shield != null and spirit.bound())
	sim.casters[0].heat = 1700
	sim.say(Words.Id.PULL, 0)
	check("too many words at once do take it down", sim.casters[0].shield == null)

	sim = _pair()
	sim.air = null
	_say(sim, "G".repeat(230))
	sim.casters[0].heat = 1000
	_watch(sim, 1.0)
	check("even the heaviest hands cool in the end", sim.casters[0].heat < 1000, "%d of 1000 left" % sim.casters[0].heat)

	sim = _pair(7.0)
	sim.casters[0].aim = Vector3.FORWARD
	_say(sim, "GGGGKKJPP")
	sim.release(0)
	_watch(sim, 0.3)
	_say(sim, "C")
	sim.step()
	check("Chill is a word too, and ends a beam", not sim.world.any(func(b: SpellBody) -> bool: return b.streams))

	sim = _pair(6.0)
	_say(sim, "GGKSJVP")
	sim.casters[0].aim = Vector3.FORWARD
	sim.release(0)
	_watch(sim, 1.0)
	sim.targets[0].health = 0.0
	check("the spirits of a fallen mage do nothing any more", _watch(sim, 5.0).harm[1] == 0.0)

	sim = _pair()
	var wind := SpellBody.mote(0.2)
	wind.spin = 1.0
	wind.free = true
	var orb := SpellBody.mote(5.0)
	orb.pull = 1
	orb.free = true
	orb.holder = wind
	sim.world.append_array([wind, orb] as Array[SpellBody])
	for i in SpellSim.MAX_WORLD:
		var b := SpellBody.mote(3.0)
		b.free = true
		sim.world.append(b)
	sim._make_room()
	check("what has to make room is gone for those who went with it", wind.dead and sim.world.size() == SpellSim.MAX_WORLD)

	# A round that is over
	sim = _pair(6.0)
	var duel := Duel.new(0)
	duel.phase = Duel.Phase.FIGHT
	_say(sim, "GGGKKSSP", 1)
	sim.targets[0].health = 1.0
	sim.casters[1].aim = (sim.targets[0].center() - sim.casters[1].hand_pos()).normalized()
	sim.release(1)
	_say(sim, "GGG", 0)
	sim.targets[1].health = 0.0
	check("a round ends when one has fallen", duel.update(sim) == "round" and duel.last_winner == 0 and sim.casters[0].hand.is_empty())
	var hurt := _watch(sim, 2.0)
	check("and the winner does not fall after it", hurt.harm[0] > 1.0 and not sim.targets[0].beaten() and sim.targets[0].health == 1.0, "%.1f harm" % hurt.harm[0])
	duel.phase = Duel.Phase.OVER
	check("a duel that is over says so for as long as somebody asks", duel.update(sim) == "over" and duel.update(sim) == "over")


## Mana is never made or lost, in any form.
func _kept_in_all_forms() -> void:
	var worst := 0.0
	var which := ""
	for words: String in ["GGKJP", "GGFKP", "GGFRPP", "GGZVOX", "GGKSJV", "GGZSJVP", "GKSXGGKOP", "GGFVRP", "GGKSGFV", "GFSVP", "GGGKOSJVSP"]:
		for reply: String in ["P", "V", "F", "X", "J", "S", "O", "R"]:
			var sim := _pair(6.0)
			var all := _all_mana(sim)
			_say(sim, words, 0)
			_say(sim, "GKSP", 1)
			sim.release(0)
			sim.release(1)
			for n in 8:
				for i in 40:
					sim.step()
				_say(sim, reply, 0)
				_say(sim, reply, 1)
				if n % 3 == 2:
					sim.release(0)
					sim.release(1)
				sim.events.clear()
			for i in 200:
				sim.step()
			if absf(_all_mana(sim) - all) > maxf(worst, 0.05):
				which = "%s answered by %s" % [words, reply]
			worst = maxf(worst, absf(_all_mana(sim) - all))
	check("mana is kept in every form", worst < 0.05, "worst %.3f %s" % [worst, which])
	var ends: Array[String] = []
	for n in 2:
		var sim := _pair(7.0)
		_say(sim, "GGZVOX", 0)
		sim.release(0)
		_say(sim, "GGKSJV", 1)
		sim.release(1)
		_watch(sim, 4.0)
		ends.append("%.6f %.6f %d" % [sim.targets[0].health, sim.targets[1].health, sim.world.size()])
	check("the same duel ends the same", ends[0] == ends[1], ends[0])
