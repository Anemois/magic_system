extends SceneTree
## A bot that casts random spells and prints the strongest, longest and oddest.
## Use it to look for broken words and for spells nobody planned.
## Run: godot --headless -s tests/random_spells.gd -- 4000

func _init() -> void:
	var tries := 3000
	for a in OS.get_cmdline_user_args():
		tries = int(a)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var all: Array[Dictionary] = []
	var slowest := 0
	var bad := 0
	var used := {}
	var seen := {}
	for n in tries:
		var words := rng.randi_range(4, 14)
		var spell := "G"
		var gaps: Array[float] = [rng.randf_range(0.35, 0.55)]
		for i in words - 1:
			# Half the time a gather or a state, so that spells have something in them
			var letter := Words.LETTERS[rng.randi_range(0, Words.COUNT - 1)]
			if rng.randf() < 0.3:
				letter = "GGKZF"[rng.randi_range(0, 4)]
			spell += letter
			gaps.append(rng.randf_range(0.3, 0.5))
		if rng.randf() < 0.8:                    # most spells should go somewhere
			spell += "PPPLE"[rng.randi_range(0, 4)]
			gaps.append(0.4)
		var started := Time.get_ticks_usec()
		var r := Bench.cast(spell, gaps, 20.0)
		var took := Time.get_ticks_usec() - started
		slowest = maxi(slowest, took)
		if is_nan(r.power) or r.power > 400.0 or r.most > SpellSim.MAX_WORLD + SpellSim.MAX_HAND:
			bad += 1
			print("BAD ", spell, " ", r.power, " ", r.most)
		for i in spell.length():
			var k := spell[i]
			used[k] = used.get(k, [0, 0.0])
			used[k][0] += 1
			used[k][1] += r.power
		r.spell = spell
		for k: String in r.names:
			seen[k] = seen.get(k, 0) + 1
		r.erase("sim")
		all.append(r)
	print("tries %d  bad %d  broke %d  no effect %d  slowest %.0f ms for 20 s of play" % [tries, bad,
		all.filter(func(r: Dictionary) -> bool: return r.broke or r.crack).size(),
		all.filter(func(r: Dictionary) -> bool: return r.power == 0.0 and r.moved < 0.3).size(), slowest / 1000.0])
	for key: String in ["power", "lifted", "moved", "most"]:
		all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a[key] > b[key])
		print("most ", key)
		for r in all.slice(0, 5):
			print("   %-16s %s=%.1f  power %.1f  hits %d  lasts %.1f s  burned %s" % [r.spell, key, r[key], r.power, r.hits.size(), r.last_hit - r.first_hit, r.burned])
	var line := ""
	for k: String in used:
		line += "%s %.1f  " % [k, used[k][1] / used[k][0]]
	print("mean power of spells with each word: ", line)
	print("reactions seen by chance: %d of %d  " % [seen.size(), Reactions.count()], seen)
	quit()
