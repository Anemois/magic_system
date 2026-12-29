extends SceneTree
## Run: godot --headless -s tests/test_game.gd
## Plays the real game with real key events, in real time.

var game: Node3D
var failed := 0


func _init() -> void:
	_run()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await create_timer(0.6).timeout
	var nodes := get_node_count()

	# Words on the left hand, the shot on the mouse
	var mid: Target = game.sim.targets[0]
	await _keys([[KEY_F, 0.35], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.3]])
	_check("the camera starts up high", game.rig.camera.global_position.y > 8.0, "%.1f m" % game.rig.camera.global_position.y)
	await _mouse_to(mid.center())
	_check("the pointer finds the dummy", game.player.over == mid)
	_button(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.35).timeout
	_check("holding left click brings the camera down", game.rig.is_down() and game.rig.camera.global_position.y < 3.5, "%.1f m" % game.rig.camera.global_position.y)
	_check("the crosshair lands on the dummy", game.player.over == mid)
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(0.75).timeout
	_check("letting go shoots and brings it up again", game.last_record != null and not game.rig.want_low and game.rig.low < 0.05)
	var back: Vector2 = game.rig.camera.unproject_position(mid.center())
	_check("the pointer comes back where you aimed", game.player.cursor.distance_to(back) < 60.0, "%.0f px away" % game.player.cursor.distance_to(back))
	await create_timer(2.2).timeout
	_check("the fireball hits", game.last_record.hits.size() == 1, game.hud._title)

	# Every dummy, from where we stand and while walking
	var struck := 0
	for i: int in [1, 2, 3, 4]:
		await _keys([[KEY_F, 0.45], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_S, 0.3], [KEY_A, 0.2]])
		await _walk_to(Vector3(-3.0 if i % 2 == 0 else 3.0, 0, 11.0))
		await _mouse_to(game.sim.targets[i].center())
		_button(MOUSE_BUTTON_LEFT, true)
		var until := Time.get_ticks_msec() + 500
		while Time.get_ticks_msec() < until:
			_follow(game.sim.targets[i])
			await process_frame
		_button(MOUSE_BUTTON_LEFT, false)
		await create_timer(2.6).timeout
		struck += int(game.last_record.hits.has(i))
	_check("aimed shots hit while walking", struck == 4, "%d of 4" % struck)

	await _keys([[KEY_F, 0.35], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.2]])
	var shots: int = game._next_cast
	await _mouse_to(mid.center())
	_button(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.3).timeout
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_RIGHT, false)
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(0.5).timeout
	_check("right click calls the shot off", game.me.hand.size() == 1 and game.record.released < 0.0 and not game.rig.want_low)
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(0.4).timeout
	_check("a quick click still comes down first, then shoots", game.record.released >= 0.0 and shots == game._next_cast)
	await create_timer(2.0).timeout
	_button(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.3).timeout
	_check("empty hands do not aim", not game.rig.want_low)
	_button(MOUSE_BUTTON_LEFT, false)

	await _keys([[KEY_F, 0.10], [KEY_F, 0.10], [KEY_F, 1.5]])
	_check("mashing says Too hot", game.hud._title == "Too hot")
	await _keys([[KEY_F, 0.08], [KEY_E, 0.06], [KEY_F, 1.5]])
	_check("rushed chill says Cracked", game.hud._title == "Cracked")
	await _keys([[KEY_F, 0.4], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.3]])
	await _mouse_to(mid.center())
	_button(MOUSE_BUTTON_LEFT, true)
	await create_timer(10.5).timeout
	_check("aiming too long cracks it and lets you go", game.hud._title == "Held too long" and not game.rig.want_low and game.me.hand.is_empty(), game.hud._title)
	_button(MOUSE_BUTTON_LEFT, false)

	# Walking, dashing, walls and things in the way
	await _walk_to(Vector3(3.0, 0, 13.0))
	await create_timer(1.6).timeout
	_check("right click walks there", _flat(game.me.pos, Vector3(3.0, 0, 13.0)) < 0.3, "%.2f m off" % _flat(game.me.pos, Vector3(3.0, 0, 13.0)))
	var from: Vector3 = game.me.pos
	await _mouse_to(Vector3(-3.0, 0, 13.0))
	await _keys([[KEY_SPACE, 0.35]])
	_check("dash goes towards the pointer", from.x - game.me.pos.x > 2.0, "%.1f m" % (from.x - game.me.pos.x))
	var arrived := 0
	var trips := [[Vector3(-6, 0, 9), Vector3(-10.4, 0, 9)], [Vector3(-10.4, 0, 9.5), Vector3(-10.4, 0, 2.5)], [Vector3(-7, 0, 1), Vector3(5, 0, 2)], [Vector3(-11, 0, -3), Vector3(11, 0, -9)], [Vector3(10.4, 0, -14.5), Vector3(10.2, 0, -21)]]
	for trip: Array in trips:
		game.me.pos = trip[0]
		game.player.walk_to(trip[1])
		var left := 7.0
		while left > 0.0 and game.player.goal != Vector3.INF:
			left -= root.get_process_delta_time()
			await process_frame
		var off := _flat(game.me.pos, HallPlan.keep_inside(trip[1], 0.4))
		arrived += int(off < 0.9)
		if off >= 0.9:
			print("      trip to ", trip[1], " ended at ", game.me.pos)
	_check("walks round columns, tables and dummies", arrived == trips.size(), "%d of %d trips" % [arrived, trips.size()])
	game.player.walk_to(Vector3(30, 0, 30))
	await create_timer(5.0).timeout
	_check("walls stop you", absf(game.me.pos.x) <= HallPlan.SHELF_FACE and game.me.pos.z < HallPlan.HALF_LONG)

	# The camera, all the way round, in tight places too
	var outside := 0
	for spot: Vector3 in [Vector3(-11.5, 0, 14), Vector3(11.5, 0, -20), Vector3(0, 0, 21), Vector3(8.9, 0, 3), Vector3(0, 0, -21)]:
		game.me.pos = spot
		game.rig.follow = spot
		for k in 12:
			game.rig.drop_to(spot + Vector3(cos(k * TAU / 12.0) * 6.0, 1.0, sin(k * TAU / 12.0) * 6.0))
			for f in 6:
				await process_frame
				var c: Vector3 = game.rig.camera.global_position
				outside += int(absf(c.x) > HallPlan.SHELF_FACE or absf(c.z) > HallPlan.HALF_LONG or not c.is_finite())
			game.rig.rise()
			for f in 6:
				await process_frame
				var c: Vector3 = game.rig.camera.global_position
				outside += int(absf(c.x) > HallPlan.SHELF_FACE or absf(c.z) > HallPlan.HALF_LONG or not c.is_finite())
	_check("the camera never leaves the hall", outside == 0, "%d frames outside" % outside)
	game.rig.yaw = 0.0

	# Saving and moving words
	game.book.keep(0, game.last_record)
	_check("a cast can be saved", game.book.spells[0].spell == "GKSP" and game.book.spells[0].gaps.size() == 4, game.book.spells[0].spell)
	game.page.toggle()
	game.page._picked = Words.Id.SPIN
	game.page.take_key(KEY_S)
	_check("words trade keys", game.book.word_for(KEY_S) == Words.Id.SPIN and game.book.word_for(KEY_R) == Words.Id.SHELL)
	game.page._picked = Words.Id.SPIN
	game.page.take_key(KEY_SPACE)
	_check("a word can take the dash key, and dash moves", game.book.word_for(KEY_SPACE) == Words.Id.SPIN and game.book.actions.dash == KEY_S)
	game.page._picked = Words.Id.SPIN
	game.page.take_key(KEY_F1)
	_check("fixed keys are protected", game.book.word_for(KEY_F1) == -1 and game.book.word_for(KEY_SPACE) == Words.Id.SPIN)
	game.page._picked = -1
	game.page.toggle()
	game.book.reset_keys()
	var old := {layout = 1.0, keys = [], words = [], spells = game.book.spells}
	for w in Words.COUNT:
		old.keys.append(float(KEY_F13 + w))
		old.words.append(float(w))
	var saved := FileAccess.open(Spellbook.file, FileAccess.WRITE)
	saved.store_string(JSON.stringify(old))
	saved.close()
	var fresh := Spellbook.new()
	fresh.load_saved()
	_check("old key files keep the spells but not the keys", fresh.word_for(KEY_F) == Words.Id.GATHER and fresh.spells[0].spell == game.book.spells[0].spell)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Spellbook.file))

	await _test_settings(mid)

	# Far more splitting than anyone needs
	game.player.caster.pos = HallPlan.START
	game.player.goal = Vector3.INF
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


## The settings page and what each camera choice does.
func _test_settings(mid: Target) -> void:
	var s: Settings = game.settings
	var cam: Camera3D = game.rig.camera
	game.me.pos = Vector3(0, 0, 11)
	game.player.goal = Vector3.INF
	await create_timer(0.6).timeout

	# Every option at both ends must work
	for o in Settings.LIST:
		for v: float in ([o.from, o.to] if o.kind == Settings.Kind.SLIDER else range(o.options.size())):
			s.put(o.key, v, false)
			await process_frame
		s.put(o.key, o.start, false)
	_check("every option can be changed and put back", s.values.values().all(func(v: float) -> bool: return is_finite(v)) and s.pick("quick") == 0)

	# The page itself, with a real mouse and real keys
	await _keys([[KEY_ESCAPE, 0.1]])
	_check("Esc opens the settings", game.options.visible)
	await _keys([[KEY_F, 0.1]])
	_check("no spells while it is open", game.me.hand.is_empty())
	await _click_text("Sound")
	_check("tabs open with a click", game.options.tab == "Sound")
	var row: Dictionary = game.options._spots.filter(func(x: Dictionary) -> bool: return x.get("key") == "volume" and x.has("slider"))[0]
	var y: float = row.rect.get_center().y
	var track: Vector2 = game.options._track()
	await _drag(Vector2(track.x + track.y * 0.5, y), Vector2(track.x + track.y * 0.2, y))
	_check("dragging the volume slider works", absf(s.num("volume") - 0.2) < 0.02, s.shown(Settings.option("volume")))
	var master := AudioServer.get_bus_volume_db(0)
	s.put("volume", 0.5, false)
	_check("the volume is heard", AudioServer.get_bus_volume_db(0) > master + 8.0, "%.1f dB at 20%%, %.1f dB at 50%%" % [master, AudioServer.get_bus_volume_db(0)])
	s.put("volume", 0.0, false)
	_check("zero is silent", AudioServer.is_bus_mute(0) or AudioServer.get_bus_volume_db(0) < -70.0)
	s.put("volume", 0.5, false)
	await _click_text("Keys")
	game.options._wait_for_key({word = Words.Id.KINDLE}, "Kindle")
	await _keys([[KEY_L, 0.1]])
	_check("a word moves to any key", game.book.word_for(KEY_L) == Words.Id.KINDLE)
	game.options._wait_for_key({action = "dash"}, "Dash")
	var side := InputEventMouseButton.new()
	side.button_index = MOUSE_BUTTON_XBUTTON1
	side.pressed = true
	Input.parse_input_event(side)
	await create_timer(0.1).timeout
	_check("dash moves to a side mouse button", game.book.action_for(-MOUSE_BUTTON_XBUTTON1) == "dash", Spellbook.key_label(game.book.actions.dash))
	game.options._use_hand(true)
	_check("there is a layout for the right hand", game.book.keys.size() == Words.COUNT and game.book.word_for(KEY_F) == -1)
	game.options._use_hand(false)
	await _keys([[KEY_ESCAPE, 0.1]])
	_check("Esc closes them", not game.options.visible)

	# What is saved comes back, and nonsense is ignored
	s.put("shoulder_fov", 80.0)
	var again := Settings.new()
	again.load_saved()
	_check("settings are kept", again.num("shoulder_fov") == 80.0)
	for text: String in ["{", "[]", '{"volume": "loud", "aim_view": 99, "high_fov": -5000, "shake": null}']:
		var f := FileAccess.open(Settings.file, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		again = Settings.new()
		again.load_saved()
	_check("a damaged settings file does no harm", again.num("volume") == 0.5 and again.pick("aim_view") == 0 and again.num("high_fov") == 30.0)
	s.put("shoulder_fov", 54.0, false)

	# Quick clicks from up high, holding comes down after a moment
	s.put("quick", 1, false)
	await _keys([[KEY_F, 0.4], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.4]])
	await _mouse_to(mid.center())
	_button(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.05).timeout
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(0.3).timeout
	_check("a quick click shoots from up high", game.record.released >= 0.0 and game.rig.low == 0.0)
	await create_timer(2.6).timeout
	_check("and hits what you point at", game.last_record.hits.size() == 1)
	await _keys([[KEY_F, 0.4], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.4]])
	await _mouse_to(mid.center())
	_button(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.09).timeout
	var early: bool = game.rig.want_low
	await create_timer(0.5).timeout
	_check("holding comes down after the delay", not early and game.rig.is_down() and game.player.over == mid)
	game.player.cancel()
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(0.7).timeout

	# Always up high
	s.put("aim_view", 2, false)
	_button(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.7).timeout
	_check("stay up high never comes down", game.rig.low == 0.0 and game.player.aiming)
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(0.2).timeout
	_check("and shoots when you let go", game.record.released >= 0.0)
	await create_timer(2.6).timeout

	# First person, turned around by the mouse
	s.put("aim_view", 1, false)
	s.put("quick", 0, false)
	await _keys([[KEY_F, 0.4], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.4]])
	await _mouse_to(mid.center())
	_button(MOUSE_BUTTON_LEFT, true)
	await create_timer(0.6).timeout
	_check("first person looks out of the mage's eyes", _flat(cam.global_position, game.me.pos) < 0.5 and absf(cam.fov - 75.0) < 2.0, "%.2f m away" % _flat(cam.global_position, game.me.pos))
	_check("and still aims at the dummy", game.player.over == mid)
	var tip: float = game.rig.pitch
	s.put("invert", 1, false)
	_look(Vector2(0, -100))
	await process_frame
	await process_frame
	_check("up and down can be reversed", game.rig.pitch < tip - 0.1)
	s.put("invert", 0, false)
	_look(Vector2(0, -100))
	await process_frame
	await process_frame
	s.put("aim_speed", 0.5, false)
	var turn: float = game.rig.yaw
	_look(Vector2(100, 0))
	await process_frame
	await process_frame
	_check("half the aiming speed turns half as far", absf(absf(game.rig.yaw - turn) - 100 * Player.AIM_SPEED * 0.5) < 0.002, "%.3f" % absf(game.rig.yaw - turn))
	_look(Vector2(-100, 0))
	await process_frame
	await process_frame
	s.put("aim_speed", 1.0, false)
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(3.0).timeout
	_check("a first person shot hits", game.last_record.hits.size() == 1, game.hud._title)
	s.put("aim_view", 0, false)

	# Turning back after a shot, and swapped buttons
	s.put("after_shot", 1, false)
	s.put("swap", 1, false)
	game.rig.yaw = 0.0
	await _keys([[KEY_F, 0.4], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.4]])
	await _mouse_to(game.sim.targets[3].center())
	_button(MOUSE_BUTTON_RIGHT, true)
	await create_timer(0.6).timeout
	var turned: float = game.rig.yaw
	_button(MOUSE_BUTTON_RIGHT, false)
	await create_timer(1.2).timeout
	_check("swapped buttons shoot with the right one", game.record.released >= 0.0)
	_check("the view can turn back after a shot", absf(turned) > 0.05 and absf(game.rig.yaw) < 0.001, "turned %.2f, back at %.2f" % [turned, game.rig.yaw])
	s.put("after_shot", 0, false)
	s.put("swap", 0, false)

	# Reactions are written down the first time
	game.book.found.clear()
	await _keys([[KEY_F, 0.45], [KEY_F, 0.45], [KEY_D, 0.4], [KEY_C, 0.5]])
	_check("finding a reaction writes it in the book", game.book.found.has("Plasma"), ", ".join(game.book.found))
	await create_timer(12.0).timeout
	game.book.found.clear()


func _look(by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.screen_relative = by
	e.relative = by
	Input.parse_input_event(e)


func _point_at(at: Vector2, held := 0) -> void:
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	e.button_mask = held
	Input.parse_input_event(e)
	await process_frame


func _press_at(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	Input.parse_input_event(e)
	await process_frame


func _drag(from: Vector2, to: Vector2) -> void:
	await _point_at(from)
	await _press_at(from, true)
	for i in 6:
		await _point_at(from.lerp(to, (i + 1) / 6.0), MOUSE_BUTTON_MASK_LEFT)
	await _press_at(to, false)


## Clicks a tab of the settings page by its name.
func _click_text(tab: String) -> void:
	var at: Rect2 = game.options._spots[Settings.TABS.find(tab)].rect
	await _point_at(at.get_center())
	await _press_at(at.get_center(), true)
	await _press_at(at.get_center(), false)
	await process_frame
	await process_frame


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


## Moves the pointer to a place in the hall, with a real mouse event.
func _mouse_to(at: Vector3) -> void:
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * game.rig.camera.unproject_position(at)      # window pixels, as a real mouse sends
	e.global_position = e.position
	Input.parse_input_event(e)
	for i in 3:
		await process_frame


func _button(which: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = which
	e.pressed = down
	e.position = root.get_final_transform() * game.player.cursor
	e.global_position = e.position
	Input.parse_input_event(e)


func _walk_to(at: Vector3) -> void:
	await _mouse_to(at)
	_button(MOUSE_BUTTON_RIGHT, true)
	await process_frame
	await process_frame
	_button(MOUSE_BUTTON_RIGHT, false)
	await process_frame


## Keeps the crosshair on a dummy with small mouse movements, like a hand would.
func _follow(t: Target) -> void:
	if not game.rig.is_down():
		return
	var to: Vector3 = t.center() - game.rig.camera.global_position
	var e := InputEventMouseMotion.new()
	e.screen_relative = Vector2(-wrapf(atan2(-to.x, -to.z) - game.rig.yaw, -PI, PI), -(atan2(to.y, Vector2(to.x, to.z).length()) - game.rig.pitch)) / Player.AIM_SPEED * 0.3
	Input.parse_input_event(e)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _check(label: String, ok: bool, more := "") -> void:
	print(("ok    " if ok else "FAIL  ") + label + ("  (%s)" % more if more != "" else ""))
	if not ok:
		failed += 1
