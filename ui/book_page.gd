class_name BookPage
extends Control
## The spellbook: every word and its law, your keys, and your saved spells.
## Click a word, then press a key to move it there.

const INK := Color("2a1838")
const PAPER := Color("f3e3bd")
const SHADE := Color("d9c28f")
const RUBRIC := Color("a5322e")

var book: Spellbook

var _picked := -1
var _over := -1
var _message := ""
var _boxes: Array[Rect2] = []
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
		_picked = _word_at(event.position)
		_message = "Press the new key for %s" % Words.NAMES[_picked] if _picked >= 0 else ""
		queue_redraw()


## True if the key was used to move a word.
func take_key(key: int) -> bool:
	if _picked < 0:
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
	_write(_display, top, "Spellbook", 58, INK)
	_write(_text, top + Vector2(290, -2), _message if _message != "" else "Click a word, then press a key to move it. Tab closes the book.", 25, RUBRIC if _message != "" else Color(INK, 0.75))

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
	_write(_text, at + Vector2(0, 14), "Saved spells. 1 to 5 play them, Ctrl with 1 to 5 keeps your last cast.", 20, Color(INK, 0.75))
	var each := wide / Spellbook.SLOTS
	for i in Spellbook.SLOTS:
		var s := book.spells[i]
		var p := at + Vector2(i * each, 42)
		_write(_display, p, "%d  %s" % [i + 1, s.name], 25, INK, each - 12.0)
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
