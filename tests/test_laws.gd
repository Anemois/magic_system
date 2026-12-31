extends SceneTree
## Run: godot --headless -s tests/test_laws.gd
## The laws of matter one by one, then together, and that energy only comes from words.

const Layers := preload("res://tests/layers.gd")

var failed := 0


func _init() -> void:
	_one_by_one()
	_layers()
	_targets()
	_energy()
	print("FAILED: %d" % failed if failed else "all laws hold")
	quit(1 if failed else 0)


func check(label: String, ok: bool, more := "") -> void:
	print(("ok    " if ok else "FAIL  ") + label + ("  (%s)" % more if more != "" else ""))
	if not ok:
		failed += 1


func _thing(words: String) -> SpellBody:
	return _said(words)[0]


func _said(words: String) -> Array[SpellBody]:
	var sim := SpellSim.new()
	for i in words.length():
		sim.say(Words.from_letter(words[i]))
		sim.casters[0].heat = 0
		sim.casters[0].chill = 0
	return sim.casters[0].hand


func _age(b: SpellBody, seconds: float) -> Array[String]:
	var log: Array[String] = []
	for i in int(seconds * 30):
		Laws.age(b, 1.0 / 30.0, false, log)
	return log


func _one_by_one() -> void:
	var shell := _thing("GGKSGFS")
	var hot: float = shell.kids.filter(func(k: SpellBody) -> bool: return k.is_shell)[0].kids[0].temp()
	var story := Layers.left_alone("GKSGFS", 5.0)
	check("1  heat flows: a flame melts the ice round it", story.contains("Melts"), "heart at %.1f degrees. %s" % [hot, story])
	var kettle := _thing("GFKK")
	check("2  hot water swells", _age(kettle, 3.0).has("Boils") and kettle.steam > 0.3, "%.1f of %.1f is steam" % [kettle.steam, kettle.steam + kettle.water])
	kettle.heat = 0.1 * kettle.holds()
	check("2  and cold steam rains", _age(kettle, 4.0).has("Rains"))
	var fire := _thing("GK")
	var before := fire.temp()
	_age(fire, 1.0)
	check("3  dry fire gets hotter by itself", fire.temp() > before + 0.3, "%.2f to %.2f" % [before, fire.temp()])
	var damp := _thing("GFKK")
	check("3  wet mana does not burn", not Laws.burns(damp) and damp.temp() > Laws.IGNITE)
	check("4  charge stays behind a dry wall", not Layers.left_alone("GZSGS", 3.0).contains("Spark"))
	check("4  a bigger gap jumps it", Layers.left_alone("GZZSGS", 3.0).contains("Spark"))
	check("4  water lets it through", Layers.left_alone("GZSGFKS", 3.0).contains("Spark"))
	check("4  ice does not", not Layers.left_alone("GZSGFFS", 3.0).contains("Spark"))
	check("5  heat breaks a shell in the end", Layers.left_alone("GKS", 6.0).contains("CRACK"))
	check("5  and two walls later", _when("GKSS", "CRACK") > _when("GKS", "CRACK") + 0.3, "%.1f s and %.1f s" % [_when("GKS", "CRACK"), _when("GKSS", "CRACK")])
	var leaky := _thing("GKKSJ")
	SpellSim.new()._age_shell(leaky, 0.03, Vector3.ZERO)
	check("5  a hole lets it out", leaky.pressure == 0.0)


func _when(spell: String, what: String) -> float:
	for part in Layers.left_alone(spell, 20.0).split(", "):
		if part.begins_with(what):
			return float(part.get_slice(" ", part.get_slice_count(" ") - 1))
	return INF


func _layers() -> void:
	var fuses: Array[float] = [_when("GGKSGFS", "CRACK"), _when("GGKSGFFS", "CRACK")]
	check("more ice in the coat makes a longer fuse", fuses[0] < fuses[1] - 2.0, "%.1f and %.1f s" % fuses)
	check("and too much puts the fire out", _when("GGKSGFFFS", "CRACK") == INF and _when("GGKSGFFFS", "Goes out") < INF)
	var plain := _when("GKKSGFS", "Melts")
	check("an empty shell in between keeps heat in", _when("GKKSSGFS", "Melts") > 1.6 * plain, "%.1f s against %.1f s" % [_when("GKKSSGFS", "Melts"), plain])
	check("order matters", Layers.left_alone("GKKSGFS") != Layers.left_alone("GFSGKKS"))
	check("a heart that is drawn together melts it sooner", _when("GKVSGFS", "Melts") < _when("GKSGFS", "Melts"), "%.2f against %.2f s" % [_when("GKVSGFS", "Melts"), _when("GKSGFS", "Melts")])
	var forced := Layers.left_alone("GKSGFFSKK", 8.0)
	check("ice that is burst from inside flies apart", Layers.left_alone("GKKKKSGFFS", 9.0) != "" and _any_splinters(), forced)


## Some spell in a small family should end in splinters.
func _any_splinters() -> bool:
	for spell: String in ["GZZZZSGFFS", "GZZZZZSGFFS", "GZZZSGFFSGKKKS", "GKKKSGFFSGKKKKS", "GGGKKSGFFS", "GGZZZZSGFFFS", "GGKKVVSGFFFS", "GGKKKVVSGFFFFS", "GGGKKKSGFFFFS"]:
		if Layers.left_alone(spell, 12.0).contains("Splinters"):
			return true
	return false


## Casts one spell after another at the same target and returns the reports.
func _after(first: String, second: String, wait := 0.4) -> Array[Dictionary]:
	var sim := Bench.room()
	sim.targets = [sim.targets[1]]
	sim.targets[0].index = 0
	var a := Bench.cast(first, 0.42, first.length() * 0.42 + 1.3 + wait, sim)
	for i in 400:                                 # empty the room, keep the target
		if sim.world.all(func(b: SpellBody) -> bool: return b.planted):
			break
		sim.step()
	sim.events.clear()
	sim.targets[0].pos = sim.targets[0].home
	sim.targets[0].vel = Vector3.ZERO
	var started := sim.time()
	var rows: Array[Dictionary] = [a]
	var b := {story = [] as Array[String], power = 0.0}
	for i in second.length():
		sim.say(Words.from_letter(second[i]))
		sim.casters[0].heat = 0
		sim.casters[0].chill = 0
	sim.release()
	while sim.time() < started + 2.2:
		sim.step()
		for e in sim.events:
			if e.type == "change":
				b.story.append(e.name)
			if e.type == "hurt" and not e.slow:
				b.power += e.power
		sim.events.clear()
	b.sim = sim
	rows.append(b)
	return rows


func _targets() -> void:
	var dry: float = _after("GSP", "GZSP")[1].power
	var r := _after("GGFKSSP", "GZSP")
	check("lightning on someone soaked hits harder", r[1].story.has("Conducts") and r[1].power > 1.8 * dry, "%.1f against %.1f" % [r[1].power, dry])
	var held: Array[float] = [_after("GSP", "GFSP")[1].sim.targets[0].frozen, _after("GGFKSSP", "GFSP")[1].sim.targets[0].frozen]
	check("ice on someone soaked holds longer", held[1] > 1.2 * held[0], "%.1f s against %.1f s" % [held[1], held[0]])
	r = _after("GFSP", "GZSP", 0.0)
	check("lightning shatters ice on someone", r[1].story.has("Shatters") and r[1].power > 1.5 * dry, "%.1f against %.1f" % [r[1].power, dry])
	r = _after("GGFKSSP", "GKSP")
	check("fire dries someone soaked and does not catch", r[1].story.has("Boils off") and r[1].sim.targets[0].burning <= 0.0, ", ".join(r[1].story))
	check("fire sets someone dry alight", _after("GSP", "GKSP")[1].sim.targets[0].burning > 0.5)
	check("water puts someone out", _after("GGKSSP", "GFKSP", 0.0)[1].story.has("Puts out"))
	var sim := Bench.room()
	sim.targets[1].pos = sim.targets[0].pos + Vector3(0.9, 0, 0)
	sim.targets[1].home = sim.targets[1].pos
	sim.targets[0].temp = 2.6
	var spread := false
	for i in 400:
		sim.step()
		spread = spread or sim.targets[1].burning > 0.0
	check("fire spreads between two who stand close", spread)
	sim = Bench.room()
	Bench.cast("GGFKSSP", 0.42, 5.5, sim)
	var pools := sim.world.filter(func(b: SpellBody) -> bool: return b.planted)
	check("water leaves a puddle", pools.size() == 1 and pools[0].state == SpellBody.State.WATER)
	sim.targets[1].pos = sim.targets[1].home
	sim._leap(sim.targets[1].center() + Vector3(0, 0, 2), 4.0, 1.0, 1)
	check("lightning makes it live", pools[0].volts() > 0.35, "%.2f volts" % pools[0].volts())


## Seals random contents and watches the sum of all energy inside.
func _energy() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var worst := 0.0
	var where := ""
	var steps := 0
	for n in 500:
		var spell := "G"
		for i in rng.randi_range(4, 14):
			spell += "GGKKFFZSSJXVO"[rng.randi_range(0, 12)]
		spell += "SSS"
		var hand := _said(spell)
		for b in hand:
			if not b.is_shell:
				continue
			var sim := SpellSim.new()
			b.vel = Vector3.ZERO
			sim.world = [b]
			var last := Laws.energy(b)
			for i in 240:
				sim.step()
				if sim.world.size() != 1 or sim.world[0] != b or b.opened:
					break
				var now := Laws.energy(b)
				steps += 1
				if now - last > worst:
					worst = now - last
					where = spell
				last = now
	check("no sealed spell gains energy", worst < 0.002, "largest gain in %d steps: %.5f %s" % [steps, worst, where])
	var a := _thing("GKZ")
	var b := _thing("GF")
	var sum := Laws.energy(a) + Laws.energy(b)
	Laws.pour(a, b)
	check("nor do two things that melt together", absf(Laws.energy(a) - sum) < 0.001)
