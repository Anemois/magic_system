extends SceneTree
## Run: godot --headless -s tests/test_game.gd
## Plays the real game with real key events, in real time.

var game: Node3D
var failed := 0


func _init() -> void:
	_run()


func _run() -> void:
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await create_timer(0.6).timeout
	var nodes := get_node_count()

	await _keys([[KEY_J, 0.35], [KEY_K, 0.3], [KEY_L, 0.3], [KEY_SEMICOLON, 0.3], [KEY_SPACE, 3.0]])
	_check("fireball from the keyboard hits", game.last_record.hits.size() == 1, game.hud._title)
	await _keys([[KEY_J, 0.10], [KEY_J, 0.10], [KEY_J, 1.5]])
	_check("mashing says Too hot", game.hud._title == "Too hot")
	await _keys([[KEY_J, 0.08], [KEY_H, 0.06], [KEY_J, 1.5]])
	_check("rushed chill says Cracked", game.hud._title == "Cracked")
	await _keys([[KEY_J, 0.45], [KEY_K, 0.35], [KEY_I, 0.35], [KEY_SEMICOLON, 0.3], [KEY_SPACE, 7.0]])
	_check("fire tornado from the keyboard", game.last_record.title == "Fire tornado" and game.last_record.hits.size() >= 1, "%s, %d hit" % [game.last_record.title, game.last_record.hits.size()])

	# Walking, dashing, walls and targets
	var from: Vector3 = game.me.pos
	await _hold(KEY_A, 0.6)
	_check("A walks left", game.me.pos.x < from.x - 1.5, "%.1f m" % (from.x - game.me.pos.x))
	from = game.me.pos
	await _hold(KEY_SHIFT, 0.3)
	_check("dash moves about 3 m", from.distance_to(game.me.pos) > 2.0, "%.1f m" % from.distance_to(game.me.pos))
	await _hold(KEY_D, 6.0)
	_check("walls stop you", absf(game.me.pos.x) <= HallPlan.SHELF_FACE, "x %.1f" % game.me.pos.x)
	var first: Target = game.player.target
	await _keys([[KEY_E, 0.4]])
	_check("E changes target", game.player.target != first)
	await _keys([[KEY_J, 0.35], [KEY_K, 0.3], [KEY_L, 0.3], [KEY_E, 0.2], [KEY_SEMICOLON, 0.3], [KEY_SPACE, 3.0]])
	print("      from the corner: ", game.hud._title, ", ", game.last_record.hits.size(), " hit")

	# Saving and moving words
	game.book.keep(0, game.last_record)
	_check("a cast can be saved", game.book.spells[0].spell == "GKSP" and game.book.spells[0].gaps.size() == 4)
	game.page.toggle()
	game.page._picked = Words.Id.SPIN
	game.page.take_key(KEY_L)
	_check("words trade keys", game.book.word_for(KEY_L) == Words.Id.SPIN and game.book.word_for(KEY_I) == Words.Id.SHELL)
	game.page._picked = Words.Id.SPIN
	game.page.take_key(KEY_W)
	_check("walking keys are protected", game.book.word_for(KEY_W) == -1)
	game.page.toggle()
	game.book.reset_keys()

	# Far more splitting than anyone needs
	game.player.caster.pos = HallPlan.START
	var most_lights := 0
	var most_bodies := 0
	var worst_camera := 0.0
	for n in 6:
		game.play("GKSPXXXXXXXXXX", [0.4, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3], game.now())
		for f in 260:
			await process_frame
			most_lights = maxi(most_lights, game.lights.active_count())
			most_bodies = maxi(most_bodies, game.sim.world.size() + game.me.hand.size())
			worst_camera = maxf(worst_camera, game.rig._kick.pos.length())
	await create_timer(6.0).timeout
	_check("never more than 7 spell lights", most_lights <= 7, "saw %d" % most_lights)
	_check("splitting stays within its limit", most_bodies <= SpellSim.MAX_WORLD + SpellSim.MAX_HAND, "saw %d" % most_bodies)
	_check("the camera stays put", worst_camera < 0.6, "moved %.2f m" % worst_camera)
	_check("nothing was created while playing", nodes == get_node_count(), "%d nodes before, %d after" % [nodes, get_node_count()])
	_check("nothing is left drawn", game.painter._looks.size() == game.sim.world.size() + game.me.hand.size(), "%d" % game.painter._looks.size())

	# A computer that stops for a moment, again and again
	game.play("GGKSSPXX", [0.5, 0.4, 0.3, 0.3, 0.3, 0.3, 0.3, 0.3], game.now())
	var jump := 0.0
	var before: Vector3 = game.rig.camera.global_position
	for f in 25:
		OS.delay_msec(180)
		await process_frame
		jump = maxf(jump, game.rig.camera.global_position.distance_to(before))
	_check("at 5 frames a second the camera still holds", jump < 1.0, "moved %.2f m" % jump)
	print("FAILED: %d" % failed if failed else "game works")
	quit(1 if failed else 0)


func _send(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = down
	Input.parse_input_event(e)


func _keys(list: Array) -> void:
	for k: Array in list:
		_send(k[0], true)
		_send(k[0], false)
		await create_timer(k[1]).timeout


func _hold(key: Key, seconds: float) -> void:
	_send(key, true)
	await create_timer(seconds).timeout
	_send(key, false)
	await process_frame


func _check(label: String, ok: bool, more := "") -> void:
	print(("ok    " if ok else "FAIL  ") + label + ("  (%s)" % more if more != "" else ""))
	if not ok:
		failed += 1
