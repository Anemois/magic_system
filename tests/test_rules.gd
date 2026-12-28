extends SceneTree
## Run: godot --headless -s tests/test_rules.gd
## Checks the rules against known spells, and against tests/reference.json
## (3,000 random casts recorded from the original browser prototype).

const KEYS := {"G": 0, "C": 1, "K": 2, "S": 3, "P": 4, "X": 5}

var failed := 0


func _init() -> void:
	check("fireball hits one", cast("GKSP", [0.3, 0.3, 0.3, 0.2]).hits == 1)
	check("mashed fireball blows up", cast("GKSP", [0.08, 0.08, 0.08, 0.08]).broke)
	check("three gathers at 0.5 s are safe", not cast("GGG", [0.5, 0.5, 0.5]).broke)
	check("three gathers at 0.3 s blow up", cast("GGG", [0.3, 0.3, 0.3]).broke)
	check("0.3 s with a chill is safe", not cast("GCGCGC", [0.08, 0.22, 0.08, 0.22, 0.08, 0.22]).broke)
	check("a rushed chill cracks", cast("GCG", [0.08, 0.08, 0.2]).broke)
	var slow := cast("GGGKSSSP", [0.5, 0.5, 0.5, 0.15, 0.3, 0.3, 0.3, 0.2])
	var fast := cast("GCGCGCKSSSP", [0.08, 0.22, 0.08, 0.22, 0.08, 0.22, 0.15, 0.3, 0.3, 0.3, 0.2])
	check("expert is faster", fast.time < slow.time - 0.5)
	check("expert keeps the power", absf(fast.power - slow.power) < 0.3)
	check("swarm hits all three", cast("GKGSSPXX", [0.5, 0.35, 0.35, 0.3, 0.3, 0.3, 0.3, 0.2]).hits == 3)

	var path := "res://tests/reference.json"
	if FileAccess.file_exists(path):
		var data: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
		var same := 0
		for row: Array in data:
			var r := cast(row[0], row[1])
			if r.hits == int(row[2]) and r.broke == bool(row[4]) and absf(r.power - row[3]) < 0.25:
				same += 1
		var share := 100.0 * same / data.size()
		print("prototype match: %d of %d (%.1f%%)" % [same, data.size(), share])
		check("matches the prototype", share > 98.0)

	print("FAILED: %d" % failed if failed else "all rules pass")
	quit(1 if failed else 0)


func check(label: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func cast(spell: String, gaps: Array) -> Dictionary:
	var sim := SpellSim.new()
	var next := 0
	var at := 0.0
	var released := false
	var release_time := 0.0
	var hits := {}
	var power := 0.0
	var broke := false
	for n in 1440:
		while not released and next <= spell.length() and sim.time() >= at - 1e-6:
			if next == spell.length():
				sim.release()
				released = true
				release_time = sim.time()
				break
			sim.say(KEYS[spell[next]])
			at += gaps[next]
			next += 1
			if sim.must_drop():
				break
		if not released and sim.must_drop():
			sim.release()
			released = true
			release_time = sim.time()
		sim.step()
		if not released and sim.must_drop():
			sim.release()
			released = true
			release_time = sim.time()
		for e in sim.events:
			if e.type == "blast":
				for i: int in e.hit:
					hits[i] = true
					power += e.power
			elif e.type == "overheat":
				broke = true
		sim.events.clear()
		if released and sim.world.is_empty():
			break
	return {hits = hits.size(), power = power, broke = broke, time = release_time}
