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
const COLUMNS := 4
const ROWS := 3
const OWN := Vector2(186, 38)               # tiles of words you made
const OWN_ROWS := 4
const MOST_OWN := 12

var record: CastRecord
var sim: SpellSim
var book: Spellbook
var lock_at := Vector2.INF                  # where the target you point at is on screen
var lock_size := 60.0
var dashes := 2.0                           # how many are left, and how much of the next
var down := 0.0                             # 1 when the camera is down to aim
var cursor := Vector2.ZERO
var aiming_high := false                    # holding the button without coming down
var draw_cursor := false                    # recordings have no real pointer
var guides := true
var walk_key := "Right"                     # which mouse button walks
var shoot_key := "left"
var stats := ""
var first := false                          # always first person, with an arrow to walk
var arrow := Vector2.ZERO                   # where you walk, seen from here: up is ahead, 1 is full speed
var arrow_long := 170.0                     # full speed, in window pixels
var drawing := false                        # right button held
var duel: Duel                              # null in the practice hall
var rival_view: RivalView
var camera: Camera3D
var hit_mark := 0.0
var own: WordPlayer                         # words you made, and the one you are making

var _press: Array[float] = []               # one per tile
var _press_own := {}                        # id -> the same
var _space := 0.0
var _callouts: Array[Dictionary] = []
var _reactions: Array[Dictionary] = []
var _title := ""
var _detail := ""
var _good := false
var _find := ""
var _find_key := ""
var _find_shown := 0.0
var _shown := 0.0
var _hint := 14.0
var _tiles_seen := 1.0
var _banner := ""
var _under := ""
var _banner_age := 0.0
var _banner_stay := 0.0
var _blows: Array[Dictionary] = []          # where you were hit from
var _bars: Array[float] = [1.0, 1.0]        # health shown, runs after the real one
var _display: Font = load("res://fonts/GrenzeGotisch-Bold.woff2")
var _text: Font = load("res://fonts/Grenze-Medium.woff2")
var _pointer: Texture2D = load("res://ui/cursor.png")


var _pen: CanvasItem = self                 # what the small drawing helpers draw on
var _tiles := Control.new()                 # drawn again only when a tile changes
var _tiles_were := 0


func _ready() -> void:
	_press.resize(Words.COUNT)
	_press.fill(0.0)
	_tiles.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tiles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tiles.show_behind_parent = true
	_tiles.draw.connect(func() -> void:
		_pen = _tiles
		_draw_tiles()
		_pen = self)
	add_child(_tiles)


func pressed(word: int) -> void:
	_press[book.words.find(word)] = 1.0


func pressed_own(id: int) -> void:
	_press_own[id] = 1.0


func let_go() -> void:
	_space = 1.0


## The spoken word appears beside the hands for a moment.
func call_out(word: String, at: Vector2, color: Color) -> void:
	for c in _callouts:
		c.age = maxf(c.age, 0.30)
		c.slot += 1
	_callouts.append({text = word, at = at, color = color, age = 0.0, slot = 0, rise = 0.0, lean = randf_range(-0.08, 0.05)})


## What just happened to something, in a word, where it happened.
func react(name: String, at: Vector2) -> void:
	for x in _reactions:
		if x.text == name and x.age < 0.6 and x.at.distance_to(at) < 80.0:      # once is enough
			return
	if _reactions.size() > 5:
		_reactions.pop_front()
	_reactions.append({text = name, at = at, age = 0.0, stay = 1.0})


## A story that is not in the book yet.
func show_find(story: Array[String], key: String) -> void:
	_find = " > ".join(story.slice(0, 7)) + (" ..." if story.size() > 7 else "")
	_find_key = key
	_find_shown = 0.001


func show_result(r: CastRecord) -> void:
	_title = r.headline()
	_detail = r.detail()
	_good = r.hits.size() > 0
	_shown = 0.001


## New numbers for the report that is already there.
func refresh(r: CastRecord) -> void:
	_detail = r.detail()


## True while this cast's report is still on the screen, to update its numbers.
func showing(r: CastRecord) -> bool:
	return _title == r.headline() and _shown < 5.0


func show_note(title: String, detail: String) -> void:
	_title = title
	_detail = detail
	_good = true
	_shown = 0.001


## Large, in the middle: the countdown, who won.
func show_banner(text: String, under: String, stay: float) -> void:
	_banner = text
	_under = under
	_banner_age = 0.0
	_banner_stay = stay


## An arc round the crosshair points at whoever hit you.
func hurt_from(at: Vector3) -> void:
	_blows.append({at = at, age = 0.0})


## For another place or another round.
func clear() -> void:
	_shown = 0.0
	_find_shown = 0.0
	_callouts.clear()
	_reactions.clear()
	_blows.clear()
	_banner_stay = 0.0
	_bars = [1.0, 1.0]


func hide_hint() -> void:
	_hint = minf(_hint, 0.6)


func _process(delta: float) -> void:
	for i in _press.size():
		_press[i] = move_toward(_press[i], 0.0, delta * 6.0)
	for id: int in _press_own.keys():
		_press_own[id] -= delta * 4.0
		if _press_own[id] <= 0.0:
			_press_own.erase(id)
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
	if _find_shown > 0.0:
		_find_shown += delta
	for b in _blows:
		b.age += delta
	_blows = _blows.filter(func(b: Dictionary) -> bool: return b.age < 1.1)
	hit_mark = move_toward(hit_mark, 0.0, delta * 4.0)
	_banner_age += delta
	_hint = maxf(_hint - delta, 0.0)
	_check_tiles(delta)
	queue_redraw()


func _check_tiles(delta: float) -> void:
	# See-through while you point at the floor behind them
	var behind := down < 0.5 and Rect2(_tiles_from(), Vector2(COLUMNS * (TILE.x + GAP) + 40.0, ROWS * (TILE.y + GAP))).grow(14.0).has_point(cursor)
	_tiles_seen = move_toward(_tiles_seen, 0.28 if behind else 1.0, delta * 6.0)
	var now: Array = [_tiles_seen, duel != null, size, guides, book.keys, book.words, _press_own]
	if duel == null:
		for w in book.own:
			now.append([w.id, w.name, w.key])
	for i in Words.COUNT:
		now.append(_press[i])
		now.append(guides and _would_burst(book.words[i]))
	var mark := now.hash()
	if mark != _tiles_were:
		_tiles_were = mark
		_tiles.queue_redraw()


func _tiles_from() -> Vector2:
	return Vector2(44.0, size.y - 40.0 - ROWS * TILE.y - (ROWS - 1) * GAP)


func _draw() -> void:
	_draw_lock()
	if rival_view != null and rival_view.visible:
		_draw_rival_words()
		_draw_rival_side()
		_draw_incoming()
	_draw_blows()
	_draw_arrow()
	_draw_shield()
	_draw_crosshair()
	_draw_reactions()
	_draw_callouts()
	if guides:
		_draw_ribbon()
	_draw_making()
	if duel != null:
		_draw_health()
	_draw_result()
	_draw_find()
	_draw_banner()
	if _hint > 0.0:
		var a := clampf(_hint, 0.0, 1.0)
		var y := 64.0 if duel == null else 150.0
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
	if first:
		return ["Hold %s click and draw an arrow to walk that way. A click alone stops" % walk_key.to_lower(),
			"%sis a fireball. %s click shoots it" % [fireball, shoot_key.capitalize()],
			"%s dashes. %s opens the spellbook. Esc opens the settings" % [Spellbook.key_label(book.actions.dash), Spellbook.key_label(book.actions.book)]]
	return ["%s click walks there. %s dashes to the pointer" % [walk_key, Spellbook.key_label(book.actions.dash)],
		"%sis a fireball. Hold %s click to aim, let go to shoot" % [fireball, shoot_key],
		"%s opens the spellbook. Esc opens the settings" % Spellbook.key_label(book.actions.book)]


func _draw_reactions() -> void:
	for x in _reactions:
		var pop := 1.0 + 0.6 * pow(maxf(1.0 - x.age * 7.0, 0.0), 2.0)
		var fade := 1.0 - smoothstep(x.stay - 0.35, x.stay, x.age)
		var font_size := 34
		var hue := Color("e9dcff")
		var w := _display.get_string_size(x.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_set_transform(x.at + Vector2(0, -34.0 * minf(x.age * 2.0, 1.0)), 0.0, Vector2.ONE * pop)
		draw_string_outline(_display, Vector2(-w / 2.0, 0), x.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 12, Color(INK, fade))
		draw_string(_display, Vector2(-w / 2.0, 0), x.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(hue, fade))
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
	if hit_mark > 0.0:                          # you hit them
		for way: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(at + way * 13.0, at + way * (18.0 + 8.0 * hit_mark), Color(INK, hit_mark * a), 7.0, true)
			draw_line(at + way * 13.0, at + way * (18.0 + 8.0 * hit_mark), Color(Color("ffe2a6"), hit_mark * a), 3.2, true)


## The arrow that walks you. It stays when you let go, and turns as you turn.
func _draw_arrow() -> void:
	if not first or not drawing and arrow.length() < 0.02:
		return
	var middle := size / 2.0
	var full := arrow_long * size.y / maxf(get_window().size.y, 1.0)
	var a := 1.0 if drawing else 0.55
	if drawing:                                  # out here is full speed
		draw_arc(middle, full, 0.0, TAU, 72, Color(INK, 0.45), 6.0, true)
		draw_arc(middle, full, 0.0, TAU, 72, Color("cbb8ff", 0.55), 2.0, true)
	if arrow.length() < 0.02:
		draw_circle(middle, 9.0, Color("cbb8ff", 0.9))
		return
	var way := arrow.normalized()
	var tip := middle + arrow * full
	var hue := Color("cbb8ff").lerp(Color("ffc766"), arrow.length())
	var side := way.orthogonal() * (12.0 + 8.0 * arrow.length())
	var from := middle + way * minf(30.0, arrow.length() * full * 0.5)
	var neck := tip - way * (16.0 + 8.0 * arrow.length())
	draw_line(from, neck, Color(INK, 0.6 * a), 12.0, true)
	draw_line(from, neck, Color(hue, a), 5.5, true)
	draw_colored_polygon(PackedVector2Array([tip + way * 6.0, neck + side * 1.35 - way * 4.0, neck - side * 1.35 - way * 4.0]), Color(INK, 0.7 * a))
	draw_colored_polygon(PackedVector2Array([tip, neck + side, neck - side]), Color(hue, a))


## Arcs that point at whoever hit you.
func _draw_blows() -> void:
	if camera == null:
		return
	for b in _blows:
		var to: Vector3 = camera.global_transform.affine_inverse() * b.at
		var angle := atan2(to.x, -to.z) - PI / 2.0
		var a := 1.0 - smoothstep(0.5, 1.1, b.age)
		draw_arc(size / 2.0, 190.0, angle - 0.30, angle + 0.30, 24, Color(INK, 0.7 * a), 18.0, true)
		draw_arc(size / 2.0, 190.0, angle - 0.27, angle + 0.27, 24, Color(RED, a), 10.0, true)


func _draw_health() -> void:
	var wide := 560.0
	var names: Array[String] = ["You", Rival.LEVELS[duel.level].name]
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var share := clampf(sim.targets[i].health / Duel.HEALTH, 0.0, 1.0) if sim.targets.size() > i else 0.0
		_bars[i] = share if share > _bars[i] else move_toward(_bars[i], share, get_process_delta_time() * 0.45)
		var left := size.x / 2.0 + (-90.0 - wide if i == 0 else 90.0)
		var r := Rect2(left, 38.0, wide, 26.0)
		_slab(r.grow(5.0), Color(INK, 0.85))
		var fill := func(s: float, c: Color) -> void:           # both bars empty towards the outside
			draw_rect(Rect2(r.position.x + (wide * (1.0 - s) if i == 0 else 0.0), r.position.y, wide * s, r.size.y), c)
		fill.call(_bars[i], Color(PAPER, 0.75))
		fill.call(share, (Color("5fd08a") if i == 0 else Color("e2504a")).lerp(RED, smoothstep(0.35, 0.1, share)))
		var t := sim.targets[i]
		var state := "Frozen" if t.frozen > 0.0 else "Burning" if t.burning > 0.0 else "Wet" if t.wet > 0.15 else ""
		_label(_display, Vector2(size.x / 2.0 + side * 90.0, 104.0), names[i], 38, PAPER, -int(side))
		if state != "":
			_label(_text, Vector2(size.x / 2.0 + side * (90.0 + wide), 100.0), state, 27, {Frozen = FROST, Burning = EMBER, Wet = Color("5c9dff")}[state], int(side))
		for n in Duel.TO_WIN:                   # rounds won
			var at := Vector2(size.x / 2.0 + side * (30.0 + n * 30.0), 51.0)
			var d := PackedVector2Array([at + Vector2(0, -13), at + Vector2(11, 0), at + Vector2(0, 13), at + Vector2(-11, 0)])
			draw_colored_polygon(d, Color(INK, 0.85))
			draw_polyline(d + PackedVector2Array([d[0]]), Color("ffc766"), 2.5, true)
			if duel.wins[i] > n:
				draw_colored_polygon(PackedVector2Array([at + Vector2(0, -8), at + Vector2(7, 0), at + Vector2(0, 8), at + Vector2(-7, 0)]), Color("ffc766"))
	_draw_air()


## How much there is to gather where you stand.
func _draw_air() -> void:
	var share := sim.air.offer(sim.casters[0].pos, SpellSim.GATHER_MANA) / SpellSim.GATHER_MANA
	var at := Vector2(size.x / 2.0 - 120.0, size.y - 74.0)
	draw_rect(Rect2(at - Vector2(3, 3), Vector2(246, 16)), Color(INK, 0.8))
	for i in 12:
		var on := share > (i + 0.5) / 12.0
		draw_rect(Rect2(at + Vector2(i * 20.0, 0), Vector2(18, 10)), Color("6fb4ff") if on else Color(0.35, 0.33, 0.5, 0.5))
	_label(_text, at + Vector2(120, -10), "Mana here" if share > 0.75 else "Thin air: move" if share > 0.0 else "No mana here", 23, Color(PAPER, 0.9) if share > 0.75 else Color("ffb24a"), 0)


## What the other mage is saying, above their head.
func _draw_rival_words() -> void:
	if camera == null or rival_view.words.is_empty() or rival_view.word_age > 2.5:
		return
	var head := rival_view.head()
	if camera.is_position_behind(head):
		return
	var at := camera.unproject_position(head)
	var step := 0.0
	var fade := 1.0 - smoothstep(1.9, 2.5, rival_view.word_age)
	for i in rival_view.words.size():
		step += _text.get_string_size(Words.NAMES[rival_view.words[i]], HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + 12.0
	at.x = clampf(at.x - step / 2.0, 20.0, size.x - step - 20.0)
	at.y = clampf(at.y, 150.0, size.y - 60.0)
	for i in rival_view.words.size():
		var last := i == rival_view.words.size() - 1
		var name: String = Words.NAMES[rival_view.words[i]]
		var pop := 27 + (roundi(9.0 * maxf(1.0 - rival_view.word_age * 6.0, 0.0)) if last else 0)
		_label(_text, at, name, pop, Color(Words.COLORS[rival_view.words[i]], fade * (1.0 if last else 0.7)), -1)
		at.x += _text.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + 12.0


## A ring closes on a spell that flies at you, and shuts as it reaches your shield.
## Its colour says how it would end: blue holds, red breaks. Gold means your hands
## are free and nothing is up yet. The marks above it are the Pulls it would take.
func _draw_incoming() -> void:
	if camera == null:
		return
	var me := sim.casters[0]
	var from := me.pos + Vector3(0, Shield.HIGH, 0)
	for b in sim.world:
		if b.caster == 0 or b.planted or b.bound() or b.roams() or b.streams or b.splinter or b.is_field() or b.opened:
			continue
		var d := b.pos.distance_to(from) - Shield.AWAY
		if d > 11.0 or (from - b.pos).dot(b.vel) <= 0.0 or camera.is_position_behind(b.pos):
			continue
		var at := camera.unproject_position(b.pos)
		var force := Shield.force_of(b)
		var hue := Color("ffd24a") if me.hand.is_empty() else Color(PAPER, 0.35)
		if me.shield != null:
			hue = Color("6fd8ff") if me.shield.health >= force else RED
		var r := 40.0 + maxf(d, 0.0) * 28.0
		var a := (1.0 - smoothstep(8.0, 11.0, d)) * hue.a
		draw_arc(at, 40.0, 0.0, TAU, 40, Color(INK, 0.5 * a), 6.0, true)
		draw_arc(at, 40.0, 0.0, TAU, 40, Color(hue, 0.55 * a), 2.0, true)
		draw_arc(at, r, 0.0, TAU, 56, Color(INK, 0.5 * a), 6.0, true)
		draw_arc(at, r, 0.0, TAU, 56, Color(hue, a), 3.4, true)
		var pulls := 0
		while pulls < Shield.MOST and Shield.HOLDS * pow(2.0, pulls) < force:
			pulls += 1
		for i in pulls:
			var spot := at + Vector2((i - (pulls - 1) / 2.0) * 20.0, -58.0)
			draw_colored_polygon(PackedVector2Array([spot + Vector2(0, -10), spot + Vector2(9, 0), spot + Vector2(0, 10), spot + Vector2(-9, 0)]), Color(INK, 0.8 * a))
			draw_colored_polygon(PackedVector2Array([spot + Vector2(0, -6), spot + Vector2(5, 0), spot + Vector2(0, 6), spot + Vector2(-5, 0)]), Color(Words.COLORS[Words.Id.PULL], a))


## What your shield still holds, as an arc under the crosshair. It is longer for a
## stronger one.
func _draw_shield() -> void:
	var s := sim.casters[0].shield
	if s == null:
		return
	var at := size / 2.0
	var wide := 0.30 + 0.22 * s.focus
	var hue := Color("6fd8ff").lerp(Color("ffc766"), s.focus / 3.0)
	draw_arc(at, 100.0, PI / 2.0 - wide, PI / 2.0 + wide, 40, Color(INK, 0.75), 13.0, true)
	draw_arc(at, 100.0, PI / 2.0 - wide, PI / 2.0 + wide, 40, Color(hue, 0.25), 7.0, true)
	draw_arc(at, 100.0, PI / 2.0 - wide * s.share(), PI / 2.0 + wide * s.share(), 40, hue.lerp(RED, smoothstep(0.35, 0.1, s.share())), 7.0, true)


## An arrow at the edge of the screen while the other mage is out of sight.
func _draw_rival_side() -> void:
	if camera == null or duel != null and duel.phase == Duel.Phase.OVER:
		return
	var to: Vector3 = camera.global_transform.affine_inverse() * (rival_view.position + Vector3.UP)
	var on := camera.unproject_position(rival_view.position + Vector3.UP) if to.z < 0.0 else Vector2(-1, -1)
	if Rect2(Vector2.ZERO, size).has_point(on):
		return
	var way := Vector2(to.x, to.z if down > 0.5 else -to.y).normalized()
	if way == Vector2.ZERO:
		way = Vector2.DOWN
	var half := size / 2.0 - Vector2(90, 190)
	var at := size / 2.0 + way * minf(half.x / maxf(absf(way.x), 0.001), half.y / maxf(absf(way.y), 0.001))
	var side := way.orthogonal() * 22.0
	draw_colored_polygon(PackedVector2Array([at + way * 40.0, at + side * 1.4 - way * 8.0, at - side * 1.4 - way * 8.0]), Color(INK, 0.85))
	draw_colored_polygon(PackedVector2Array([at + way * 30.0, at + side - way * 2.0, at - side - way * 2.0]), Color("e2504a"))


func _draw_banner() -> void:
	if _banner_age >= _banner_stay:
		return
	var a := 1.0 - smoothstep(_banner_stay - 0.3, _banner_stay, _banner_age)
	var pop := 1.0 + 0.7 * pow(maxf(1.0 - _banner_age * 6.0, 0.0), 2.0)
	var at := Vector2(size.x / 2.0, size.y * 0.33)
	if _banner != "":
		var big := 170 if _banner.length() < 3 else 110
		var w := _display.get_string_size(_banner, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
		draw_set_transform(at, 0.0, Vector2.ONE * pop)
		draw_string_outline(_display, Vector2(-w / 2.0, 0), _banner, HORIZONTAL_ALIGNMENT_LEFT, -1, big, 24, Color(INK, a))
		draw_string(_display, Vector2(-w / 2.0, 0), _banner, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(Color("ffc766"), a))
		draw_set_transform(Vector2.ZERO)
	if _under != "":
		_label(_display, at + Vector2(0, 62), _under, 44, Color(PAPER, a), 0)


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
	var from := _tiles_from()
	var see := Color(1, 1, 1, _tiles_seen)
	for i in Words.COUNT:
		var row := i / COLUMNS
		var at := from + Vector2((i % COLUMNS) * (TILE.x + GAP) + row * 9.0, row * (TILE.y + GAP))
		var word: int = book.words[i]
		var hue := Words.COLORS[word]
		var risky := guides and _would_burst(word)
		var face := Color("33264a").lerp(hue, 0.10)
		if risky:
			face = Color("251c38")
		face = face.lerp(hue, _press[i])
		_slab(Rect2(at + Vector2(0, 6), TILE), INK * see)
		var r := Rect2(at + Vector2(0, _press[i] * 5.0), TILE)
		_slab(r, face * see)
		_pen.draw_rect(Rect2(r.position + Vector2(9, TILE.y - 9), Vector2(TILE.x - 20, 3)), Color(hue, 0.25 if risky else 0.95) * see)
		var ink := Color(INK if _press[i] > 0.5 else PAPER, 0.34 if risky else 1.0)      # dim means "too soon"
		_label(_display, r.position + Vector2(TILE.x / 2.0 + 4.0, 41), Words.NAMES[word], 28, ink * see, 0, false)
		_label(_text, r.position + Vector2(9, 20), Spellbook.key_label(book.keys[i]), 21, (Color(hue.lerp(Color.WHITE, 0.3), 0.4 if risky else 1.0) if _press[i] < 0.5 else INK) * see, -1, false)
	if duel == null:
		_draw_own(from + Vector2(COLUMNS * (TILE.x + GAP) + 44.0, 0.0), see)


## The words you made, beside the basic ones. Only the practice hall has them.
func _draw_own(from: Vector2, see: Color) -> void:
	var n := 0
	for w in book.own:
		if w.key == 0 or n >= MOST_OWN:
			continue
		var at := from + Vector2((n / OWN_ROWS) * (OWN.x + 8.0), size.y - 40.0 - OWN_ROWS * OWN.y - (OWN_ROWS - 1) * 8.0 - from.y + (n % OWN_ROWS) * (OWN.y + 8.0))
		n += 1
		var down_by: float = _press_own.get(w.id, 0.0)
		_slab(Rect2(at + Vector2(0, 4), OWN), INK * see)
		var r := Rect2(at + Vector2(0, down_by * 3.0), OWN)
		_slab(r, Color("4a3a22").lerp(Color("ffc766"), down_by) * see)
		var ink := INK if down_by > 0.5 else PAPER
		var key := Spellbook.key_label(w.key)
		_label(_text, r.position + Vector2(10, 26), key, 21, (Color("ffd98a") if down_by <= 0.5 else INK) * see, -1, false)
		var left := 18.0 + _text.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
		var fits := OWN.x - left - 8.0
		var font_size := 24
		while font_size > 17 and _display.get_string_size(w.name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > fits:
			font_size -= 1
		_pen.draw_string(_display, r.position + Vector2(left, 27), w.name, HORIZONTAL_ALIGNMENT_LEFT, fits, font_size, ink * see)
	if n > 0:
		_label(_text, from + Vector2(4, size.y - 40.0 - OWN_ROWS * OWN.y - (OWN_ROWS - 1) * 8.0 - from.y - 10.0), "Your words", 20, DIM * see, -1)


## What still has to be said of a word of yours, and the one being made.
func _draw_making() -> void:
	if own == null or duel != null:
		return
	if own.making:
		var at := Vector2(size.x / 2.0, 74.0)
		var steps := own.told()
		var text := steps if steps != "" else "Say it, one word after another"
		var wide := maxf(_text.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x, 420.0) + 60.0
		wide = minf(wide, size.x - 200.0)
		_slab(Rect2(at.x - wide / 2.0, 30.0, wide, 92.0), Color(INK, 0.88))
		draw_circle(Vector2(at.x - wide / 2.0 + 28.0, 56.0), 8.0, Color(RED, 0.65 + 0.35 * sin(sim.time() * 5.0)))
		_label(_display, Vector2(at.x, 66.0), "Making a word.  %s keeps it" % Spellbook.key_label(book.actions.record), 30, Color("ffd98a"), 0, false)
		draw_string(_text, Vector2(at.x - wide / 2.0 + 20.0, 104.0), text, HORIZONTAL_ALIGNMENT_CENTER, wide - 40.0, 27, PAPER if steps != "" else DIM)
	if own.busy():
		var coming := own.coming()
		var most := 640.0
		var wide := minf(_text.get_string_size(coming, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x, most)
		var at := Vector2(size.x - 48.0 - 600.0, size.y - 40.0 - 156.0 - 62.0)
		draw_string_outline(_text, at, coming, HORIZONTAL_ALIGNMENT_LEFT, most, 24, 9, INK)
		draw_string(_text, at, coming, HORIZONTAL_ALIGNMENT_LEFT, most, 24, Color("ffd98a"))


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
	if dashes < Player.DASHES:
		for i in Player.DASHES:
			var r := Rect2(size.x / 2.0 + (i - Player.DASHES / 2.0) * 58.0 + 2.0, size.y - 43.0, 54.0, 9.0)
			draw_rect(r, Color(INK, 0.8))
			var full := clampf(dashes - i, 0.0, 1.0)
			draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(50.0 * full, 5.0)), Color("cbb8ff") if full >= 1.0 else Color("cbb8ff", 0.45))


func _draw_result() -> void:
	if _shown <= 0.0 or _shown > 5.0:
		return
	var slide := 1.0 - pow(1.0 - clampf(_shown / 0.18, 0.0, 1.0), 3.0)
	var a := slide * (1.0 - smoothstep(4.4, 5.0, _shown))
	var at := Vector2(52.0 - 40.0 * (1.0 - slide), 100.0 if duel == null else 190.0)
	draw_string_outline(_display, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 78, 17, Color(INK, a))
	draw_string(_display, at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, 78, Color(Color("ffb24a") if _good else Color("ff6a4d"), a))
	_label(_text, at + Vector2(4, 42), _detail, 30, Color(PAPER, a), -1)


## Under the result, in gold: a reaction that is new to you.
func _draw_find() -> void:
	if _find_shown <= 0.0 or _find_shown > 7.0:
		return
	var slide := 1.0 - pow(1.0 - clampf(_find_shown / 0.25, 0.0, 1.0), 3.0)
	var a := slide * (1.0 - smoothstep(6.3, 7.0, _find_shown))
	var at := Vector2(56.0 - 40.0 * (1.0 - slide), 206.0 if duel == null else 296.0)
	_label(_display, at, "New reaction", 40, Color(Color("ffd24a"), a), -1)
	_label(_text, at + Vector2(0, 34), _find, 27, Color(PAPER, a), -1)
	_label(_text, at + Vector2(0, 66), "Press %s to name it" % _find_key, 24, Color(Color("ffd24a"), a * 0.9), -1)


## A slightly uneven panel, as if cut from paper.
func _slab(r: Rect2, color: Color) -> void:
	_pen.draw_colored_polygon(PackedVector2Array([
		r.position + Vector2(5, 0), r.position + Vector2(r.size.x - 9, 2), r.position + Vector2(r.size.x, 9),
		r.end - Vector2(2, 7), r.end - Vector2(11, 0), r.position + Vector2(8, r.size.y - 2),
		r.position + Vector2(0, r.size.y - 11), r.position + Vector2(1, 6)]), color)


## side: -1 starts at the point, 0 is centred on it, 1 ends at it.
func _label(font: Font, at: Vector2, text: String, font_size: int, color: Color, side := -1, outlined := true) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	at.x -= w * (side + 1) / 2.0
	if outlined:
		_pen.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 9, Color(INK, color.a))
	_pen.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
