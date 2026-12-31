extends Node3D
## Connects the parts: keys go into the rules, and what the rules report is
## passed on to the mage, lights, effects, sounds and screen.

const RECOVERY := 0.45                      # seconds without casting after a spell bursts in hand
const LAB_SPEED := 0.25
const WORTH_LEARNING := 4.0                 # harm by one of your spells that makes a Master take notes
const RESULT_WAIT := 9.0                    # traps and companions may last for ages, so report by then

## More casts to watch with --play=name,name. They show the timing lessons.
const LESSONS := {
	"beginner": ["GGGKSSSP", [0.5, 0.5, 0.5, 0.15, 0.3, 0.3, 0.3, 0.2]],
	"expert": ["GCGCGCKSSSP", [0.08, 0.22, 0.08, 0.22, 0.08, 0.22, 0.15, 0.3, 0.3, 0.3, 0.2]],
	"masher": ["GGGKSSSP", [0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12]],
}

var sim := SpellSim.new()
var clock := SpellClock.new(sim)
var own := WordPlayer.new()                  # says the words you made
var book := Spellbook.new()
var settings := Settings.new()
var record: CastRecord
var last_record: CastRecord
var records := {}
var quality := 1
var me: Caster
var duel: Duel                              # null in the practice hall
var rival: Rival
var trainer: Trainer                        # throws spells at you in the practice hall, if you want
var foe: Caster                             # whichever of them is there
var practice: Array[Target] = []            # the dummies

var speed := 1.0                            # below 1 in the slow lab
var _clock_from := 0.0                      # game time at the last change of speed
var _ticks_from := 0
var _movie_time := 0.0
var _next_cast := 1
var _last_shown := 0                       # the newest cast that was reported
var _blocked_until := 0.0
var _chill_ends := -1.0
var _wind := Vector4.ZERO
var _back_to_start := false                 # the settings were opened from there
var _fallen := 0.0
var _warm := 0
var _hurt := 0.0                            # how red the edges of the screen are
var _impact_left := 0
var _ring := 1.0                             # the shockwave on the screen: 1 when it is gone
var _ring_at := Vector3.ZERO
var _ring_hard := 0.0
var _last_flash := -10.0
var _named := {}                            # when each change was last named on screen
var _worst := 0.0
var _worst_shown := 0.0
var _stats_timer := 0.0
var _real_mouse := false                    # false in tests and recordings
var _captured_at := 0                       # frame, to skip the jump when the mouse is caught
var _walk_mark := 0.0
var _glow := OmniLight3D.new()              # keeps the mage easy to find from up high
var _walk_spot := Vector3.ZERO

@onready var hall: Node3D = $Hall
@onready var player: Player = $Player
@onready var mage: Mage = $Mage
@onready var lights: LightDirector = $Lights
@onready var fx: Fx = $Fx
@onready var painter: SpellPainter = $Spells
@onready var sounds: Sounds = $Sounds
@onready var rig: CameraRig = $CameraRig
@onready var hud: Hud = $Screen/Hud
@onready var page: BookPage = $Screen/Page
@onready var options: SettingsPage = $Screen/Options
@onready var lab: LabPanel = $Screen/Lab
@onready var start: StartPage = $Screen/Start
@onready var impact: ColorRect = $Screen/Impact
@onready var ripple: ColorRect = $Screen/Ripple
@onready var edges: ColorRect = $Screen/Hurt
@onready var rival_view: RivalView = $Rival
@onready var motes: AirMotes = $AirMotes
var dummies: Array[Dummy] = []


func _ready() -> void:
	me = sim.casters[0]
	sim.bounds = HallPlan.bounds()
	sim.pillars = HallPlan.pillars()
	_place_targets()
	painter.fx = fx
	painter.lights = lights
	fx.lights = lights
	fx.storm.setup(hall)
	fx.storm.sounds = sounds
	if DisplayServer.get_name() != "headless" and not OS.has_feature("movie"):
		_real_mouse = true
		book.load_saved()
		settings.load_saved()
		Input.set_custom_mouse_cursor(load("res://ui/cursor.png"), Input.CURSOR_ARROW, Vector2(24, 24))
		Input.mouse_mode = Input.MOUSE_MODE_CONFINED
	else:                                        # tests and recordings never touch your own files
		Spellbook.file = "user://test_spellbook.json"
		Settings.file = "user://test_settings.json"
	_glow.position = Vector3(0, 3.0, 0.5)
	_glow.light_color = Color(0.78, 0.74, 1.0)
	_glow.omni_range = 5.0
	mage.add_child(_glow)
	hud.sim = sim
	hud.own = own
	lab.sim = sim
	own.sim = sim
	own.book = book
	own.say = func(word: int) -> void:
		hud.pressed(word)
		_say(word)
	own.let_go = _release
	hud.camera = rig.camera
	hud.book = book
	page.book = book
	page.say_it.connect(_say_own)
	options.book = book
	options.settings = settings
	options.resumed.connect(_close_pages)
	options.leave.connect(func() -> void: _open_start("Magic Duel", "" if duel == null else "Your duel is waiting. Esc goes back to it."))
	start.settings = settings
	start.chose_duel.connect(start_duel)
	start.chose_practice.connect(start_practice)
	start.chose_trainer.connect(start_practice.bind(true))
	start.chose_settings.connect(func() -> void:
		_open_page(options)
		_back_to_start = true)
	start.chose_quit.connect(func() -> void: get_tree().quit())
	rival_view.fx = fx
	player.sim = sim
	player.caster = me
	player.targets = sim.targets
	player.rig = rig
	player.mage = mage
	player.dashed.connect(_on_dash)
	player.fired.connect(_on_fired)
	player.went_down.connect(_on_went_down)
	player.went_up.connect(_on_went_up)
	player.setup(HallPlan.START)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	settings.changed.connect(_use_setting)
	settings.changed.connect(func(_key: String) -> void: options.queue_redraw())
	for o in Settings.LIST:
		_use_setting(o.key)
	fx.warm_up(Vector3(0, 0.6, -HallPlan.HALF_LONG + 1.5))
	_ticks_from = Time.get_ticks_usec()
	motes.fill(null)
	_read_arguments()
	if _real_mouse and OS.get_cmdline_user_args().is_empty():
		_open_start("Magic Duel", "")


func _place_targets() -> void:
	var scene: PackedScene = load("res://game/dummy.tscn")
	for spot in HallPlan.TARGETS:
		var t := Target.new()
		t.index = sim.targets.size()
		t.home = Vector3(spot.x, 0.0, spot.y)
		t.pos = t.home
		t.path = Vector3(spot.z, 0.0, spot.w)
		sim.targets.append(t)
		var d: Dummy = scene.instantiate()
		d.target = t
		d.fx = fx
		$Dummies.add_child(d)
		dummies.append(d)
	practice = sim.targets


func _read_arguments() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play="):                # names of your words, or written spells such as GKSP
			hud.hide_hint()
			var at := 0.8
			for n in arg.trim_prefix("--play=").split(","):
				at = _play_named(n, at) + 2.6
		elif arg.begins_with("--quality="):
			settings.put("quality", int(arg.trim_prefix("--quality=")), false)
		elif arg == "--stats":
			settings.put("stats", 1, false)
		elif arg.begins_with("--set="):                # --set=aim_view:1,volume:0.2
			for pair in arg.trim_prefix("--set=").split(","):
				settings.put(pair.get_slice(":", 0), float(pair.get_slice(":", 1)), false)
		elif arg.begins_with("--duel="):               # 0 to 2
			start_duel(int(arg.trim_prefix("--duel=")))
		elif arg == "--start":
			_open_start("Magic Duel", "")
		elif arg == "--book":
			page.toggle()
			_set_mouse()


func now() -> float:
	return _movie_time if OS.has_feature("movie") else _clock_from + (Time.get_ticks_usec() - _ticks_from) / 1e6 * speed


## Slows down everything, with the clock that times your words.
func set_speed(to: float) -> void:
	_clock_from = now()
	_ticks_from = Time.get_ticks_usec()
	speed = to
	Engine.time_scale = to


# --- where you are ---------------------------------------------------------

func _new_cast() -> int:
	_next_cast += 1
	return _next_cast - 1


## Clears the hall of whatever was going on.
func _empty_hall() -> void:
	set_speed(1.0)
	lab.visible = false
	lab.slow = false
	lab.target = null
	lab.record = null
	_forget_casts()
	sim.world.clear()
	sim.events.clear()
	sim.owners.clear()
	me.hand.clear()
	me.shield = null
	own.stop()
	own.making = false
	me.heat = 0
	me.drop = false
	hud.clear()
	fx.storm.clear()
	fx.scars.wipe()


func _forget_casts() -> void:
	records.clear()
	record = null
	hud.record = null
	_last_shown = 0


func start_practice(with_trainer := false) -> void:
	_close_pages()
	if duel == null and (trainer != null) == with_trainer:
		return
	_empty_hall()
	duel = null
	rival = null
	trainer = null
	foe = null
	hud.duel = null
	me.body = null
	sim.air = null
	sim.casters.resize(1)
	sim.targets = practice.duplicate()
	if with_trainer:
		_add_foe()
		trainer = Trainer.new(sim, foe, me, _new_cast)
		foe.body.pos = foe.pos
		rival_view.stand_up()
		hud.show_note("Raise a shield", "Empty hands, look at the spell, and say Shell as it comes. Pull makes it smaller and stronger.")
	player.targets = sim.targets.filter(func(t: Target) -> bool: return t.owner != 0)
	player.held = false
	player.place(HallPlan.START, 0.0)
	motes.fill(null)
	rival_view.visible = with_trainer
	$Dummies.visible = true
	_set_mouse()


## A second mage, and bodies for both that can be hit.
func _add_foe() -> void:
	foe = Caster.new()
	foe.index = 1
	sim.casters.append(foe)
	for c in sim.casters:
		c.body = Target.new()
		c.body.index = sim.targets.size()
		c.body.owner = c.index
		c.body.pos = c.pos
		sim.targets.append(c.body)
	rival_view.caster = foe
	hud.rival_view = rival_view


func start_duel(level: int, luck := randi()) -> void:
	var notes: Array[String] = rival.learned if rival != null else ([] as Array[String])
	_close_pages()
	_empty_hall()
	duel = Duel.new(level)
	trainer = null
	sim.casters.resize(1)
	sim.targets = []
	_add_foe()
	sim.air = Air.new(sim.bounds)
	motes.fill(sim.air)
	rival = Rival.new(sim, foe, me, level, luck, _new_cast)
	rival.learned = notes                      # it keeps its notes from duel to duel
	rival_view.visible = true
	$Dummies.visible = false
	player.targets = [foe.body]
	hud.duel = duel
	_next_round()


func _next_round() -> void:
	duel.start_round(sim)
	_forget_casts()
	player.place(Duel.PLACES[0], 0.0)
	rival.ready_for_round()
	rival_view.stand_up()
	_hurt = 0.0
	_set_mouse()


func _run_duel(delta: float) -> void:
	rival.awake = duel.fighting()
	rival.update(delta)
	player.held = not duel.fighting()
	match duel.update(sim):
		"":
			pass
		"fight":
			hud.show_banner("Duel!", "", 0.9)
			sounds.play("brace", 0.7, 0.0)
		"round":
			me.hand.clear()
			var line := "%d to %d" % [duel.wins[0], duel.wins[1]]
			hud.show_banner(["You win the round", "%s wins the round" % rival.level.name, "Both of you fall"][duel.last_winner], line, Duel.PAUSE)
			sounds.play("boom_big", 0.6, -3.0)
		"next":
			_next_round()
		"over":
			_end_duel()
		var number:
			hud.show_banner(number, "Round %d" % duel.round_number, 0.95)
			sounds.play("rune", 0.75, -4.0)
	if rival.dashed:
		rival.dashed = false
		fx.dash(rival.me.pos, rival.velocity)
		sounds.play_at("dash", rival.me.pos, randf_range(0.85, 0.95), -4.0)


func _end_duel() -> void:
	var won := duel.last_winner == 0
	var name: String = rival.level.name
	start.last_level = mini(duel.level + 1, Rival.LEVELS.size() - 1) if won else duel.level
	_open_start("You win" if won else "You lose", "%d to %d against the %s.%s" % [duel.wins[0], duel.wins[1], name,
		"" if rival.learned.is_empty() else " It has learned %d of your spells." % rival.learned.size()])


func _open_start(title: String, line: String) -> void:
	_close_pages()
	start.title = title
	start.line = line
	_open_page(start)


## Off, then the lab, then the lab in slow motion.
func _next_lab() -> void:
	if duel != null:
		hud.show_note("Not in a duel", "The lab is in the practice hall")
		return
	if not lab.visible:
		lab.visible = true
		hud.show_note("Lab", "See what happens inside a spell. %s again for slow motion" % Spellbook.key_label(book.actions.lab))
	elif speed == 1.0:
		set_speed(LAB_SPEED)
		hud.show_note("Slow motion", "Everything runs at a quarter of its speed, your hands too")
	else:
		set_speed(1.0)
		lab.visible = false
	lab.slow = speed < 1.0


func _exit_tree() -> void:
	Engine.time_scale = 1.0


# --- mouse and keys --------------------------------------------------------

func _busy() -> bool:
	return page.visible or options.visible or start.visible


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not _busy():
		if Engine.get_process_frames() - _captured_at > 1:
			player.move_mouse(event.position, event.screen_relative)
	elif event is InputEventMouseButton:
		if event.button_index >= MOUSE_BUTTON_XBUTTON1:      # extra buttons work like keys
			if event.pressed:
				_key(-event.button_index, event.ctrl_pressed)
		elif not _busy():
			_click(event)
	elif event is InputEventKey and event.pressed and page.visible and page.writing():
		page.type(event)
	elif event is InputEventKey and event.pressed and (not event.echo or options.visible):
		_key(event.physical_keycode, event.ctrl_pressed)


func _click(event: InputEventMouseButton) -> void:
	if not player.rig.want_low:
		player.cursor = event.position
	var button := event.button_index
	if settings.on("swap") and button <= MOUSE_BUTTON_RIGHT:
		button = MOUSE_BUTTON_RIGHT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_LEFT
	match button:
		MOUSE_BUTTON_LEFT:
			if not event.pressed:
				player.let_go()
			elif _anything_to_shoot():
				player.press_aim()
		MOUSE_BUTTON_RIGHT:
			player.press_walk(event.pressed)
			if event.pressed and player.first:
				hud.hide_hint()
			if event.pressed and player.walk_held:
				hud.hide_hint()
				_walk_mark = 1.0
		MOUSE_BUTTON_MIDDLE:
			player.turning = event.pressed
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				settings.put("height", settings.num("height") + (-0.05 if button == MOUSE_BUTTON_WHEEL_UP else 0.05))


func _anything_to_shoot() -> bool:
	return not me.hand.is_empty() or own.busy() or sim.world.any(func(b: SpellBody) -> bool: return b.bound() and b.holder == null and b.caster == me.index)


func _on_went_down() -> void:
	_set_mouse()
	sounds.play("dash", 1.5, -14.0)


## The pointer comes back on top of whatever you were aiming at.
func _on_went_up(at: Vector2) -> void:
	_set_mouse()
	if _real_mouse:
		get_viewport().warp_mouse(at)


func _set_mouse() -> void:
	_captured_at = Engine.get_process_frames()
	if not _real_mouse:
		return
	if _busy():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if rig.want_low else Input.MOUSE_MODE_CONFINED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_drop_mouse()                            # let go of everything when you switch windows


func _drop_mouse() -> void:
	player.cancel()
	player.walk_held = false
	player.turning = false
	player.stand()


func _open_page(which: Control) -> void:
	var was: bool = which.visible
	_close_pages()
	if not was:
		_drop_mouse()
		which.toggle()
		_set_mouse()
	if duel != null:                             # a duel waits for you
		set_speed(0.0 if _busy() else 1.0)


func _close_pages() -> void:
	_back_to_start = false
	for p: Control in [page, options, start]:
		if p.visible:
			p.toggle()
	if duel != null:
		set_speed(1.0)
	if rig.want_low and not player.aiming:
		rig.show_low(false)                      # the settings page was showing the aiming view
	_set_mouse()


func _key(key: int, ctrl: bool) -> void:
	if (page.visible and page.take_key(key, ctrl)) or (options.visible and options.take_key(key)):
		return
	var word := book.word_for(key)
	var action := book.action_for(key)
	if key == KEY_ESCAPE:
		if start.visible and (duel == null or duel.phase == Duel.Phase.OVER):
			start_practice()
		elif options.visible and _back_to_start:
			_open_page(start)
		elif _busy():
			_close_pages()
		else:
			_open_page(options)
	elif action == "book":
		_open_page(page)
	elif options.visible or start.visible:
		return
	elif word >= 0:
		hud.pressed(word)
		_press_word(word)
	elif action == "dash":
		player.dash()
	elif action == "lab":
		_next_lab()
	elif action == "record":
		_make_word()
	elif not book.own_on(key).is_empty():
		var w := book.own_on(key)
		if duel == null:
			own.note("#%d" % w.id)
		_say_own(w)
	elif key == KEY_MINUS or key == KEY_EQUAL:
		settings.put("aim_speed", settings.num("aim_speed") * (1.1 if key == KEY_EQUAL else 1.0 / 1.1) + (0.02 if key == KEY_EQUAL else -0.02))
		hud.show_note("Aiming speed " + settings.shown(Settings.option("aim_speed")), "How fast the mouse turns you while you aim")
	elif key == KEY_F1:
		settings.put("quality", quality + 1)
		hud.show_note("Quality: " + Quality.NAMES[quality], "F3 shows how fast it runs")
	elif key == KEY_F2:
		settings.put("flashes", settings.num("flashes") + 1)
		hud.show_note("Impact flashes " + settings.shown(Settings.option("flashes")).to_lower(), "")
	elif key == KEY_F3:
		settings.put("stats", settings.num("stats") + 1)
	elif key == KEY_F4:
		settings.put("guides", settings.num("guides") + 1)
		hud.show_note("Heat guide " + settings.shown(Settings.option("guides")).to_lower(), "")
	elif key == KEY_F11:
		settings.put("fullscreen", settings.num("fullscreen") + 1)


## Puts one option to work. Called for each at the start and whenever one changes.
func _use_setting(key: String) -> void:
	match key:
		"aim_speed": player.aim_scale = settings.num(key)
		"turn_speed": player.turn_scale = settings.num(key)
		"invert": player.upside_down = settings.on(key)
		"swap":
			hud.walk_key = "Left" if settings.on(key) else "Right"
			hud.shoot_key = "right" if settings.on(key) else "left"
		"style", "aim_view":
			var first := settings.pick("style") == 1
			rig.first_person = first or settings.pick("aim_view") == 1
			player.stay_high = settings.pick("aim_view") == 2 and not first
			hud.first = first
			if first != player.first:
				player.use_first_person(first)
				_set_mouse()
		"flashes":
			fx.storm.flashes = settings.on(key)
			lights.gentle = not settings.on(key)
		"arrow": player.arrow_long = settings.num(key)
		"quick": player.quick_shots = settings.on(key)
		"hold_time": player.hold_time = settings.num(key)
		"drop_time": rig.drop_time = settings.num(key)
		"rise_time": rig.rise_time = settings.num(key)
		"after_shot": rig.turn_back = settings.on(key)
		"high_fov": rig.high_fov = settings.num(key)
		"height": rig.height = settings.num(key)
		"shoulder_fov": rig.shoulder_fov = settings.num(key)
		"shoulder": rig.left_shoulder = settings.on(key)
		"first_fov": rig.first_fov = settings.num(key)
		"shake": rig.shake_amount = settings.num(key)
		"volume": sounds.set_volume("Master", settings.num(key))
		"effects": sounds.set_volume("Effects", settings.num(key))
		"ambience": sounds.set_volume("Ambience", settings.num(key))
		"quality":
			quality = settings.pick(key)
			Quality.apply(quality, get_viewport(), lights)
		"fullscreen":
			if _real_mouse:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if settings.on(key) else DisplayServer.WINDOW_MODE_WINDOWED)
		"vsync":
			if _real_mouse:
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.on(key) else DisplayServer.VSYNC_DISABLED)
		"fps":
			if _real_mouse:
				Engine.max_fps = [0, 60, 120, 144, 240][settings.pick(key)]
		"guides": hud.guides = settings.on(key)


func _press_word(word: int) -> void:
	if duel == null:
		own.note(Words.LETTERS[word])
	if own.busy():                               # after what is still being said
		own.put(Words.LETTERS[word])
	else:
		clock.press(now(), _say.bind(word))


## One of your own words, or a recipe from the book: {steps, gaps}
func _say_own(w: Dictionary) -> void:
	_close_pages()
	if duel != null:
		hud.show_note("Not in a duel", "Here you say every word yourself")
		return
	hud.hide_hint()
	hud.pressed_own(w.get("id", 0))
	own.put_all(book.unfold(w))


## Starts listening, or makes a word of what was said since.
func _make_word() -> void:
	if duel != null:
		hud.show_note("Not in a duel", "You can make words in the practice hall")
	elif not own.making:
		own.start_making()
		sounds.play("rune", 1.2, -4.0)
	else:
		own.making = false
		if own.steps.is_empty():
			hud.show_note("Nothing to keep", "Say some words before you press it again")
			return
		var w := book.make("", own.steps, own.gaps)
		if w.is_empty():
			hud.show_note("Too deep or too many", "It could not be made into a word")
			return
		sounds.play("chill_done", 1.0, -4.0)
		me.hand.clear()                          # it is written down now, so your hands are free
		me.heat = 0
		record = null
		hud.record = null
		lab.record = null
		if not page.visible:
			_open_page(page)
		page.show_own(w.id, true)


## Presses the keys of a written spell at the right moments.
func say_all(spell: String, gaps: Array, from: float) -> float:
	for i in spell.length():
		var word := Words.from_letter(spell[i])
		clock.press(from, func() -> void:
			hud.pressed(word)
			_say(word))
		from += gaps[i]
	return from


## The same, and lets it go at the cursor without coming down to aim.
func play(spell: String, gaps: Array, from: float) -> float:
	from = say_all(spell, gaps, from)
	clock.press(from, _release)
	return from


func _play_named(name: String, at: float) -> float:
	if LESSONS.has(name):
		return play(LESSONS[name][0], LESSONS[name][1], at)
	if not book.own_called(name).is_empty():
		var words := book.unfold(book.own_called(name))
		return play("".join(words.map(func(x: Array) -> String: return x[0])), words.map(func(x: Array) -> float: return maxf(x[1], 0.4)), at)
	var gaps: Array[float] = []
	gaps.resize(name.length())
	gaps.fill(0.42)
	return play(name, gaps, at)


# --- into the rules --------------------------------------------------------

func _say(word: Words.Id) -> void:
	if sim.time() < _blocked_until or duel != null and not duel.fighting():
		return
	hud.hide_hint()
	if record == null or record.released >= 0.0:
		if word != Words.Id.GATHER:              # nothing in your hands: only a shield listens
			_say_to_shield(word)
			return
		record = CastRecord.new()
		record.id = _new_cast()
		lab.record = record
		record.started = sim.time()
		records[record.id] = record
		hud.record = record
		me.cast_id = record.id
	record.words.append({word = word, at = sim.time() - record.started})
	record.heat_line.append(Vector2(sim.time() - record.started, me.heat_ratio()))
	sim.say(word)
	record.heat_line.append(Vector2(sim.time() - record.started, me.heat_ratio()))
	if word == Words.Id.GATHER and me.hand.is_empty() and not me.drop:      # there was nothing to gather
		records.erase(record.id)
		record = null
		hud.record = null
		return
	if word == Words.Id.CHILL:
		_chill_ends = sim.time() + 0.17
	if me.drop:
		_release()
		_blocked_until = sim.time() + RECOVERY


## Said with empty hands. It costs heat even when there is nothing it can do.
func _say_to_shield(word: Words.Id) -> void:
	me.cast_id = _new_cast()
	sim.say(word)
	if me.drop:                                  # too many, too fast
		sim.release()
		_blocked_until = sim.time() + RECOVERY


func _release() -> void:
	if record == null or record.released >= 0.0:
		sim.release()                            # with empty hands this sends off what circles you
		return
	record.released = sim.time()
	record.title = book.own_name(record.spelled())
	if record.title == "":
		record.title = CastRecord.name_of(me.hand)
	last_record = record
	sim.release()


func _on_fired() -> void:
	hud.let_go()
	if own.busy():
		own.put("")
	else:
		clock.press(now(), _release)


func _on_dash(way: Vector3) -> void:
	clock.press(now(), sim.dash)
	fx.dash(me.pos, way)
	sounds.play("dash", randf_range(0.95, 1.08), -4.0)
	rig.punch_zoom(6.0)


# --- out of the rules ------------------------------------------------------

func _process(delta: float) -> void:
	_movie_time += delta
	if speed == 0.0:                             # a page is open in the middle of a duel
		rig.update(0.0001)
		return
	player.update(delta)
	if duel != null:
		_run_duel(delta)
	elif trainer != null:
		trainer.update()
	clock.advance(now())
	own.update()
	if foe != null:
		rival_view.update(delta)
	if me.drop:
		_release()
		me.drop = false
	if player.aiming and not _anything_to_shoot():
		player.cancel()                          # it cracked or leaked away while you aimed
	for e in sim.events:
		_show(e)
	sim.events.clear()

	if record != null and record.released < 0.0:
		record.heat_line.append(Vector2(sim.time() - record.started, me.heat_ratio()))
		if me.hand.is_empty() and sim.time() - record.started - record.words[-1].at > 1.0:
			_release()                           # everything leaked away

	_paint(delta)
	_finish_casts()
	_update_hold(delta)
	_update_screen(delta)


func _show(e: Dictionary) -> void:
	if e.get("caster", 0) == 1 and foe != null and e.type in ["word", "release", "overheat"]:
		_show_rival(e)
		return
	match e.type:
		"word":
			_show_word(e.word, e.share)
		"release":
			_show_release(me, _hands_in_view())
			mage.throw()
			sounds.play("throw", randf_range(0.95, 1.05), -5.0)
			rig.punch_zoom(3.5)
			rig.kick(Vector3(0, 0.05, -1.3))
		"overheat":
			own.stop()
			if own.making:
				own.making = false
				hud.show_note("It burst", "Nothing was kept. Try again, a little slower")
			if record != null and record.id == me.cast_id:
				record.overheated = true
				record.shocked = e.shocked
			else:
				hud.show_note("Too hot", "Your shield burst in your hands. Wait longer between words")
			mage.recoil()
			sounds.play("crack", 0.8, 0.0)
		"snuffed":
			record.notes["snuffed"] = true
			fx.fizzle(me.hand_pos())
			sounds.play("fizzle")
		"faded":
			_note(e.cast_id, "fire_faded" if e.state == SpellBody.State.FIRE else "mana_faded")
			fx.fizzle(e.pos, 0.8)
			sounds.play_at("fizzle", e.pos, 1.0, -6.0)
		"starved":
			_note(e.cast_id, "starved")
		"crack", "impact":
			if e.type == "crack" and e.in_hand:
				_note(e.cast_id, "held_too_long")
			elif e.type == "crack":
				_note(e.cast_id, "crack")
				_tell("Bursts", e.cast_id)
			fx.shards(e.pos)
			sounds.play_at("crack", e.pos, randf_range(0.9, 1.15), -4.0)
		"inner_crack":
			sounds.play("crack", 1.5, -14.0)
		"change":
			_tell(e.name, e.cast_id)
			_show_change(e.name, e.pos)
		"planted":
			sounds.play_at("brace", e.pos, 1.3, -6.0)
			fx.snap(e.pos, Color(0.9, 0.75, 0.5), 0.8)
		"steam":
			fx.blast(e.pos, 0.6, 0.4, SpellBody.State.STEAM)
			sounds.play_at("burst_steam", e.pos, 1.6, -12.0)
		"swallowed":
			fx.snap(e.pos, Words.COLORS[Words.Id.PULL], 0.6)
			sounds.play_at("rune", e.pos, 0.6, -10.0)
		"arc":
			_show_arc(e)
		"spark":
			fx.thunder(e.pos, e.power * 0.7)
			sounds.play_at("zap", e.pos, 1.5, -10.0)
		"blast":
			_show_blast(e)
		"hurt":
			_show_hurt(e)
		"shaken":
			fx.snap(e.pos, Words.COLORS[Words.Id.PULL], 1.0)
			_say_at("Shaken off", e.pos)
		"shield":
			_show_shield(e)
		"warded":
			painter.strike(e.caster, e.power)
			if e.power > 0.15:
				var hue: Color = Fx.GLOW[e.state]
				fx.snap(e.pos, hue.lerp(Color(0.6, 0.85, 1.0), 0.5), 0.8 + 0.12 * minf(e.power, 8.0))
				for i in fx._n(clampi(roundi(e.power * 3.0), 3, 22)):       # what is left of it slides off
					var way := fx.any_way()
					fx.streak(e.pos + way * 0.2, way * randf_range(2.0, 6.0), 0.6, 0.32, Fx.SPARK[e.state], -5.0, 0.7)
				sounds.play_at("shell", e.pos, 0.6 + 0.12 * minf(e.power, 5.0) * randf_range(0.95, 1.05), 0.0)
				sounds.play_at("clank", e.pos, 1.5, -7.0)
				if e.caster == 0:
					rig.shake(minf(0.1 + e.power * 0.05, 0.6))
		"broken":
			fx.shards(e.pos)
			sounds.play_at("crack" if e.what == "shield" else "burst_ice", e.pos, 0.8, 0.0)
			if e.what == "shield":
				painter.forget_shield(e.caster)
				fx.shards(e.pos + Vector3(0, 0.2, 0))
				_say_at("Broken", e.pos)
		"risen":
			_show_risen(e)
		"acts":
			fx.change(e.from, e.state)
			if e.state != SpellBody.State.BOLT:
				sounds.play_at("throw", e.from, 1.5, -9.0)


func _show_shield(e: Dictionary) -> void:
	var c := sim.casters[e.caster]
	var at := Shield.middle(c)
	match e.what:
		"raised", "mended":
			painter.forget_shield(e.caster)
			sounds.play_at("brace", at, 1.25, -4.0)
		"drawn":
			sounds.play_at("brace", at, 1.25 + 0.28 * e.focus, -3.0)
		"lowered":
			painter.forget_shield(e.caster)


func _say_at(text: String, at: Vector3) -> void:
	var middle := get_viewport().get_visible_rect().size * Vector2(0.5, 0.42)
	hud.react(text, middle if rig.camera.is_position_behind(at) else rig.camera.unproject_position(at))


## A pillar or a wall breaks through the floor.
func _show_risen(e: Dictionary) -> void:
	var high: float = e.tall
	for i in fx._n(26):
		var out := fx.any_way()
		out.y = absf(out.y) + 0.6
		fx.puff(e.pos + out * Vector3(0.7, 0.1, 0.7), out * Vector3(2.0, 3.2 * high * 0.5, 2.0), randf_range(0.6, 1.2), 0.7, Fx.LOOK_OF[e.state], 0.5, 1.5, Vector2(0.7, 1.0))
		fx.streak(e.pos + out * 0.4, out * Vector3(3.0, 6.0, 3.0), 0.8, 0.5, Fx.SPARK[e.state], -9.0, 0.3)
	for i in fx._n(8):
		fx.chunk(e.pos + fx.any_way() * 0.4, Vector3(randf_range(-2.5, 2.5), randf_range(3.0, 6.0), randf_range(-2.5, 2.5)), randf_range(0.10, 0.2), 0.9, Color(0.35, 0.33, 0.42))
	lights.burst(e.pos + Vector3(0, 1, 0), Fx.GLOW[e.state], 7.0, 8.0, 0.35)
	sounds.play_at("boom_small", e.pos, 0.65, -2.0)
	sounds.play_at("burst_ice" if e.state == SpellBody.State.ICE else "whoosh", e.pos, 0.8, -4.0)
	rig.shake(0.2)


## The other mage's words and hands.
func _show_rival(e: Dictionary) -> void:
	var at := foe.hand_pos()
	match e.type:
		"word":
			rival_view.say(e.word)
			if e.word == Words.Id.GATHER:
				fx.gather(at)
				sounds.play_at("gather", at, 0.82, -5.0)
			elif e.word in [Words.Id.KINDLE, Words.Id.FREEZE, Words.Id.CHARGE]:
				var state: SpellBody.State = {Words.Id.KINDLE: SpellBody.State.FIRE, Words.Id.FREEZE: SpellBody.State.ICE, Words.Id.CHARGE: SpellBody.State.BOLT}[e.word]
				fx.change(at, state)
				sounds.play_at({Words.Id.KINDLE: "kindle", Words.Id.FREEZE: "freeze", Words.Id.CHARGE: "charge"}[e.word], at, 0.85, -3.0)
				lights.burst(at, Fx.GLOW[state], 3.5, 8.0, 0.3)
			else:
				fx.snap(at, Words.COLORS[e.word])
				sounds.play_at("shell" if e.word == Words.Id.SHELL else "rune", at, 0.8, -8.0)
		"release":
			_show_release(foe, Vector3.ZERO)
			rival_view.let_go()
			sounds.play_at("throw", at, randf_range(0.8, 0.9), -1.0)
		"overheat":
			rival_view.words.clear()
			rival_view.mage.recoil()
			sounds.play_at("crack", at, 0.8, 0.0)


func _tell(name: String, cast: int) -> void:
	if records.has(cast):
		var r: CastRecord = records[cast]
		r.tell(name, sim.time() - r.released if r.released >= 0.0 else r.words[-1].at - (sim.time() - r.started))


## What the laws did: one word where it happened, a sound and a little light.
func _show_change(name: String, at: Vector3) -> void:
	var again: bool = sim.time() - _named.get(name, -10.0) < 0.25      # a swarm says it once
	if again:
		return
	_named[name] = sim.time()
	if (settings.on("names") or lab.visible) and not rig.camera.is_position_behind(at):
		var spot := rig.camera.unproject_position(at + Vector3(0, 0.5, 0))
		if at.distance_to(me.hand_pos()) < 0.6:     # beside the mage, clear of the words
			spot = rig.camera.unproject_position(me.pos + Vector3(0, 1.1, 0)) + Vector2(-190.0 - 90.0 * rig.low, 10.0)
		hud.react(name, spot)
	var in_hand := at.distance_to(me.hand_pos()) < 0.3
	var soft := -8.0 if in_hand else -2.0
	match name:
		"Ignites", "Fire spreads", "Dries and burns":
			fx.change(at, SpellBody.State.FIRE)
			sounds.play_at("kindle", at, randf_range(1.0, 1.2), soft - 3.0)
		"Goes out", "Burns out", "Puts out":
			fx.fizzle(at, 0.7)
			sounds.play_at("fizzle", at, 0.9, soft - 3.0)
		"Melts", "Rains", "Thaws":
			fx.snap(at, Fx.GLOW[SpellBody.State.WATER], 0.9)
			sounds.play_at("splash", at, 1.45, soft - 8.0)
		"Boils", "Boils off", "Dries":
			fx.change(at, SpellBody.State.STEAM)
			sounds.play_at("burst_steam", at, 1.7, soft - 9.0)
		"Freezes", "Freezes solid":
			fx.change(at, SpellBody.State.ICE)
			sounds.play_at("freeze", at, 0.9, soft - 3.0)
		"Spark":
			fx.change(at, SpellBody.State.BOLT)
			sounds.play_at("zap", at, 1.3, soft - 3.0)
			lights.burst(at, Fx.GLOW[SpellBody.State.BOLT], 4.0, 8.0, 0.2)
		"Breaks inside", "Caves in":
			fx.snap(at, Color(0.9, 0.97, 1.0), 1.0)
			sounds.play_at("crack", at, 1.3 if name == "Breaks inside" else 0.7, soft - 4.0)
		"Shatters", "Splinters":
			fx.shards(at)
			sounds.play_at("burst_ice", at, randf_range(1.2, 1.5), -4.0)
		"Clash":
			fx.snap(at, Color(1.0, 0.95, 0.8), 2.0)
			sounds.play_at("crack", at, 0.75, 0.0)
			rig.shake(0.35)


func _show_word(word: Words.Id, share := 1.0) -> void:
	var center := me.hand_pos()
	var hue := Words.COLORS[word]
	mage.react(word)
	hud.call_out(Words.NAMES[word], rig.camera.unproject_position(center + rig.camera.global_basis * Vector3(0.75, 0.42, 0)), hue)
	var held := me.hand.size()
	match word:
		Words.Id.GATHER:
			if share < 0.75:
				hud.react("Thin air" if share > 0.0 else "No mana here", get_viewport().get_visible_rect().size * Vector2(0.5, 0.62))
			if share == 0.0:
				sounds.play("fizzle", 1.3, -4.0)
				return
			fx.gather(center)
			sounds.play("gather", 0.94 + 0.05 * mini(held, 10), -3.0)
			lights.burst(center, Fx.GLOW[0], 1.6, 5.0, 0.25)
		Words.Id.CHILL:
			fx.chill(center)
			sounds.play("chill", 1.0, -4.0)
			mage.frost = 1.0
			lights.burst(center, Color(0.4, 1.0, 1.0), 2.4, 6.0, 0.24)
		Words.Id.KINDLE, Words.Id.FREEZE, Words.Id.CHARGE:
			var state: SpellBody.State = {Words.Id.KINDLE: SpellBody.State.FIRE, Words.Id.FREEZE: SpellBody.State.ICE, Words.Id.CHARGE: SpellBody.State.BOLT}[word]
			for b in me.hand:                        # show what it became: kindled ice splashes
				if not b.is_shell and b.state != SpellBody.State.RAW:
					state = b.state
			fx.change(center, state)
			sounds.play({Words.Id.KINDLE: "kindle", Words.Id.FREEZE: "freeze", Words.Id.CHARGE: "charge"}[word], randf_range(0.96, 1.05), -3.0)
			lights.burst(center, Fx.GLOW[state], 4.5, 9.0, 0.35)
			rig.shake(0.35)
		Words.Id.SHELL:
			fx.snap(center, hue)
			var depth := me.hand[-1].shell_depth() if not me.hand.is_empty() else 1
			sounds.play("shell", 0.88 + 0.12 * mini(depth, 8), -7.0)
			lights.burst(center, Color(0.65, 0.9, 1.0), 1.4, 4.5, 0.16)
		Words.Id.PUSH:
			sounds.play("push", 1.0, -3.0)
			rig.kick(Vector3(0, 0, 0.55))
		Words.Id.PULL:
			fx.snap(center, hue, 1.3)
			sounds.play("push", 0.72, -5.0)
			rig.kick(Vector3(0, 0, -0.45))
		Words.Id.SPLIT:
			fx.snap(center, hue, 1.4)
			sounds.play("split", 0.9 + 0.03 * mini(held, 12), -7.0)
		Words.Id.SPIN:
			fx.snap(center, hue, 1.3)
			sounds.play("whoosh", 1.0, -4.0)
		Words.Id.ROOT:
			fx.snap(center, hue, 1.3)
			sounds.play("brace", 0.9, -5.0)
		_:
			fx.snap(center, hue)
			sounds.play("rune", 1.0, -6.0)
			lights.burst(center, hue, 1.2, 4.0, 0.18)


## What leaves the hands. The event comes first, so the spell is already in the hall.
func _show_release(c: Caster, shift: Vector3) -> void:
	var mana := 0.0
	var state := SpellBody.State.RAW
	var most := 0.0
	for b in sim.world:
		if b.cast_id == c.cast_id and b.age < 0.1:
			mana += b.total_mana()
			if b.total_mana() > most:
				most = b.total_mana()
				state = b.main_state()
	if mana <= 0.0:
		return
	fx.let_go(c.hand_pos() + shift, c.pos, c.aim, state, mana)
	lights.burst(c.hand_pos() + shift + c.aim * 0.4, Fx.GLOW[state], 3.0 + 1.2 * sqrt(mana), 9.0, 0.3)
	if mana > 9.0:
		_push_air(c.hand_pos() + shift + c.aim, 0.25 + mana * 0.012)
		rig.shake(clampf(mana * 0.014, 0.1, 0.5))
		sounds.play_at("boom_small", c.pos, 0.6, clampf(-12.0 + mana * 0.3, -12.0, -3.0))


## Bends the picture in a ring round a place in the hall.
func _push_air(at: Vector3, hard: float) -> void:
	if quality == 0 or rig.camera.is_position_behind(at) or _ring < 0.5 and _ring_hard > hard:
		return
	_ring = 0.0
	_ring_at = at
	_ring_hard = minf(hard, 1.0)


func _show_blast(e: Dictionary) -> void:
	var at: Vector3 = e.pos
	var power: float = e.power
	var state: SpellBody.State = e.state
	if state == SpellBody.State.RAW:
		fx.snap(at, Fx.GLOW[0], 1.0)
		sounds.play_at("fizzle", at, 1.4, -8.0)
		return
	fx.blast(at, power, e.radius, state)
	if power > 2.5 and (state == SpellBody.State.FIRE or state == SpellBody.State.PLASMA) and absf(at.x) > 5.0:
		fx.pages(at + Vector3(0, 0.4, 0), clampf(power * 1.6, 3.0, 12.0))
	var far := at.distance_to(rig.camera.global_position)
	var glare := 0.5 if far < 7.0 else 0.78
	var root := sqrt(power)
	lights.burst(at + Vector3(0, 0.3, 0.3), Fx.GLOW[state].lerp(Color(1.0, 0.7, 0.4), 0.35 if state == SpellBody.State.FIRE else 0.0), (5.0 + 2.4 * root) * glare, 8.0 + 2.4 * root, 0.55 + 0.05 * minf(power, 12.0))
	var near := clampf(1.0 - far / 26.0, 0.15, 1.0)
	rig.shake(near * (0.42 + 0.16 * root))
	var push := (rig.camera.global_position - at).normalized()
	rig.kick(rig.camera.global_basis.inverse() * push * (0.5 + 0.42 * root) * near)
	_wind = Vector4(at.x, at.y, at.z, minf(0.35 + 0.13 * power, 2.2))
	if power > 2.0:
		_push_air(at, (0.2 + 0.09 * power) * clampf(1.4 - far / 22.0, 0.25, 1.0))
	if power > 6.0:                              # dust comes down from the vault
		for i in fx._n(16):
			fx.puff(at + Vector3(randf_range(-6, 6), randf_range(7.0, 9.5), randf_range(-6, 6)), Vector3(0, -1.0, 0), randf_range(0.4, 1.0), 1.8, Fx.Look.STEAM, -2.0, 0.6, Vector2(0.5, 1.3), Color(0.5, 0.45, 0.6, 0.35))
	match state:
		SpellBody.State.ICE:
			sounds.play_at("burst_ice", at, randf_range(0.92, 1.1), minf(-5.0 + power * 0.6, 2.0))
		SpellBody.State.STEAM:
			sounds.play_at("burst_steam", at, randf_range(0.92, 1.06), minf(-3.0 + power * 0.6, 3.0))
		SpellBody.State.WATER:
			sounds.play_at("splash", at, randf_range(0.85, 1.05), minf(-3.0 + power * 0.5, 2.0))
		SpellBody.State.PLASMA:
			sounds.play_at("burst_plasma", at, randf_range(0.92, 1.06), minf(-2.0 + power * 0.7, 3.0))
		_:
			sounds.play_at("boom_big" if power > 3.0 else "boom_small", at, randf_range(0.94, 1.06) * (1.1 if power < 1.2 else 1.0), minf(-3.0 + power * 0.8, 4.0))
	var soft := state == SpellBody.State.WATER or state == SpellBody.State.STEAM
	if settings.on("flashes") and not soft and power > 7.0 and sim.time() - _last_flash > 1.5:
		_last_flash = sim.time()
		_impact_left = 2
		impact.material.set_shader_parameter("focus", rig.camera.unproject_position(at) / get_viewport().get_visible_rect().size)
	if e.burned.has(1):
		rival_view.mage.recoil()
	if e.burned.has(0):
		mage.recoil()
		if records.has(e.cast_id):
			records[e.cast_id].burned = true


func _show_arc(e: Dictionary) -> void:
	fx.arc(e.from, e.to, e.power)
	if e.get("first", false):
		fx.thunder(e.from, e.power, e.to)
		if e.power > 1.6:
			sounds.play_at("boom_big", e.to, randf_range(0.42, 0.55), minf(-8.0 + e.power, 2.0))
			_push_air(e.to, 0.2 + e.power * 0.06)
			_wind = Vector4(e.to.x, e.to.y, e.to.z, minf(0.4 + 0.15 * e.power, 2.0))
	if e.has("quiet"):                          # between two charged things, again and again
		sounds.play_at("zap", e.to, randf_range(1.3, 1.6), -16.0)
		return
	lights.burst(e.to, Fx.GLOW[SpellBody.State.BOLT], 4.0 + 1.2 * sqrt(e.power), 11.0, 0.26)
	sounds.play_at("zap", e.to, randf_range(0.85, 1.2), minf(-6.0 + e.power * 0.8, 1.0))
	rig.shake(minf(0.12 + e.power * 0.08, 0.38))


func _show_hurt(e: Dictionary) -> void:
	if e.target >= sim.targets.size():
		return
	var t := sim.targets[e.target]
	if not e.slow:
		lab.target = t
	if t.owner == 0:
		_show_my_hurt(e)
		return
	if t.owner == 1:
		rival_view.hit(e.power, e.from, e.state, e.slow)
		if not e.slow:
			hud.hit_mark = 1.0
			sounds.play_at("clank", t.pos + Vector3.UP * 1.4, randf_range(0.6, 0.7), -5.0)
	else:
		dummies[e.target].hit(e.power, e.from, e.state, e.slow)
		if not e.slow and e.power > 0.15:
			sounds.play_at("clank", t.pos + Vector3.UP * 1.6, randf_range(0.85, 1.2), -4.0)
	var r: CastRecord = records.get(e.cast_id)
	if r != null and e.power > 0.0:
		r.hits[e.target] = true
		r.power += e.power


func _show_my_hurt(e: Dictionary) -> void:
	_hurt = minf(1.0, _hurt + (0.06 if e.slow else 0.35) + e.power * 0.06)
	if e.slow:
		return
	hud.hurt_from(e.from)
	rig.shake(minf(0.35 + e.power * 0.05, 0.9))
	mage.recoil()
	sounds.play("clank", randf_range(0.5, 0.6), -4.0)


func _note(cast: int, what: String) -> void:
	if records.has(cast):
		records[cast].notes[what] = true


## Reports a cast when nothing of it is left, and again if a trap goes off later.
## Someone who still burns from it does not hold up the report. An old cast never
## talks over a newer one.
func _finish_casts() -> void:
	if records.is_empty():
		return
	var alive := {}
	var quiet := {}                             # only traps, companions and pools are left
	for b in sim.world:
		alive[b.cast_id] = true
		if not (b.planted or b.bound() or b.roams()):
			quiet[b.cast_id] = false
	var burns := {}
	for t in sim.targets:
		if t.burning > 0.0:
			burns[t.lit_by] = true
	for id: int in records.keys():
		var r: CastRecord = records[id]
		if r.released < 0.0:
			continue
		var waited := sim.time() - r.released > RESULT_WAIT
		if not alive.has(id):
			if r.has_gather() and id >= _last_shown and not r.done and (r.shown_power < 0.0 or r.power > r.shown_power + 0.5):
				_last_shown = id
				r.done = true
				hud.show_result(r)
			elif r.done and hud.showing(r):
				hud.refresh(r)                   # someone still burns from it
			if not r.written:
				r.written = true
				if r.has_gather() and r.story.size() > 1 and not r.overheated and book.write_down(r):
					page.pushed_down()
					hud.show_find(r.story, Spellbook.key_label(book.actions.book))
				page.queue_redraw()
				if rival != null and r.power >= WORTH_LEARNING and r.has_gather() and rival.study(r.spelled()):
					hud.show_banner("", "The %s has learned your %s" % [rival.level.name, r.headline().to_lower() if book.own_name(r.spelled()) == "" else book.own_name(r.spelled())], 2.6)
			if burns.has(id):
				continue
			book.stronger(r)
			records.erase(id)
		elif r.shown_power < 0.0 and (waited or not quiet.has(id)) and sim.time() - r.released > 0.6 and id >= _last_shown:
			r.shown_power = r.power
			_last_shown = id
			hud.show_note(r.title, "It waits." if r.power == 0.0 else r.detail())


# --- pictures --------------------------------------------------------------

func _paint(delta: float) -> void:
	var ahead := clampf(now() - clock._skipped - sim.time(), 0.0, SpellSim.DT)
	var n := me.hand.size()
	var burning := 0
	for b in sim.world:
		fx.storm.feel(b.main_state(), minf(b.total_mana(), 14.0) * (0.35 if b.is_shell else (1.5 if b.is_field() else 0.8)))
	var lists: Array = [me.hand, sim.world]
	if foe != null:
		lists.append(foe.hand)
	for list: Array[SpellBody] in lists:
		for b in list:
			if b.main_state() != SpellBody.State.RAW:
				burning += 1
	painter.begin(n + sim.world.size(), burning)
	if _warm < 5:
		_warm += 1
		painter.warm_up(Vector3(0, 0.6, -HallPlan.HALF_LONG + 1.5))
	var shift := _hands_in_view()
	for c in sim.casters:
		painter.aims[c.index] = c.aim
	_paint_hands(me, shift, delta)
	if foe != null:
		_paint_hands(foe, Vector3.ZERO, delta)
		for t: Target in [me.body, foe.body]:
			if t.frozen > 0.0 and (t.owner == 1 or rig.low < 0.5):
				painter.freeze(t.pos, minf(t.frozen * 2.0, 1.0), t.index)
			if t.burning > 0.0:
				lights.ask(t, t.pos + Vector3(0, 1.4, 0.3), Fx.GLOW[1], minf(t.burning, 1.0) * 1.7, 4.8)
	for c in sim.casters:
		if c.shield != null:
			var at := Shield.middle(c)
			if c == me and rig.first_person and rig.low > 0.5:      # before your eyes, not your chest
				at = rig.camera.global_position + c.aim * Shield.AWAY - Vector3(0, 0.06, 0)
			painter.paint_shield(c.index, c.shield, at, c.aim, delta)
	var howl := 0.0
	var where := Vector3.ZERO
	for b in sim.world:
		var still := b.planted or b.bound()
		if b.streams:                                # out of the hands, where you see them
			painter.paint(b, sim.casters[b.caster].hand_pos(), shift if b.caster == me.index else Vector3.ZERO, false, delta)
			continue
		var pace := b.tempo * b.here * (SpellSim.WHIRL_SPEED if b.is_whirl() else (SpellSim.CLOUD_SPEED if b.is_cloud() else 1.0))
		painter.paint(b, b.pos if still else b.pos + b.vel * pace * ahead, Vector3.ZERO, false, delta)
		if b.is_whirl() and b.mana + 1.0 > howl:
			howl = b.mana + 1.0
			where = b.pos
	for d in dummies:
		if duel == null and d.target.frozen > 0.0:
			painter.freeze(d.position, minf(d.target.frozen * 2.0, 1.0), d.target.index)
	_mark_walk(delta)
	painter.finish()
	fx.storm.update(delta)
	var gale := fx.storm.amount.y * 3.0 + fx.storm.amount.w * 1.5
	if gale > howl:                              # snow through the whole hall
		howl = gale
		where = rig.camera.global_position + Vector3(0, 2, -3)
	sounds.wind(where, howl, delta)
	for d in dummies:
		if duel == null and d.burning > 0.0:
			lights.ask(d, d.position + Vector3(0, 1.4, 0.5), Fx.GLOW[1], minf(d.burning, 1.0) * 1.7, 4.8)


func _paint_hands(c: Caster, shift: Vector3, delta: float) -> void:
	var mana := 0.0
	var most := 0.0
	var state := SpellBody.State.RAW
	for b in c.hand:
		mana += b.total_mana()
		var here := b.main_state()
		if here != SpellBody.State.RAW and b.total_mana() > most:
			most = b.total_mana()
			state = here
	fx.draw_in(c.index, c.hand_pos() + shift, state, mana, delta)
	if state != SpellBody.State.RAW:
		fx.storm.feel(state, minf(mana, 24.0) * 0.35)
	if c == me or mana > 0.0:
		fx.storm.held = maxf(0.0 if c == me else fx.storm.held, clampf((mana - 6.0) / 26.0, 0.0, 1.0))
	if (state == SpellBody.State.BOLT or state == SpellBody.State.STORM) and randf() < delta * (2.0 + mana * 0.5):
		var a := randf() * TAU                     # charge looks for a way down
		fx.fork(c.hand_pos() + shift, c.pos + Vector3(cos(a) * randf_range(0.7, 1.8), 0.03, sin(a) * randf_range(0.7, 1.8)), 0.022 + 0.0012 * mana, 0.3, 0.14)
	var turn := Basis(Vector3.UP, c.yaw)
	var done := c.hand.filter(func(b: SpellBody) -> bool: return b.done)
	var newest := c.hand.filter(func(b: SpellBody) -> bool: return not b.done)
	for i in newest.size():
		painter.paint(newest[i], c.hand_pos(), turn * _hold_offset(i, newest) + shift, true, delta)
	for i in done.size():                        # finished layers wait round the new one
		var a := sim.time() * 1.6 + TAU * i / done.size()
		painter.paint(done[i], c.hand_pos(), turn * Vector3(cos(a) * 0.5, 0.08 + sin(a) * 0.3, sin(a) * 0.3) + shift, true, delta)


## In first person the hands and the spell move up in front of the eyes.
func _hands_in_view() -> Vector3:
	var shift := Vector3.ZERO
	if rig.first_person and rig.low > 0.0:
		var at := rig.camera.global_position + rig.camera.global_basis * Vector3(0.74, -0.58, -1.65)
		shift = (at - me.hand_pos()) * smoothstep(0.35, 1.0, rig.low)
	mage.shift = Basis(Vector3.UP, -me.yaw) * shift
	return shift


## Several things in hand: a few loose ones circle, sealed ones line up, and
## crowds spread out like seeds in a sunflower.
func _hold_offset(i: int, hand: Array) -> Vector3:
	var n := hand.size()
	if n <= 1:
		return Vector3.ZERO
	if n > 5:
		var r := 0.135 * sqrt(i + 0.5)
		var turn := i * 2.39996 + sim.time() * 0.8
		return Vector3(cos(turn) * r, sin(turn) * r * 0.8 + 0.08, sin(turn) * r * 0.25)
	if hand[0].is_shell:
		var x := i - (n - 1) / 2.0
		return Vector3(x * 0.42, 0.10 - absf(x) * absf(x) * 0.05, 0.0)
	var a := sim.time() * 3.4 + TAU * i / n
	return Vector3(cos(a) * 0.27, sin(a) * 0.17, sin(a) * 0.20)


## The spot you clicked, for a moment.
func _mark_walk(delta: float) -> void:
	if player.goal != Vector3.INF:
		_walk_spot = player.goal
	_walk_mark = 1.0 if player.walk_held else maxf(0.0, _walk_mark - delta * 2.2)
	if _walk_mark > 0.0:
		painter.mark(_walk_spot, 0.5 * _walk_mark)


func _update_hold(delta: float) -> void:
	var mana := 0.0
	var fire := false
	for b in me.hand:
		mana += b.total_mana()
		fire = fire or b.mana_in(SpellBody.State.FIRE) + b.mana_in(SpellBody.State.PLASMA) > 0.0
	mage.heat = me.heat_ratio()
	mage.holding = not me.hand.is_empty()
	sounds.hold(me.heat_ratio(), mana, fire, delta)
	if _chill_ends > 0.0 and sim.time() >= _chill_ends:
		_chill_ends = -1.0
		if not me.hand.is_empty():
			sounds.play("chill_done", 1.0, -10.0)


func _update_screen(delta: float) -> void:
	_wind.w = lerpf(_wind.w, 0.0, 1.0 - exp(-3.2 * delta))
	RenderingServer.global_shader_parameter_set("blast_wind", _wind)
	ripple.visible = _ring < 1.0 and not rig.camera.is_position_behind(_ring_at)
	if _ring < 1.0:
		_ring += delta * 2.6
		var screen := get_viewport().get_visible_rect().size
		var spot := rig.camera.unproject_position(_ring_at) / screen
		var close := 9.0 / maxf(rig.camera.global_position.distance_to(_ring_at), 2.0)
		ripple.material.set_shader_parameter("ring", Vector4(spot.x, spot.y, (1.0 - pow(1.0 - minf(_ring, 1.0), 2.0)) * 0.62 * close, _ring_hard * pow(maxf(1.0 - _ring, 0.0), 1.5)))
		ripple.material.set_shader_parameter("shape", screen.x / screen.y)
	impact.visible = _impact_left > 0
	_impact_left = maxi(_impact_left - 1, 0)

	hud.dashes = player.dashes
	RenderingServer.global_shader_parameter_set("open_view", Vector4(rig.follow.x, rig.columns_down, rig.follow.z, rig.open))
	hall.open = rig.open
	_glow.light_energy = 0.9 * rig.open
	hud.down = rig.low
	hud.arrow = player.arrow()
	hud.arrow_long = player.arrow_pixels()
	hud.drawing = player.drawing
	motes.update(sim.air, delta)
	_update_edges(delta)
	hud.aiming_high = player.aiming and not rig.want_low
	_preview_setting()
	hud.cursor = player.cursor
	hud.lock_at = Vector2.INF
	if player.over != null and (rig.low < 0.1 or rig.low > 0.9) and (rig.want_low or _anything_to_shoot()):
		var middle := player.over.pos + Vector3(0, 1.05, 0)
		if not rig.camera.is_position_behind(middle):
			hud.lock_at = rig.camera.unproject_position(middle)
			hud.lock_size = clampf(hud.lock_at.distance_to(rig.camera.unproject_position(middle + rig.camera.global_basis.y * 1.2)), 14.0, 400.0)

	_worst = maxf(_worst, delta)
	_stats_timer += delta
	if _stats_timer > 0.5:
		_stats_timer = 0.0
		_worst_shown = _worst
		_worst = 0.0
		hud.stats = _stats_text() if settings.on("stats") else ""


## Red when you are hit, flames, rime or drops for what sticks to you.
func _update_edges(delta: float) -> void:
	_hurt = move_toward(_hurt, 0.0, delta * 1.3)
	var b := me.body
	edges.visible = b != null
	if b == null:
		return
	var m: ShaderMaterial = edges.material
	var low := 0.0 if b.most_health == 0.0 else smoothstep(0.35, 0.0, b.health / Duel.HEALTH) * (0.22 + 0.10 * sin(sim.time() * 5.0))
	m.set_shader_parameter("hurt", maxf(_hurt, low))
	m.set_shader_parameter("burn", clampf(b.burning, 0.0, 1.0))
	m.set_shader_parameter("frost", clampf(b.frozen, 0.0, 1.0))
	m.set_shader_parameter("wet", clampf(b.wet, 0.0, 1.0))
	_fallen = move_toward(_fallen, 1.0 if b.beaten() else 0.0, delta * 2.0)
	m.set_shader_parameter("fall", _fallen)


func _stats_text() -> String:
	var id := get_viewport().get_viewport_rid()
	return "%d fps, worst frame %.1f ms\ngraphics card %.1f ms, processor %.1f ms\n%d draw calls, %d magic things, spell lights: %d\nquality %s (F1)" % [
		Engine.get_frames_per_second(), _worst_shown * 1000.0,
		RenderingServer.viewport_get_measured_render_time_gpu(id),
		RenderingServer.viewport_get_measured_render_time_cpu(id) + RenderingServer.get_frame_setup_time_cpu(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		sim.world.size() + me.hand.size(), lights.active_count(), Quality.NAMES[quality]]


## While you change an option of the aiming view, the camera shows that view.
func _preview_setting() -> void:
	if not options.visible or player.aiming:
		return
	var low := options.tab == "Camera" and options.active in ["aim_view", "shoulder_fov", "shoulder", "first_fov", "drop_time"] and settings.pick("aim_view") != 2
	if low != rig.want_low:
		rig.show_low(low)
