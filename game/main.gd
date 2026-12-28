extends Node3D
## Connects the parts: keys go into the rules, and what the rules report is
## passed on to the mage, lights, effects, sounds and screen.

const KEYS := {
	KEY_A: SpellSim.Word.GATHER, KEY_S: SpellSim.Word.CHILL, KEY_D: SpellSim.Word.KINDLE,
	KEY_F: SpellSim.Word.SHELL, KEY_J: SpellSim.Word.PUSH, KEY_K: SpellSim.Word.SPLIT,
}
const WORD_COLORS: Array[Color] = [Color("7fb8ff"), Color("7ff0f0"), Color("ffb13d"), Color("d9f1ff"), Color("ffe08a"), Color("ff9d6b")]
const AIM_LIMIT := 0.42
const RECOVERY := 0.45                      # seconds without casting after a spell bursts in hand

## Example casts: letters are G C K S P X, gaps are seconds before the next word.
const EXAMPLES := {
	"fireball": ["GKSP", [0.4, 0.3, 0.3, 0.25]],
	"beginner": ["GGGKSSSP", [0.5, 0.5, 0.5, 0.15, 0.3, 0.3, 0.3, 0.2]],
	"expert": ["GCGCGCKSSSP", [0.08, 0.22, 0.08, 0.22, 0.08, 0.22, 0.15, 0.3, 0.3, 0.3, 0.2]],
	"swarm": ["GKGSSPXX", [0.5, 0.35, 0.35, 0.3, 0.3, 0.3, 0.3, 0.25]],
	"masher": ["GGGKSSSP", [0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12]],
}
const LETTERS := {"G": 0, "C": 1, "K": 2, "S": 3, "P": 4, "X": 5}

@export var impact_flashes := true

var sim := SpellSim.new()
var clock := SpellClock.new(sim)
var record: CastRecord
var records := {}
var aim := 0.0
var quality := 1

var _views: Array[SpellView] = []
var _start_usec := 0
var _next_cast := 1
var _blocked_until := 0.0
var _chill_ends := -1.0
var _wind := Vector4.ZERO
var _impact_left := 0
var _show_stats := false
var _worst := 0.0
var _worst_shown := 0.0
var _stats_timer := 0.0
var _aim_marks := Node3D.new()
var _aim_material: StandardMaterial3D

@onready var mage: Mage = $Mage
@onready var lights: LightDirector = $Lights
@onready var effects: EffectPool = $Effects
@onready var sounds: Sounds = $Sounds
@onready var rig: CameraRig = $CameraRig
@onready var hud: Hud = $Screen/Hud
@onready var impact: ColorRect = $Screen/Impact
@onready var dummies: Array[Dummy] = [$DummyLeft, $DummyMiddle, $DummyRight]


func _ready() -> void:
	sim.walls_burst = true
	sim.bounds = Rect2(-170, -40, 1050, 420)
	for i in dummies.size():
		dummies[i].position = Space.to_3d(sim.targets[i], 0.0)
	var scene: PackedScene = load("res://game/spell.tscn")
	for i in 40:
		var v: SpellView = scene.instantiate()
		$Spells.add_child(v)
		_views.append(v)
	_make_aim_marks()
	hud.sim = sim
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_set_quality(quality)
	effects.warm_up(Vector3(0, 0.6, -15.0))
	_start_usec = Time.get_ticks_usec()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--play="):
			_queue_examples(arg.trim_prefix("--play=").split(","))
		elif arg.begins_with("--quality="):
			_set_quality(int(arg.trim_prefix("--quality=")))
		elif arg.begins_with("--aim="):
			aim = clampf(float(arg.trim_prefix("--aim=")), -AIM_LIMIT, AIM_LIMIT)
		elif arg == "--stats":
			_show_stats = true


func now() -> float:
	return (Time.get_ticks_usec() - _start_usec) / 1e6 if not OS.has_feature("movie") else _movie_time


var _movie_time := 0.0


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var half := get_viewport().get_visible_rect().size.x / 2.0
		aim = clampf((event.position.x - half) / half, -1.0, 1.0) * AIM_LIMIT
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode
		if KEYS.has(key):
			var word: SpellSim.Word = KEYS[key]
			hud.pressed(word)
			clock.press(now(), _say.bind(word))
		elif key == KEY_SPACE:
			hud.pressed(6)
			clock.press(now(), _release)
		elif key >= KEY_1 and key <= KEY_5:
			_example(EXAMPLES.keys()[key - KEY_1], now())
		elif key == KEY_TAB:
			hud.guides = not hud.guides
		elif key == KEY_F1:
			_set_quality((quality + 1) % 3)
			hud.show_note("Quality: " + Quality.NAMES[quality], "F3 shows how fast it runs")
		elif key == KEY_F2:
			impact_flashes = not impact_flashes
			hud.show_note("Impact flashes " + ("on" if impact_flashes else "off"), "")
		elif key == KEY_F3:
			_show_stats = not _show_stats
		elif key == KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif key == KEY_ESCAPE:
			get_tree().quit()


func _example(name: String, from: float) -> float:
	var spell: String = EXAMPLES[name][0]
	var gaps: Array = EXAMPLES[name][1]
	for i in spell.length():
		var word: int = LETTERS[spell[i]]
		clock.press(from, _say.bind(word))
		from += gaps[i]
	clock.press(from, _release)
	return from


func _queue_examples(names: PackedStringArray) -> void:
	hud.hide_hint()
	var at := 0.8
	for n in names:
		at = _example(n, at) + 2.6


# --- into the rules --------------------------------------------------------

func _say(word: SpellSim.Word) -> void:
	if sim.time() < _blocked_until:
		return
	hud.hide_hint()
	if record == null or record.released >= 0.0:
		if word != SpellSim.Word.GATHER:
			return                               # there is nothing in your hands yet
		record = CastRecord.new()
		record.id = _next_cast
		_next_cast += 1
		record.started = sim.time()
		records[record.id] = record
		hud.record = record
		sim.cast_id = record.id
	record.words.append({word = word, at = sim.time() - record.started})
	record.heat_line.append(Vector2(sim.time() - record.started, sim.heat_ratio()))
	sim.say(word)
	record.heat_line.append(Vector2(sim.time() - record.started, sim.heat_ratio()))
	if word == SpellSim.Word.CHILL:
		_chill_ends = sim.time() + 0.17
	if sim.must_drop():
		_release()
		_blocked_until = sim.time() + RECOVERY


func _release() -> void:
	if record == null or record.released >= 0.0:
		return
	record.released = sim.time()
	sim.release(aim)


# --- out of the rules ------------------------------------------------------

func _process(delta: float) -> void:
	_movie_time += delta
	clock.advance(now())
	if sim.must_drop():
		_release()
	for e in sim.events:
		_show(e)
	sim.events.clear()

	if record != null and record.released < 0.0:
		record.heat_line.append(Vector2(sim.time() - record.started, sim.heat_ratio()))
		if sim.hand.is_empty() and sim.time() - record.started - record.words[-1].at > 1.0:
			_release()                           # everything leaked away

	_follow_spells(delta)
	_finish_casts()
	_update_hold(delta)
	_update_screen(delta)


func _show(e: Dictionary) -> void:
	var center := Space.to_3d(SpellSim.HAND)
	match e.type:
		"word":
			_show_word(e.word, center)
		"release":
			mage.throw()
			sounds.play("throw", randf_range(0.95, 1.05), -5.0)
			rig.punch_zoom(3.5)
			rig.kick(Vector3(0, 0.05, -1.3))
		"overheat":
			record.overheated = true
			record.shocked = e.shocked
			mage.recoil()
			sounds.play("crack", 0.8, 0.0)
		"snuffed":
			record.notes["snuffed"] = true
			effects.play("fizzle", center)
			sounds.play("fizzle")
		"faded":
			_note(e.cast_id, "fire_faded" if e.hot else "mana_faded")
			effects.play("fizzle", center if e.held else Space.to_3d(e.pos), 0.8)
			sounds.play("fizzle", 1.0, -6.0)
		"starved":
			_note(e.cast_id, "starved")
		"gone":
			_note(e.cast_id, "flew_past")
		"crack", "impact":
			var at := center if e.in_hand else Space.to_3d(e.pos)
			if e.type == "crack":
				_note(e.cast_id, "crack")
			effects.play("shards", at)
			sounds.play_at("crack", at, randf_range(0.9, 1.15), -4.0)
		"inner_crack":
			sounds.play("crack", 1.5, -14.0)
		"blast":
			_show_blast(e)


func _show_word(word: SpellSim.Word, center: Vector3) -> void:
	mage.react(word)
	hud.call_out(SpellSim.WORD_NAMES[word], rig.camera.unproject_position(center + Vector3(0.75, 0.42, 0)), WORD_COLORS[word])
	var held := sim.hand.size()
	match word:
		SpellSim.Word.GATHER:
			effects.play("gather", center)
			sounds.play("gather", 0.94 + 0.07 * held, -3.0)
			lights.burst(center, Color(0.35, 0.62, 1.0), 1.6, 5.0, 0.25)
		SpellSim.Word.CHILL:
			effects.play("chill", center)
			sounds.play("chill", 1.0, -4.0)
			mage.frost = 1.0
			lights.burst(center, Color(0.4, 1.0, 1.0), 2.4, 6.0, 0.24)
		SpellSim.Word.KINDLE:
			effects.play("ignite", center)
			sounds.play("kindle", randf_range(0.96, 1.05), -3.0)
			lights.burst(center, Color(1.0, 0.55, 0.2), 4.5, 9.0, 0.35)
			rig.shake(0.12)
		SpellSim.Word.SHELL:
			effects.play("snap", center)
			var depth := sim.hand[0].shell_depth() if not sim.hand.is_empty() else 1
			sounds.play("shell", 0.88 + 0.12 * depth, -7.0)
			lights.burst(center, Color(0.65, 0.9, 1.0), 1.4, 4.5, 0.16)
		SpellSim.Word.PUSH:
			sounds.play("push", 1.0, -3.0)
			rig.kick(Vector3(0, 0, 0.55))
		SpellSim.Word.SPLIT:
			effects.play("snap", center, 1.4)
			sounds.play("split", 0.9 + 0.05 * held, -7.0)


func _show_blast(e: Dictionary) -> void:
	var at := Space.to_3d(e.pos)
	var power: float = e.power
	var size := 0.55 + 0.42 * sqrt(power)
	effects.play("explosion", at, size, clampf(0.45 + power * 0.1, 0.5, 1.0))
	effects.play("scorch", Vector3(at.x, 0.02 + randf() * 0.01, at.z), 0.5 + size * 0.55)
	if power > 2.5:
		effects.play("pages", at + Vector3(0, 0.4, 0), 1.0, clampf(power / 7.0, 0.3, 1.0))
	var glare := 0.62 if at.distance_to(rig.camera.global_position) < 7.0 else 1.0
	lights.burst(at + Vector3(0, 0.3, 0.3), Color(1.0, 0.62, 0.28), (5.0 + 2.4 * sqrt(power)) * glare, 8.0 + 2.4 * sqrt(power), 0.55 + 0.05 * power)
	var near := clampf(1.0 - at.distance_to(rig.camera.global_position) / 26.0, 0.15, 1.0)
	rig.shake(near * (0.30 + 0.13 * sqrt(power)))
	var push := (rig.camera.global_position - at).normalized()
	rig.kick(rig.global_basis.inverse() * push * (0.5 + 0.42 * sqrt(power)) * near)
	_wind = Vector4(at.x, at.y, at.z, 0.35 + 0.13 * power)
	sounds.play_at("boom_big" if power > 3.0 else "boom_small", at, randf_range(0.94, 1.06) * (1.1 if power < 1.2 else 1.0), minf(-3.0 + power * 0.8, 4.0))
	if impact_flashes and power > 5.0:
		_impact_left = 2
		impact.material.set_shader_parameter("focus", rig.camera.unproject_position(at) / get_viewport().get_visible_rect().size)

	var r: CastRecord = records.get(e.cast_id)
	for i: int in e.hit:
		dummies[i].hit(power, at)
		sounds.play_at("clank", dummies[i].position + Vector3.UP * 1.6, randf_range(0.85, 1.2), -4.0)
		if r != null:
			r.hits[i] = true
			r.power += power
	if e.burned:
		mage.recoil()
		if r != null:
			r.burned = true


func _note(cast: int, what: String) -> void:
	if records.has(cast):
		records[cast].notes[what] = true


func _finish_casts() -> void:
	for id: int in records.keys():
		var r: CastRecord = records[id]
		if r.released < 0.0:
			continue
		var flying := false
		for b in sim.world:
			if b.cast_id == id:
				flying = true
				break
		if not flying:
			hud.show_result(r)
			records.erase(id)


# --- pictures --------------------------------------------------------------

func _follow_spells(delta: float) -> void:
	var ahead := clampf(now() - clock._skipped - sim.time(), 0.0, SpellSim.DT)
	var seen := {}
	var n := sim.hand.size()
	for i in n:
		var b := sim.hand[i]
		seen[b.id] = true
		_view_for(b, _hold_offset(i, n)).follow(b, Space.to_3d(SpellSim.HAND), _hold_offset(i, n), true, delta, lights)
	for b in sim.world:
		seen[b.id] = true
		_view_for(b, Vector3.ZERO).follow(b, Space.to_3d(b.pos + b.vel * ahead), Vector3.ZERO, false, delta, lights)
	for v in _views:
		if v.body_id != 0 and not seen.has(v.body_id):
			v.leave(record != null and record.released < 0.0 and v.position.distance_to(Space.to_3d(SpellSim.HAND)) < 1.5)
	for d in dummies:
		if d.burning > 0.0:
			lights.ask(d, d.position + Vector3(0, 1.4, 0.5), SpellView.FIRE, minf(d.burning, 1.0) * 1.7, 4.8)


func _view_for(b: SpellBody, offset: Vector3) -> SpellView:
	for v in _views:
		if v.body_id == b.id:
			return v
	var at := Space.to_3d(SpellSim.HAND) if sim.hand.has(b) else Space.to_3d(b.pos)
	for v in _views:
		if v.is_free():
			v.begin(b, at, offset)
			return v
	var last := _views[-1]
	last.begin(b, at, offset)
	return last


## Several things in hand: loose motes circle, sealed ones line up.
func _hold_offset(i: int, n: int) -> Vector3:
	if n <= 1:
		return Vector3.ZERO
	if sim.hand[0].is_shell:
		var x := i - (n - 1) / 2.0
		return Vector3(x * 0.42, 0.10 - absf(x) * absf(x) * 0.05, 0.0)
	var a := sim.time() * 3.4 + TAU * i / n
	return Vector3(cos(a) * 0.27, sin(a * 1.0) * 0.17, sin(a) * 0.20)


## Three small darts on the floor point where the spell will go.
func _make_aim_marks() -> void:
	var dart := PrismMesh.new()
	dart.size = Vector3(0.20, 0.26, 0.01)
	_aim_material = StandardMaterial3D.new()
	_aim_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_aim_material.albedo_color = Color(1.5, 1.25, 0.8, 0.0)
	dart.material = _aim_material
	for i in 3:
		var m := MeshInstance3D.new()
		m.mesh = dart
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = Vector3(0.0, 0.03, -1.9 - i * 0.75)
		m.rotation.x = -PI / 2.0
		_aim_marks.add_child(m)
	add_child(_aim_marks)


func _update_hold(delta: float) -> void:
	var mana := 0.0
	var fire := false
	for b in sim.hand:
		mana += b.total_mana()
		fire = fire or b.burning_mana() > 0.0
	mage.heat = sim.heat_ratio()
	mage.holding = not sim.hand.is_empty()
	_aim_marks.rotation.y = -aim
	_aim_material.albedo_color.a = move_toward(_aim_material.albedo_color.a, 0.75 if mage.holding else 0.0, delta * 4.0)
	mage.rotation.y = lerp_angle(mage.rotation.y, -aim * 0.5, 1.0 - exp(-10.0 * delta))
	rig.rotation.y = lerp_angle(rig.rotation.y, -aim * 0.8, 1.0 - exp(-10.0 * delta))
	sounds.hold(sim.heat_ratio(), mana, fire, delta)
	if _chill_ends > 0.0 and sim.time() >= _chill_ends:
		_chill_ends = -1.0
		if not sim.hand.is_empty():
			sounds.play("chill_done", 1.0, -10.0)


func _update_screen(delta: float) -> void:
	_wind.w = lerpf(_wind.w, 0.0, 1.0 - exp(-3.2 * delta))
	RenderingServer.global_shader_parameter_set("blast_wind", _wind)
	impact.visible = _impact_left > 0
	_impact_left = maxi(_impact_left - 1, 0)

	_worst = maxf(_worst, delta)
	_stats_timer += delta
	if _stats_timer > 0.5:
		_stats_timer = 0.0
		_worst_shown = _worst
		_worst = 0.0
		hud.stats = _stats_text() if _show_stats else ""


func _stats_text() -> String:
	var id := get_viewport().get_viewport_rid()
	return "%d fps, worst frame %.1f ms\ngraphics card %.1f ms, processor %.1f ms\n%d draw calls, spell lights: %d\nquality %s (F1)" % [
		Engine.get_frames_per_second(), _worst_shown * 1000.0,
		RenderingServer.viewport_get_measured_render_time_gpu(id),
		RenderingServer.viewport_get_measured_render_time_cpu(id) + RenderingServer.get_frame_setup_time_cpu(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		lights.active_count(), Quality.NAMES[quality]]


func _set_quality(level: int) -> void:
	quality = level
	Quality.apply(level, get_viewport(), lights, $CameraRig/Camera/InkLines)
