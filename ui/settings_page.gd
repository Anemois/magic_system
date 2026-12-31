class_name SettingsPage
extends Control
## The settings. Drag a slider, click a choice, or use the arrow keys. The page
## stays on the right, so you can see what the camera settings do.

signal leave
signal resumed

const INK := Color("2a1838")
const PAPER := Color("f3e3bd")
const SHADE := Color("d9c28f")
const RUBRIC := Color("a5322e")
const WIDE := 980.0
const ROW := 54.0
const TILE := Vector2(140, 62)

var settings: Settings
var book: Spellbook
var tab := "Mouse"
var active := ""                            # the option under the pointer or last changed

var _drag := ""
var _spots: Array[Dictionary] = []          # {rect, does} built while drawing
var _picked := {}                           # {word} or {action} waiting for a key
var _message := ""
var _display: Font = load("res://fonts/GrenzeGotisch-Bold.woff2")
var _text: Font = load("res://fonts/Grenze-Medium.woff2")


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func toggle() -> void:
	visible = not visible
	_picked = {}
	_message = ""
	_drag = ""
	active = ""
	queue_redraw()


func _panel() -> Rect2:
	return Rect2(size.x - WIDE - 36.0, 32.0, WIDE, size.y - 64.0)


# --- input -----------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _drag != "":
			_slide(_drag, event.position.x)
		else:
			for s in _spots:
				if s.rect.has_point(event.position) and s.has("key"):
					active = s.key
		queue_redraw()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_drag = ""
		elif event.pressed:
			_press(event)
		queue_redraw()


func _press(event: InputEventMouseButton) -> void:
	for i in range(_spots.size() - 1, -1, -1):
		var s := _spots[i]
		if not s.rect.has_point(event.position):
			continue
		var turn := {MOUSE_BUTTON_WHEEL_UP: 1, MOUSE_BUTTON_WHEEL_DOWN: -1}.get(event.button_index, 0) as int
		if turn != 0:
			if s.has("key"):
				nudge(s.key, turn)
			return
		if event.button_index != MOUSE_BUTTON_LEFT:
			return
		if s.has("slider"):
			_drag = s.key
			_slide(s.key, event.position.x)
		elif s.has("does"):
			s.does.call()
		elif s.has("key"):
			nudge(s.key, -1 if event.position.x < s.rect.get_center().x and s.has("sides") else 1)
		return


func nudge(key: String, by: int) -> void:
	var o := Settings.option(key)
	active = key
	settings.put(key, settings.num(key) + by * (o.step * (5.0 if o.unit == "%" and o.step < 0.02 else 1.0) if o.kind == Settings.Kind.SLIDER else 1.0))
	queue_redraw()


func _slide(key: String, x: float) -> void:
	var o := Settings.option(key)
	var r := _track()
	active = key
	settings.put(key, lerpf(o.from, o.to, clampf((x - r.x) / r.y, 0.0, 1.0)))


## Left end and length of every slider
func _track() -> Vector2:
	return Vector2(_panel().position.x + 480.0, 330.0)


## Keys pressed while the page is open. True if the page used it.
func take_key(key: int) -> bool:
	if not _picked.is_empty():
		var name: String = Words.NAMES[_picked.word] if _picked.has("word") else Spellbook.ACTION_NAMES[_picked.action]
		if key == KEY_ESCAPE:
			_message = ""
			_picked = {}
		elif book.bind(_picked.word, key) if _picked.has("word") else book.bind_action(_picked.action, key):
			_message = "%s is now on %s" % [name, Spellbook.key_label(key)]
			_picked = {}
		else:
			_message = "%s has a fixed job. Choose another key." % Spellbook.key_label(key)
		queue_redraw()
		return true
	var rows := Settings.on_tab(tab)
	var at := rows.find_custom(func(o: Dictionary) -> bool: return o.key == active)
	match key:
		KEY_UP, KEY_DOWN:
			if not rows.is_empty():
				active = rows[posmod(at + (1 if key == KEY_DOWN else -1), rows.size())].key
		KEY_LEFT, KEY_RIGHT:
			if at >= 0:
				nudge(active, 1 if key == KEY_RIGHT else -1)
		KEY_PAGEUP, KEY_PAGEDOWN:
			_open(Settings.TABS[posmod(Settings.TABS.find(tab) + (1 if key == KEY_PAGEDOWN else -1), Settings.TABS.size())])
		_:
			return false
	queue_redraw()
	return true


func _open(name: String) -> void:
	tab = name
	active = ""
	_picked = {}
	_message = ""
	queue_redraw()


func _wait_for_key(what: Dictionary, name: String) -> void:
	_picked = what
	_message = "Press the new key for %s" % name


# --- drawing ---------------------------------------------------------------

func _draw() -> void:
	_spots.clear()
	var p := _panel()
	draw_rect(Rect2(p.position + Vector2(-8, 12), p.size), Color(0.05, 0.02, 0.1, 0.85))
	draw_rect(p, PAPER)
	draw_rect(p.grow(-9.0), SHADE, false, 2.0)
	_write(_display, p.position + Vector2(38, 66), "Settings", 56, INK)

	var x := p.position.x + 300.0
	for name in Settings.TABS:
		var w := _display.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		var r := Rect2(x - 10, p.position.y + 28, w + 20, 48)
		if name == tab:
			draw_rect(Rect2(x, p.position.y + 70, w, 4), RUBRIC)
		_write(_display, Vector2(x, p.position.y + 62), name, 32, RUBRIC if name == tab else Color(INK, 0.65))
		_spots.append({rect = r, does = _open.bind(name)})
		x += w + 34.0

	if tab == "Keys":
		_draw_keys(p)
	else:
		var y := p.position.y + 112.0
		for o in Settings.on_tab(tab):
			_draw_row(o, Rect2(p.position.x + 28.0, y, p.size.x - 56.0, ROW))
			y += ROW
		if active != "" and Settings.option(active).get("tab") == tab:
			var help := _wrap(Settings.option(active).help, 25, p.size.x - 90.0)
			for i in help.size():
				_write(_text, Vector2(p.position.x + 40, y + 42 + i * 28), help[i], 25, Color(INK, 0.8))

	var foot := p.end.y - 74.0
	_button("Back to the game", Rect2(p.position.x + 38, foot, 236, 46), func() -> void: resumed.emit())
	if tab == "Keys":
		_button("Keys for the left hand", Rect2(p.position.x + 290, foot, 226, 46), _use_hand.bind(false))
		_button("For the right hand", Rect2(p.position.x + 532, foot, 196, 46), _use_hand.bind(true))
	else:
		_button("Reset this page", Rect2(p.position.x + 290, foot, 226, 46), func() -> void: settings.reset(tab))
	_button("First page", Rect2(p.end.x - 38 - 160, foot, 160, 46), func() -> void: leave.emit())


func _use_hand(right: bool) -> void:
	if right:
		book.right_hand_keys()
	else:
		book.reset_keys()
	book.save()
	_message = "All keys are back to the %s-hand layout" % ("right" if right else "left")


func _draw_row(o: Dictionary, r: Rect2) -> void:
	var live := settings.matters(o)
	var a := 1.0 if live else 0.32
	if o.key == active:
		draw_rect(r.grow_individual(0, -3, 0, -3), Color(SHADE, 0.55))
	_write(_text, r.position + Vector2(12, 36), o.name, 28, Color(INK, a))
	_spots.append({rect = r, key = o.key})
	if o.kind == Settings.Kind.SLIDER:
		var t := _track()
		var y := r.get_center().y
		var share := inverse_lerp(o.from, o.to, settings.num(o.key))
		draw_rect(Rect2(t.x, y - 3, t.y, 6), Color(INK, 0.28 * a))
		draw_rect(Rect2(t.x, y - 3, t.y * share, 6), Color(RUBRIC, a))
		var knob := Vector2(t.x + t.y * share, y)
		draw_colored_polygon(PackedVector2Array([knob + Vector2(0, -15), knob + Vector2(11, 0), knob + Vector2(0, 15), knob + Vector2(-11, 0)]), Color(INK, a))
		_write(_text, Vector2(t.x + t.y + 24, y + 9), settings.shown(o), 26, Color(INK, a))
		_spots.append({rect = Rect2(t.x - 14, r.position.y, t.y + 28, r.size.y), key = o.key, slider = true})
	else:
		var box := Rect2(r.position.x + 452, r.position.y + 6, r.size.x - 464, r.size.y - 12)
		draw_rect(box, Color(INK, 0.10 * a))
		var label := settings.shown(o)
		var w := _text.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		_write(_text, Vector2(box.get_center().x - w / 2.0, box.get_center().y + 9), label, 26, Color(INK, a))
		for side: float in [-1.0, 1.0]:
			var tip := Vector2(box.get_center().x + side * (box.size.x / 2.0 - 14.0), box.get_center().y)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-side * 11, -9), tip + Vector2(-side * 11, 9)]), Color(RUBRIC, a))
		_spots.append({rect = box, key = o.key, sides = true})


## The words where their keys are, and everything else below.
func _draw_keys(p: Rect2) -> void:
	var from := p.position + Vector2(38, 160)
	_write(_text, p.position + Vector2(40, 132), _message if _message != "" else "Click a word, then press a key or an extra mouse button. Whatever was there trades places.", 24, RUBRIC if _message != "" else Color(INK, 0.8))
	for i in Words.COUNT:
		var at := from + Vector2(i % 4 * (TILE.x + 10) + (i / 4) * 12.0, (i / 4) * (TILE.y + 10))
		var word: int = book.words[i]
		_draw_key(Rect2(at, TILE), Words.NAMES[word], Spellbook.key_label(book.keys[i]), Words.COLORS[word], _picked.get("word", -1) == word, _wait_for_key.bind({word = word}, Words.NAMES[word]))
	from.y += 3 * (TILE.y + 10) + 26
	_write(_display, from + Vector2(0, 24), "Everything else", 32, RUBRIC)
	from.y += 42
	var n := 0
	for a: String in Spellbook.ACTIONS:
		var at := from + Vector2(n % 4 * 226.0, (n / 4) * (TILE.y + 10))
		_draw_key(Rect2(at, Vector2(214, TILE.y)), Spellbook.ACTION_NAMES[a], Spellbook.key_label(book.actions[a]), SHADE, _picked.get("action", "") == a, _wait_for_key.bind({action = a}, Spellbook.ACTION_NAMES[a]))
		n += 1
	from.y += ceili(n / 4.0) * (TILE.y + 10) + 30
	for line: String in ["The words you made have their keys in the spellbook, under My words.", "Fixed keys: Esc settings, - and = aiming speed, F1 to F4 and F11 picture."]:
		_write(_text, from, line, 24, Color(INK, 0.8))
		from.y += 30


func _draw_key(r: Rect2, name: String, key: String, hue: Color, picked: bool, does: Callable) -> void:
	draw_rect(Rect2(r.position + Vector2(0, 4), r.size), Color(INK, 0.55))
	draw_rect(r, INK if not picked else RUBRIC)
	draw_rect(Rect2(r.position + Vector2(8, r.size.y - 8), Vector2(r.size.x - 16, 3)), hue)
	_write(_display, r.position + Vector2(12, 47), name, 28, PAPER)
	_write(_text, r.position + Vector2(10, 19), key, 19, hue.lerp(Color.WHITE, 0.35))
	_spots.append({rect = r, does = does})


func _button(label: String, r: Rect2, does: Callable) -> void:
	var over := r.has_point(get_local_mouse_position())
	draw_rect(Rect2(r.position + Vector2(0, 4), r.size), Color(INK, 0.6))
	draw_rect(r, RUBRIC if over else INK)
	var w := _text.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	_write(_text, r.get_center() + Vector2(-w / 2.0, 8), label, 24, PAPER)
	_spots.append({rect = r, does = does})


func _write(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _wrap(text: String, font_size: int, wide: float) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" "):
		var longer := word if line == "" else line + " " + word
		if _text.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > wide and line != "":
			out.append(line)
			line = word
		else:
			line = longer
	out.append(line)
	return out
