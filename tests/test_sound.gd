extends SceneTree
## Run: godot --headless -s tests/test_sound.gd
## Every word and every event of the rules goes through SoundStage, every file is
## there, and no loop outlives what it belongs to: not when the spell ends, not when
## a page is open, not when the hall is emptied. First without the game, then in it.

const SOON := 0.5                            # seconds: nothing may be heard longer than this after its source

var failed := 0
var sounds: Sounds
var stage: SoundStage
var sim: SpellSim
var played := {}


func _init() -> void:
	_run()


func _run() -> void:
	await process_frame
	sounds = Sounds.new()
	root.add_child(sounds)
	_files()
	_room()
	_words()
	_events()
	await _loops()
	sounds.queue_free()
	await process_frame
	await _in_the_game()
	print("FAILED: %d" % failed if failed else "sound works")
	quit(1 if failed else 0)


func check(label: String, ok: bool, more := "") -> void:
	print(("ok    " if ok else "FAIL  ") + label + ("  (%s)" % more if more != "" else ""))
	if not ok:
		failed += 1


## A hall for two, with no game round it.
func _room() -> void:
	sim = SpellSim.new()
	sim.bounds = HallPlan.bounds()
	var foe := Caster.new()
	foe.index = 1
	sim.casters.append(foe)
	for c in sim.casters:
		c.pos = Duel.PLACES[c.index]
		c.body = Target.new()
		c.body.index = c.index
		c.body.owner = c.index
		c.body.pos = c.pos
		c.body.heal(Duel.HEALTH)
		sim.targets.append(c.body)
	var dummy := Target.new()
	dummy.index = 2
	dummy.pos = Vector3(5, 0, 0)
	sim.targets.append(dummy)
	stage = SoundStage.new()
	stage.setup(sim, sounds, sim.casters[0])
	stage.foe = foe


func _files() -> void:
	var wanted := {}
	var missing := []
	for name: String in Sounds.ONCE:
		for i: int in Sounds.ONCE[name][0]:
			wanted[Sounds.file_of(name, i)] = true
	for name in Sounds.LOOPS + ([Sounds.ROOM] as Array[String]):
		wanted[name] = true
	for f: String in wanted:
		if not ResourceLoader.exists("res://audio/%s.wav" % f):
			missing.append(f)
	check("every sound has its file", missing.is_empty(), ", ".join(missing) if missing else "%d" % wanted.size())
	var extra := []
	var size := 0
	for f in DirAccess.get_files_at("res://audio"):
		if f.ends_with(".wav"):
			size += FileAccess.get_file_as_bytes("res://audio/" + f).size()
			if not wanted.has(f.get_basename()):
				extra.append(f)
	check("and no file lies there unused", extra.is_empty(), ", ".join(extra))
	check("together they stay under 12 MB", size < 12_000_000, "%.1f MB" % (size / 1e6))


## What began to play because of this.
func _heard(what: Callable) -> Array[String]:
	sounds.hush()
	stage._named.clear()
	sounds._clock += 10.0
	what.call()
	var out: Array[String] = []
	for name: String in sounds._began:
		if not sounds._began[name].is_empty():
			out.append(name)
			played[name] = true
	return out


func _words() -> void:
	var silent := []
	var used := {}
	for who in 2:
		for word in Words.COUNT:
			sim.casters[who].hand = [SpellBody.mote(4.0)]
			var got := _heard(func() -> void: stage.hear({type = "word", word = word, shocked = false, caster = who, share = 1.0}))
			if got.is_empty():
				silent.append(Words.NAMES[word])
			elif who == 0:
				used[got[0]] = true
	check("every word is heard, from both mages", silent.is_empty(), ", ".join(silent))
	check("and each has a voice of its own", used.size() == Words.COUNT, "%d voices" % used.size())
	var me := sim.casters[0]
	me.hand.clear()
	check("no mana here sounds empty", _heard(func() -> void: stage.hear({type = "word", word = Words.Id.GATHER, caster = 0, share = 0.0})) == ["gather_none"])
	me.hand = [SpellBody.mote(1.0)]
	check("and thin air sounds thin", _heard(func() -> void: stage.hear({type = "word", word = Words.Id.GATHER, caster = 0, share = 0.3})) == ["gather_thin"])
	# A phrase climbs
	stage._step[0] = 0
	var notes: Array[float] = []
	for i in 9:
		_heard(func() -> void: stage.hear({type = "word", word = Words.Id.GATHER, caster = 0, share = 1.0}))
		for v in sounds._flat:
			if v.player.playing:
				var made: int = SoundStage.MADE_ON[sounds._files["word_gather"].find(v.player.stream)]
				notes.append(made + 12.0 * log(v.player.pitch_scale) / log(2.0))
	var climbs := notes.size() == 9
	for i in range(1, notes.size()):
		climbs = climbs and notes[i] > notes[i - 1] + 0.5
	check("the words of a spell climb a scale", climbs, " ".join(notes.map(func(x: float) -> String: return "%.0f" % x)))
	stage.hear({type = "release", caster = 0})
	check("and the next spell starts below again", stage._step[0] == 0)
	me.hand.clear()
	sim.casters[1].hand.clear()


## One of everything the rules can say, in every state and size.
func _events() -> void:
	var at := Vector3(1, 1, 0)
	var tries: Array[Dictionary] = []
	for who in 2:
		tries.append_array([{type = "release", caster = who}, {type = "overheat", word = 0, shocked = false, caster = who}])
		for what: String in ["raised", "mended", "lowered"]:
			tries.append({type = "shield", what = what, caster = who})
		for focus in [1, 2, 3]:
			tries.append({type = "shield", what = "drawn", caster = who, focus = focus})
		for power: float in [0.3, 2.0, 9.0]:
			tries.append({type = "warded", pos = at, power = power, caster = who, cast_id = 1, state = 1, left = 0.2})
		tries.append({type = "broken", pos = at, what = "shield", cast_id = 1, caster = who})
	for target in 3:
		for power: float in [0.3, 2.0, 9.0]:
			tries.append({type = "hurt", target = target, power = power, from = at, state = 1, cast_id = 1, slow = false})
	tries.append({type = "hurt", target = 0, power = 0.1, from = at, state = 1, cast_id = 1, slow = true})
	for state in SpellBody.State.size():
		tries.append({type = "risen", pos = at, id = 1, state = state, tall = 2.0, cast_id = 1})
		if state != SpellBody.State.BOLT:
			tries.append({type = "acts", from = at, to = at, state = state, caster = 0})
		for power: float in [0.5, 6.0, 20.0]:
			tries.append({type = "blast", state = state, pos = at, power = power, radius = 1.0, hit = [], burned = [], cast_id = 1})
	for power: float in [0.5, 4.0, 12.0]:
		tries.append_array([{type = "arc", from = at, to = at, power = power}, {type = "arc", from = at, to = at, power = power, first = true}, {type = "arc", from = at, to = at, power = power, first = false}, {type = "spark", pos = at, power = power}])
	tries.append_array([{type = "arc", from = at, to = at, power = 0.5, quiet = true}, {type = "snuffed", cast_id = 1}, {type = "faded", pos = at, state = 1, held = false, cast_id = 1}, {type = "crack", pos = at, in_hand = true, cast_id = 1},
		{type = "impact", pos = at, in_hand = false, cast_id = 1}, {type = "inner_crack", id = 1}, {type = "planted", pos = at, id = 1}, {type = "steam", pos = at}, {type = "swallowed", pos = at}, {type = "broken", pos = at, what = "wall", cast_id = 1},
		{type = "shaken", pos = at}, {type = "too_small"}])
	for name: String in _laws():
		tries.append({type = "change", name = name, pos = at, cast_id = 1})
	var silent := []
	for e in tries:
		if _heard(func() -> void: stage.hear(e)).is_empty():
			silent.append("%s %s" % [e.type, e.get("name", e.get("what", ""))])
	check("everything that happens is heard", silent.is_empty(), ", ".join(silent) if silent else "%d kinds" % tries.size())
	check("but being beaten waits for the end of the round", _heard(func() -> void: stage.hear({type = "beaten", target = 0, cast_id = 1})).is_empty())
	var unknown := _unheard_types(tries)
	check("no kind of event is missing here", unknown.is_empty(), ", ".join(unknown))
	silent = []
	for what: String in ["fight", "round", "count", "start_word", "word_made", "came_down", "dash", "rival_dash"]:
		if _heard(func() -> void: stage.cue(what)).is_empty():
			silent.append(what)
	check("and so is every cue", silent.is_empty(), ", ".join(silent))
	sim.casters[0].body.health = 0.0
	check("losing a round sounds different", _heard(func() -> void: stage.cue("round")) == ["round_lost"])
	sim.casters[0].body.heal(Duel.HEALTH)
	# Three sizes of each
	var sizes := {}
	for power: float in [1.0, 6.0, 15.0]:
		for name in _heard(func() -> void: stage.hear({type = "blast", state = SpellBody.State.FIRE, pos = at, power = power})):
			sizes[name] = true
	check("a great fire is another sound than a small one", sizes.has("fire_small") and sizes.has("fire_mid") and sizes.has("fire_great"))
	# A swarm
	var many := func() -> void:
		for i in 20:
			stage.hear({type = "blast", state = SpellBody.State.FIRE, pos = at, power = 1.0})
	_heard(many)
	var busy := sounds._placed.filter(func(v: Sounds.Voice) -> bool: return v.player.playing).size()
	check("twenty at once are one", busy == 1, "%d" % busy)


## The names the laws use, read from the rules, so that a new one is noticed.
func _laws() -> Array[String]:
	var out: Array[String] = []
	var find := RegEx.create_from_string("(?:log\\.append|_react)\\((.*)")
	var quoted := RegEx.create_from_string("\"([A-Z][a-z ]+)\"")
	for f in DirAccess.get_files_at("res://rules"):
		if f.ends_with(".gd"):
			for line in find.search_all(FileAccess.get_file_as_string("res://rules/" + f)):
				for name in quoted.search_all(line.get_string(1)):
					if not out.has(name.get_string(1)):
						out.append(name.get_string(1))
	check("the laws have names for what they do", out.size() > 12, "%d" % out.size())
	return out


## Types of events that the rules can send and that were not tried above.
func _unheard_types(tries: Array[Dictionary]) -> Array[String]:
	var known := ["word", "beaten"]
	for e in tries:
		known.append(e.type)
	var out: Array[String] = []
	var find := RegEx.create_from_string("\\{type = \"([a-z_]+)\"(?: if [^,]* else \"([a-z_]+)\")?")
	for f in DirAccess.get_files_at("res://rules"):
		if f.ends_with(".gd"):
			for hit in find.search_all(FileAccess.get_file_as_string("res://rules/" + f)):
				for i in [1, 2]:
					var name := hit.get_string(i)
					if name != "" and not known.has(name) and not out.has(name):
						out.append(name)
	return out


# --- loops -----------------------------------------------------------------

## Feeds the stage for a while, like main.gd does.
func _feed(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		stage.update(0.016)
		await process_frame


func _wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		await process_frame


func _loose(state: int, spin: float, pushed: int) -> SpellBody:
	var b := SpellBody.mote(8.0)
	b.state = state
	b.spin = spin
	b.pushed = pushed
	b.free = true
	b.caster = 1
	b.pos = Vector3(0, 1, 2)
	b.vel = Vector3(0, 0, 3)
	return b


func _loops() -> void:
	sounds.hush()
	var me := sim.casters[0]
	var sources := {
		"a tornado": func() -> void: sim.world = [_loose(SpellBody.State.FIRE, 1.0, 1)],
		"a beam": func() -> void:
			var b := _loose(SpellBody.State.ICE, 0.0, 1)
			b.streams = true
			sim.world = [b],
		"a storm": func() -> void: sim.world = [_loose(SpellBody.State.STORM, 0.0, 0)],
		"a spirit": func() -> void:
			var b := SpellBody.shell([_loose(SpellBody.State.BOLT, 0.0, 0)], 3.0)
			b.pull = 1
			b.holes = 1
			b.free = true
			sim.world = [b],
		"a spell in the air": func() -> void: sim.world = [_loose(SpellBody.State.WATER, 0.0, 1)],
		"a held spell": func() -> void: me.hand = [_loose(SpellBody.State.FIRE, 0.0, 0)],
		"hot hands": func() -> void:
			me.hand = [SpellBody.mote(4.0)]
			me.heat = me.limit() - 20,
		"the other mage's hands": func() -> void: sim.casters[1].hand = [_loose(SpellBody.State.PLASMA, 0.0, 0)],
	}
	for name: String in sources:
		sources[name].call()
		await _feed(0.35)
		var on := sounds.sounding()
		sim.world = []
		me.hand.clear()
		me.heat = 0
		sim.casters[1].hand.clear()
		await _feed(SOON)
		check("%s is heard, and not after it is gone" % name, not on.is_empty() and sounds.sounding().is_empty(), "%s, then %s" % [", ".join(on), sounds.sounding()])
	var close := _loose(SpellBody.State.FIRE, 0.0, 1)
	sim.world = [close]
	var times := 0
	sounds._began.clear()
	for i in 20:                                  # from the front, past your shoulder, and away
		close.pos = me.pos + Vector3(1.0, 1.3, -5.0 + i * 0.5)
		close.vel = Vector3(0, 0, 12)
		stage.update(0.016)
		times = maxi(times, sounds._began.get("pass", []).size())
	check("a spell that just misses you is heard once", times == 1, "%d" % times)
	sim.world = []
	me.hand = [SpellBody.mote(4.0)]
	me.heat = me.limit() - 20
	stage.update(0.016)
	me.heat = 0
	stage.update(0.016)
	check("and so are hands that have cooled down", sounds._began.has("hands_cool"))
	me.hand.clear()
	await _feed(SOON)
	sources["a tornado"].call()
	await _feed(0.3)
	await _wait(SOON)                            # nobody calls update(): a page is open
	check("when the game stands still, loops fall silent by themselves", sounds.sounding().is_empty(), str(sounds.sounding()))
	await _feed(0.2)
	check("and come back when it goes on", sounds.sounding().has("howl"))
	Engine.time_scale = 0.0
	await _wait(SOON)
	check("also when time is stopped", sounds.sounding().is_empty(), str(sounds.sounding()))
	Engine.time_scale = 1.0
	await _feed(0.2)
	stage.hush()
	check("an emptied hall is silent at once", sounds.sounding().is_empty() and not (sounds._flat + sounds._placed).any(func(v: Sounds.Voice) -> bool: return v.player.playing))
	# More storms than there are players
	var many: Array[SpellBody] = []
	for i in 30:
		many.append(_loose(SpellBody.State.FIRE, 1.0, 1))
	sim.world = many
	await _feed(0.3)
	var on := sounds.sounding().size()
	sim.world = []
	await _feed(SOON)
	check("thirty tornadoes are no louder than three", on <= SoundStage.MOST_LOOPS and sounds.sounding().is_empty(), "%d loops" % on)


# --- in the real game ------------------------------------------------------

func _in_the_game() -> void:
	var game: Node3D = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await create_timer(0.5).timeout
	sounds = game.sounds
	var rules: SpellSim = game.sim

	_cast(rules, "GGFOP")                          # the ice tornado the owner complained about
	rules.release()
	var heard := false
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until and (rules.world.any(func(b: SpellBody) -> bool: return b.is_whirl()) or not heard):
		heard = heard or sounds.sounding().has("howl")
		await process_frame
	check("a real tornado howls until it ends", heard and Time.get_ticks_msec() < until)
	await _wait(SOON)
	check("and half a second later the howl is gone", not sounds.sounding().has("howl"), str(sounds.sounding()))

	game.start_duel(1, 3)
	var ready_at := Time.get_ticks_msec() + 9000
	while not game.duel.fighting() and Time.get_ticks_msec() < ready_at:
		await process_frame
	_cast(rules, "GGKOP")
	rules.release()
	_cast(rules, "GGK")
	await _wait(0.3)
	var on := sounds.sounding()
	game._open_page(game.options)
	check("a page stops the clock in a duel", game.speed == 0.0)
	await _wait(SOON)
	check("and every loop with it", on.size() >= 3 and sounds.sounding().is_empty(), "%s, then %s" % [", ".join(on), sounds.sounding()])
	game._close_pages()
	await _wait(0.3)
	check("they go on when it closes", sounds.sounding().size() >= 2, ", ".join(sounds.sounding()))
	rules.casters[1].body.health = 0.0
	await _wait(0.1)
	rules.world.clear()
	rules.casters[1].hand.clear()
	await _wait(SOON)
	check("the round is over: nothing goes on", sounds.sounding().is_empty() or not rules.world.is_empty(), str(sounds.sounding()))
	_cast(rules, "GGKOP")
	rules.release()
	await _wait(0.3)
	game.start_practice()
	check("from the duel to the practice hall: silent at once", sounds.sounding().is_empty(), str(sounds.sounding()))
	await _wait(SOON)
	check("and it stays so", sounds.sounding().is_empty(), str(sounds.sounding()))
	check("only the hall itself is always there", sounds._room.playing)
	game.queue_free()
	await process_frame


func _cast(rules: SpellSim, spell: String) -> void:
	for letter in spell:
		rules.say(Words.from_letter(letter))
		rules.casters[0].heat = 0
		rules.casters[0].chill = 0
