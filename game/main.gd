extends Node3D
## Connects the parts: keys go into the rules, and what the rules report is
## passed on to the mage, lights, effects, sounds and screen.

const RECOVERY := 0.45                      # seconds without casting after a spell bursts in hand
const RESULT_WAIT := 9.0                    # traps and halos may last for ages, so report by then

## More casts to watch with --play=name,name. They show the timing lessons.
const LESSONS := {
	"beginner": ["GGGKSSSP", [0.5, 0.5, 0.5, 0.15, 0.3, 0.3, 0.3, 0.2]],
	"expert": ["GCGCGCKSSSP", [0.08, 0.22, 0.08, 0.22, 0.08, 0.22, 0.15, 0.3, 0.3, 0.3, 0.2]],
	"masher": ["GGGKSSSP", [0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12]],
}

var sim := SpellSim.new()
var clock := SpellClock.new(sim)
var book := Spellbook.new()
var settings := Settings.new()
var record: CastRecord
var last_record: CastRecord
var records := {}
var quality := 1
var me: Caster

var _start_usec := 0
var _movie_time := 0.0
var _next_cast := 1
var _blocked_until := 0.0
var _chill_ends := -1.0
var _wind := Vector4.ZERO
var _impact_left := 0
var _last_flash := -10.0
var _named := {}                            # when each reaction was last named on screen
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
@onready var impact: ColorRect = $Screen/Impact
var dummies: Array[Dummy] = []


func _ready() -> void:
	me = sim.casters[0]
	sim.bounds = HallPlan.bounds()
	sim.pillars = HallPlan.pillars()
	_place_targets()
	painter.fx = fx
	painter.lights = lights
	if DisplayServer.get_name() != "headless" and not OS.has_feature("movie"):
		_real_mouse = true
		book.load_saved()
		settings.load_saved()
		if not settings.was_saved:                 # from before there was a settings file
			for old: String in book.old_options:
				settings.put(old, book.old_options[old], false)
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
	hud.book = book
	page.book = book
	options.book = book
	options.settings = settings
	options.resumed.connect(_close_pages)
	options.quit_game.connect(func() -> void: get_tree().quit())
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
	_start_usec = Time.get_ticks_usec()
	_read_arguments()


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


func _read_arguments() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play="):                # names, saved slots, or written spells such as GKSP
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
		elif arg == "--book":
			page.toggle()
			_set_mouse()


func now() -> float:
	return _movie_time if OS.has_feature("movie") else (Time.get_ticks_usec() - _start_usec) / 1e6


# --- mouse and keys --------------------------------------------------------

func _busy() -> bool:
	return page.visible or options.visible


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
			if event.pressed and player.walk_held:
				hud.hide_hint()
				_walk_mark = 1.0
		MOUSE_BUTTON_MIDDLE:
			player.turning = event.pressed
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				settings.put("height", settings.num("height") + (-0.05 if button == MOUSE_BUTTON_WHEEL_UP else 0.05))


func _anything_to_shoot() -> bool:
	return not me.hand.is_empty() or sim.world.any(func(b: SpellBody) -> bool: return b.orbits and b.caster == me.index)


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


func _open_page(which: Control) -> void:
	var was: bool = which.visible
	_close_pages()
	if not was:
		_drop_mouse()
		which.toggle()
		_set_mouse()


func _close_pages() -> void:
	for p: Control in [page, options]:
		if p.visible:
			p.toggle()
	if rig.want_low and not player.aiming:
		rig.show_low(false)                      # the settings page was showing the aiming view
	_set_mouse()


func _key(key: int, ctrl: bool) -> void:
	if (page.visible and page.take_key(key)) or (options.visible and options.take_key(key)):
		return
	var word := book.word_for(key)
	var action := book.action_for(key)
	if key == KEY_ESCAPE:
		if _busy():
			_close_pages()
		else:
			_open_page(options)
	elif action == "book":
		_open_page(page)
	elif options.visible:
		return
	elif word >= 0:
		hud.pressed(word)
		clock.press(now(), _say.bind(word))
	elif action == "dash":
		player.dash()
	elif action.begins_with("spell"):
		_slot(int(action.trim_prefix("spell")) - 1, ctrl)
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
		"aim_view":
			rig.first_person = settings.pick(key) == 1
			player.stay_high = settings.pick(key) == 2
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


func _slot(slot: int, keep: bool) -> void:
	if not keep:
		var s := book.spells[slot]
		say_all(s.spell, s.gaps, now())          # the shot is yours
	elif last_record == null or last_record.overheated:
		hud.show_note("Nothing to save", "Cast a spell that holds together first")
	else:
		book.keep(slot, last_record)
		hud.show_note("Saved on " + Spellbook.key_label(book.actions["spell%d" % (slot + 1)]), last_record.title)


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
	if name.is_valid_int():
		var s := book.spells[int(name) - 1]
		return play(s.spell, s.gaps, at)
	var gaps: Array[float] = []
	gaps.resize(name.length())
	gaps.fill(0.42)
	return play(name, gaps, at)


# --- into the rules --------------------------------------------------------

func _say(word: Words.Id) -> void:
	if sim.time() < _blocked_until:
		return
	hud.hide_hint()
	if record == null or record.released >= 0.0:
		if word != Words.Id.GATHER and word != Words.Id.BRACE:
			return                               # there is nothing in your hands yet
		record = CastRecord.new()
		record.id = _next_cast
		_next_cast += 1
		record.started = sim.time()
		records[record.id] = record
		hud.record = record
		me.cast_id = record.id
	record.words.append({word = word, at = sim.time() - record.started})
	record.heat_line.append(Vector2(sim.time() - record.started, me.heat_ratio()))
	sim.say(word)
	record.heat_line.append(Vector2(sim.time() - record.started, me.heat_ratio()))
	if word == Words.Id.CHILL:
		_chill_ends = sim.time() + 0.17
	if me.drop:
		_release()
		_blocked_until = sim.time() + RECOVERY


func _release() -> void:
	if record == null or record.released >= 0.0:
		sim.release()                            # with empty hands this sends off what circles you
		return
	record.released = sim.time()
	record.title = CastRecord.name_of(me.hand)
	last_record = record
	sim.release()


func _on_fired() -> void:
	hud.let_go()
	clock.press(now(), _release)


func _on_dash(way: Vector3) -> void:
	clock.press(now(), sim.dash)
	fx.dash(me.pos, way)
	sounds.play("dash", randf_range(0.95, 1.08), -4.0)
	rig.punch_zoom(6.0)


# --- out of the rules ------------------------------------------------------

func _process(delta: float) -> void:
	_movie_time += delta
	player.update(delta)
	clock.advance(now())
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
	match e.type:
		"word":
			_show_word(e.word)
		"release":
			mage.throw()
			sounds.play("throw", randf_range(0.95, 1.05), -5.0)
			rig.punch_zoom(3.5)
			rig.kick(Vector3(0, 0.05, -1.3))
		"echo":
			sounds.play_at("throw", e.pos, randf_range(1.15, 1.3), -8.0)
			mage.throw()
		"overheat":
			record.overheated = true
			record.shocked = e.shocked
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
			fx.shards(e.pos)
			sounds.play_at("crack", e.pos, randf_range(0.9, 1.15), -4.0)
		"inner_crack":
			sounds.play("crack", 1.5, -14.0)
		"react":
			_show_reaction(e.name, e.pos)
		"bounce":
			fx.snap(e.pos, Color(0.8, 0.95, 1.0), 0.7)
			sounds.play_at("bounce", e.pos, randf_range(0.9, 1.2), -4.0)
		"planted":
			sounds.play_at("brace", e.pos, 1.3, -6.0)
			fx.snap(e.pos, Color(0.9, 0.75, 0.5), 0.8)
		"steam":
			fx.blast(e.pos, 0.6, 0.4, SpellBody.State.STEAM)
			sounds.play_at("burst_steam", e.pos, 1.6, -12.0)
		"swallowed":
			fx.snap(e.pos, Words.COLORS[Words.Id.DRINK], 0.6)
			sounds.play_at("rune", e.pos, 0.6, -10.0)
		"arc":
			_show_arc(e)
		"spark":
			fx.snap(e.pos, Fx.GLOW[SpellBody.State.BOLT], 1.2)
			sounds.play_at("zap", e.pos, 1.5, -12.0)
		"blast":
			_show_blast(e)
		"hurt":
			_show_hurt(e)


## Its name where it happened, a sound, and a line in the spellbook the first time.
func _show_reaction(name: String, at: Vector3) -> void:
	var is_new := book.discover(name)
	var again: bool = sim.time() - _named.get(name, -10.0) < 3.0      # not on every shock of a puddle
	_named[name] = sim.time()
	if (settings.on("names") or is_new) and not again and not rig.camera.is_position_behind(at):
		var spot := rig.camera.unproject_position(at + Vector3(0, 0.5, 0))
		if at.distance_to(me.hand_pos()) < 0.6:     # beside the mage, clear of the words
			spot = rig.camera.unproject_position(me.pos + Vector3(0, 1.1, 0)) + Vector2(-190.0 - 90.0 * rig.low, 10.0)
		hud.react(name, spot, is_new)
	match name:
		"Shatter", "Hail", "Break":
			fx.shards(at)
			sounds.play_at("burst_ice", at, randf_range(1.2, 1.5), -4.0)
		"Thunder", "Skyfire", "Dry lightning":
			sounds.play_at("thunder", at, randf_range(0.9, 1.05), 0.0)
			lights.burst(at, Fx.GLOW[SpellBody.State.STORM], 9.0, 16.0, 0.5)
			rig.shake(0.6)
		"Storm", "Live water", "Thunderhead", "Downpour":
			fx.change(at, SpellBody.State.STORM)
			sounds.play_at("thunder", at, 1.5, -9.0)
		"Plasma", "Overload", "Feed":
			fx.change(at, SpellBody.State.PLASMA)
			sounds.play_at("charge", at, 0.7, -3.0)
		"Condense", "Rain", "Put out", "Thaw", "Douse":
			fx.snap(at, Fx.GLOW[SpellBody.State.WATER], 1.1)
			sounds.play_at("splash", at, 1.35, -9.0)
		"Freeze over", "Frozen solid":
			fx.change(at, SpellBody.State.ICE)
			sounds.play_at("freeze", at, 0.8, -3.0)
		"Clash":
			fx.snap(at, Color(1.0, 0.95, 0.8), 2.0)
			sounds.play_at("crack", at, 0.75, 0.0)
			rig.shake(0.35)
		"Stuck":
			sounds.play_at("brace", at, 0.8, -3.0)
		"Catch fire", "Spread", "Fan the flames":
			sounds.play_at("kindle", at, 1.1, -6.0)


func _show_word(word: Words.Id) -> void:
	var center := me.hand_pos()
	var hue := Words.COLORS[word]
	mage.react(word)
	hud.call_out(Words.NAMES[word], rig.camera.unproject_position(center + rig.camera.global_basis * Vector3(0.75, 0.42, 0)), hue)
	var held := me.hand.size()
	match word:
		Words.Id.GATHER:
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
			var depth := me.hand[0].shell_depth() if not me.hand.is_empty() else 1
			sounds.play("shell", 0.88 + 0.12 * mini(depth, 8), -7.0)
			lights.burst(center, Color(0.65, 0.9, 1.0), 1.4, 4.5, 0.16)
		Words.Id.PUSH, Words.Id.LIFT:
			sounds.play("push", 1.0 if word == Words.Id.PUSH else 1.35, -3.0)
			rig.kick(Vector3(0, 0, 0.55) if word == Words.Id.PUSH else Vector3(0, 0.6, 0))
		Words.Id.SPLIT, Words.Id.ECHO:
			fx.snap(center, hue, 1.4)
			sounds.play("split", (0.9 if word == Words.Id.SPLIT else 1.2) + 0.03 * mini(held, 12), -7.0)
		Words.Id.SPIN, Words.Id.ORBIT:
			fx.snap(center, hue, 1.3)
			sounds.play("whoosh", 1.0 if word == Words.Id.SPIN else 1.25, -4.0)
		Words.Id.BRACE:
			fx.snap(me.pos + Vector3(0, 0.9, 0), hue, 1.8)
			sounds.play("brace", 1.0 + 0.12 * mini(me.braces, 5), -4.0)
		_:
			fx.snap(center, hue)
			# Each of these words has its own note, so you can hear what you said.
			sounds.play("rune", pow(2.0, [0, 0, 0, 0, 0, 0, 7, -5, 12, 0, 3, 5, 0, -7, 0, 0, 0, 10, -9, 0, -2, 0, 0, 2][word] / 12.0), -6.0)
			lights.burst(center, hue, 1.2, 4.0, 0.18)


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
	var glare := 0.62 if far < 7.0 else 1.0
	var root := sqrt(power)
	lights.burst(at + Vector3(0, 0.3, 0.3), Fx.GLOW[state].lerp(Color(1.0, 0.7, 0.4), 0.35 if state == SpellBody.State.FIRE else 0.0), (5.0 + 2.4 * root) * glare, 8.0 + 2.4 * root, 0.55 + 0.05 * minf(power, 12.0))
	var near := clampf(1.0 - far / 26.0, 0.15, 1.0)
	rig.shake(near * (0.42 + 0.16 * root))
	var push := (rig.camera.global_position - at).normalized()
	rig.kick(rig.camera.global_basis.inverse() * push * (0.5 + 0.42 * root) * near)
	_wind = Vector4(at.x, at.y, at.z, minf(0.35 + 0.13 * power, 2.2))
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
	if not e.burned.is_empty():
		mage.recoil()
		if records.has(e.cast_id):
			records[e.cast_id].burned = true


func _show_arc(e: Dictionary) -> void:
	fx.arc(e.from, e.to, e.power)
	lights.burst(e.to, Fx.GLOW[SpellBody.State.BOLT], 5.0 + 2.0 * sqrt(e.power), 10.0, 0.26)
	sounds.play_at("zap", e.to, randf_range(0.85, 1.2), minf(-6.0 + e.power * 0.8, 1.0))
	rig.shake(0.38)


func _show_hurt(e: Dictionary) -> void:
	var d := dummies[e.target]
	d.hit(e.power, e.from, e.state, e.slow)
	if not e.slow and e.power > 0.15:
		sounds.play_at("clank", d.position + Vector3.UP * 1.6, randf_range(0.85, 1.2), -4.0)
	var r: CastRecord = records.get(e.cast_id)
	if r != null and e.power > 0.0:
		r.hits[e.target] = true
		r.power += e.power


func _note(cast: int, what: String) -> void:
	if records.has(cast):
		records[cast].notes[what] = true


## Reports a cast when nothing of it is left, and again if a trap goes off later.
func _finish_casts() -> void:
	if records.is_empty():
		return
	var alive := {}
	var quiet := {}                             # only traps, halos and patches are left
	for list: Array[SpellBody] in [sim.world, me.waiting]:
		for b in list:
			alive[b.cast_id] = true
			if not (b.planted or b.orbits):
				quiet[b.cast_id] = false
	for t in sim.targets:                        # someone is still burning from it
		if t.burning > 0.0:
			alive[t.lit_by] = true
	for id: int in records.keys():
		var r: CastRecord = records[id]
		if r.released < 0.0:
			continue
		var waited := sim.time() - r.released > RESULT_WAIT
		if not alive.has(id):
			if r.has_gather() and (r.shown_power < 0.0 or r.power > r.shown_power + 0.5):
				hud.show_result(r)
			records.erase(id)
		elif r.shown_power < 0.0 and (waited or not quiet.has(id)) and sim.time() - r.released > 0.6:
			r.shown_power = r.power
			hud.show_note(r.title, "It waits." if r.power == 0.0 else r.detail())


# --- pictures --------------------------------------------------------------

func _paint(delta: float) -> void:
	var ahead := clampf(now() - clock._skipped - sim.time(), 0.0, SpellSim.DT)
	var n := me.hand.size()
	var burning := 0
	for list: Array[SpellBody] in [me.hand, me.waiting, sim.world]:
		for b in list:
			if b.main_state() != SpellBody.State.RAW:
				burning += 1
	painter.begin(n + me.waiting.size() + sim.world.size(), burning)
	var shift := _hands_in_view()
	for i in n:
		painter.paint(me.hand[i], me.hand_pos(), Basis(Vector3.UP, me.yaw) * _hold_offset(i, n) + shift, true, delta)
	for i in me.waiting.size():
		painter.paint(me.waiting[i], me.hand_pos(), Basis(Vector3.UP, me.yaw) * _hold_offset(i, me.waiting.size()) + shift, true, delta)
	var howl := 0.0
	var where := Vector3.ZERO
	for b in sim.world:
		var still := b.planted or b.orbits or b.stuck_to >= 0
		painter.paint(b, b.pos if still else b.pos + b.vel * b.tempo * ahead * (SpellSim.WHIRL_SPEED if b.is_whirl() else (SpellSim.CLOUD_SPEED if b.is_cloud() else 1.0)), Vector3.ZERO, false, delta)
		if b.is_whirl() and b.mana + 1.0 > howl:
			howl = b.mana + 1.0
			where = b.pos
	for d in dummies:
		if d.target.frozen > 0.0:
			painter.freeze(d.position, minf(d.target.frozen * 2.0, 1.0), d.target.index)
	_mark_landing()
	_mark_walk(delta)
	painter.finish()
	sounds.wind(where, howl, delta)
	for d in dummies:
		if d.burning > 0.0:
			lights.ask(d, d.position + Vector3(0, 1.4, 0.5), Fx.GLOW[1], minf(d.burning, 1.0) * 1.7, 4.8)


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
func _hold_offset(i: int, n: int) -> Vector3:
	if n <= 1:
		return Vector3.ZERO
	if n > 5:
		var r := 0.135 * sqrt(i + 0.5)
		var turn := i * 2.39996 + sim.time() * 0.8
		return Vector3(cos(turn) * r, sin(turn) * r * 0.8 + 0.08, sin(turn) * r * 0.25)
	if me.hand.size() > 0 and me.hand[0].is_shell:
		var x := i - (n - 1) / 2.0
		return Vector3(x * 0.42, 0.10 - absf(x) * absf(x) * 0.05, 0.0)
	var a := sim.time() * 3.4 + TAU * i / n
	return Vector3(cos(a) * 0.27, sin(a) * 0.17, sin(a) * 0.20)


## Things with weight show where they will come down.
func _mark_landing() -> void:
	var shown := 0
	var turn := Basis.looking_at(me.aim, Vector3.UP if absf(me.aim.y) < 0.99 else Vector3.RIGHT)
	for b in me.hand:
		if not b.falls or shown >= 8:
			continue
		var v := turn * b.vel
		var from := me.hand_pos()
		var t := (v.y + sqrt(maxf(v.y * v.y + 2.0 * SpellSim.GRAVITY * (from.y - 0.2), 0.0))) / SpellSim.GRAVITY
		var at := from + v * t
		if sim.bounds.has_point(Vector3(at.x, 1.0, at.z)):
			painter.mark(at, 0.55)
			shown += 1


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
	mage.holding = not me.hand.is_empty() or not me.waiting.is_empty()
	sounds.hold(me.heat_ratio(), mana, fire, delta)
	if _chill_ends > 0.0 and sim.time() >= _chill_ends:
		_chill_ends = -1.0
		if not me.hand.is_empty():
			sounds.play("chill_done", 1.0, -10.0)


func _update_screen(delta: float) -> void:
	_wind.w = lerpf(_wind.w, 0.0, 1.0 - exp(-3.2 * delta))
	RenderingServer.global_shader_parameter_set("blast_wind", _wind)
	impact.visible = _impact_left > 0
	_impact_left = maxi(_impact_left - 1, 0)

	hud.dash_ready = 1.0 - player._dash_rest / Player.DASH_REST
	RenderingServer.global_shader_parameter_set("open_view", Vector4(rig.follow.x, rig.columns_down, rig.follow.z, rig.open))
	hall.open = rig.open
	_glow.light_energy = 0.9 * rig.open
	hud.down = rig.low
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
