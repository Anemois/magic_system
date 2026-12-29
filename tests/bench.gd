class_name Bench
## Casts a written-down spell in an empty room and reports what happened.
## Letters are in Words.LETTERS, gaps are seconds after each word.

static func room(classic := false) -> SpellSim:
	var sim := SpellSim.new()
	sim.classic = classic
	sim.casters[0].pos = Vector3(-0.55, 0.0, 0.5)     # puts the hands at x 0, z 0
	for x: float in [-2.2917, 0.0, 2.2917]:
		var t := Target.new()
		t.index = sim.targets.size()
		t.home = Vector3(x, 0.0, -11.0417)
		t.pos = t.home
		sim.targets.append(t)
	if classic:
		sim.bounds = AABB(Vector3(-3.9583, 0, -13.125), Vector3(7.9167, 10, 15.0))
	return sim


static func cast(spell: String, gaps: Variant, seconds := 12.0, classic := false, sim: SpellSim = null) -> Dictionary:
	if sim == null:
		sim = room(classic)
	var out := {hits = {}, power = 0.0, broke = false, crack = false, burned = false, time = 0.0, most = 0,
			lifted = 0.0, moved = 0.0, frozen = 0.0, events = {}, names = {}, first_hit = -1.0, last_hit = -1.0, sim = sim}
	var next := 0
	var at := 0.0
	var released := false
	for n in int(seconds * SpellSim.HZ):
		while not released and next <= spell.length() and sim.time() >= at - 1e-6:
			if next == spell.length():
				sim.release()
				released = true
				out.time = sim.time()
				break
			sim.say(Words.from_letter(spell[next]))
			at += gaps[next] if gaps is Array else gaps
			next += 1
			if sim.casters[0].drop:
				break
		for pass_number in 2:
			if not released and sim.casters[0].drop:
				sim.release()
				released = true
				out.time = sim.time()
			if pass_number == 0:
				sim.step()
		for e in sim.events:
			out.events[e.type] = out.events.get(e.type, 0) + 1
			match e.type:
				"hurt":
					out.hits[e.target] = out.hits.get(e.target, 0.0) + e.power
					out.power += e.power
					if out.first_hit < 0.0:
						out.first_hit = sim.time() - out.time
					out.last_hit = sim.time() - out.time
				"react": out.names[e.name] = out.names.get(e.name, 0) + 1
				"overheat": out.broke = true
				"crack": out.crack = out.crack or e.in_hand
				"blast": out.burned = out.burned or not e.burned.is_empty()
		sim.events.clear()
		out.most = maxi(out.most, sim.world.size() + sim.casters[0].hand.size())
		for t in sim.targets:
			out.lifted = maxf(out.lifted, t.pos.y)
			out.moved = maxf(out.moved, Vector2(t.pos.x - t.home.x, t.pos.z - t.home.z).length())
			out.frozen = maxf(out.frozen, t.frozen)
		if released and sim.world.is_empty() and sim.casters[0].waiting.is_empty() and classic:
			break
	return out
