extends SceneTree
## Run: godot --headless -s tests/test_reactions.gd
## Makes every reaction happen, in the air and inside a shell.

const S := SpellBody.State
var failed := 0


func _init() -> void:
	_pairs()
	_effects()
	_hand()
	_no_free_mana()
	print("FAILED: %d" % failed if failed else "all %d reactions work" % Reactions.count())
	quit(1 if failed else 0)


func check(label: String, ok: bool, more := "") -> void:
	if not ok or more != "":
		print(("ok    " if ok else "FAIL  ") + label + ("  (%s)" % more if more != "" else ""))
	failed += int(not ok)


func mote(state: int, mana: float, at := Vector3(0, 1.5, -3)) -> SpellBody:
	var b := SpellBody.mote(mana)
	b.state = state
	b.pos = at
	b.cast_id = 1
	return b


## Runs the rules and returns the names of the reactions, in order.
func run(sim: SpellSim, seconds: float) -> Array[String]:
	var names: Array[String] = []
	for i in int(seconds * SpellSim.HZ):
		sim.step()
		for e in sim.events:
			if e.type == "react":
				names.append(e.name)
		sim.events.clear()
	return names


func empty_room() -> SpellSim:
	var sim := Bench.room()
	sim.targets.clear()
	return sim


func _pairs() -> void:
	for p in Reactions.PAIRS:
		var sim := empty_room()
		sim.world.assign([mote(p[0], 4.0), mote(p[1], 4.0)])
		var names := run(sim, 0.1)
		check("%s + %s in the air" % [Reactions.STATE_NAMES[p[0]], Reactions.STATE_NAMES[p[1]]], names.size() > 0 and names[0] == p[5], "" if names.size() > 0 and names[0] == p[5] else str(names))

		var s := SpellBody.shell([mote(p[0], 4.0), mote(p[1], 4.0)], 1000.0)
		s.pos = Vector3(0, 1.5, 0)
		sim = empty_room()
		sim.world.append(s)
		names = run(sim, 0.1)
		var states := {}
		for k in s.kids:
			states[k.state] = true
		check("%s + %s in a shell" % [Reactions.STATE_NAMES[p[0]], Reactions.STATE_NAMES[p[1]]], names.size() > 0 and names[0] == p[5] and (states.has(p[3]) or names.size() > 1), "" if names.size() > 0 and names[0] == p[5] else str(names, states))
		check("it settles", s.settled)


func _with_target(state: int, mana: float, ready: Callable, seconds := 1.0) -> Array[String]:
	var sim := Bench.room()
	var t := sim.targets[1]
	ready.call(t)
	var b := SpellBody.shell([mote(state, mana)], 50.0)
	b.pos = t.pos + Vector3(0, 1.2, 0.9)
	b.vel = Vector3(0, 0, -7.5)
	b.cast_id = 1
	sim.world.append(b)
	return run(sim, seconds)


func _effects() -> void:
	var seen := {}
	var soak := func(t: Target) -> void: t.wet = 5.0
	var frost := func(t: Target) -> void: t.frozen = 5.0
	var light := func(t: Target) -> void: t.burning = 5.0
	seen["Conduct"] = _with_target(S.BOLT, 4.0, soak)
	seen["Frozen solid"] = _with_target(S.ICE, 4.0, soak)
	seen["Break"] = _with_target(S.BOLT, 4.0, frost)
	seen["Thaw"] = _with_target(S.FIRE, 4.0, frost)
	seen["Put out"] = _with_target(S.WATER, 4.0, light)
	seen["Fan the flames"] = _with_target(S.STEAM, 4.0, light)

	var sim := Bench.room()
	sim.targets[0].home = Vector3(-0.9, 0, -11)
	sim.targets[0].pos = sim.targets[0].home
	sim.targets[1].burning = 4.0
	seen["Spread"] = run(sim, 1.5)

	sim = Bench.room()
	sim.targets[1].burning = 5.0
	var whirl := mote(S.RAW, 6.0, sim.targets[1].pos + Vector3(0, 0.3, 0.8))
	whirl.spin = 1.0
	sim.world.append(whirl)
	seen["Catch fire"] = run(sim, 0.5)

	sim = Bench.room()
	var ice := mote(S.ICE, 12.0, sim.targets[1].pos)
	ice.roots = true
	ice.planted = true
	sim.world.append(ice)
	run(sim, 0.2)
	sim.targets[1].shove(Vector3(3, 0, 0))
	seen["Slip"] = run(sim, 0.3)

	sim = empty_room()
	for x: float in [0.0, 0.8]:
		var pool := mote(S.WATER, 4.0, Vector3(x, 0.2, -3))
		pool.roots = true
		pool.planted = true
		sim.world.append(pool)
	seen["Grow"] = run(sim, 0.2)
	check("two pools become one", sim.world.size() == 1 and sim.world[0].mana > 7.0)

	sim = empty_room()
	for side: float in [-1.0, 1.0]:
		var s := SpellBody.shell([mote(S.FIRE, 2.0)], 3.0 + side)
		s.pos = Vector3(side * 2.0, 1.5, -4)
		s.vel = Vector3(-side * 6.0, 0, 0)
		s.cast_id = int(side) + 5
		sim.world.append(s)
	seen["Clash"] = run(sim, 0.5)
	check("the thicker shell survives a clash", sim.world.size() == 1 and sim.world[0].cast_id == 6)

	sim = Bench.room()
	var bomb := SpellBody.shell([mote(S.FIRE, 3.0)], 3.0)
	bomb.pos = sim.targets[1].pos + Vector3(0, 1.2, 1.5)
	bomb.vel = Vector3(0, 0, -7.5)
	bomb.roots = true
	bomb.cast_id = 1
	sim.world.append(bomb)
	seen["Stuck"] = run(sim, 0.4)
	sim.targets[1].shove(Vector3(4, 0, 0))
	run(sim, 0.3)
	check("a stuck shell moves with its target", sim.world.size() == 1 and sim.world[0].pos.distance_to(sim.targets[1].center()) < 0.9)

	for e in Reactions.EFFECTS:
		check(e[0], seen.has(e[0]) and seen[e[0]].has(e[0]), "" if seen.has(e[0]) and seen[e[0]].has(e[0]) else str(seen.get(e[0])))

	# Longer chains
	sim = Bench.room()
	for t in sim.targets:
		t.wet = 9.0
	var wet := Bench.cast("GGZSP", 0.45, 8.0, false, sim)
	var dry := Bench.cast("GGZSP", 0.45, 8.0)
	check("soaking first makes lightning much stronger", wet.power > dry.power * 1.8, "%.1f against %.1f" % [wet.power, dry.power])

	sim = Bench.room()
	var pool := mote(S.WATER, 20.0, sim.targets[1].pos + Vector3(0, 0.2, 0))
	pool.roots = true
	pool.planted = true
	sim.world.append(pool)
	var names := _names(Bench.cast("GGZSP", 0.45, 9.0, false, sim))
	check("lightning turns a puddle into live water", names.has("Live water"), ", ".join(names.keys()))


func _names(r: Dictionary) -> Dictionary:
	return r.names


## What the words do to things already in the hand.
func _hand() -> void:
	for row: Array in [["GF", S.ICE], ["GFK", S.WATER], ["GFKK", S.STEAM], ["GFKKZ", S.STORM], ["GFKZ", S.STORM], ["GKZ", S.PLASMA], ["GZK", S.PLASMA], ["GKF", S.RAW], ["GKZF", S.BOLT], ["GFKF", S.ICE]]:
		var sim := empty_room()
		for i in row[0].length():
			sim.say(Words.from_letter(row[0][i]))
			sim.casters[0].heat = 0
		check("%s gives %s" % [row[0], Reactions.STATE_NAMES[row[1]]], sim.casters[0].hand[0].state == row[1], "" if sim.casters[0].hand[0].state == row[1] else Reactions.STATE_NAMES[sim.casters[0].hand[0].state])
	var sim := empty_room()
	for w in "GFZ":
		sim.say(Words.from_letter(w))
		sim.casters[0].heat = 0
	check("charging ice breaks it into three", sim.casters[0].hand.size() == 3 and sim.casters[0].hand[0].splinter)


## Reactions may swell a spell a little, but never feed themselves.
func _no_free_mana() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var worst := 0.0
	for n in 400:
		var kids: Array[SpellBody] = []
		var before := 0.0
		for i in rng.randi_range(2, 7):
			var m := rng.randf_range(0.3, 5.0)
			before += m
			kids.append(mote(rng.randi_range(0, 7), m))
		var s := SpellBody.shell(kids, 100000.0)
		s.pos = Vector3(0, 1.5, 0)
		var sim := empty_room()
		sim.world.append(s)
		sim.step()
		worst = maxf(worst, s.total_mana() / before)
		if not s.settled:
			worst = 99.0
	check("no mix makes much mana out of nothing", worst < 2.0, "at most x%.2f" % worst)
