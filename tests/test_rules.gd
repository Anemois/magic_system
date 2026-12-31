extends SceneTree
## Run: godot --headless -s tests/test_rules.gd
## Rhythm, the twelve words, and what they make together.

var failed := 0


func _init() -> void:
	_timing()
	_words()
	_layers()
	_limits()
	print("FAILED: %d" % failed if failed else "all rules pass")
	quit(1 if failed else 0)


func check(label: String, ok: bool, more := "") -> void:
	print(("ok    " if ok else "FAIL  ") + label + ("  (%s)" % more if more != "" else ""))
	if not ok:
		failed += 1


## What is in the hand after these words, said with cold hands.
func _said(words: String) -> Array[SpellBody]:
	var sim := Bench.room()
	for l in words:
		sim.say(Words.from_letter(l))
		sim.casters[0].heat = 0
		sim.casters[0].chill = 0
	return sim.casters[0].hand


func _timing() -> void:
	check("fireball hits one", Bench.cast("GKSP", 0.3).hits.size() == 1)
	check("mashed fireball blows up", Bench.cast("GKSP", 0.08).broke)
	check("three gathers at 0.5 s are safe", not Bench.cast("GGG", 0.5).broke)
	check("three gathers at 0.3 s blow up", Bench.cast("GGG", 0.3).broke)
	var gallop := [0.08, 0.22, 0.08, 0.22, 0.08, 0.22]
	check("0.3 s with a chill is safe", not Bench.cast("GCGCGC", gallop).broke)
	check("a rushed chill cracks", Bench.cast("GCG", [0.08, 0.08, 0.2]).broke)
	var walking := Bench.room()
	walking.casters[0].moving = true
	check("walking cools slower", Bench.cast("GGGG", 0.5, 4.0, walking).broke)


func _words() -> void:
	var r := Bench.cast("GGKSPXX", [0.5, 0.5, 0.35, 0.3, 0.3, 0.3, 0.3])
	check("split makes a swarm", r.hits.size() == 3 and r.most >= 4)
	r = Bench.cast("GGKOP", 0.5)
	check("loose fire that turns is a tornado", r.lifted > 0.8 and r.power > 1.0, "lifted %.1f m, power %.1f" % [r.lifted, r.power])
	r = Bench.cast("GOP", 0.4)
	check("without fire it lifts but hardly hurts", r.lifted > 0.8 and r.power < 1.0, "lifted %.1f m, power %.1f" % [r.lifted, r.power])
	r = Bench.cast("GFSP", 0.35)
	check("ice freezes", r.frozen > 1.0, "%.1f s" % r.frozen)
	r = Bench.cast("GGZSP", [0.5, 0.4, 0.3, 0.3, 0.3])
	check("lightning leaps to all three", r.hits.size() == 3 and r.events.get("arc", 0) >= 3)
	r = Bench.cast("GKSRP", 0.35, 25.0)
	check("a rooted shell is a trap that waits", r.power == 0.0 and r.events.get("planted", 0) == 1)
	r = Bench.cast("GGKSJP", [0.5, 0.5, 0.4, 0.3, 0.3, 0.3])
	check("a hole leaves a trail of fire", r.events.get("faded", 0) + r.events.get("blast", 0) >= 4)
	var sim := Bench.room()
	sim.targets[1].home = Vector3(1.6, 0, -11.0)
	sim.targets[1].pos = sim.targets[1].home
	sim.targets.resize(2)
	check("Pull and Push bend towards somebody", Bench.cast("GKSVP", 0.35, 8.0, sim).hits.size() == 1)
	r = Bench.cast("GFSVVP", 0.4)
	check("and somebody towards it", r.moved > 0.3, "%.1f m" % r.moved)
	r = Bench.cast("GKS", 0.35)
	check("not thrown, it falls at your feet", r.burned and r.hits.is_empty())
	check("two walls are thicker", _said("GKSS")[0].shell_depth() == 2)
	check("Pull melts loose pieces into one", _said("GKGF").size() == 2 and _said("GKGFV").size() == 1 and _said("GKGFV")[0].total_mana() == 8.0)
	check("so split after it, not before", _said("GZXV").size() == 1 and _said("GZVX").size() == 2)
	var squeezed := _said("GKKSVV")[0]
	var plain := _said("GKKS")[0]
	for b: SpellBody in [squeezed, plain]:
		for i in 60:
			sim._age(b, SpellSim.DT, true)
	check("what is squeezed reacts faster and presses harder", squeezed.pressure > plain.pressure * 1.6, "%.2f against %.2f" % [squeezed.pressure, plain.pressure])


func _layers() -> void:
	var hand := _said("GKSGFO")
	check("a Gather after a Shell starts a new layer", hand.size() == 2 and hand[0].done and hand[0].spin == 0.0 and hand[1].spin == 1.0)
	hand = SpellSim.nest(hand)
	check("what is finished goes inside what is made after it", hand.size() == 1 and hand[0].is_whirl() and hand[0].kids.size() == 1)
	hand = _said("GKSGFOS")
	check("Shell closes all layers into one", hand.size() == 1 and hand[0].is_shell and hand[0].kids.size() == 1 and hand[0].kids[0].kids.size() == 1)
	hand = _said("GKSGFSP")
	check("a coat stays beside its heart", hand[0].kids.size() == 2 and hand[0].pushed == 1)
	hand = SpellSim.nest(_said("GGKSGFOX"))
	check("two holders share what is inside", hand.size() == 2 and absf(hand[0].kids[0].total_mana() - 4.0) < 0.01 and absf(hand[1].kids[0].total_mana() - 4.0) < 0.01)
	hand = _said("GZVOGK")
	check("what is drawn to you is finished too", hand.size() == 2 and hand[0].heat == 0.0 and hand[1].heat > 0.0)


func _limits() -> void:
	var r := Bench.cast("GGKSSP" + "X".repeat(12), 0.45, 14.0)
	check("splitting has a limit", r.most <= SpellSim.MAX_HAND, "%d pieces" % r.most)
	var long := "GKSGFSOVGGZSRGKSJVGOSXGKSVXPP"
	check("a %d-word spell can be cast at a calm pace" % long.length(), not Bench.cast(long, 0.5, 40.0).broke)
	check("a fireball held for 14 s cracks", Bench.cast("GGKSP", [0.5, 0.4, 0.4, 0.4, 14.0], 20.0).crack)
	var held: Array[float] = [0.5, 0.4, 0.4, 0.4, 0.4]
	for i in 16:
		held.append(0.8)
	check("the same fireball chilled every 0.8 s does not", not Bench.cast("GGKSP" + "C".repeat(16), held, 20.0).crack)
	Spellbook.file = "user://test_rules.json"
	var book := Spellbook.new()
	for w in book.own:
		if w.key >= KEY_F1:                          # whole spells, not parts of one
			r = Bench.cast(book.letters(w), 0.42)
			check("%s works" % w.name, not r.broke and not r.crack and not r.burned, "%s, power %.1f" % [book.letters(w), r.power])
	var a := Bench.cast("GKOSPXV", 0.4)
	var b := Bench.cast("GKOSPXV", 0.4)
	check("the same words give the same spell", a.power == b.power and a.lifted == b.lifted)
