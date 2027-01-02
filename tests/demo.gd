extends SceneTree
## Plays a set scene for recording a preview, for example:
## godot -s tests/demo.gd --write-movie out/f.png --fixed-fps 30 --quit-after 900 -- --scene=forms

var game: Node3D


func _init() -> void:
	_run()


func _run() -> void:
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.hud.hide_hint()
	game.hud._hint = 0.0
	game.hud.draw_cursor = true
	var scene := "forms"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			scene = a.trim_prefix("--scene=")
	await call("_" + scene)


func _wait(seconds: float) -> void:
	var until: float = game._movie_time + seconds
	while game._movie_time < until:
		await process_frame


func _cast(spell: String, gap := 0.36) -> void:
	var gaps: Array[float] = []
	for i in spell.length():
		gaps.append(0.5 if spell[i] == "G" and i + 1 < spell.length() and spell[i + 1] == "G" else gap)
	game.say_all(spell, gaps, game.now())


## Slides the pointer to a place in the hall.
func _point(at: Vector3, seconds := 0.35) -> void:
	var from: Vector2 = game.player.cursor
	var left := seconds
	while left > 0.0:
		left -= game.get_process_delta_time()
		var t := 1.0 - clampf(left / seconds, 0.0, 1.0)
		var to: Vector2 = game.rig.camera.unproject_position(at)
		game.player.cursor = from.lerp(to, t * t * (3.0 - 2.0 * t))
		await process_frame


func _walk(at: Vector3, seconds := 0.25) -> void:
	await _point(at, seconds)
	game.player.press_walk(true)
	game._walk_mark = 1.0
	await process_frame
	game.player.press_walk(false)


## Holds left click on a dummy, follows it for a moment, and lets go.
func _shoot(index: int, hold := 0.45) -> void:
	var t: Target = game.sim.targets[index]
	await _point(t.center(), 0.3)
	game.player.press_aim()
	var left := hold
	while left > 0.0:
		left -= game.get_process_delta_time()
		_steady(t)
		await process_frame
	game.player.let_go()
	while game.rig.want_low:
		_steady(t)
		await process_frame


## Keeps the crosshair on a dummy, the way a hand on the mouse would.
func _steady(t: Target) -> void:
	if not game.player.aiming:
		return
	var to: Vector3 = t.center() - game.rig.camera.global_position
	game.rig.yaw = lerp_angle(game.rig.yaw, atan2(-to.x, -to.z), 0.5)
	game.rig.pitch = lerpf(game.rig.pitch, atan2(to.y, Vector2(to.x, to.z).length()), 0.5)


## Stands in different places and looks both ways, to check what is in view.
func _views() -> void:
	for spot: Vector3 in [Vector3(0, 0, 13), Vector3(0, 0, 0), Vector3(-6, 0, 8), Vector3(-11, 0, 3), Vector3(9.5, 0, -10), Vector3(0, 0, -19), Vector3(0, 0, 21)]:
		game.me.pos = spot
		game.rig.follow = spot
		game.rig.rise()
		game.rig.low = 0.0
		await _wait(0.4)
		game.me.hand.clear()
		game.rig.drop_to(game.sim.targets[0].center() if spot.length() > 3.0 else game.sim.targets[7].center())
		await _wait(0.4)


## The pages of the book, with something in them.
func _pages() -> void:
	for x: Array in [["GGKSGFFSP", "Cinder Egg", ["Melts", "Boils", "Bursts"], 14.2], ["GZZSGFSP", "", ["Spark", "Ignites", "Melts"], 6.1],
			["GGFKZSSP", "Bottled Monday", ["Boils", "Conducts", "Dries"], 11.6], ["GFFSGKKKSP", "", ["Melts", "Breaks inside", "Boils", "Bursts"], 8.8]]:
		var gaps: Array[float] = []
		for i in x[0].length(): gaps.append(0.45 if i % 3 else 0.38)
		var story: Array[String] = []
		story.assign(x[2])
		game.book.finds.append({name = x[1], spell = x[0], gaps = gaps, story = story, power = x[3]})
	await _wait(0.4)
	game._open_page(game.page)
	for tab: int in [BookPage.WORDS, BookPage.OWN, BookPage.REACTIONS, BookPage.LAWS]:
		game.page._open(tab)
		if tab == BookPage.OWN:
			game.page.show_own(game.book.own[-1].id)
		await _wait(0.4)
	game.page.show_own(game.book.own[-1].id, true)
	await _wait(0.4)


## Any spells, one after another, said at once: --scene=try --spells=GGKJPP,GGFKP
func _try() -> void:
	var spells := "GGKJPP"
	var seconds := 2.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--spells="):
			spells = a.trim_prefix("--spells=")
		elif a.begins_with("--each="):
			seconds = float(a.trim_prefix("--each="))
	game.player.place(Vector3(0, 0, 9.0), 0.0)
	await _wait(0.3)
	for spell in spells.split(","):
		_at_once(spell)
		game.sim.release()
		await _wait(seconds)


func _at_once(spell: String, who := 0) -> void:
	for letter in spell:
		game.sim.say(Words.from_letter(letter), who)
		game.sim.casters[who].heat = 0
		game.sim.casters[who].chill = 0


# --- a duel ------------------------------------------------------------------

const DUEL_SPELLS: Array[String] = ["GKSP", "GGZVOX", "GGFKP", "GGKJPP", "GGKSJV", "GGZSSP", "GGFRPP", "GKSXGKOP", "GKSVP", "GFSP", "GGKOP"]

## Plays a duel through the player's own controls: steering, looking, words and
## the left button. --level=2 --luck=5 --seconds=60 --high=1
func _duel() -> void:
	var level := 1
	var luck := 5
	if "--high=1" in OS.get_cmdline_user_args():
		game.settings.put("style", 0, false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="): level = int(a.trim_prefix("--level="))
		if a.begins_with("--luck="): luck = int(a.trim_prefix("--luck="))
	var rng := RandomNumberGenerator.new()
	rng.seed = luck
	game.start_duel(level, luck)
	var p: Player = game.player
	var plan := ""
	var said := 0
	var next: float = game.now() + 3.4
	var pick := 0
	var turn_at := 0.0
	var wish := Vector2.ZERO
	var guarding: SpellBody = null
	var met := {}
	while true:
		await process_frame
		if game.duel == null or not game.duel.fighting():
			plan = ""
			said = 0
			next = game.now() + 0.4
			p.stand()
			guarding = null
			_look_at_rival(p, 0.12)
			continue
		var delta: float = game.get_process_delta_time()
		_look_at_rival(p, 1.0 - exp(-7.0 * delta))
		if game.now() > turn_at:                      # somewhere else, near the edge
			turn_at = game.now() + rng.randf_range(0.7, 1.5)
			var apart: float = game.me.pos.distance_to(game.rival.me.pos)
			wish = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 0.1) if apart > 9.0 else rng.randf_range(-0.2, 0.9))
			p.walk_way = Basis(Vector3.UP, game.rig.yaw) * Vector3(wish.x, 0, wish.y).limit_length(1.0)      # as if just drawn
		if game.me.drop:
			plan = ""
			next = game.now() + 0.6
			continue
		for b: SpellBody in game.sim.world:           # a shield before what comes flying
			if b.caster != 1 or b.planted or b.bound() or b.is_field() or b.streams or met.has(b.id) or not game.me.hand.is_empty():
				continue
			var to: Vector3 = game.me.pos + Vector3(0, Shield.HIGH, 0) - b.pos
			if b.vel.length() > 3.0 and to.normalized().dot(b.vel.normalized()) > 0.95 and to.length() < b.vel.length() * 0.62:
				met[b.id] = true
				guarding = b if rng.randf() < 0.85 else null
		if guarding != null:
			if guarding.dead or guarding.opened or not game.sim.world.has(guarding):
				guarding = null
				next = maxf(next, game.now() + 0.15)
			else:
				_look_at(p, guarding.pos)
				var s: Shield = game.me.shield
				if game.now() >= next:
					var word: int = Words.Id.SHELL if s == null else (Words.Id.PULL if s.health < Shield.force_of(guarding) * 1.1 and s.focus < Shield.MOST else -1)
					if word >= 0 and game.me.heat + game.sim.cost(word) <= game.me.limit():
						game._say(word)
						next = game.now() + 0.11
				continue
		if game.now() < next:
			continue
		if plan == "":
			plan = DUEL_SPELLS[pick % DUEL_SPELLS.size()]
			pick += 1
			said = 0
		elif said < plan.length():
			var word := Words.from_letter(plan[said])
			if game.me.heat + game.sim.cost(word) > game.me.limit():
				continue
			game._say(word)
			said += 1
			next = game.now() + 0.30
		else:
			plan = ""
			if not game.me.hand.is_empty():
				p.press_aim()
				await process_frame
				p.let_go()
			next = game.now() + (1.0 if pick % 3 else 0.5)


func _look_at_rival(p: Player, share: float) -> void:
	var eye: Vector3 = game.rig.camera.global_position
	var to: Vector3 = game.rival.me.pos + Vector3(0, 1.2, 0) - eye
	game.rig.yaw = lerp_angle(game.rig.yaw, atan2(-to.x, -to.z), share)
	game.rig.pitch = lerpf(game.rig.pitch, atan2(to.y, Vector2(to.x, to.z).length()), share)


## What sticks to you, and pools that bend time.
func _states() -> void:
	game.start_duel(1, 3)
	await _wait(3.2)
	game.rival.awake = false
	game._run_duel(0.0)
	var b: Target = game.me.body
	game.duel.phase = Duel.Phase.PAUSE
	game.duel.until = 99.0
	game.player.held = false
	b.temp = 2.0
	await _wait(0.8)
	b.temp = -2.0
	b.water = 1.0
	await _wait(0.8)
	b.temp = 0.0
	b.water = 1.2
	b.health = 6.0
	game._show_my_hurt({power = 6.0, from = game.me.pos + Vector3(3, 1, 1), slow = false})
	await _wait(0.8)
	b.health = 25.0
	b.water = 0.0
	for spell: String in ["GGGVVRP", "GGGFVVOR"]:
		_at_once(spell)
		game.sim.release()
		await _wait(1.4)
	_at_once("GKKSGFS")
	await _wait(1.0)
	b.health = 0.0
	await _wait(0.8)


func _starting() -> void:
	game._open_start("Magic Duel", "")
	await _wait(0.6)
	game.start.last_level = 2
	game._open_start("You win", "2 to 1 against the Adept.")


## A trainer throws and the shield meets it, wide, then small, then too late.
func _shields() -> void:
	game.start_practice(true)
	var p: Player = game.player
	p.place(Vector3(0, 0, 12.0), 0.0)
	game.trainer._next = 1e9
	var foe: Caster = game.foe
	for x: Array in [["GKSP", "S", 0.45], ["GGKSP", "SV", 0.42], ["GGGKSSP", "SVV", 0.5], ["GGGKSSP", "S", 0.45], ["GGGKSSP", "SVVV", 0.6]]:
		foe.cast_id = game._new_cast()
		_at_once(x[0], 1)
		await _wait(0.5)
		foe.aim = (game.me.pos + Vector3(0, 1.2, 0) - foe.hand_pos()).normalized()
		game.sim.release(1)
		await process_frame
		var b: SpellBody = game.sim.world[-1]
		game.me.heat = 0
		var said := 0
		var next := 0.0
		var until: float = game._movie_time + 3.0
		while game._movie_time < until:
			await process_frame
			_look_at(p, b.pos if game.sim.world.has(b) else foe.pos + Vector3(0, 1.2, 0))
			var d: float = b.pos.distance_to(game.me.pos + Vector3(0, 1.3, 0)) - Shield.AWAY
			if said < x[1].length() and d < b.vel.length() * x[2] and game._movie_time >= next:
				game._say(Words.from_letter(x[1][said]))
				said += 1
				next = game._movie_time + 0.11


## Walking with an arrow: draw it, let go, look round, draw another.
func _arrow() -> void:
	var p: Player = game.player
	p.place(Vector3(0, 0, 12.0), 0.0)
	await _wait(0.5)
	for x: Array in [[Vector2(0.75, -0.6), 0.9], [Vector2(-0.95, 0.05), -0.8], [Vector2.ZERO, 0.0]]:
		p.press_walk(true)
		await _wait(0.1)
		var drawn := Vector2.ZERO
		while drawn.distance_to(x[0]) > 0.02:
			var by: Vector2 = (x[0] - drawn).limit_length(game.get_process_delta_time() * 4.0)
			drawn += by
			p.move_mouse(Vector2.ZERO, by * p.arrow_pixels())
			await process_frame
		await _wait(0.15)
		p.press_walk(false)
		await _wait(0.5)
		var until: float = game._movie_time + 1.3
		while game._movie_time < until:
			p.move_mouse(Vector2.ZERO, Vector2(-x[1] / 1.3 * game.get_process_delta_time() / Player.AIM_SPEED, 0))
			await process_frame


## The shapes of loose magic, said word by word in first person while walking.
func _forms() -> void:
	var p: Player = game.player
	p.place(Vector3(-1.0, 0, 11.0), 0.0)
	await _wait(0.4)
	for x: Array in [["GGKJPP", 0, Vector2(500, -60), 1.5], ["GGZVOX", 1, Vector2(-420, -300), 3.0], ["GGKSJV", 2, Vector2(330, 60), 3.2], ["GGFKP", 0, Vector2(-300, 30), 1.9], ["GGFRPP", 1, Vector2(120, 200), 1.6]]:
		var at: float = game._movie_time
		var i := 0
		var spell: String = x[0]
		while i < spell.length():
			_walk_by(p, x[2] / 500.0)
			_look_at(p, game.sim.targets[x[1]].center())
			if game._movie_time >= at and game.me.heat + game.sim.cost(Words.from_letter(spell[i])) <= game.me.limit():
				game._say(Words.from_letter(spell[i]))
				at = game._movie_time + 0.27
				i += 1
			await process_frame
		var until: float = game._movie_time + 0.3
		while game._movie_time < until:
			_look_at(p, game.sim.targets[x[1]].center())
			await process_frame
		p.press_aim()
		await process_frame
		p.let_go()
		until = game._movie_time + x[3]
		while game._movie_time < until:
			_walk_by(p, x[2] / 800.0)
			_look_at(p, game.sim.targets[x[1]].center())
			if spell == "GGZVOX" and until - game._movie_time < 0.7 and game.me.hand.is_empty() and game.sim.world.any(func(b: SpellBody) -> bool: return b.circles() and b.charge > 0.5):
				p.press_aim()                          # all the charge at once
				await process_frame
				p.let_go()
			await process_frame


func _walk_by(p: Player, wish: Vector2) -> void:
	p.walk_way = Basis(Vector3.UP, game.rig.yaw) * Vector3(wish.x, 0, wish.y).limit_length(1.0)


func _look_at(p: Player, at: Vector3) -> void:
	var to: Vector3 = at - game.rig.camera.global_position
	var share := 1.0 - exp(-8.0 * game.get_process_delta_time())
	game.rig.yaw = lerp_angle(game.rig.yaw, atan2(-to.x, -to.z), share)
	game.rig.pitch = lerpf(game.rig.pitch, atan2(to.y, Vector2(to.x, to.z).length()), share)


## Making words in the practice hall, and building on them, with real keys.
func _own() -> void:
	var p: Player = game.player
	p.place(Vector3(0.5, 0, 9.5), 0.0)
	game.book.forget_own(game.book.own_called("Wake").id)
	game.book.forget_own(game.book.own_called("Fire spirit").id)
	await _wait(0.5)
	game._key(KEY_QUOTELEFT, false)                  # listen
	await _wait(0.5)
	await _type_keys([KEY_S, KEY_Q, KEY_V], 0.42)
	game._key(KEY_QUOTELEFT, false)                  # that is a word
	await _wait(0.7)
	for c in "Wake":
		game.page._name += c
		game.page.queue_redraw()
		await _wait(0.11)
	await _wait(0.3)
	game.page._keep_name()
	game.page.queue_redraw()
	await _wait(0.8)
	game._key(KEY_2, false)
	await _wait(0.9)
	game._close_pages()
	await _wait(0.4)
	await _type_keys([KEY_F, KEY_F, KEY_D, KEY_2], 0.48)      # and part of a bigger one
	await _wait(1.0)
	await _shot()
	await _wait(3.0)
	await _type_keys([KEY_F, KEY_F, KEY_C, KEY_2], 0.48)
	await _wait(1.0)
	await _shot()
	await _wait(2.6)
	game._key(KEY_F9, false)                         # a whole spell from one key
	await _wait(3.6)
	await _shot()
	await _wait(3.4)


func _type_keys(keys: Array, gap: float) -> void:
	for k: int in keys:
		game._key(k, false)
		var until: float = game._movie_time + gap
		while game._movie_time < until:
			_look_at(game.player, game.sim.targets[0].center())
			await process_frame


func _shot() -> void:
	game.player.press_aim()
	await process_frame
	game.player.let_go()
	await process_frame


## Things inside things, in first person: --scene=layers
func _layers() -> void:
	var p: Player = game.player
	p.place(Vector3(0.5, 0, 9.5), 0.0)
	await _wait(0.4)
	for x: Array in [["GKSXGGKOP", 0, 4.0], ["GGZVOXGGFOP", 0, 4.0], ["GGKSGFV", 1, 4.0]]:
		for l: String in x[0]:
			while game.me.heat + game.sim.cost(Words.from_letter(l)) > game.me.limit():
				_look_at(p, game.sim.targets[x[1]].center())
				await process_frame
			game._say(Words.from_letter(l))
			var until: float = game._movie_time + 0.26
			while game._movie_time < until:
				_look_at(p, game.sim.targets[x[1]].center())
				await process_frame
		await _shot()
		await _wait(x[2])



## What strong magic does to the hall, said word by word while walking:
## --scene=power --spells=GGGKKSSP:1.8,GGGFFSSP:2.0
func _power() -> void:
	var list := "GGKKSSP:1.8,GGGFFSSP:2.2,GGGZSSP:2.2"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--spells="):
			list = a.trim_prefix("--spells=")
	var p: Player = game.player
	p.place(Vector3(0.0, 0, 10.0), 0.0)
	await _wait(0.3)
	var n := 0
	for x in list.split(","):
		var spell := x.get_slice(":", 0)
		var way := Vector2(0.45 if n % 2 == 0 else -0.5, 0.0)
		var aim: Vector3 = game.sim.targets[1].center() if n % 3 else game.sim.targets[0].center()
		n += 1
		var i := 0
		var at: float = game._movie_time
		while i < spell.length():
			_walk_by(p, way)
			_look_at(p, aim)
			var word := Words.from_letter(spell[i])
			if game._movie_time >= at and game.me.heat + game.sim.cost(word) <= game.me.limit():
				game._say(word)
				at = game._movie_time + 0.2
				i += 1
			await process_frame
		var until: float = game._movie_time + 0.25
		while game._movie_time < until:
			_look_at(p, aim)
			await process_frame
		await _shot()
		until = game._movie_time + float(x.get_slice(":", 1))
		while game._movie_time < until:
			_walk_by(p, way * 0.6)
			_look_at(p, aim)
			await process_frame


## Mana in the hall, seen by somebody who walks to the middle and gathers it all.
func _mana() -> void:
	game.start_duel(0, 3)
	await _wait(0.2)
	game.duel.until = 1.0e9                      # the count never ends, so nobody fights
	var p: Player = game.player
	for spot: Vector3 in [Vector3(-8.0, 0, 15.0), Vector3(0, 0, 11.0), Vector3(0, 0, 4.0)]:
		p.place(spot, 0.0)
		_look_at(p, Vector3(0, 0.4, 0))
		await _wait(0.6)
	for i in 7:
		var got: float = game.sim.air.take(p.caster.pos, SpellSim.GATHER_MANA)
		game.air_glow.pull(0, p.caster.pos, got / SpellSim.GATHER_MANA)
		await _wait(0.45)
	await _wait(0.4)
	p.place(Vector3(0, 0, 9.0), 0.0)
	_look_at(p, Vector3(0, 0.4, 2.0))
	await _wait(1.0)
