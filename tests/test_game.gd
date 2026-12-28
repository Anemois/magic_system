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

	await _keys([[KEY_A, 0.35], [KEY_D, 0.3], [KEY_F, 0.3], [KEY_J, 0.3], [KEY_SPACE, 3.0]])
	_check("fireball from the keyboard hits", game.hud._title == "Hit")

	await _keys([[KEY_A, 0.10], [KEY_A, 0.10], [KEY_A, 1.5]])
	_check("mashing says Too hot", game.hud._title == "Too hot")

	await _keys([[KEY_A, 0.08], [KEY_S, 0.06], [KEY_A, 1.5]])
	_check("rushed chill says Cracked", game.hud._title == "Cracked")

	await _keys([[KEY_A, 0.5], [KEY_D, 0.35], [KEY_A, 0.35], [KEY_F, 0.3], [KEY_F, 0.3], [KEY_J, 0.3], [KEY_K, 0.3], [KEY_K, 0.25], [KEY_SPACE, 3.5]])
	_check("swarm from the keyboard hits all three", game.hud._title == "Swarm")

	game.aim = 0.4
	await _keys([[KEY_A, 0.35], [KEY_D, 0.3], [KEY_F, 0.3], [KEY_J, 0.3], [KEY_SPACE, 4.0]])
	_check("aiming wide misses", game.hud._title == "Missed")
	game.aim = 0.0

	# Overlapping casts: more bodies and lights than a normal fight.
	var most_lights := 0
	for n in 4:
		game._example("swarm", game.now())
		for f in 150:
			await process_frame
			most_lights = maxi(most_lights, game.lights.active_count())
	await create_timer(5.0).timeout
	_check("never more than 7 spell lights (saw %d)" % most_lights, most_lights <= 7)
	_check("nothing was created while playing (%d nodes before, %d after)" % [nodes, get_node_count()], nodes == get_node_count())
	_check("all spell views were returned", game._views.all(func(v: SpellView) -> bool: return v.is_free()))
	print("FAILED: %d" % failed if failed else "game works")
	quit(1 if failed else 0)


func _keys(list: Array) -> void:
	for k: Array in list:
		for down: bool in [true, false]:
			var e := InputEventKey.new()
			e.physical_keycode = k[0]
			e.pressed = down
			Input.parse_input_event(e)
		await create_timer(k[1]).timeout


func _check(label: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1
