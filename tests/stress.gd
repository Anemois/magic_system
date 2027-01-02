extends SceneTree
## Somebody who presses everything: the real game, driven by random but valid keys,
## clicks and mouse moves, through duels, practice, the trainer and all pages, much
## faster than real time. After every frame it checks what must always be true.
## Run: godot --headless --fixed-fps 60 -s tests/stress.gd -- 4 5 1
##      (how many games, minutes in each, first seed)

const SPELLS: Array[String] = ["GKSP", "GGKSSP", "GGKJPP", "GGZJPP", "GGGGGGKKJPP", "GGKOP", "GGFOP", "GGZOP", "GGKSJV", "GGZSJVP", "GGFSJVRP", "GGKSJVR",
	"GGZVOX", "GGFRP", "GGKRP", "GGFKP", "GKSXGGKOP", "GGZVOXGGFOP", "GKSVP", "GGFSR", "GGKSGFSP", "GGGKOSJVSP", "S", "SV", "SVV", "GGGGGGGG", "GGKKC", "GKC", "GGZXXP"]
const OTHER: Array[Key] = [KEY_TAB, KEY_ESCAPE, KEY_F10, KEY_QUOTELEFT, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_1, KEY_2, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_ENTER, KEY_MINUS, KEY_EQUAL]
const LONGEST_SILENCE := 14.0               # seconds the opponent may go without a word


class Ears extends Logger:
	var heard := {}
	func _log_error(where: String, file: String, line: int, code: String, why: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		if why.contains("Clipboard"):               # there is none without a screen
			return
		var what := "%s:%d %s %s %s" % [file.get_file(), line, where, code, why]
		heard[what] = heard.get(what, 0) + 1


var ears := Ears.new()
var game: Node3D
var rng := RandomNumberGenerator.new()
var wrong := {}
var games := 2
var minutes := 4.0
var number := 1

var _frame := 0
var _line := ""                             # words still to press
var _next := 0.0
var _left := 0.0                            # seconds until the left button comes up again
var _right := 0.0
var _probe := -1                            # frames since it began to check that you can still act
var _waiting := 0
var _held := 0                               # frames of that in which it could do nothing
var _rival_said := 0.0
var _round := 0
var _mana := 0.0
var _nodes := 0
var _objects := 0
var _over := 0
var _seen := {}                             # what was visited, to know that this tests anything
var _dashes := 0.0


func _init() -> void:
	var a := OS.get_cmdline_user_args()
	games = int(a[0]) if a.size() > 0 else games
	minutes = float(a[1]) if a.size() > 1 else minutes
	number = int(a[2]) if a.size() > 2 else number
	OS.add_logger(ears)


func _start() -> void:
	rng.seed = number
	seed(number * 77)
	root.size = Vector2i(1280, 720)
	game = load("res://game/main.tscn").instantiate()
	game.by_frames = true
	root.add_child(game)
	_frame = 0
	_line = ""
	_probe = -1


func _first_choice() -> void:
	for c in game.start.chose_quit.get_connections():
		game.start.chose_quit.disconnect(c.callable)
	game.settings.put("style", rng.randi() % 2, false)
	match number % 4:
		0: game.start_duel(rng.randi() % 3, number)
		1: game.start_practice(true)
		2: game._open_start("Magic Duel", "")


func _process(_delta: float) -> bool:
	if game == null:
		_start()
		return false
	_frame += 1
	if _frame == 1:
		_first_choice()
	if _frame == 30:
		_nodes = get_node_count()
	if _frame == 60 * 30:                       # everything was made once
		_objects = Performance.get_monitor(Performance.OBJECT_COUNT)
	_play()
	_check()
	if _frame > minutes * 3600:
		return _end_game()
	return false


func _end_game() -> bool:
	game._close_pages()
	game._empty_hall()
	_line = ""
	var now := Performance.get_monitor(Performance.OBJECT_COUNT)
	print("game %d: %s, objects %d then %d, orphans %d" % [number, _seen, _objects, now, Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
	if now > _objects + 800:
		_tell("objects pile up: %d after half a minute, %d at the end" % [_objects, now])
	if Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) > 5:
		_tell("nodes that belong nowhere")
	game.free()
	game = null
	games -= 1
	number += 1
	_seen = {}
	if games > 0:
		return false
	for what: String in ears.heard:
		_tell("ERROR " + what, ears.heard[what])
	for what: String in wrong:
		print("WRONG  %s: %d times, first %s" % [what, wrong[what][0], wrong[what][1]])
	print("FAILED: %d" % wrong.size() if wrong.size() > 0 else "the game works")
	quit(1 if wrong.size() > 0 else 0)
	return true


func _tell(what: String, often := 1) -> void:
	if not wrong.has(what):
		wrong[what] = [0, "in game %d after %.1f s (%s)" % [number, _frame / 60.0, _where()]]
	wrong[what][0] += often


func _where() -> String:
	if game == null:
		return "over"
	var out := "practice" if game.duel == null else "duel %d %s" % [game.duel.level, Duel.Phase.keys()[game.duel.phase]]
	if game.trainer != null:
		out = "trainer"
	for p in ["page", "options", "start"]:
		if game[p].visible:
			out += " " + p
	return out


# --- hands -----------------------------------------------------------------

func _key(key: int) -> void:
	if key < 0:                                 # a side button of the mouse
		_mouse(-key as MouseButton, true)
		_mouse(-key as MouseButton, false)
		return
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = down
		if down and key >= KEY_A and key <= KEY_Z:
			e.unicode = key + 32
		Input.parse_input_event(e)


## On whatever key it is by now: the pages let you move them.
func _say(letter: String) -> void:
	_key(game.book.keys[game.book.words.find(Words.from_letter(letter))])


func _mouse(which: MouseButton, down: bool, at := Vector2.INF) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = which
	e.pressed = down
	e.position = root.get_final_transform() * (at if at != Vector2.INF else game.player.cursor)
	e.global_position = e.position
	Input.parse_input_event(e)


func _move(by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.screen_relative = by
	e.relative = by
	e.position = (root.get_final_transform() * (game.player.cursor + by)).clamp(Vector2(5, 5), Vector2(1275, 715))
	e.global_position = e.position
	Input.parse_input_event(e)


## Mostly looks at the other mage or at a dummy, as people do.
func _look() -> void:
	var at: Vector3 = (game.foe.pos if game.foe != null else game.sim.targets[0].pos) + Vector3(rng.randf_range(-1, 1), rng.randf_range(0, 1.6), 0)
	if game.rig.want_low:
		var to: Vector3 = at - game.rig.camera.global_position
		_move(Vector2(-wrapf(atan2(-to.x, -to.z) - game.rig.yaw, -PI, PI), -(atan2(to.y, Vector2(to.x, to.z).length()) - game.rig.pitch)) / Player.AIM_SPEED)
	elif not game.rig.camera.is_position_behind(at):
		_move(game.rig.camera.unproject_position(at) - game.player.cursor)


func _play() -> void:
	var dt := 1.0 / 60.0
	if _probe >= 0:
		_act()
		return
	if _left > 0.0:
		_left -= dt
		if _left <= 0.0:
			_mouse(MOUSE_BUTTON_LEFT, false)
	if _right > 0.0:
		_right -= dt
		_move(Vector2(rng.randf_range(-30, 30), rng.randf_range(-40, 15)))
		if _right <= 0.0:
			_mouse(MOUSE_BUTTON_RIGHT, false)
	_next -= dt
	if _next > 0.0:
		return
	_next = rng.randf_range(0.08, 0.5)
	if game._busy():
		_turn_pages()
		return
	if _line != "":
		_say(_line[0])
		_line = _line.substr(1)
		if rng.randf() < 0.04:
			_line = ""
		_next = rng.randf_range(0.15, 0.55)
		if _line == "" and rng.randf() < 0.85:
			_look()
			_mouse(MOUSE_BUTTON_LEFT, true)
			_left = rng.randf_range(0.02, 0.6)
			_next = _left + 0.1
		return
	var r := rng.randf()
	if r < 0.45:
		_line = SPELLS[rng.randi() % SPELLS.size()]
	elif r < 0.55:
		for i in rng.randi_range(2, 9):
			_line += "GGKFZCSJXPVOR"[rng.randi() % 13]
	elif r < 0.66:
		_key(game.book.actions.dash)
	elif r < 0.80:
		if game.rig.want_low or rng.randf() < 0.5:
			_mouse(MOUSE_BUTTON_RIGHT, true)
			_right = rng.randf_range(0.05, 0.5)
		else:
			_move(Vector2(rng.randf_range(-500, 500), rng.randf_range(-300, 300)))
	elif r < 0.86:
		_mouse(MOUSE_BUTTON_LEFT, true)
		_left = rng.randf_range(0.02, 1.5)
	elif r < 0.93:
		_look()
	elif r < 0.935 and game.duel != null and game.duel.fighting():
		game.rival.me.body.health = 0.5              # or nobody would ever win against it
	elif r < 0.96:
		_key(OTHER[rng.randi() % OTHER.size()])
	elif r < 0.965:
		if game.duel == null:                        # back to the first page, where all ways begin
			game._open_start("Magic Duel", "")
	elif r < 0.97:
		_mouse(MOUSE_BUTTON_MIDDLE, rng.randf() < 0.5)
	else:
		_probe = 0


func _turn_pages() -> void:
	var page: Control = game.page if game.page.visible else (game.options if game.options.visible else game.start)
	var spots: Array = page.get("_spots") if page.get("_spots") != null else []
	var r := rng.randf()
	if game.duel != null and game.duel.phase != Duel.Phase.OVER and rng.randf() < 0.6:
		_key(KEY_ESCAPE)                            # or no duel would ever be fought to its end
	elif r < 0.5 and not spots.is_empty():
		var at: Vector2 = spots[rng.randi() % (3 if page == game.start and rng.randf() < 0.6 else spots.size())].rect.get_center()
		_mouse(MOUSE_BUTTON_LEFT, true, at)
		_mouse(MOUSE_BUTTON_LEFT, false, at)
	elif r < 0.6:
		var at := Vector2(rng.randf_range(0, game.hud.size.x), rng.randf_range(0, game.hud.size.y))
		_mouse(MOUSE_BUTTON_LEFT, true, at)
		_mouse(MOUSE_BUTTON_LEFT, false, at)
	elif r < 0.75:
		_say(Words.LETTERS[rng.randi() % Words.COUNT])
	elif r < 0.9:
		_key(OTHER[rng.randi() % OTHER.size()])
	else:
		_key(KEY_ESCAPE)


## Now and then it stops, and then it must be able to walk, dash, say something and
## raise a shield.
func _act() -> void:
	if _probe == 0:
		_held = 0
		_line = ""
		for b: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_mouse(b, false)
		_left = 0.0
		_right = 0.0
	if game._busy():                            # out of every page, as a player would
		if _probe > 400:
			_tell("cannot get out of the pages")
			_probe = -1
			return
		if _probe % 20 == 10:
			_key(KEY_ESCAPE)
		_probe += 1
		return
	if game.duel != null and not game.duel.fighting():
		return
	if game.me.pos.y > 0.3 and _probe % 90 == 60:  # carried off by a whirlwind: out of it
		_key(game.book.actions.dash)
	if game.me.stuck() or game.own.busy() or game.own.making:
		_held = _held + 1 if game.own.line.size() == _waiting else 0      # a long word of your own takes its time
		_waiting = game.own.line.size()
		if _probe >= 1000:                          # something hit while it tried: another time
			_probe = -1
		elif _held > 900:
			_tell("stuck: frozen %.1f, high %.1f, says %d, makes %s" % [game.me.body.frozen if game.me.body != null else 0.0, game.me.pos.y, game.own.line.size(), game.own.making])
			_probe = -1
		else:
			_probe += 1
			if game.own.making and _probe % 90 == 30:
				_key(game.book.actions.record)
		return
	_probe = maxi(_probe, 1000) + 1
	match _probe:
		1002:
			game.player.dashes = 2.0
			if game.sim.air != null:
				game.sim.air.settle()
			_mana = _all_mana()
		1180:                                       # three seconds are enough for any hands
			if not game.me.hand.is_empty():
				_mouse(MOUSE_BUTTON_LEFT, true)
				_mouse(MOUSE_BUTTON_LEFT, false)
		1240:
			if game.me.hand.is_empty() and game.me.heat == 0:
				_say("S")
				_seen.probes = _seen.get("probes", 0) + 1
			else:
				_probe = -1
		1246:
			if game.me.shield == null and game.me.body != null and game.me.body.restless > 0.2:
				_tell("cannot raise a shield")
		1270:
			if game.sim.air == null or game.sim.air.offer(game.me.pos, 4.0) > 1.0:
				_say("G")
		1280:
			if game.me.hand.is_empty() and (game.sim.air == null or game.sim.air.offer(game.me.pos, 4.0) > 1.0) and (game.me.body == null or game.me.body.restless > 0.3):
				_tell("cannot gather")
			if not game.rig.want_low:
				_move(Vector2(200, 0))
		1282:
			_dashes = game.player.dashes
			if _dashes >= 1.0:
				_key(game.book.actions.dash)
			else:
				_tell("dashes do not come back")
		1284:                                       # with your back to a wall it takes you nowhere
			if _dashes >= 1.0 and game.player.dashes > _dashes - 0.5:
				_tell("cannot dash")
			_probe = -1


# --- what must be true -----------------------------------------------------

func _all_mana() -> float:
	var sim: SpellSim = game.sim
	if sim.air == null:
		return 0.0
	var sum := sim.air.total()
	for c in sim.casters:
		sum += c.carries()
	for b in sim.world:
		if not b.dead:
			sum += b.total_mana()
		elif not b.is_shell:
			for k in b.kids:
				sum += k.total_mana()
	return sum


func _check() -> void:
	var sim: SpellSim = game.sim
	var here := _where()
	_seen[here.get_slice(" ", 0) if game.duel == null else here.left(6)] = _seen.get(here.get_slice(" ", 0) if game.duel == null else here.left(6), 0) + 1
	var room := sim.bounds.grow(1.0)
	for b in sim.world:
		if not (b.pos.is_finite() and b.vel.is_finite()) or is_nan(b.total_mana()):
			_tell("something is nowhere")
		elif not room.has_point(b.pos):
			_tell("something is outside the hall: " + CastRecord._called(b, 1))
		if b.is_shell and b.kids.is_empty() and not b.opened and not b.dead and b.age > 0.5:
			_tell("an empty shell lives on")
		if b.caster >= sim.casters.size():
			_tell("magic of somebody who is not here")
	if sim.world.size() > SpellSim.MAX_WORLD:
		_tell("too many things")
	# You
	var p: Player = game.player
	if not (p.velocity.is_finite() and game.me.pos.is_finite() and game.rig.camera.global_transform.is_finite()) or not is_finite(game.me.aim.length()) or absf(game.me.aim.length() - 1.0) > 0.01:
		_tell("the player is out of order")
	if absf(game.me.pos.x) > HallPlan.SHELF_FACE + 0.1 or absf(game.me.pos.z) > HallPlan.HALF_LONG + 0.1:
		_tell("the player left the hall")
	if p.dashes < 0.0 or p.dashes > Player.DASHES or game.rival != null and (game.rival._dashes < 0.0 or game.rival._dashes > Player.DASHES):
		_tell("dashes out of order")
	if game.me.heat < 0 or game.me.hand.size() > SpellSim.MAX_HAND:
		_tell("hands out of order")
	# What was said
	var r: CastRecord = game.record
	if r != null and r.released < 0.0 and game.me.hand.is_empty() and sim.time() - r.started - r.words[-1].at > 1.2 and not game._busy():
		_tell("a spell without hands")
	if (r == null or r.released >= 0.0) and not game.me.hand.is_empty() and game.speed > 0.0:
		_tell("hands full, and nothing was said")
	var lost := 0
	for x: CastRecord in game.records.values():
		lost += int(x.released < 0.0 and x != r)
	if lost > 0:
		_tell("casts that will never end")
	if game.records.size() > 120:
		_tell("casts pile up")
	if sim.owners.size() > 1500:
		_tell("owners pile up")
	for list: Array in [game.hud._callouts, game.hud._reactions, game.hud._blows, game.clock._queue]:
		if list.size() > 40:
			_tell("something on the screen piles up")
	if _nodes > 0 and get_node_count() > _nodes + 60:
		_tell("nodes pile up")
	# Modes
	if game.duel == null:
		if game.speed != 1.0 and not (game.lab.visible and game.speed == game.LAB_SPEED):
			_tell("the wrong speed in practice")
		if sim.air != null or game.rival != null or (sim.casters.size() > 1) != (game.trainer != null):
			_tell("something of a duel is left")
		_round = 0
		return
	if (game.speed == 0.0) != game._busy():
		_tell("a page does not stop the clock, or nothing starts it again")
	if game.duel.phase == Duel.Phase.OVER and not game._busy():
		_over += 1
		if _over > 3:
			_tell("left alone in a duel that is over")
	else:
		_over = 0
	if game.speed == 0.0:
		return
	var round_now: int = game.duel.round_number
	if round_now != _round or game.duel.phase == Duel.Phase.COUNT:
		_round = round_now
		_mana = _all_mana()
		_rival_said = sim.time()
		if not sim.world.is_empty() or sim.casters.any(func(c: Caster) -> bool: return not c.hand.is_empty() or c.shield != null or c.heat > 0):
			_tell("something is left from the last round")
		if sim.casters.any(func(c: Caster) -> bool: return c.body.health != Duel.HEALTH or c.body.most_health != Duel.HEALTH or c.body.temp != 0.0 or c.body.water != 0.0):
			_tell("somebody is not healed")
		return
	if game.duel.phase == Duel.Phase.PAUSE and sim.casters.all(func(c: Caster) -> bool: return c.body.beaten()) and game.duel.last_winner >= 0:
		_tell("the winner fell after the round")
	if absf(_all_mana() - _mana) > 0.5 and game.duel.fighting():
		_tell("mana was made or lost")
		_mana = _all_mana()
	if game.rival_view.word_age < 0.1 or game.rival.me.stuck() or not game.duel.fighting():
		_rival_said = sim.time()
	elif sim.time() - _rival_said > LONGEST_SILENCE:
		_tell("the opponent says nothing, its plan is %s" % game.rival.plan)
		_rival_said = sim.time()
