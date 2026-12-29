class_name BookPage
extends Control
## The spellbook. The first page has every word and its law, your keys and your
## saved spells. The second has the reactions you have found.

const INK := Color("2a1838")
const PAPER := Color("f3e3bd")
const SHADE := Color("d9c28f")
const RUBRIC := Color("a5322e")

var book: Spellbook
var reactions := false                      # which page is open

var _picked := -1
var _over := -1
var _message := ""
var _boxes: Array[Rect2] = []
var _tabs: Array[Rect2] = [Rect2(), Rect2()]
var _display: Font = load("res://fonts/GrenzeGotisch-Bold.woff2")
var _text: Font = load("res://fonts/Grenze-Medium.woff2")


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_boxes.resize(Words.COUNT)


func toggle() -> void:
	visible = not visible
	_picked = -1
	_message = ""
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var over := _word_at(event.position)
		if over != _over:
			_over = over
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in 2:
			if _tabs[i].has_point(event.position):
				reactions = i == 1
				_picked = -1
				queue_redraw()
				return
		if reactions:
			return
		_picked = _word_at(event.position)
		_message = "Press the new key for %s" % Words.NAMES[_picked] if _picked >= 0 else ""
		queue_redraw()


## True if the key was used to move a word.
func take_key(key: int) -> bool:
	if _picked < 0:
		if key == KEY_LEFT or key == KEY_RIGHT:
			reactions = key == KEY_RIGHT
			queue_redraw()
			return true
		return false
	if key == KEY_ESCAPE:
		_message = ""
	elif book.bind(_picked, key):
		_message = "%s is now on %s" % [Words.NAMES[_picked], Spellbook.key_label(key)]
	else:
		_message = "%s already does something else. Choose another key." % Spellbook.key_label(key)
		queue_redraw()
		return true
	_picked = -1
	queue_redraw()
	return true


func _word_at(p: Vector2) -> int:
	for w in _boxes.size():
		if _boxes[w].has_point(p):
			return w
	return -1


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.02, 0.10, 0.72))
	var page := Rect2(size.x / 2.0 - 890.0, 36.0, 1780.0, size.y - 72.0)
	draw_rect(Rect2(page.position + Vector2(10, 12), page.size), Color(0.05, 0.02, 0.1, 0.9))
	draw_rect(page, PAPER)
	draw_rect(page.grow(-10.0), SHADE, false, 2.0)
	var top := page.position + Vector2(40, 66)
	for i in 2:
		var name: String = ["Words", "Reactions"][i]
		var w := _display.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
		var x := top.x + 190.0 * i
		var here := reactions == (i == 1)
		_write(_display, Vector2(x, top.y), name, 54, INK if here else Color(INK, 0.45))
		if here:
			draw_rect(Rect2(x, top.y + 10, w, 4), RUBRIC)
		_tabs[i] = Rect2(x - 8, top.y - 46, w + 16, 66)
	if reactions:
		_draw_reactions(page)
		return
	_write(_text, top + Vector2(470, -2), _message if _message != "" else "Click a word, then press a key to move it. Tab closes the book.", 25, RUBRIC if _message != "" else Color(INK, 0.75))

	var wide := 326.0
	var groups := Words.GROUPS.keys()
	for g in groups.size():
		var at := page.position + Vector2(40.0 + g * (wide + 18.0), 122.0)
		_write(_display, at, groups[g], 36, RUBRIC)
		draw_line(at + Vector2(0, 10), at + Vector2(wide - 10.0, 10), Color(RUBRIC, 0.5), 2.0)
		var y := at.y + 20.0
		var list: Array = Words.GROUPS[groups[g]]
		for word: int in list:
			y += _draw_word(word, Vector2(at.x, y), wide)
	_draw_saved(Vector2(page.position.x + 40.0, page.end.y - 142.0), page.size.x - 80.0)


## Your own notes: only what you have seen happen, in the order you saw it. There
## is no count and there are no blanks, so the page never says how much is left.
func _draw_reactions(page: Rect2) -> void:
	_write(_text, page.position + Vector2(510, 64), "What you have seen so far. Mana takes on whatever touches it.", 25, Color(INK, 0.75))
	if book.found.is_empty():
		_write(_text, page.position + Vector2(40, 150), "Nothing yet. Let two kinds of magic touch, in your hands or in the hall.", 28, Color(INK, 0.8))
	for n in book.found.size():
		_draw_card(page.position + Vector2(40, 108) + Vector2(n / 9 * 430.0, n % 9 * 98.0), 418.0, book.found[n])


func _draw_card(at: Vector2, wide: float, name: String) -> void:
	var how := ""
	var what := ""
	var hues := [Color("c9a06a"), Color("c9a06a")]
	for p in Reactions.PAIRS:
		if p[5] == name:
			how = "%s and %s" % [Reactions.STATE_NAMES[p[0]], Reactions.STATE_NAMES[p[1]].to_lower()]
			what = p[6]
			hues = [Fx.GLOW[p[0]], Fx.GLOW[p[1]]]
	for e in Reactions.EFFECTS:
		if e[0] == name:
			how = e[1]
			what = e[2]
	draw_rect(Rect2(at, Vector2(wide - 6, 90)), Color(SHADE, 0.55))
	for i in 2:
		draw_rect(Rect2(at + Vector2(0, 45 * i), Vector2(6, 45)), hues[i].darkened(0.15))
	_write(_text, at + Vector2(16, 22), how, 19, Color(INK, 0.75))
	_write(_display, at + Vector2(16, 48), name, 27, RUBRIC)
	var lines := _wrap(what, 18, wide - 34)
	for i in mini(lines.size(), 2):
		_write(_text, at + Vector2(16, 67 + i * 17), lines[i], 18, Color(INK, 0.88))


func _draw_word(word: int, at: Vector2, wide: float) -> float:
	var lines := _wrap(Words.LAWS[word], 22, wide - 14.0)
	var tall := 37.0 + lines.size() * 23.5
	_boxes[word] = Rect2(at, Vector2(wide, tall))
	if word == _picked or word == _over:
		draw_rect(_boxes[word], Color(SHADE, 0.85 if word == _picked else 0.45))
	var key := book.label_for(word)
	draw_rect(Rect2(at + Vector2(4, 8), Vector2(27, 25)), INK)
	draw_rect(Rect2(at + Vector2(4, 30), Vector2(27, 4)), Words.COLORS[word])
	var w := _text.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 21).x
	_write(_text, at + Vector2(17.5 - w / 2.0, 26), key, 21, PAPER)
	_write(_display, at + Vector2(40, 31), Words.NAMES[word], 30, INK)
	for i in lines.size():
		_write(_text, at + Vector2(6, 54 + i * 23.5), lines[i], 22, Color(INK, 0.88))
	return tall + 5.0


func _draw_saved(at: Vector2, wide: float) -> void:
	draw_line(at - Vector2(0, 8), at + Vector2(wide, -8), Color(RUBRIC, 0.5), 2.0)
	_write(_text, at + Vector2(0, 14), "Saved spells. Their keys say the words and leave the shot to you. Ctrl with the same key keeps your last cast.", 20, Color(INK, 0.75))
	var each := wide / Spellbook.SLOTS
	for i in Spellbook.SLOTS:
		var s := book.spells[i]
		var p := at + Vector2(i * each, 42)
		_write(_display, p, "%s  %s" % [Spellbook.key_label(book.actions["spell%d" % (i + 1)]), s.name], 25, INK, each - 12.0)
		var names := PackedStringArray()
		for k in s.spell.length():
			names.append(Words.NAMES[Words.from_letter(s.spell[k])])
		var lines := _wrap(" ".join(names), 18, each - 20.0)
		for k in mini(lines.size(), 3):
			_write(_text, p + Vector2(0, 23 + k * 19), lines[k] + ("..." if k == 2 and lines.size() > 3 else ""), 18, Color(INK, 0.8))


func _write(font: Font, at: Vector2, text: String, font_size: int, color: Color, widest := -1.0) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, widest, font_size, color)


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
