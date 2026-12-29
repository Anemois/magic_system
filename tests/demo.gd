extends SceneTree
## Plays a set scene for recording a preview, for example:
## godot -s tests/demo.gd --write-movie out/f.png --fixed-fps 30 --quit-after 900 -- --scene=tour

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
	var scene := "tour"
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


func _tour() -> void:
	await _wait(0.4)
	_cast("GGKSSP", 0.34)                        # weave while saying a fireball
	await _walk(Vector3(-4.0, 0, 10.0))
	await _wait(0.75)
	await _walk(Vector3(1.5, 0, 8.6))
	await _wait(0.85)
	await _walk(Vector3(4.5, 0, 11.0))
	await _shoot(0, 0.5)
	await _wait(1.5)
	_cast("GGKUOP", 0.34)                        # tornado at the three in the middle
	await _walk(Vector3(5.8, 0, 6.0))
	await _wait(0.9)
	await _walk(Vector3(2.0, 0, 9.5))
	await _wait(0.6)
	await _shoot(1, 0.45)
	await _wait(3.4)
	await _point(Vector3(-6.0, 0, 9.0), 0.25)       # dash, then lightning
	game.player.dash()
	await _wait(0.5)
	_cast("GGGZSP", 0.32)
	await _wait(0.4)
	await _walk(Vector3(-5.0, 0, 3.5))
	await _wait(1.6)
	await _shoot(2, 0.45)
	await _wait(2.2)
	_cast("GGKSBLPXX", 0.34)                     # meteors
	await _walk(Vector3(-2.0, 0, 5.0))
	await _wait(2.4)
	await _shoot(5, 0.5)
	await _wait(3.5)


## Things meeting things: soak and shock, freeze and break, a storm, and plasma.
func _reactions() -> void:
	game.me.pos = Vector3(0, 0, 7.0)
	game.rig.follow = game.me.pos
	await _wait(0.4)
	_cast("GGFKSBP", 0.33)                       # water: soaked, and a puddle
	await _wait(2.3)
	await _shoot(0, 0.45)
	await _wait(1.3)
	_cast("GGZSBP", 0.33)                        # lightning into the puddle
	await _walk(Vector3(3.0, 0, 6.0))
	await _wait(1.7)
	await _shoot(0, 0.45)
	await _wait(2.4)
	_cast("GGFSBP", 0.33)                        # ice on the soaked one
	await _walk(Vector3(-2.0, 0, 6.5))
	await _wait(1.7)
	await _shoot(0, 0.45)
	await _wait(1.0)
	_cast("GGZSBP", 0.30)                        # and lightning while it is frozen
	await _wait(1.8)
	await _shoot(0, 0.4)
	await _wait(1.8)
	game._open_page(game.options)
	game.options._open("Camera")
	await _wait(0.7)
	game.options.nudge("aim_view", 1)
	await _wait(0.9)
	game._close_pages()
	await _wait(0.4)
	_cast("GGFKZSBP", 0.42)                      # a storm, in first person
	await _walk(Vector3(1.0, 0, 8.0))
	await _wait(3.1)
	await _shoot(1, 0.6)
	await _wait(3.6)
	_cast("GGBKZSSP", 0.33)                      # plasma
	await _wait(2.6)
	await _shoot(2, 0.5)
	await _wait(2.6)
	game.settings.put("quick", 1, false)         # quick clicks from up high
	_cast("GGKSBP", 0.33)
	await _walk(Vector3(-2.0, 0, 7.0))
	await _wait(1.7)
	await _point(game.sim.targets[0].center(), 0.25)
	game.player.press_aim()
	await _wait(0.06)
	game.player.let_go()
	await _wait(2.4)


## Every page, then the other ways to aim, one picture each.
func _pages() -> void:
	for name: String in ["Steam", "Plasma", "Douse", "Shatter", "Live water", "Conduct", "Break", "Put out", "Clash", "Grow", "Rain", "Storm"]:
		game.book.found.append(name)
	game._open_page(game.page)
	game.page.reactions = true
	await _wait(0.6)
	game._open_page(game.options)
	for tab: String in Settings.TABS:
		game.options._open(tab)
		game.options.active = {"Mouse": "aim_speed", "Camera": "quick", "Sound": "volume", "Picture": "quality", "Keys": ""}[tab]
		await _wait(0.6)
	game.options._open("Camera")
	game.options.active = "shoulder_fov"
	await _wait(0.8)
	game._close_pages()
	game.settings.put("aim_view", 1, false)
	_cast("GGKSP", 0.3)
	await _wait(2.0)
	await _shoot(0, 0.8)
	await _wait(1.0)
	game.settings.put("aim_view", 2, false)
	_cast("GGZSP", 0.3)
	await _wait(1.9)
	await _point(game.sim.targets[1].center(), 0.3)
	game.player.press_aim()
	await _wait(0.6)
	game.player.let_go()
	await _wait(1.5)


func _storm() -> void:
	game.me.pos = Vector3(0, 0, 7.0)
	game.rig.follow = game.me.pos
	await _wait(0.2)
	_cast("GGFKZSBP", 0.42)
	await _wait(3.7)
	await _shoot(1, 0.3)
	await _wait(3.0)
