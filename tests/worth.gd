extends SceneTree
## Is any word always worth saying? Adds each word at every place in many spells and
## compares the harm done for each second spent casting. A word that improves nearly
## every spell is a rule that only makes things stronger, and should be changed.
##
## Run: godot --headless -s tests/worth.gd                the whole table
##      godot --headless -s tests/worth.gd -- GKSP GGKSJV  only these spells

const BASES: Array[String] = ["GKSP", "GGKSP", "GKKSP", "GFSP", "GZSP", "GGZSP", "GGFKSP", "GKSXP", "GGKSXXP", "GGKOP", "GGKJPP", "GGZJPP", "GGKP",
	"GGFKP", "GKSVP", "GGZVOX", "GGKSJV", "GGFSJV", "GGKSJVO", "GGKR", "GGKRP", "GFSGKSSP", "GGFKZSP", "GGKSRP"]

static func room() -> SpellSim:
	var sim := SpellSim.new()
	sim.bounds = HallPlan.bounds()
	var foe := Caster.new()
	foe.index = 1
	sim.casters.append(foe)
	for c in sim.casters:
		c.body = Target.new()
		c.body.index = c.index
		c.body.owner = c.index
		sim.targets.append(c.body)
	sim.casters[0].pos = Vector3(3.5, 0, 12.0)
	return sim


## Says it as fast as the hands allow, at somebody who walks to and fro and shoots
## nothing back. Returns harm, casting time and when half the harm was done.
static func cast(spell: String, far: float, turn: float, seconds := 11.0) -> Dictionary:
	var sim := room()
	var me := sim.casters[0]
	var foe := sim.casters[1]
	var speed := func() -> float: return cos(sim.time() * 1.5 + turn) * 3.4 if turn >= 0.0 else 0.0
	var walk := func() -> void:
		if foe.stuck():
			return
		var wish := Vector3(speed.call(), 0, (12.0 - far - foe.pos.z) * 0.8)
		for b in sim.world:                          # out of whirls and pools, like anybody would
			if (b.is_whirl() or b.planted) and not b.is_shell:
				var away := foe.pos - b.pos
				away.y = 0.0
				if away.length() < b.reach() + 0.8:
					wish = away.normalized() * 4.6
		foe.pos += wish * foe.tempo * SpellSim.DT
		foe.moving = true
	foe.pos = Vector3(3.5 + (sin(turn) * 2.2 if turn >= 0.0 else 0.0), 0, 12.0 - far)
	var aim := func() -> void:
		var to := foe.pos + Vector3(0, 1.15, 0) - me.hand_pos()
		me.aim_distance = to.length()
		me.aim = (to + Vector3(speed.call(), 0, 0) * to.length() / SpellSim.PUSH_SPEED * 0.9).normalized()
	var said := 0
	var next := 0.0
	var burst := false
	while said < spell.length() and sim.time() < 20.0:
		walk.call()
		aim.call()
		var word := Words.from_letter(spell[said])
		if sim.time() >= next and me.heat + sim.cost(word) <= me.limit():
			sim.say(word)
			said += 1
			next = sim.time() + 0.22
		sim.step()
		if me.drop or me.hand.is_empty() and said > 0:
			burst = true
			break
	var harm := 0.0
	var own := 0.0
	var curve: Array[float] = []
	var took := sim.time() + 0.15
	if not burst:
		for i in 18:
			walk.call()
			sim.step()
		aim.call()
		sim.release()
	for e in sim.events:
		if e.type == "hurt":
			if e.target == 1: harm += e.power
			else: own += e.power
	sim.events.clear()
	for i in int(seconds * SpellSim.HZ):
		walk.call()
		aim.call()
		sim.step()
		for e in sim.events:
			if e.type == "hurt":
				if e.target == 1: harm += e.power
				else: own += e.power
		sim.events.clear()
		if i % 60 == 0:
			curve.append(harm)
	return {harm = harm, own = own, took = took, burst = burst, curve = curve}


## Harm for each second of casting, over a few distances and moments.
static func value(spell: String) -> Dictionary:
	var out := {harm = 0.0, took = 0.0, worth = 0.0, own = 0.0, burst = false, half = 0.0}
	var n := 0
	for x: Array in [[4.5, 0.3], [6.5, 1.6], [8.5, 3.1], [6.0, 4.6], [6.5, -1.0]]:
		var r := cast(spell, x[0], x[1])
		out.harm += r.harm
		out.own += r.own
		out.took += r.took
		out.burst = out.burst or r.burst
		for i in r.curve.size():
			if r.curve[i] >= r.harm * 0.5:
				out.half += i * 0.5
				break
		n += 1
	for k: String in ["harm", "took", "own", "half"]:
		out[k] /= n
	out.worth = (out.harm - out.own) / (out.took + 0.35)
	return out


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var only := ""                                # "+Z" looks at one word, spell by spell
	if not args.is_empty() and args[0].begins_with("+"):
		only = args[0].substr(1)
		args.remove_at(0)
	var bases: Array[String] = []
	bases.assign(args if not args.is_empty() else BASES)
	var start := {}
	for b in bases:
		start[b] = value(b)
		print("%-11s %5.1f harm, %4.1f s to say, %5.2f a second, half of it after %.1f s%s%s" % [b, start[b].harm, start[b].took, start[b].worth, start[b].half,
			", own %.1f" % start[b].own if start[b].own > 0.05 else "", "  BURST" if start[b].burst else ""])
	if only == "" and not args.is_empty():
		quit()
		return
	print()
	for w in Words.COUNT:
		if only != "" and not only.contains(Words.LETTERS[w]):
			continue
		var better := 0
		var sum := 0.0
		var most := 0.0
		var best := ""
		for b in bases:
			var top := 0.0
			var how := ""
			for i in range(1, b.length() + 1):
				var spell := b.insert(i, Words.LETTERS[w])
				var v := value(spell)
				if not v.burst and v.worth > top:
					top = v.worth
					how = spell
			var gain := top / maxf(start[b].worth, 0.3)
			sum += gain
			better += int(gain > 1.05)
			if only != "":
				print("   %-10s %-10s %5.2f to %5.2f a second, x%.2f" % [b, how, start[b].worth, top, gain])
			if gain > most:
				most = gain
				best = "%s to %s" % [b, how]
		print("%-7s helps %2d of %d spells, x%.2f on average, most: %s x%.1f" % [Words.NAMES[w], better, bases.size(), sum / bases.size(), best, most])
	quit()
