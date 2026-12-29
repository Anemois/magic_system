class_name Hud
extends Control
## The word tiles, the heat ribbon, the crosshair and the last result.

const INK := Color("130c26")
const PAPER := Color("f3e3bd")
const EMBER := Color("ff7a2e")
const RED := Color("ff3b2a")
const FROST := Color("66e6ef")
const DIM := Color(0.95, 0.89, 0.74, 0.62)
const TILE := Vector2(96, 56)
const GAP := 6.0
const COLUMNS := 6
const FAR_GAP := 16.0                       # before the column that is only for the lab

var record: CastRecord
var sim: SpellSim
var book: Spellbook
var lock_at := Vector2.INF                  # where the target you point at is on screen
var lock_size := 60.0
var dash_ready := 1.0
var down := 0.0                             # 1 when the camera is down to aim
var cursor := Vector2.ZERO
var aiming_high := false                    # holding the button without coming down
var draw_cursor := false                    # recordings have no real pointer
var guides := true
var walk_key := "Right"                     # which mouse button walks
var shoot_key := "left"
var stats := ""

var _press: Array[float] = []               # one per tile
var _space := 0.0
var _callouts: Array[Dictionary] = []
var _reactions: Array[Dictionary] = []
var _title := ""
var _detail := ""
var _good := false
var _shown := 0.0
var _hint := 14.0
var _tiles_seen := 1.0
var _display: Font = load("res://fonts/GrenzeGotisch-Bold.woff2")
var _text: Font = load("res://fonts/Grenze-Medium.woff2")
var _pointer: Texture2D = load("res://ui/cursor.png")


func _ready() -> void:
	_press.resize(Words.COUNT)
	_press.fill(0.0)


func pressed(word: int) -> void:
	_press[book.words.find(word)] = 1.0


func let_go() -> void:
	_space = 1.0


## The spoken word appears beside the hands for a moment.
func call_out(word: String, at: Vector2, color: Color) -> void:
	for c in _callouts:
		c.age = maxf(c.age, 0.30)
		c.slot += 1
	_callouts.append({text = word, at = at, color = color, age = 0.0, slot = 0, rise = 0.0, lean = randf_range(-0.08, 0.05)})


## The name of a reaction, where it happened. Gold the first time you see it.
func react(name: String, at: Vector2, is_new: bool) -> void:
	for x in _reactions:
		if x.text == name and x.age < 0.45:
			return                                  # a swarm says it once
	if _reactions.size() > 5:
		_reactions.pop_front()
	_reactions.append({text = name, at = at, age = 0.0, new = is_new, stay = 2.2 if is_new else 1.0})


func show_result(r: CastRecord) -> void:
	_title = r.headline()
	_detail = r.detail()
	_good = r.hits.size() > 0
	_shown = 0.001


func show_note(title: String, detail: String) -> void:
	_title = title
	_detail = detail
	_good = true
	_shown = 0.001


func hide_hint() -> void:
	_hint = minf(_hint, 0.6)


func _process(delta: float) -> void:
	for i in _press.size():
		_press[i] = move_toward(_press[i], 0.0, delta * 6.0)
	_space = move_toward(_space, 0.0, delta * 6.0)
	for c in _callouts:
		c.age += delta
		c.rise = lerpf(c.rise, c.slot * 50.0, 1.0 - exp(-24.0 * delta))
	_callouts = _callouts.filter(func(c: Dictionary) -> bool: return c.age < 0.62)
	for x in _reactions:
		x.age += delta
	_reactions = _reactions.filter(func(x: Dictionary) -> bool: return x.age < x.stay)
	if _shown > 0.0:
		_shown += delta
	_hint = maxf(_hint - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	_draw_lock()
	_draw_crosshair()
	_draw_reactions()
	_draw_callouts()
	_draw_tiles()
	if guides:
		_draw_ribbon()
	_draw_result()
	if _hint > 0.0:
		var a := clampf(_hint, 0.0, 1.0)
		var y := 64.0
		for line: String in _hints():
			_label(_text, Vector2(size.x - 64, y), line, 27, Color(PAPER, a), 1)
			y += 36.0
	if stats != "":
		var y := 230.0
		for line in stats.split("\n"):
			_label(_text, Vector2(size.x - 64, y), line, 22, PAPER, 1)
			y += 27.0
	if draw_cursor and down < 0.3:
		draw_texture(_pointer, cursor - Vector2(24, 24))


func _hints() -> Array[String]:
	var fireball := ""
	for w: int in [Words.Id.GATHER, Words.Id.KINDLE, Words.Id.SHELL, Words.Id.PUSH]:
		fireball += book.label_for(w) + " "
	return ["%s click walks there. %s dashes to the pointer" % [walk_key, Spellbook.key_label(book.actions.dash)],
		"%sis a fireball. Hold %s click to aim, let go to shoot" % [fireball, shoot_key],
		"%s opens the spellbook. Esc opens the settings" % Spellbook.key_label(book.actions.book)]


func _draw_reactions() -> void:
	for x in _reactions:
		var pop := 1.0 + 0.6 * pow(maxf(1.0 - x.age * 7.0, 0.0), 2.0)
		var fade := 1.0 - smoothstep(x.stay - 0.35, x.stay, x.age)
		var font_size := 44 if x.new else 34
		var hue := Color("ffd24a") if x.new else Color("e9dcff")
		var w := _display.get_string_size(x.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_set_transform(x.at + Vector2(0, -34.0 * minf(x.age * 2.0, 1.0)), 0.0, Vector2.ONE * pop)
		draw_string_outline(_display, Vector2(-w / 2.0, 0), x.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 12, Color(INK, fade))
		draw_string(_display, Vector2(-w / 2.0, 0), x.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(hue, fade))
		if x.new:
			_label(_text, Vector2(0, 26), "New in your spellbook", 22, Color(PAPER, fade), 0)
	draw_set_transform(Vector2.ZERO)


## Brass corners around the target you point at.
func _draw_lock() -> void:
	if lock_at == Vector2.INF:
		return
	var r := lock_size
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p := lock_at + corner * Vector2(r * 0.62, r)
		var arm := maxf(r * 0.22, 7.0)
		var line := PackedVector2Array([p - Vector2(corner.x * arm, 0), p, p - Vector2(0, corner.y * arm)])
		draw_polyline(line, Color(INK, 0.8), 6.0, true)
		draw_polyline(line, Color("ffc766"), 2.6, true)


## Only while aiming. The ring fills as the spell in your hands gets closer to
## cracking, so you can see how long you may keep aiming.
func _draw_crosshair() -> void:
	if down < 0.5 and not aiming_high:
		return
	var a := smoothstep(0.5, 1.0, down) if not aiming_high else 1.0
	var at := size / 2.0 if not aiming_high else cursor
	var most := 0.0
	for b in sim.casters[0].hand:
		most = maxf(most, b.stress() if b.is_shell else 0.0)
	draw_circle(at, 4.6, Color(INK, 0.85 * a))
	draw_circle(at, 2.6, Color(Color("ffe2a6"), a))
	var r := lerpf(44.0, 25.0, a)
	draw_arc(at, r, 0.0, TAU, 48, Color(INK, 0.55 * a), 5.0, true)
	draw_arc(at, r, 0.0, TAU, 48, Color(PAPER, 0.45 * a), 1.6, true)
	if most > 0.02:
		var hue := EMBER.lerp(RED, smoothstep(0.5, 0.9, most))
		draw_arc(at, r, -PI / 2.0, -PI / 2.0 + TAU * minf(most, 1.0), 48, Color(hue, a), 4.6, true)


func _draw_callouts() -> void:
	for c in _callouts:
		var t: float = c.age / 0.62
		var pop := 1.0 + 0.45 * pow(maxf(1.0 - t * 5.0, 0.0), 2.0)
		var fade := 1.0 - smoothstep(0.55, 1.0, t)
		var font_size := 54
		var w := _display.get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_set_transform(c.at + Vector2(0, -26.0 - 30.0 * (1.0 - pow(1.0 - t, 2.0)) - c.rise), c.lean, Vector2.ONE * pop)
		draw_string_outline(_display, Vector2(-w / 2.0, 0), c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 14, Color(INK, fade))
		draw_string(_display, Vector2(-w / 2.0, 0), c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(c.color, fade))
	draw_set_transform(Vector2.ZERO)


## The tiles sit on the screen the way the keys sit on the keyboard.
func _draw_tiles() -> void:
	var from := Vector2(44.0, size.y - 40.0 - 4.0 * TILE.y - 3.0 * GAP)
	# See-through while you point at the floor behind them
	var behind := down < 0.5 and Rect2(from, Vector2(COLUMNS * (TILE.x + GAP) + 50.0, 4.0 * (TILE.y + GAP))).grow(14.0).has_point(cursor)
	_tiles_seen = move_toward(_tiles_seen, 0.28 if behind else 1.0, get_process_delta_time() * 6.0)
	var see := Color(1, 1, 1, _tiles_seen)
	for i in Words.COUNT:
		var row := i / COLUMNS
		var far := i % COLUMNS == COLUMNS - 1
		var at := from + Vector2((i % COLUMNS) * (TILE.x + GAP) + row * 9.0 + (FAR_GAP if far else 0.0), row * (TILE.y + GAP))
		var word: int = book.words[i]
		var hue := Words.COLORS[word]
		var risky := guides and _would_burst(word)
		var face := Color("33264a").lerp(hue, 0.10) if not far else Color("2a2140")
		if risky:
			face = Color("251c38")
		face = face.lerp(hue, _press[i])
		_slab(Rect2(at + Vector2(0, 6), TILE), INK * see)
		var r := Rect2(at + Vector2(0, _press[i] * 5.0), TILE)
		_slab(r, face * see)
		draw_rect(Rect2(r.position + Vector2(9, TILE.y - 9), Vector2(TILE.x - 20, 3)), Color(hue, 0.25 if risky else 0.95) * see)
		var ink := Color(INK if _press[i] > 0.5 else PAPER, 0.34 if risky else 1.0)      # dim means "too soon"
		_label(_display, r.position + Vector2(TILE.x / 2.0 + 4.0, 41), Words.NAMES[word], 28, ink * see, 0, false)
		if far and row == 0:
			_label(_text, at + Vector2(TILE.x / 2.0, -9), "Lab only", 19, DIM * see, 0)
		_label(_text, r.position + Vector2(9, 20), Spellbook.key_label(book.keys[i]), 21, (Color(hue.lerp(Color.WHITE, 0.3), 0.4 if risky else 1.0) if _press[i] < 0.5 else INK) * see, -1, false)


func _would_burst(word: int) -> bool:
	return sim != null and sim.casters[0].heat + sim.cost(word) > sim.casters[0].limit()


## Heat over time, with each word where it was said. This is the spell's score.
func _draw_ribbon() -> void:
	var area := Rect2(size.x - 48.0 - 600.0, size.y - 40.0 - 156.0, 600.0, 156.0)
	_draw_hand_line(Vector2(area.position.x, area.position.y - 16.0))
	if record == null or record.words.is_empty():
		return
	_slab(area, Color(INK, 0.80))
	var end := record.released - record.started if record.released >= 0.0 else sim.time() - record.started
	var span := 3.6
	var from := maxf(0.0, end - span + 0.25)
	var x_of := func(s: float) -> float: return area.position.x + 78.0 + (s - from) / span * (area.size.x - 104.0)
	var low := area.end.y - 16.0
	var high := area.position.y + 62.0
	var top := sim.casters[0].limit() / float(SpellSim.HEAT_LIMIT) if record.released < 0.0 else 1.0
	var y_of := func(h: float) -> float: return low - minf(h, 1.12) * (low - high)
	draw_dashed_line(Vector2(area.position.x + 78, y_of.call(1.0)), Vector2(area.end.x - 26, y_of.call(1.0)), Color(RED, 0.9), 2.0, 9.0)
	_label(_text, Vector2(area.position.x + 66, y_of.call(1.0) + 7), "Limit" if top <= 1.0 else "+%d%%" % roundi((top - 1.0) * 100.0), 20, RED, 1, false)
	_label(_text, Vector2(area.position.x + 66, low + 3), "Heat", 20, DIM, 1, false)
	var last := -100.0
	var step := 0
	for w in record.words:
		if w.at < from:
			continue
		var x: float = x_of.call(w.at)
		if w.word == Words.Id.CHILL:
			var x2: float = x_of.call(w.at + 0.17)
			draw_rect(Rect2(x, high - 6.0, x2 - x, low - high + 6.0), Color(FROST, 0.24))
		step = 1 - step if x - last < 62.0 else 0       # neighbours take turns on two lines
		last = x
		_label(_text, Vector2(x, area.position.y + 24 + step * 22), Words.NAMES[w.word], 21, Words.COLORS[w.word], 0, false)
	var line := PackedVector2Array()
	var colors := PackedColorArray()
	for p in record.heat_line:
		if p.x >= from:
			line.append(Vector2(x_of.call(p.x), y_of.call(p.y)))
			colors.append(EMBER.lerp(RED, smoothstep(0.7, 1.0, p.y)))
	if line.size() > 1:
		draw_polyline_colors(line, colors, 4.0, true)
		draw_circle(line[-1], 6.0, colors[-1])


## Above the ribbon: what is in your hands, and whether you can dash.
func _draw_hand_line(at: Vector2) -> void:
	var c := sim.casters[0]
	var text := ""
	if not c.hand.is_empty():
		text = CastRecord.name_of(c.hand)
		var most := 0.0
		for b in c.hand:
			most = maxf(most, b.stress() if b.is_shell else 0.0)
		if most > 0.55:
			text += ", about to crack" if most > 0.8 else ", straining"
	if text != "":
		_label(_display, at, text, 38, PAPER, -1)
	if dash_ready < 1.0:
		draw_rect(Rect2(size.x / 2.0 - 50.0, size.y - 40.0, 100.0, 7.0), Color(INK, 0.8))
		draw_rect(Rect2(size.x / 2.0 - 48.0, size.y - 38.0, 96.0 * dash_ready, 3.0), Color("cbb8ff"))


func _draw_result() -> void:
	if _shown <= 0.0 or _shown > 5.0:
		return
	var slide := 1.0 - pow(1.0 - clampf(_shown / 0.18, 0.0, 1.0), 3.0)
	var a := slide * (1.0 - smoothstep(4.4, 5.0, _shown))
	var at := Vector2(52.0 - 40.0 * (1.0 - slide), 100.0)
	draw_string_outline(_display, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 78, 17, Color(INK, a))
	draw_string(_display, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 78, Color(Color("ffb24a") if _good else Color("ff6a4d"), a))
	_label(_text, at + Vector2(4, 42), _detail, 30, Color(PAPER, a), -1)


## A slightly uneven panel, as if cut from paper.
func _slab(r: Rect2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		r.position + Vector2(5, 0), r.position + Vector2(r.size.x - 9, 2), r.position + Vector2(r.size.x, 9),
		r.end - Vector2(2, 7), r.end - Vector2(11, 0), r.position + Vector2(8, r.size.y - 2),
		r.position + Vector2(0, r.size.y - 11), r.position + Vector2(1, 6)]), color)


## side: -1 starts at the point, 0 is centred on it, 1 ends at it.
func _label(font: Font, at: Vector2, text: String, font_size: int, color: Color, side := -1, outlined := true) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	at.x -= w * (side + 1) / 2.0
	if outlined:
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 9, Color(INK, color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
