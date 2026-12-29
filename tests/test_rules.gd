extends SceneTree
## Run: godot --headless -s tests/test_rules.gd

var failed := 0


func _init() -> void:
	_timing()
	_words()
	_prototype()
	print("FAILED: %d" % failed if failed else "all rules pass")
	quit(1 if failed else 0)


func check(label: String, ok: bool, more := "") -> void:
	print(("ok    " if ok else "FAIL  ") + label + ("  (%s)" % more if more != "" else ""))
	if not ok:
		failed += 1


func _timing() -> void:
	check("fireball hits one", Bench.cast("GKSP", 0.3).hits.size() == 1)
	check("mashed fireball blows up", Bench.cast("GKSP", 0.08).broke)
	check("three gathers at 0.5 s are safe", not Bench.cast("GGG", 0.5).broke)
	check("three gathers at 0.3 s blow up", Bench.cast("GGG", 0.3).broke)
	var gallop := [0.08, 0.22, 0.08, 0.22, 0.08, 0.22]
	check("0.3 s with a chill is safe", not Bench.cast("GCGCGC", gallop).broke)
	check("a rushed chill cracks", Bench.cast("GCG", [0.08, 0.08, 0.2]).broke)
	check("brace allows a faster pace", Bench.cast("GGG", 0.34).broke and not Bench.cast("BGGG", [0.15, 0.34, 0.34, 0.5]).broke)
	var walking := Bench.room()
	walking.casters[0].moving = true
	check("walking cools slower", Bench.cast("GGGG", 0.5, 4.0, false, walking).broke)


func _words() -> void:
	var r := Bench.cast("GKGSSPXX", [0.5, 0.35, 0.35, 0.3, 0.3, 0.3, 0.3, 0.2])
	check("swarm hits all three", r.hits.size() == 3)

	r = Bench.cast("GKOP", 0.4)
	check("fire tornado lifts and burns", r.lifted > 0.8 and r.power > 1.0, "lifted %.1f m, power %.1f" % [r.lifted, r.power])
	r = Bench.cast("GOP", 0.4)
	check("plain whirl lifts but hardly hurts", r.lifted > 0.8 and r.power < 1.0, "lifted %.1f m, power %.1f" % [r.lifted, r.power])
	r = Bench.cast("GFSP", 0.35)
	check("ice freezes", r.frozen > 1.0, "%.1f s" % r.frozen)
	r = Bench.cast("GGZSP", [0.5, 0.4, 0.3, 0.3, 0.3])
	check("lightning leaps to all three", r.hits.size() == 3 and r.events.get("arc", 0) >= 3)
	r = Bench.cast("GKSPL", 0.35)
	check("lift lands on the targets", r.hits.size() >= 1 and r.first_hit > 1.0, "after %.1f s" % r.first_hit)
	check("falling adds force", Bench.cast("GKSLP", 0.42).power > 1.3 * Bench.cast("GKSP", 0.42).power)
	r = Bench.cast("GKSRNP", 0.35, 25.0)
	check("a trap waits on the floor", r.power == 0.0 and r.events.get("planted", 0) == 1)
	r = Bench.cast("GKSRNLP", 0.35, 25.0)
	check("a trap thrown at a target goes off", r.power > 1.0, "power %.1f" % r.power)
	r = Bench.cast("GKSE", 0.35)
	check("seek finds a target without a push", r.hits.size() >= 1)
	r = Bench.cast("GKSDDP", 0.35)
	check("delay bounces, then opens", r.events.get("bounce", 0) >= 1 and r.events.get("crack", 0) >= 1)
	r = Bench.cast("GGKSJP", [0.5, 0.4, 0.3, 0.3, 0.3, 0.3])
	check("a pierced shell leaves a trail of fire", r.events.get("blast", 0) + r.events.get("faded", 0) >= 6)
	r = Bench.cast("GKSPYY", 0.35)
	check("echo makes four shots in a row", r.events.get("echo", 0) == 3 and r.last_hit - r.first_hit > 0.6, "over %.1f s" % (r.last_hit - r.first_hit))
	r = Bench.cast("GWSVDDP", 0.4)
	check("pull drags targets", r.moved > 0.6, "%.1f m" % r.moved)
	var narrow: float = Bench.cast("GGKSSP", 0.4).power
	var before: int = Bench.cast("GGKSSP", 0.4).hits.size()
	r = Bench.cast("GGKSSPII", 0.4)
	check("widen reaches more and bites less", r.hits.size() > before and r.hits[1] < narrow, "%d hit" % r.hits.size())

	var sim := Bench.room()
	r = Bench.cast("GSKQ", 0.35, 1.9, false, sim)
	check("orbit stays with the caster", sim.world.size() == 1 and r.power == 0.0)
	sim.release()
	var landed := false
	for i in 360:
		sim.step()
		landed = landed or sim.events.any(func(e: Dictionary) -> bool: return e.type == "hurt")
	check("space sends the orbit off", landed, "pressure and all")

	r = Bench.cast("GKSGFSSP", [0.4, 0.3, 0.3, 0.4, 0.3, 0.3, 0.3, 0.3])
	check("fire and ice in separate shells stay apart", not r.crack and r.events.get("steam", 0) == 0)
	r = Bench.cast("GFGKSSSP", [0.5, 0.45, 0.5, 0.05, 0.3, 0.3, 0.3, 0.3])
	var steam := Bench.cast("GFSGKSP", 0.45)
	check("one flame turns ice back into mana", Bench.cast("GFKSP", 0.4).frozen == 0.0)
	var one := Bench.cast("GGGUKSSSP", [0.5, 0.5, 0.5, 0.2, 0.3, 0.3, 0.3, 0.3, 0.3])
	var three := Bench.cast("GGGKSSSP", [0.5, 0.5, 0.7, 0.3, 0.3, 0.3, 0.3, 0.3])
	check("fused fire keeps more power", one.power > three.power, "%.1f against %.1f" % [one.power, three.power])

	r = Bench.cast("GGKSSP" + "X".repeat(12), 0.45, 14.0)
	check("splitting has a limit", r.most <= SpellSim.MAX_HAND, "%d pieces" % r.most)

	var long := "GKSGFSOEGGZSRNGKSIVGOSUBGKSWXEYP"
	check("a 32-word spell can be cast at a calm pace", not Bench.cast(long, 0.46, 40.0).broke)
	check("a fireball held for 14 s cracks", Bench.cast("GKSP", [0.4, 0.4, 0.4, 14.0], 20.0).crack)
	var held: Array[float] = [0.4, 0.4, 0.4, 0.4]
	for i in 16:
		held.append(0.8)
	check("the same fireball chilled every 0.8 s does not", not Bench.cast("GKSP" + "C".repeat(16), held, 20.0).crack)
	var steady := ""
	var beats: Array[float] = []
	for i in long.length():
		steady += long[i] + "C"
		beats.append_array([0.08, 0.38])
	r = Bench.cast(steady, beats, 50.0)
	check("the same spell holds with a chill after every word", not r.crack and not r.broke, "%.0f s of casting, power %.1f, %d hit" % [r.time, r.power, r.hits.size()])

	for starter in Spellbook.STARTERS:
		r = Bench.cast(starter[0], starter[1])
		check("starter spell %s works" % starter[0], not r.broke and not r.crack and r.hits.size() > 0, "%d hit, power %.1f" % [r.hits.size(), r.power])

	var a := Bench.cast("GKOSPXYV", 0.4)
	var b := Bench.cast("GKOSPXYV", 0.4)
	check("the same words give the same spell", a.power == b.power and a.lifted == b.lifted)


func _prototype() -> void:
	var path := "res://tests/reference.json"
	if not FileAccess.file_exists(path):
		return
	var data: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	var same := 0
	for row: Array in data:
		var r := Bench.cast(row[0], row[1], 12.0, true)
		if r.hits.size() == int(row[2]) and r.broke == bool(row[4]) and absf(r.power - row[3]) < 0.25:
			same += 1
	check("the first six words still match the prototype", 100.0 * same / data.size() > 98.0, "%d of %d" % [same, data.size()])
