extends "res://tests/test_game.gd"
## Run: godot --headless -s tests/test_match.gd
## First person with steering, and a whole duel, played with real events.


func _run() -> void:
	root.size = Vector2i(1280, 720)
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await create_timer(0.6).timeout
	await _test_steering()
	await _test_start_page()
	await _test_duel()
	await _test_trainer()
	print("FAILED: %d" % failed if failed else "matches work")
	quit(1 if failed else 0)


func _right() -> void:
	_button(MOUSE_BUTTON_RIGHT, true)
	_button(MOUSE_BUTTON_RIGHT, false)
	await process_frame
	await process_frame


## Holds the right button and draws an arrow. x and y are shares of a full one.
func _draw_arrow(by: Vector2, let_go := true) -> void:
	_button(MOUSE_BUTTON_RIGHT, true)
	await process_frame
	await process_frame
	for i in 4:
		_look(by * game.player.arrow_pixels() / 4.0)
		await process_frame
	await process_frame
	if let_go:
		_button(MOUSE_BUTTON_RIGHT, false)
		await process_frame
		await process_frame


## How far the mage goes in this many seconds, and which way.
func _goes(seconds: float) -> Vector3:
	var from: Vector3 = game.me.pos
	await create_timer(seconds).timeout
	return (game.me.pos - from) / seconds


func _test_steering() -> void:
	var p: Player = game.player
	var rig: CameraRig = game.rig
	_check("it starts in first person", rig.first_person and rig.low == 1.0 and _flat(rig.camera.global_position, game.me.pos) < 0.5)
	var yaw := rig.yaw
	_look(Vector2(100, 0))
	await create_timer(0.1).timeout
	_check("the mouse looks round", absf(rig.yaw - yaw) > 0.1 and game.me.pos.distance_to(HallPlan.START) < 0.01, "%.2f" % (rig.yaw - yaw))
	_look(Vector2(-100, 0))
	await create_timer(0.1).timeout

	await _right()
	var way := await _goes(0.4)
	_check("a right click alone does not move you", way.length() < 0.01 and p.walk_way == Vector3.ZERO)
	await _draw_arrow(Vector2(0.08, 0.05))
	way = await _goes(0.4)
	_check("nor does a small slip of the hand", way.length() < 0.01)

	# Draw, hold, let go
	await _draw_arrow(Vector2(0, -1.0), false)
	await create_timer(0.35).timeout
	way = await _goes(0.4)
	_check("an arrow upwards walks forward at full speed", p.drawing and way.z < -Player.PACE * 0.95 and absf(way.x) < 0.1, "%.1f m/s" % -way.z)
	_check("and the view stays while you draw", absf(rig.yaw - yaw) < 0.001)
	_button(MOUSE_BUTTON_RIGHT, false)
	await create_timer(0.2).timeout
	way = await _goes(0.3)
	_check("it stays when you let go", not p.drawing and way.z < -Player.PACE * 0.95 and p.arrow().distance_to(Vector2(0, -1)) < 0.05, str(p.arrow()))
	_look(Vector2(-300, 0))
	await create_timer(0.1).timeout
	var turned := rig.yaw - yaw
	way = await _goes(0.4)
	_check("then the mouse looks round, without any button", turned > 0.3, "%.2f" % turned)
	_check("and you go on the same way in the hall", way.z < -Player.PACE * 0.95 and absf(way.x) < 0.15, str(way))
	_check("so the arrow turns on the screen", absf(p.arrow().angle_to(Vector2(0, -1).rotated(turned))) < 0.03, "%s for %.2f" % [p.arrow(), turned])
	await _draw_arrow(Vector2(0, -0.55))
	await create_timer(0.35).timeout
	way = await _goes(0.3)
	_check("a new arrow goes where you look now, and half of one is about half speed", way.length() > Player.PACE * 0.35 and way.length() < Player.PACE * 0.65 and way.normalized().dot(Vector3.FORWARD.rotated(Vector3.UP, rig.yaw)) > 0.98, "%.1f m/s" % way.length())
	await _right()
	await create_timer(0.35).timeout
	way = await _goes(0.3)
	_check("a click alone stops you", way.length() < 0.02 and p.arrow() == Vector2.ZERO)

	# A new arrow without a stop in between
	p.place(Vector3(0, 0, 8), 0.0)
	await _draw_arrow(Vector2(1.0, 0))
	await create_timer(0.4).timeout
	var least := 99.0
	_button(MOUSE_BUTTON_RIGHT, true)
	for i in 14:
		await process_frame
		if i == 3:
			_look(Vector2(-1.0, 0) * p.arrow_pixels())
		if i < 4:
			least = minf(least, p.velocity.length())
	_button(MOUSE_BUTTON_RIGHT, false)
	await create_timer(0.35).timeout
	way = await _goes(0.3)
	_check("you can turn round in one quick stroke", least > Player.PACE * 0.9 and way.x < -Player.PACE * 0.95, "%.1f m/s before, then %.1f" % [least, way.x])

	# Shooting without stopping
	await _keys([[KEY_F, 0.4], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.3]])
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(0.2).timeout
	way = await _goes(0.2)
	_check("left click shoots while you walk", game.record.released >= 0.0 and way.length() > 2.0, "%.1f m/s" % way.length())
	await _right()
	await create_timer(0.3).timeout

	# Standing still: aim and shoot
	p.place(Vector3(0, 0, 11), 0.0)
	await create_timer(0.3).timeout
	await _keys([[KEY_F, 0.4], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.3]])
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(2.6).timeout
	_check("a left click shoots where you look", game.last_record.hits.size() == 1, game.hud._title)
	var at: Vector3 = game.me.pos
	await _keys([[KEY_SPACE, 0.4]])
	_check("dash goes back when you stand still", game.me.pos.z > at.z + 2.0, "%.1f m" % (game.me.pos.z - at.z))
	p.dashes = Player.DASHES
	var went := 0
	for i in 5:
		went += int(p.dash())
		await create_timer(Player.DASH_TIME + 0.08).timeout
	_check("two dashes in a row, then you have to wait", went == 2 and p.dashes < 1.0, "%d of 5" % went)

	game.settings.put("style", 0, false)
	await create_timer(0.8).timeout
	_check("the high camera is one setting away", rig.camera.global_position.y > 8.0 and p.walk_way == Vector3.ZERO)
	game.settings.put("style", 1, false)
	await create_timer(0.2).timeout
	_check("and back", rig.camera.global_position.y < 2.5)


func _test_start_page() -> void:
	game._open_start("Magic Duel", "")
	await create_timer(0.1).timeout
	_check("the first page opens", game.start.visible and game._busy())
	game.me.hand.clear()
	await _keys([[KEY_F, 0.1]])
	_check("no spells behind it", game.me.hand.is_empty())
	await _click_spot(game.start, 5)                 # duels, practice, then the two ways to play
	_check("a click picks how you play", game.settings.pick("style") == 0 and not game.player.first)
	await _click_spot(game.start, 6)
	_check("and changes it back", game.settings.pick("style") == 1 and game.player.first)
	await _click_spot(game.start, 7)
	_check("settings open from here", game.options.visible and not game.start.visible)
	await _keys([[KEY_ESCAPE, 0.1]])
	_check("and Esc comes back", game.start.visible and not game.options.visible)
	await _click_spot(game.start, 0)
	_check("a click starts a duel", game.duel != null and game.duel.level == 0 and not game._busy())


func _click_spot(page: Control, i: int) -> void:
	await process_frame
	await process_frame
	await _press_spot(page._spots[i].rect)


func _test_duel() -> void:
	var sim: SpellSim = game.sim
	var p: Player = game.player
	var from: Vector3 = game.me.pos
	await _keys([[KEY_F, 0.1]])
	await _draw_arrow(Vector2(0, -1))
	await create_timer(0.4).timeout
	_check("the countdown holds you", game.me.hand.is_empty() and game.me.pos.distance_to(from) < 0.05 and game.rival.me.hand.is_empty())
	await _right()
	await create_timer(3.2).timeout
	_check("then it begins", game.duel.fighting())

	await _keys([[KEY_F5, 0.2]])
	_check("your own words stay in the hall", game.me.hand.is_empty() and not game.own.busy() and game.hud._title == "Not in a duel", game.hud._title)
	game.hud._title = ""
	await _keys([[KEY_QUOTELEFT, 0.1]])
	_check("and none are made here", not game.own.making and game.hud._title == "Not in a duel", game.hud._title)
	await _keys([[KEY_F, 0.4], [KEY_V, 0.1]])
	_check("basic words work", game.record.spelled() == "GV" and game.me.hand.size() == 1 and game.me.hand[0].bound(), game.record.spelled())
	game.me.hand.clear()
	await _keys([[KEY_F10, 0.1]])
	_check("and the lab", not game.lab.visible and game.speed == 1.0)

	await _keys_paused(KEY_ESCAPE)
	var was := sim.time()
	var spot: Vector3 = game.rival.me.pos
	await create_timer(0.6, true, false, true).timeout
	_check("a page pauses the duel", game.speed == 0.0 and sim.time() - was < 0.02 and game.rival.me.pos.distance_to(spot) < 0.01, "%.3f s" % (sim.time() - was))
	await _keys_paused(KEY_ESCAPE)
	await create_timer(0.5).timeout
	_check("and closing it goes on", game.speed == 1.0 and sim.time() - was > 0.3)

	await _keys_paused(KEY_TAB)
	await _keys_paused(KEY_F)
	await _keys_paused(KEY_D)
	await _keys_paused(KEY_SPACE)
	await _keys_paused(KEY_TAB)
	await create_timer(0.2).timeout
	_check("keys pressed over an open book do not pile up", not game._busy() and game.me.hand.is_empty() and game.player.dashes == 2.0)

	# It fights
	var said := 0
	var moved := 0.0
	var last: Vector3 = game.rival.me.pos
	var until: float = game.now() + 12.0
	while game.now() < until and game.duel.fighting():
		await process_frame
		moved += last.distance_to(game.rival.me.pos)
		last = game.rival.me.pos
		said = maxi(said, game.rival_view.words.size())
	_check("the other mage walks and casts", moved > 3.0 and said >= 3, "%.0f m, %d words" % [moved, said])
	_check("it is where the rules say", game.rival_view.position.distance_to(game.rival.me.pos) < 0.2)

	# Mana runs thin where you stand
	game.rival.plan = ""
	game.rival._next_word = INF
	game.rival.me.hand.clear()
	sim.world.clear()
	await create_timer(0.3).timeout
	p.place(Vector3(0, 0, 14), 0.0)
	sim.air.settle()
	game.me.body.health = Duel.HEALTH
	var held := 0.0
	for i in 5:
		game.me.hand.clear()
		await _keys([[KEY_F, 0.7]])
		held = game.me.hand[0].mana if game.me.hand.size() == 1 else 0.0
	_check("the air runs thin", held > 0.0 and held < 3.0, "last gather %.2f" % held)

	# Winning and losing
	game.me.hand.clear()
	var hits: float = game.rival.me.body.health
	game.rival.me.body.health = 0.0
	await create_timer(0.3).timeout
	_check("a fallen mage ends the round", game.duel.phase == Duel.Phase.PAUSE and game.duel.wins == ([1, 0] as Array[int]) and hits > 0.0)
	await create_timer(4.0).timeout
	_check("both stand again", game.duel.round_number == 2 and game.rival.me.body.health == Duel.HEALTH and game.rival_view.fallen < 0.1 and game.me.pos.distance_to(Duel.PLACES[0]) < 0.2)
	await create_timer(3.2).timeout
	game.me.body.health = 0.0
	await create_timer(4.2).timeout
	_check("one round each", game.duel.wins == ([1, 1] as Array[int]) and game.duel.round_number == 3)
	await create_timer(3.2).timeout
	game.rival.me.body.health = 0.0
	await create_timer(4.0, true, false, true).timeout
	_check("two rounds win the duel", game.start.visible and game.start.title == "You win", game.start.line)
	await _keys_paused(KEY_TAB)
	_check("the book opens over the last page", game.page.visible and not game.start.visible)
	await _keys_paused(KEY_TAB)
	_check("and behind it is that page again, not a dead hall", game.start.visible and game.start.title == "You win")
	await _keys_paused(KEY_ESCAPE)
	await create_timer(0.3).timeout
	_check("then the practice hall is as it was", game.duel == null and sim.air == null and sim.casters.size() == 1 and sim.targets.size() == game.practice.size() and game.get_node("Dummies").visible and not game.rival_view.visible)
	await _keys([[KEY_F, 0.35], [KEY_D, 0.3], [KEY_S, 0.3], [KEY_A, 0.3]])
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(3.0).timeout
	_check("and spells hit dummies again", game.last_record.hits.size() == 1, game.hud._title)


func _keys_paused(key: Key) -> void:
	_send(key, true)
	_send(key, false)
	for i in 5:
		await process_frame


func _test_trainer() -> void:
	game._open_start("Magic Duel", "")
	await create_timer(0.1).timeout
	await _click_spot(game.start, 4)
	_check("a trainer waits in the practice hall", game.trainer != null and game.rival_view.visible and game.duel == null and game.sim.casters.size() == 2)
	game.player.place(Vector3(0, 0, 11.5), 0.0)
	var raised := false
	var thrown := false
	var health: float = game.me.body.temp
	var until: float = game.now() + 9.0
	while game.now() < until and not raised:
		await process_frame
		for b: SpellBody in game.sim.world:
			thrown = thrown or b.caster == 1
			if b.caster == 1 and b.pos.distance_to(game.me.pos + Vector3(0, 1.2, 0)) < 3.0:
				_send(KEY_S, true)
				_send(KEY_S, false)
				raised = true
				break
	await create_timer(0.06).timeout
	_check("the trainer throws", thrown)
	_check("Shell with empty hands is a shield", raised and game.me.shield != null and game.me.hand.is_empty())
	await create_timer(0.5).timeout
	_check("and it stops the spell", game.me.shield != null and game.me.shield.share() < 0.85 and game.me.body.temp == health and not game.sim.world.any(func(b: SpellBody) -> bool: return b.caster == 1), "%.0f%% left" % (100.0 * game.me.shield.share() if game.me.shield != null else 0.0))
	await _keys([[KEY_S, 0.2], [KEY_V, 0.7]])
	_check("Pull draws it together", game.me.shield != null and game.me.shield.focus == 1)
	await _keys([[KEY_F, 0.1]])
	_check("Gather takes it down", game.me.shield == null and game.me.hand.size() == 1)
	game.me.hand.clear()
	await create_timer(1.5).timeout
	await _test_lost_spells()
	_test_gloves()
	await _test_page_in_duel()
	_check("nobody loses in practice", not game.me.body.beaten() and not game.foe.body.beaten())
	game.start_practice()
	await create_timer(0.3).timeout
	_check("and it can be sent away", game.trainer == null and game.sim.casters.size() == 1 and not game.rival_view.visible)


## A spell that is gone without a shot: what else you have must stay.
func _test_lost_spells() -> void:
	game.trainer._next = INF
	game.foe.hand.clear()
	game.sim.world.clear()
	game.me.body.heal(0.0)
	game.me.heat = 0
	game.record = null
	game.foe.cast_id = game._new_cast()
	for word: Words.Id in [Words.Id.GATHER, Words.Id.KINDLE, Words.Id.CHILL]:
		game.sim.say(word, 1)
		game.foe.heat = 0
		game.foe.chill = 0
	await create_timer(0.1).timeout
	_check("somebody else can put out their own flame", game.record == null and not game.foe.hand.is_empty() and not game.foe.hand[0].lit)
	game.foe.hand.clear()
	await _keys([[KEY_F, 0.5], [KEY_F, 0.5], [KEY_C, 0.4], [KEY_S, 0.3], [KEY_Q, 0.3], [KEY_V, 0.4]])
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_LEFT, false)
	await create_timer(0.9).timeout
	_check("a spirit that hit nobody has a true report", game.hud._title == "Spark spirit" and game.hud._detail == "It stays with you.", "%s: %s" % [game.hud._title, game.hud._detail])
	var spirit := func() -> bool: return game.sim.world.any(func(b: SpellBody) -> bool: return b.lives() and b.bound())
	await _keys([[KEY_F, 0.4]])
	game.me.hand.clear()                              # as if it had leaked away
	await _keys([[KEY_S, 0.1]])
	_check("a shield goes up although the last spell was never shot", game.me.shield != null)
	await create_timer(1.3).timeout
	_check("and it stays up, and so does your spirit", game.me.shield != null and spirit.call())
	await _keys([[KEY_F, 0.5]])
	game.me.hand.clear()
	await create_timer(1.3).timeout
	_check("a spell that leaks away sends off nobody", spirit.call() and game.record.released >= 0.0)
	game.sim.world.clear()
	await _keys([[KEY_F, 0.5], [KEY_F, 0.5], [KEY_F, 0.4]])
	game.me.heat = 1750
	game.sim._hurt(game.me.body, 3.0, game.foe.pos, SpellBody.State.FIRE, game.foe.cast_id)
	await create_timer(0.3).timeout
	_check("a spell that a hit burst is not blamed on your last word", game.hud._title == "Shaken loose" and game.hud._detail.contains("hit"), game.hud._detail)


## Time stands still behind a page. The first moment after it has no length, and
## nobody may be thrown out of the hall by that.
func _test_gloves() -> void:
	for side in 2:
		var hand: Node3D = game.mage.gloves[side]
		_check("hand %d points away from its mage" % side, -hand.basis.z.normalized().z < -0.7, str(hand.basis))
		_check("hand %d is a %s hand" % [side, ["left", "right"][side]], (hand.basis.determinant() > 0.0) == (side == 1))


func _test_page_in_duel() -> void:
	game.start_duel(0, 3)
	await create_timer(0.3).timeout
	var at: Vector3 = game.me.pos
	for i in 3:
		game._open_page(game.options)
		for n in 3:
			await process_frame
		game._close_pages()
		for n in 3:
			await process_frame
	_check("a page in a duel leaves you where you were", game.me.pos.is_finite() and game.me.pos.distance_to(at) < 0.5 and game.player.velocity.is_finite(), str(game.me.pos))
