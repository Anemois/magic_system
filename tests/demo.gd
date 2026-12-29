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
	game.play(spell, gaps, game.now())


func _aim_at(index: int) -> void:
	game.player.target = game.sim.targets[index]


func _tour() -> void:
	await _wait(0.5)
	_cast("GGKUOP")                              # fire tornado, while walking
	await _wait(1.0)
	game.player.stick = Vector2(-0.8, 0.4)
	await _wait(1.6)
	game.player.stick = Vector2.ZERO
	await _wait(3.6)
	game.player.stick = Vector2(1, 0)
	game.player.dash()
	await _wait(0.4)
	game.player.stick = Vector2.ZERO
	_aim_at(1)
	_cast("GGGZSP")                              # chain lightning
	await _wait(5.2)
	_aim_at(0)
	_cast("GGKSBLPXX", 0.34)                      # meteors
	await _wait(5.0)
	game.player.stick = Vector2(0.3, 1.0)
	_cast("GGFSSP")                              # ice
	await _wait(1.4)
	game.player.stick = Vector2.ZERO
	await _wait(3.0)


func _finale() -> void:
	await _wait(0.3)
	_cast("GGGKSSBPXXXX", 0.42)                   # swarm
	await _wait(4.4)
	game.player.stick = Vector2(0.7, 0.0)
	await _wait(1.0)
	game.player.stick = Vector2.ZERO
	await _wait(2.4)
	_cast("GGGGZUOEP", 0.38)                      # storm that hunts
	await _wait(12.0)


func _parts() -> void:
	await _wait(0.4)
	_cast("GKSNRLP")                             # trap
	await _wait(4.0)
	_cast("GFSGKSSP")                            # fire and ice in one ball
	await _wait(4.4)
	_cast("GGKSJP")                              # rocket
	await _wait(4.0)
	_cast("GGKSRSP")                             # burning ground
	await _wait(4.4)


func _corner() -> void:
	game.me.pos = Vector3(-11.0, 0.0, 14.0)
	_cast("BGCGCGCKS", 0.4)
	await _wait(0.8)
	game.player.stick = Vector2(0.0, -1.0)
	await _wait(1.0)
	game.player.stick = Vector2(1.0, 0.0)
	await _wait(2.4)
	game.player.stick = Vector2.ZERO
	game.player.locked = false
	for i in 60:
		game.player.look(Vector2(24, 0))
		await process_frame
	await _wait(0.5)


func _crowd() -> void:
	game.me.bonus = 1000000
	for n in 3:
		for w in ["G", "G", "G", "G", "K", "S", "S", "B", "B", "D", "D", "P", "X", "X", "X", "X"]:
			game._say(Words.from_letter(w))
			game.me.heat = 0
			game.me.bonus = 1000000
			await _wait(0.05)
		game._release()
		game.me.bonus = 1000000
		await _wait(0.2)
	await _wait(4.0)
