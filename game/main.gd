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

@export var impact_flashes := true

var sim := SpellSim.new()
var clock := SpellClock.new(sim)
var book := Spellbook.new()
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
var _show_stats := false
var _worst := 0.0
var _worst_shown := 0.0
var _stats_timer := 0.0

@onready var player: Player = $Player
@onready var mage: Mage = $Mage
@onready var lights: LightDirector = $Lights
@onready var fx: Fx = $Fx
@onready var painter: SpellPainter = $Spells
@onready var sounds: Sounds = $Sounds
@onready var rig: CameraRig = $CameraRig
@onready var hud: Hud = $Screen/Hud
@onready var page: BookPage = $Screen/Page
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
		book.load_saved()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hud.sim = sim
	hud.book = book
	page.book = book
	player.caster = me
	player.targets = sim.targets
	player.rig = rig
	player.mage = mage
	player.dashed.connect(_on_dash)
	player.setup(HallPlan.START)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_set_quality(quality)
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
			_set_quality(int(arg.trim_prefix("--quality=")))
		elif arg == "--stats":
			_show_stats = true
		elif arg == "--book":
			page.toggle()


func now() -> float:
	return _movie_time if OS.has_feature("movie") else (Time.get_ticks_usec() - _start_usec) / 1e6


# --- keys ------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not page.visible:
		player.look(event.relative)
	elif event is InputEventMouseButton and event.pressed and not page.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event.physical_keycode, event.ctrl_pressed)


func _key(key: Key, ctrl: bool) -> void:
	if page.visible and page.take_key(key):
		return
	var word := book.word_for(key)
	if key == KEY_TAB or (key == KEY_ESCAPE and page.visible):
		page.toggle()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if page.visible else Input.MOUSE_MODE_CAPTURED
	elif word >= 0:
		hud.pressed(word)
		clock.press(now(), _say.bind(word))
	elif key == KEY_SPACE:
		hud.let_go()
		clock.press(now(), _release)
	elif key == KEY_SHIFT:
		player.dash()
	elif key == KEY_Q or key == KEY_E:
		player.switch_target(-1.0 if key == KEY_Q else 1.0)
	elif key == KEY_R:
		player.toggle_lock()
	elif key >= KEY_1 and key <= KEY_5:
		_slot(key - KEY_1, ctrl)
	elif key == KEY_F1:
		_set_quality((quality + 1) % 3)
		hud.show_note("Quality: " + Quality.NAMES[quality], "F3 shows how fast it runs")
	elif key == KEY_F2:
		impact_flashes = not impact_flashes
		hud.show_note("Impact flashes " + ("on" if impact_flashes else "off"), "")
	elif key == KEY_F3:
		_show_stats = not _show_stats
	elif key == KEY_F4:
		hud.guides = not hud.guides
		hud.show_note("Guides " + ("on" if hud.guides else "off"), "")
	elif key == KEY_F11:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif key == KEY_ESCAPE:
		get_tree().quit()


func _slot(slot: int, keep: bool) -> void:
	if not keep:
		var s := book.spells[slot]
		play(s.spell, s.gaps, now())
	elif last_record == null or last_record.overheated:
		hud.show_note("Nothing to save", "Cast a spell that holds together first")
	else:
		book.keep(slot, last_record)
		hud.show_note("Saved on %d" % (slot + 1), last_record.title)


## Presses the keys of a written spell at the right moments.
func play(spell: String, gaps: Array, from: float) -> float:
	for i in spell.length():
		var word := Words.from_letter(spell[i])
		clock.press(from, func() -> void:
			hud.pressed(word)
			_say(word))
		from += gaps[i]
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
				_note(e.cast_id, "crack")
			elif e.type == "crack":
				_note(e.cast_id, "crack")
			fx.shards(e.pos)
			sounds.play_at("crack", e.pos, randf_range(0.9, 1.15), -4.0)
		"inner_crack":
			sounds.play("crack", 1.5, -14.0)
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
	if power > 2.5 and state == SpellBody.State.FIRE and absf(at.x) > 5.0:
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
		_:
			sounds.play_at("boom_big" if power > 3.0 else "boom_small", at, randf_range(0.94, 1.06) * (1.1 if power < 1.2 else 1.0), minf(-3.0 + power * 0.8, 4.0))
	if impact_flashes and power > 7.0 and sim.time() - _last_flash > 1.5:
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
	for id: int in records.keys():
		var r: CastRecord = records[id]
		if r.released < 0.0:
			continue
		var waited := sim.time() - r.released > RESULT_WAIT
		if not alive.has(id):
			if r.shown_power < 0.0 or r.power > r.shown_power + 0.5:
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
	for i in n:
		painter.paint(me.hand[i], me.hand_pos(), Basis(Vector3.UP, me.yaw) * _hold_offset(i, n), true, delta)
	for i in me.waiting.size():
		painter.paint(me.waiting[i], me.hand_pos(), Basis(Vector3.UP, me.yaw) * _hold_offset(i, me.waiting.size()), true, delta)
	var howl := 0.0
	var where := Vector3.ZERO
	for b in sim.world:
		var still := b.planted or b.orbits
		painter.paint(b, b.pos if still else b.pos + b.vel * b.tempo * ahead * (SpellSim.WHIRL_SPEED if b.is_whirl() else 1.0), Vector3.ZERO, false, delta)
		if b.is_whirl() and b.mana + 1.0 > howl:
			howl = b.mana + 1.0
			where = b.pos
	for d in dummies:
		if d.target.frozen > 0.0:
			painter.freeze(d.position, minf(d.target.frozen * 2.0, 1.0), d.target.index)
	_mark_landing()
	painter.finish()
	sounds.wind(where, howl, delta)
	for d in dummies:
		if d.burning > 0.0:
			lights.ask(d, d.position + Vector3(0, 1.4, 0.5), Fx.GLOW[1], minf(d.burning, 1.0) * 1.7, 4.8)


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


func _update_hold(delta: float) -> void:
	var mana := 0.0
	var fire := false
	for b in me.hand:
		mana += b.total_mana()
		fire = fire or b.mana_in(SpellBody.State.FIRE) > 0.0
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
	hud.lock_at = Vector2.INF
	if player.locked and player.target != null:
		var middle := player.target.pos + Vector3(0, 1.05, 0)
		if not rig.camera.is_position_behind(middle):
			hud.lock_at = rig.camera.unproject_position(middle)
			hud.lock_size = clampf(rig.camera.unproject_position(middle).distance_to(rig.camera.unproject_position(middle + rig.camera.global_basis.y * 1.2)), 14.0, 400.0)

	_worst = maxf(_worst, delta)
	_stats_timer += delta
	if _stats_timer > 0.5:
		_stats_timer = 0.0
		_worst_shown = _worst
		_worst = 0.0
		hud.stats = _stats_text() if _show_stats else ""


func _stats_text() -> String:
	var id := get_viewport().get_viewport_rid()
	return "%d fps, worst frame %.1f ms\ngraphics card %.1f ms, processor %.1f ms\n%d draw calls, %d magic things, spell lights: %d\nquality %s (F1)" % [
		Engine.get_frames_per_second(), _worst_shown * 1000.0,
		RenderingServer.viewport_get_measured_render_time_gpu(id),
		RenderingServer.viewport_get_measured_render_time_cpu(id) + RenderingServer.get_frame_setup_time_cpu(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		sim.world.size() + me.hand.size(), lights.active_count(), Quality.NAMES[quality]]


func _set_quality(level: int) -> void:
	quality = level
	Quality.apply(level, get_viewport(), lights)
