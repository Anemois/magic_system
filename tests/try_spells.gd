extends SceneTree
## Casts written spells at the first dummy in the hall and prints what they do.
## Run: godot --headless -s tests/try_spells.gd -- GKSP GGKUOP

func _init() -> void:
	for spell in OS.get_cmdline_user_args():
		var gap := 0.42
		if spell.contains("@"):
			gap = float(spell.get_slice("@", 1))
			spell = spell.get_slice("@", 0)
		var sim := SpellSim.new()
		sim.bounds = HallPlan.bounds()
		sim.pillars = HallPlan.pillars()
		for s in HallPlan.TARGETS:
			var t := Target.new()
			t.index = sim.targets.size()
			t.home = Vector3(s.x, 0, s.y)
			t.pos = t.home
			t.path = Vector3(s.z, 0, s.w)
			sim.targets.append(t)
		var c := sim.casters[0]
		c.pos = HallPlan.START
		c.aim = (sim.targets[0].center() - c.hand_pos()).normalized()
		var r := Bench.cast(spell, gap, 26.0, sim)
		var notes := ""
		if r.broke: notes += " TOO HOT"
		if r.crack: notes += " cracked"
		if r.burned: notes += " burned you"
		if r.lifted > 0.6: notes += " lifts %.1f m" % r.lifted
		if r.moved > 1.0: notes += " moves %.1f m" % r.moved
		if r.frozen > 0.5: notes += " freezes %.1f s" % r.frozen
		if r.events.has("arc"): notes += " %d arcs" % r.events.arc
		if not r.story.is_empty(): notes += "  [" + " > ".join(range(r.story.size()).map(func(i: int) -> String: return "%s %s" % [r.story[i], r.when[i] if r.when[i] >= 0.0 else "in hand"])) + "]"
		print("%-20s %-28s hits %d  power %5.1f  from %.1f to %.1f s, most %d%s" % [spell, CastRecord.name_of_words(spell), r.hits.size(), r.power, r.first_hit, r.last_hit, r.most, notes])
	quit()
