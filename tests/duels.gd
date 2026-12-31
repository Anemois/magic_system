extends SceneTree
## Lets opponents of every strength fight each other, to see that duels are fair,
## last long enough, and that no spell wins them all.
## Run: godot --headless -s tests/duels.gd -- 20

const HEALTH := Duel.HEALTH


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 12
	for pair: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(2, 2), Vector2i(1, 0), Vector2i(2, 1)]:
		var wins := [0, 0, 0]
		var long := 0.0
		var by := {}
		var self_harm := 0.0
		var harm := 0.0
		var broke := 0
		var casts := 0
		var most := 0
		var raised := 0
		var held := 0.0
		for i in n:
			var r := fight(pair.x, pair.y, i * 7 + 1)
			wins[r.winner] += 1
			long += r.time
			self_harm += r.self_harm
			harm += r.harm
			broke += r.broke
			casts += r.casts
			raised += r.raised
			held += r.held
			most = maxi(most, r.most)
			for k: String in r.by:
				by[k] = by.get(k, 0.0) + r.by[k]
		var top := by.keys()
		top.sort_custom(func(x: String, y: String) -> bool: return by[x] > by[y])
		print("%s against %s: %d to %d, %d undecided, %.0f s on average, %.1f casts a minute each, %.0f%% of harm to themselves, %d burst, most things %d, %.1f shields a duel stop %.0f%% of harm" % [
			Rival.LEVELS[pair.x].name, Rival.LEVELS[pair.y].name, wins[0], wins[1], wins[2], long / n, casts * 30.0 / long, 100.0 * self_harm / maxf(harm, 0.1), broke, most, raised / float(n), 100.0 * held / maxf(held + harm, 0.1)])
		print("      most harm: ", ", ".join(top.slice(0, 7).map(func(k: String) -> String: return "%s %.0f%%" % [k, 100.0 * by[k] / harm])))
	quit()


static func room() -> SpellSim:
	var sim := SpellSim.new()
	sim.bounds = HallPlan.bounds()
	sim.pillars = HallPlan.pillars()
	sim.air = Air.new(sim.bounds)
	sim.casters.append(Caster.new())
	for i in 2:
		var t := Target.new()
		t.index = i
		t.owner = i
		t.heal(HEALTH)
		sim.targets.append(t)
		sim.casters[i].index = i
		sim.casters[i].body = t
		sim.casters[i].pos = Vector3(0, 0, 6.0 if i == 0 else -6.0)
		t.pos = sim.casters[i].pos
	return sim


static func fight(first: int, second: int, luck: int, longest := 240.0) -> Dictionary:
	var sim := room()
	var next := [1]
	var ids := func() -> int:
		next[0] += 1
		return next[0]
	var rivals: Array[Rival] = []
	for i in 2:
		rivals.append(Rival.new(sim, sim.casters[i], sim.casters[1 - i], first if i == 0 else second, luck * 2 + i, ids))
		rivals[i].awake = true
		rivals[i].ready_for_round()
	var out := {winner = 2, time = longest, by = {}, harm = 0.0, self_harm = 0.0, broke = 0, casts = 0, most = 0, raised = 0, held = 0.0, sim = sim}
	var spells := {}
	for n in int(longest * 60):
		for r in rivals:
			r.update(1.0 / 60.0)
			spells[r.me.cast_id] = r.plan if r.plan != "" else spells.get(r.me.cast_id, "")
		sim.step()
		sim.step()
		out.most = maxi(out.most, sim.world.size())
		for e in sim.events:
			match e.type:
				"hurt":
					out.harm += e.power
					if sim.owners.get(e.cast_id, -1) == e.target:
						out.self_harm += e.power
					var s: String = spells.get(e.cast_id, "?")
					out.by[s] = out.by.get(s, 0.0) + e.power
				"overheat": out.broke += 1
				"shield": out.raised += int(e.what == "raised")
				"warded": out.held += e.power
				"release": out.casts += 1
				"beaten":
					out.winner = 1 - e.target
					out.time = sim.time()
		sim.events.clear()
		if out.winner < 2:
			break
	return out
