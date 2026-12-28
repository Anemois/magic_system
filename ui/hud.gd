class_name Hud
extends Control
## The word keys, the heat ribbon and the result of the last cast.

const INK := Color("130c26")
const PAPER := Color("f3e3bd")
const EMBER := Color("ff7a2e")
const RED := Color("ff3b2a")
const FROST := Color("66e6ef")
const DIM := Color(0.95, 0.89, 0.74, 0.62)
const WORD_KEYS: Array[String] = ["A", "S", "D", "F", "J", "K"]
const HINTS: Array[String] = ["adds mana", "cools it", "lights it", "seals it", "throws it", "halves it"]

var record: CastRecord
var sim: SpellSim
var guides := true
var stats := ""
var quality_name := ""

var _press: Array[float] = [0, 0, 0, 0, 0, 0, 0]
var _callouts: Array[Dictionary] = []
var _title := ""
var _detail := ""
var _good := false
var _shown := 0.0
var _hint := 9.0
var _display: Font = load("res://fonts/GrenzeGotisch-Bold.woff2")
var _text: Font = load("res://fonts/Grenze-Medium.woff2")


func pressed(index: int) -> void:
	_press[index] = 1.0


## The spoken word appears beside the hands for a moment.
func call_out(word: String, at: Vector2, color: Color) -> void:
	for c in _callouts:
		c.age = maxf(c.age, 0.30)
		c.slot += 1
	_callouts.append({text = word, at = at, color = color, age = 0.0, slot = 0, rise = 0.0, lean = randf_range(-0.08, 0.05)})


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
	for c in _callouts:
		c.age += delta
		c.rise = lerpf(c.rise, c.slot * 50.0, 1.0 - exp(-24.0 * delta))
	_callouts = _callouts.filter(func(c: Dictionary) -> bool: return c.age < 0.62)
	if _shown > 0.0:
		_shown += delta
	_hint = maxf(_hint - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	_draw_callouts()
	_draw_keys()
	if guides:
		_draw_ribbon()
	_draw_result()
	if _hint > 0.0:
		var a := clampf(_hint, 0.0, 1.0)
		_label(_text, Vector2(size.x - 64, 64), "Aim with the mouse. Cast with the keys, then press Space.", 28, Color(PAPER, a), 1)
		_label(_text, Vector2(size.x - 64, 102), "1 to 5 play examples", 24, Color(DIM, a * 0.8), 1)
	if stats != "":
		var y := 170.0
		for line in stats.split("\n"):
			_label(_text, Vector2(size.x - 64, y), line, 22, PAPER, 1)
			y += 27.0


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


func _draw_keys() -> void:
	var tile := Vector2(136, 86)
	var gap := 14.0
	var total := tile.x * 6 + gap * 6 + 190.0
	var x := (size.x - total) / 2.0
	var y := size.y - tile.y - 34.0
	for i in 7:
		var space := i == 6
		var w := 190.0 if space else tile.x
		var drop := _press[i] * 6.0
		var r := Rect2(x, y + drop, w, tile.y)
		var risky := not space and guides and _would_burst(i)
		var face := PAPER.lerp(Color.WHITE, _press[i])
		if risky:
			face = Color("5b4566").lerp(Color("e9a58c"), _press[i])   # dim means "too soon"
		_slab(Rect2(x, y + 8, w, tile.y), INK)
		_slab(r, face)
		var name := "Release" if space else SpellSim.WORD_NAMES[i]
		var key := "Space" if space else WORD_KEYS[i]
		_label(_display, r.position + Vector2(w / 2.0, 41), name, 39, INK if not risky else Color(PAPER, 0.55), 0, false)
		_label(_text, r.position + Vector2(w / 2.0, 71), key + "  " + ("lets go" if space else HINTS[i]), 23, Color(INK, 0.78) if not risky else Color(PAPER, 0.42), 0, false)
		x += w + gap


func _would_burst(word: int) -> bool:
	if sim == null or word == SpellSim.Word.CHILL:
		return false
	var next := sim.heat + SpellSim.HEAT_ADD[word]
	if sim.chill > SpellSim.CHILL_FORGIVE and not sim.hand.is_empty():
		next += SpellSim.HEAT_SHOCK
	return next > SpellSim.HEAT_LIMIT


## Heat over time, with each word where it was said. This is the spell's score.
func _draw_ribbon() -> void:
	if record == null or record.words.is_empty():
		return
	var area := Rect2(size.x - 64.0 - 700.0, size.y - 290.0, 700.0, 126.0)
	_slab(area, Color(INK, 0.80))
	var end := record.released - record.started if record.released >= 0.0 else sim.time() - record.started
	var span := 3.6
	var from := maxf(0.0, end - span + 0.25)
	var x_of := func(s: float) -> float: return area.position.x + 78.0 + (s - from) / span * (area.size.x - 104.0)
	var low := area.end.y - 16.0
	var high := area.position.y + 42.0
	var y_of := func(h: float) -> float: return low - minf(h, 1.12) * (low - high)
	draw_dashed_line(Vector2(area.position.x + 78, y_of.call(1.0)), Vector2(area.end.x - 26, y_of.call(1.0)), Color(RED, 0.9), 2.0, 9.0)
	_label(_text, Vector2(area.position.x + 66, y_of.call(1.0) + 7), "Limit", 20, RED, 1, false)
	_label(_text, Vector2(area.position.x + 66, low + 3), "Heat", 20, DIM, 1, false)
	for w in record.words:
		if w.at < from:
			continue
		var x: float = x_of.call(w.at)
		if w.word == SpellSim.Word.CHILL:
			var x2: float = x_of.call(w.at + 0.17)
			draw_rect(Rect2(x, high - 6.0, x2 - x, low - high + 6.0), Color(FROST, 0.24))
		_label(_display, Vector2(x, area.position.y + 28), WORD_KEYS[w.word], 26, FROST if w.word == SpellSim.Word.CHILL else PAPER, 0, false)
	var line := PackedVector2Array()
	var colors := PackedColorArray()
	for p in record.heat_line:
		if p.x >= from:
			line.append(Vector2(x_of.call(p.x), y_of.call(p.y)))
			colors.append(EMBER.lerp(RED, smoothstep(0.7, 1.0, p.y)))
	if line.size() > 1:
		draw_polyline_colors(line, colors, 4.0, true)
		draw_circle(line[-1], 6.0, colors[-1])


func _draw_result() -> void:
	if _shown <= 0.0 or _shown > 5.0:
		return
	var slide := 1.0 - pow(1.0 - clampf(_shown / 0.18, 0.0, 1.0), 3.0)
	var a := slide * (1.0 - smoothstep(4.4, 5.0, _shown))
	var at := Vector2(64.0 - 40.0 * (1.0 - slide), 112.0)
	draw_string_outline(_display, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 92, 18, Color(INK, a))
	draw_string(_display, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 92, Color(Color("ffb24a") if _good else Color("ff6a4d"), a))
	_label(_text, at + Vector2(4, 46), _detail, 30, Color(PAPER, a), -1)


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
