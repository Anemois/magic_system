class_name BookPage
extends Control
## The spellbook. The first page has the basic words and your keys. The second has
## the words you made of them: name them, put them on keys, and build bigger ones.
## The third is your notebook: every reaction you found. The last has the laws.

signal say_it(w: Dictionary)                # {steps, gaps}

enum { WORDS, OWN, REACTIONS, LAWS }
const TABS: Array[String] = ["Words", "My words", "Reactions", "Laws"]

const INK := Color("2a1838")
const PAPER := Color("f3e3bd")
const SHADE := Color("d9c28f")
const RUBRIC := Color("a5322e")
const ON_PAGE := 12                         # reactions in the list at once
const CARD := 68.0
const GOLD := Color("8a5a12")

var book: Spellbook
var tab := WORDS

var _picked := -1
var _over := -1
var _message := ""
var _boxes: Array[Rect2] = []
var _spots: Array[Dictionary] = []          # {rect, does} built while drawing
var _own := 0                               # the id of the word of yours that is open
var _own_first := 0
var _key_for := 0                           # the one that waits for its key
var _quickest := {}                         # letters -> seconds
var _chosen := 0                            # the reaction whose details are shown
var _first := 0                             # the reaction at the top of the list
var _name = null                            # the name being typed, or null
var _note := ""
var _tabs: Array[Rect2] = [Rect2(), Rect2(), Rect2(), Rect2()]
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
	_note = ""
	_name = null
	_chosen = 0
	_first = 0
	_key_for = 0
	queue_redraw()


## Opens at one of your words. A fresh one asks for its name first, then a key.
func show_own(id: int, fresh := false) -> void:
	tab = OWN
	_own = id
	_own_first = maxi(0, _own_at() - ON_PAGE + 1)
	_note = ""
	_name = "" if fresh else null
	queue_redraw()


func _own_at() -> int:
	return book.own.find_custom(func(w: Dictionary) -> bool: return w.id == _own)


## True while the keyboard belongs to a name.
func writing() -> bool:
	return _name != null


func type(event: InputEventKey) -> void:
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			_keep_name()
		KEY_ESCAPE:
			_name = null
		KEY_BACKSPACE:
			_name = _name.left(-1) if _name.length() > 0 else ""
		_:
			if event.unicode >= 32 and _name.length() < Spellbook.LONGEST_NAME:
				_name = (_name + char(event.unicode)).replace("[", "").replace("]", "")
	queue_redraw()


func _keep_name() -> void:
	if tab == OWN:
		var w := book.own_by(_own)
		if not w.is_empty() and _name.strip_edges() != "":
			w.name = Spellbook.clean(_name)
			book.save()
		if not w.is_empty() and w.key == 0:
			_ask_key()
	else:
		book.call_it(_chosen, _name)
	_name = null


func _ask_key() -> void:
	_key_for = _own
	_note = "Press a key for %s. 1 to 6, T, G, B and the F keys are free. Esc skips it." % book.own_by(_own).name


## Adds a step to the word that is open, or takes one out.
func _add_step(step: String) -> void:
	var w := book.own_by(_own)
	var steps: Array[String] = w.steps.duplicate()
	var gaps: Array[float] = w.gaps.duplicate()
	steps.append(step)
	gaps.append(Spellbook.START_GAP)
	_note = ""
	if steps.size() > Spellbook.LONGEST_SPELL or book.make(w.name, steps, gaps, 0, w.id).is_empty():
		_note = "A word cannot contain itself, or be that deep or that long."


func _take_step(i: int) -> void:
	var w := book.own_by(_own)
	if w.steps.size() < 2:
		_note = "The last one stays. Delete the word if you do not want it."
		return
	w.steps.remove_at(i)
	w.gaps.remove_at(i)
	_note = ""
	book.save()


func _new_word() -> void:
	var steps: Array[String] = ["G"]
	var gaps: Array[float] = [Spellbook.START_GAP]
	var w := book.make("", steps, gaps)
	if w.is_empty():
		_note = "There is no room for more. Delete one first."
		return
	show_own(w.id, true)


func _delete_word() -> void:
	var at := _own_at()
	book.forget_own(_own)
	_note = "Deleted. Words that used it have its steps now."
	_own = book.own[mini(at, book.own.size() - 1)].id if not book.own.is_empty() else 0


## A recipe from the notebook becomes a word you can build on.
func _make_own() -> void:
	var f := book.finds[_chosen]
	var steps: Array[String] = []
	var gaps: Array[float] = []
	for i in f.spell.length():
		steps.append(f.spell[i])
		gaps.append(f.gaps[i])
	var w := book.make(title_of(f), steps, gaps)
	if w.is_empty():
		_note = "There is no room for more words of yours."
		return
	show_own(w.id)
	_ask_key()


func _choose(i: int) -> void:
	_chosen = clampi(i, 0, maxi(book.finds.size() - 1, 0))
	_first = clampi(_first, _chosen - ON_PAGE + 1, _chosen)
	_first = maxi(_first, 0)
	_name = null
	_note = ""


## A new reaction went on top while the page was open: stay with the chosen one.
func pushed_down() -> void:
	if visible and book.finds.size() > 1:
		_chosen = mini(_chosen + 1, book.finds.size() - 1)
		_first = maxi(_first, _chosen - ON_PAGE + 1)


func _copy() -> void:
	DisplayServer.clipboard_set(Spellbook.to_code(book.finds[_chosen]))
	_note = "Copied. Paste it to a friend."


func _paste() -> void:
	if book.learn(DisplayServer.clipboard_get()):
		_choose(0)
		_first = 0
		_note = "Written down. Cast it to see what it does."
	else:
		_note = "There is no new recipe on the clipboard."


func _forget() -> void:
	book.forget(_chosen)
	_choose(_chosen)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if tab != WORDS:
			queue_redraw()                              # buttons light up under the pointer
			return
		var over := _word_at(event.position)
		if over != _over:
			_over = over
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and tab in [OWN, REACTIONS] and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var by := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
		if tab == OWN:
			_own_first = clampi(_own_first + by, 0, maxi(book.own.size() - ON_PAGE, 0))
		else:
			_first = clampi(_first + by, 0, maxi(book.finds.size() - ON_PAGE, 0))
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in _tabs.size():
			if _tabs[i].has_point(event.position):
				_open(i)
				return
		if tab != WORDS:
			_key_for = 0
			for i in range(_spots.size() - 1, -1, -1):
				if _spots[i].rect.has_point(event.position):
					_spots[i].does.call()
					queue_redraw()
					return
			if writing():
				_keep_name()
				queue_redraw()
			return
		_picked = _word_at(event.position)
		_message = "Press the new key for %s" % Words.NAMES[_picked] if _picked >= 0 else ""
		queue_redraw()


func _open(which: int) -> void:
	tab = which
	_picked = -1
	_key_for = 0
	_name = null
	_note = ""
	queue_redraw()


## True if the page used the key.
func take_key(key: int, ctrl := false) -> bool:
	if _key_for > 0:
		if key == KEY_ESCAPE:
			_note = ""
		elif book.bind_own(_key_for, key):
			_note = "%s is on %s. It works in the practice hall." % [book.own_by(_key_for).name, Spellbook.key_label(key)]
		else:
			var word := book.word_for(key)
			_note = "%s is %s. Choose another key." % [Spellbook.key_label(key), Words.NAMES[word] if word >= 0 else "already in use"]
			queue_redraw()
			return true
		_key_for = 0
		queue_redraw()
		return true
	if _picked < 0:
		if tab == OWN and (key == KEY_UP or key == KEY_DOWN) and not book.own.is_empty():
			_own = book.own[clampi(_own_at() + (1 if key == KEY_DOWN else -1), 0, book.own.size() - 1)].id
			_own_first = clampi(_own_first, _own_at() - ON_PAGE + 1, _own_at())
			_note = ""
			queue_redraw()
			return true
		if tab == REACTIONS and (key == KEY_UP or key == KEY_DOWN):
			_choose(_chosen + (1 if key == KEY_DOWN else -1))
			queue_redraw()
			return true
		if tab == REACTIONS and ctrl and (key == KEY_V or key == KEY_C):
			if key == KEY_V:
				_paste()
			elif not book.finds.is_empty():
				_copy()
			queue_redraw()
			return true
		if key == KEY_LEFT or key == KEY_RIGHT:
			_open(clampi(tab + (1 if key == KEY_RIGHT else -1), 0, _tabs.size() - 1))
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
	var x := top.x
	for i in _tabs.size():
		var w := _display.get_string_size(TABS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x
		var here := tab == i
		_write(_display, Vector2(x, top.y), TABS[i], 50, INK if here else Color(INK, 0.45))
		if here:
			draw_rect(Rect2(x, top.y + 10, w, 4), RUBRIC)
		_tabs[i] = Rect2(x - 8, top.y - 46, w + 16, 66)
		x += w + 46.0
	_spots.clear()
	match tab:
		WORDS: _draw_words(page, x)
		OWN: _draw_own(page, x)
		REACTIONS: _draw_reactions(page, x)
		LAWS: _draw_law_page(page)


func _draw_words(page: Rect2, from: float) -> void:
	_write(_text, Vector2(from + 10, page.position.y + 64), _message if _message != "" else "These twelve are all there is. The rest is what you make of them.", 26, RUBRIC if _message != "" else Color(INK, 0.75))
	var wide := 552.0
	var groups := Words.GROUPS.keys()
	for g in groups.size():
		var at := page.position + Vector2(40.0 + g * (wide + 22.0), 140.0)
		_write(_display, at, groups[g], 40, RUBRIC)
		draw_line(at + Vector2(0, 12), at + Vector2(wide - 10.0, 12), Color(RUBRIC, 0.5), 2.0)
		var y := at.y + 26.0
		for word: int in Words.GROUPS[groups[g]]:
			y += _draw_word(word, Vector2(at.x, y), wide)
	_write(_text, Vector2(page.position.x + 40.0, page.end.y - 34.0), "Click a word, then press a key to move it there. %s closes the book." % Spellbook.key_label(book.actions.book), 24, Color(INK, 0.75))


## The list on the left, the open one on the right with everything it is made of.
func _draw_own(page: Rect2, from: float) -> void:
	_write(_text, Vector2(from + 10, page.position.y + 64), _note if _note != "" else "Words made of words. They work in the practice hall.", 26, RUBRIC if _note != "" else Color(INK, 0.75), page.end.x - 230.0 - from)
	_button("New word", Rect2(page.end.x - 200, page.position.y + 32, 160, 46), _new_word)
	var left := page.position + Vector2(40, 104)
	if _own_at() < 0 and not book.own.is_empty():
		_own = book.own[0].id
	for n in mini(ON_PAGE, book.own.size() - _own_first):
		var w := book.own[_own_first + n]
		var r := Rect2(left + Vector2(0, n * CARD), Vector2(620, CARD - 8))
		draw_rect(r, Color(SHADE, 0.95 if w.id == _own else 0.42))
		var key := Spellbook.key_label(w.key) if w.key != 0 else ""
		if key != "":
			draw_rect(Rect2(r.position + Vector2(10, 12), Vector2(50, 36)), INK)
			var k := _text.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
			_write(_text, r.position + Vector2(35 - k / 2.0, 38), key, 24, PAPER)
		_write(_display, r.position + Vector2(74, 30), w.name, 28, INK, 530.0)
		_write(_text, r.position + Vector2(74, 52), book.told(w), 20, Color(INK, 0.8), 530.0)
		_spots.append({rect = r, does = func() -> void:
			_own = w.id
			_name = null
			_note = ""})
	var under := left + Vector2(0, mini(ON_PAGE, book.own.size()) * CARD + 24.0)
	if book.own.size() <= ON_PAGE - 1:
		for line in _wrap("Or press %s in the practice hall, say some words, and press it again." % Spellbook.key_label(book.actions.record), 24, 610.0):
			_write(_text, under, line, 24, Color(INK, 0.7))
			under.y += 28.0
	if book.own.is_empty():
		return
	_draw_open_word(book.own_by(_own), Rect2(left + Vector2(670, 0), Vector2(page.end.x - left.x - 710, page.size.y - 150)))


func _draw_open_word(w: Dictionary, r: Rect2) -> void:
	var at := r.position
	if writing():
		_draw_name_box(at, r.size.x, w.name)
	else:
		_write(_display, at + Vector2(0, 45), w.name, 46, INK, r.size.x)
		_write(_text, at + Vector2(0, 80), "Press %s to say it" % Spellbook.key_label(w.key) if w.key != 0 else "It has no key yet", 24, Color(INK, 0.65))
	at.y += 108.0
	var x := 0.0
	for b: Array in [["Rename", 130.0, func() -> void: _name = w.name], ["Choose a key", 180.0, _ask_key], ["Say it", 120.0, func() -> void: say_it.emit(w)],
			["Pace: as made" if not w.quick else "Pace: fastest", 200.0, func() -> void:
				w.quick = not w.quick
				book.save()], ["Delete", 120.0, _delete_word]]:
		_button(b[0], Rect2(at + Vector2(x, 0), Vector2(b[1], 46)), b[2])
		x += b[1] + 16.0
	at.y += 92.0

	_write(_display, at, "Made of", 32, RUBRIC)
	_write(_text, at + Vector2(140, -2), "Click one to take it out", 22, Color(INK, 0.6))
	at.y += 16.0
	x = 0.0
	for i in w.steps.size():
		var wide := _step_wide(w.steps[i])
		if x + wide > r.size.x:
			x = 0.0
			at.y += 48.0
		_draw_step(w.steps[i], Rect2(at + Vector2(x, 0), Vector2(wide, 40)), _take_step.bind(i))
		x += wide + 8.0
	at.y += 90.0

	_write(_display, at, "Add to the end", 32, RUBRIC)
	at.y += 16.0
	x = 0.0
	for word in book.words:
		var wide := 160.0
		if x + wide > r.size.x:
			x = 0.0
			at.y += 48.0
		_draw_step(Words.LETTERS[word], Rect2(at + Vector2(x, 0), Vector2(wide, 40)), _add_step.bind(Words.LETTERS[word]))
		x += wide + 8.0
	at.y += 56.0
	x = 0.0
	var rows := 0
	for o in book.own:
		if book.reaches(o.id, w.id):
			continue
		var wide := _step_wide("#%d" % o.id)
		if x + wide > r.size.x:
			x = 0.0
			at.y += 48.0
			rows += 1
			if rows > 2:
				break
		_draw_step("#%d" % o.id, Rect2(at + Vector2(x, 0), Vector2(wide, 40)), _add_step.bind("#%d" % o.id))
		x += wide + 8.0
	at.y += 90.0

	var letters := book.letters(w)
	if not _quickest.has(letters):
		_quickest[letters] = book.quickest(w)
	_write(_display, at, "In a duel", 32, RUBRIC)
	_write(_text, at + Vector2(140, -2), "you say %s yourself, in %.1f s at best" % ["it" if letters.length() == 1 else "all %d" % letters.length(), _quickest[letters]], 24, Color(INK, 0.75))
	at.y += 12.0
	x = 0.0
	for l in letters:                             # the keys to practise
		if x + 40.0 > r.size.x:
			x = 0.0
			at.y += 40.0
		var word := Words.from_letter(l)
		draw_rect(Rect2(at + Vector2(x, 0), Vector2(34, 34)), INK)
		draw_rect(Rect2(at + Vector2(x, 29), Vector2(34, 5)), Words.COLORS[word])
		var key := book.label_for(word)
		_write(_text, at + Vector2(x + 17.0 - _text.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x / 2.0, 24), key, 22, PAPER)
		x += 40.0


func _step_name(step: String) -> String:
	return book.own_by(int(step.substr(1))).get("name", "?") if step.begins_with("#") else Words.NAMES[Words.from_letter(step)]


func _step_wide(step: String) -> float:
	return _display.get_string_size(_step_name(step), HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x + 28.0


## A step as a tile. Your own words are gold.
func _draw_step(step: String, r: Rect2, does: Callable) -> void:
	var over := r.has_point(get_local_mouse_position())
	var yours := step.begins_with("#")
	draw_rect(r, RUBRIC if over else (GOLD if yours else INK))
	draw_rect(Rect2(r.position + Vector2(8, r.size.y - 7), Vector2(r.size.x - 16, 3)), Color("ffd98a") if yours else Words.COLORS[Words.from_letter(step)])
	var name := _step_name(step)
	var wide := _display.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
	_write(_display, r.position + Vector2((r.size.x - wide) / 2.0, 28), name, 27, PAPER)
	_spots.append({rect = r, does = does})


func _draw_name_box(at: Vector2, wide: float, was := "") -> void:
	draw_rect(Rect2(at, Vector2(wide, 62)), Color.WHITE)
	draw_rect(Rect2(at, Vector2(wide, 62)), RUBRIC, false, 3.0)
	_write(_display, at + Vector2(16, 45), _name + "_", 40, INK, wide - 30.0)
	if _name == "" and was != "":
		_write(_display, at + Vector2(44, 45), was, 40, Color(INK, 0.3), wide - 60.0)
	_write(_text, at + Vector2(0, 92), "Type a name, then press Enter.", 23, RUBRIC)


static func title_of(f: Dictionary) -> String:
	return f.name if f.name != "" else CastRecord.name_of_words(f.spell)


## The list on the left, the chosen one on the right. There is no count and there
## are no blanks: nobody knows how many there are.
func _draw_reactions(page: Rect2, from: float) -> void:
	_write(_text, Vector2(from + 10, page.position.y + 64), _note if _note != "" else "Your own notebook. Nobody knows how many there are.", 25, RUBRIC if _note != "" else Color(INK, 0.75))
	_button("Paste a recipe", Rect2(page.end.x - 270, page.position.y + 32, 230, 46), _paste)
	var left := page.position + Vector2(40, 104)
	if book.finds.is_empty():
		_write(_text, left + Vector2(0, 40), "Nothing yet. Put one thing in a shell, wrap another round it, and watch what they do to each other.", 27, Color(INK, 0.85))
		_write(_text, left + Vector2(0, 78), "%s opens the lab, which shows you why." % Spellbook.key_label(book.actions.lab), 27, Color(INK, 0.85))
		return
	_chosen = mini(_chosen, book.finds.size() - 1)
	for n in mini(ON_PAGE, book.finds.size() - _first):
		var i := _first + n
		var f := book.finds[i]
		var r := Rect2(left + Vector2(0, n * CARD), Vector2(820, CARD - 8))
		draw_rect(r, Color(SHADE, 0.95 if i == _chosen else 0.42))
		draw_rect(Rect2(r.position, Vector2(6, r.size.y)), RUBRIC if f.name != "" else Color(INK, 0.35))
		_write(_display, r.position + Vector2(20, 30), title_of(f), 28, RUBRIC if f.name != "" else INK, 780.0)
		_write(_text, r.position + Vector2(20, 52), " > ".join(f.story) if not f.story.is_empty() else "From a friend. Cast it to see what it does.", 20, Color(INK, 0.8), 780.0)
		_spots.append({rect = r, does = _choose.bind(i)})
	if book.finds.size() > ON_PAGE:                 # where you are in the list
		var whole := ON_PAGE * CARD - 8.0
		draw_rect(Rect2(left + Vector2(830, 0), Vector2(5, whole)), Color(INK, 0.15))
		draw_rect(Rect2(left + Vector2(830, whole * _first / book.finds.size()), Vector2(5, whole * ON_PAGE / book.finds.size())), Color(INK, 0.55))
	_draw_details(book.finds[_chosen], Rect2(left + Vector2(870, 0), Vector2(page.end.x - left.x - 910, page.size.y - 150)))


func _draw_details(f: Dictionary, r: Rect2) -> void:
	var at := r.position
	if writing():
		_draw_name_box(at, r.size.x)
	else:
		_write(_display, at + Vector2(0, 45), title_of(f), 46, RUBRIC if f.name != "" else INK, r.size.x)
		_write(_text, at + Vector2(0, 80), "Your name for it" if f.name != "" else "It has no name yet", 22, Color(INK, 0.65))
	at.y += 112.0
	_button("Name it" if f.name == "" else "Rename it", Rect2(at, Vector2(170, 46)), func() -> void: _name = f.name)
	_button("Cast it", Rect2(at + Vector2(186, 0), Vector2(150, 46)), func() -> void: say_it.emit({steps = Array(f.spell.split("")), gaps = f.gaps}))
	_button("Copy recipe", Rect2(at + Vector2(352, 0), Vector2(190, 46)), _copy)
	_button("Forget it", Rect2(at + Vector2(558, 0), Vector2(150, 46)), _forget)
	at.y += 92.0

	_write(_display, at, "Recipe", 32, RUBRIC)
	at.y += 18.0
	var x := 0.0
	for i in f.spell.length():                       # each word, with the wait after it
		var word := Words.from_letter(f.spell[i])
		var name: String = Words.NAMES[word]
		var wide := _display.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 22.0
		if x + wide > r.size.x:
			x = 0.0
			at.y += 58.0
		draw_rect(Rect2(at + Vector2(x, 0), Vector2(wide, 34)), INK)
		draw_rect(Rect2(at + Vector2(x + 6, 28), Vector2(wide - 12, 3)), Words.COLORS[word])
		_write(_display, at + Vector2(x + 11, 24), name, 24, PAPER)
		_write(_text, at + Vector2(x + 11, 50), "%.2f s" % f.gaps[i], 16, Color(INK, 0.6))
		x += wide + 8.0
	at.y += 98.0

	_write(_display, at, "What happens", 32, RUBRIC)
	at.y += 10.0
	var told: String = " > ".join(f.story) if not f.story.is_empty() else "Nobody has seen it here yet."
	for line in _wrap(told, 25, r.size.x):
		at.y += 30.0
		_write(_text, at, line, 25, INK)
	if f.power > 0.0:
		at.y += 34.0
		_write(_text, at, "Strongest so far: power %.1f" % f.power, 23, Color(INK, 0.7))
	at.y += 44.0
	_button("Make it a word of mine", Rect2(at, Vector2(270, 46)), _make_own)


func _button(label: String, r: Rect2, does: Callable) -> void:
	var over := r.has_point(get_local_mouse_position())
	draw_rect(Rect2(r.position + Vector2(0, 4), r.size), Color(INK, 0.6))
	draw_rect(r, RUBRIC if over else INK)
	var w := _text.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	_write(_text, r.get_center() + Vector2(-w / 2.0, 8), label, 24, PAPER)
	_spots.append({rect = r, does = does})


const SHAPES := "None of these is written down as a spell. They follow from the words. Loose and thrown, magic spreads into a wave. With a hole, it streams out as a beam. Turning, it is a whirlwind. Rooted, it is a pool, and pushed after that, a wall. In a shell it all comes out at once. What is pulled but not thrown stays by your side. Sealed, with a hole and a pull, it leaks at whoever comes near, and looks alive: beside you, or where you root it, or off on its own when you throw it."
const LAYERS := "A Gather after a Shell starts something new, and what you finished waits beside it. When you let go, it goes inside the new thing, if that turns, pulls or is rooted. So a tornado can carry fireballs, and a ball can open into a thing that throws them."
const SHIELDS := "Say Shell with empty hands, and a shield stands where you look. It takes harm until it breaks, and what is left of the blow goes on. Every Pull makes it half as big, twice as strong, and gone twice as fast, so a small one needs the right moment. Shell again mends it, Gather takes it down. It covers one side only: tornadoes, pools and what comes from behind go past it."


## The only rules there are. Everything else follows from them.
func _draw_law_page(page: Rect2) -> void:
	var at := page.position + Vector2(40, 140)
	var wide := 800.0
	_head("The laws", at, wide)
	at.y += 16.0
	for i in Laws.TOLD.size():
		at.y += 10.0
		_write(_display, at + Vector2(4, 36), str(i + 1), 40, RUBRIC)
		for line in _wrap(Laws.TOLD[i], 31, wide - 70.0):
			at.y += 34.0
			_write(_text, at + Vector2(46, 0), line, 31, INK)
		at.y += 14.0
	at = page.position + Vector2(910, 140)
	for part: Array in [["What it can become", SHAPES], ["Layers", LAYERS], ["Your shield", SHIELDS]]:
		_head(part[0], at, wide)
		at.y += 20.0
		for line in _wrap(part[1], 27, wide - 20.0):
			at.y += 31.0
			_write(_text, at + Vector2(4, 0), line, 27, Color(INK, 0.92))
		at.y += 68.0


func _head(text: String, at: Vector2, wide: float) -> void:
	_write(_display, at, text, 42, RUBRIC)
	draw_line(at + Vector2(0, 12), at + Vector2(wide - 10.0, 12), Color(RUBRIC, 0.5), 2.0)


func _draw_word(word: int, at: Vector2, wide: float) -> float:
	var lines := _wrap(Words.LAWS[word], 25, wide - 74.0)
	var tall := 50.0 + lines.size() * 28.0
	_boxes[word] = Rect2(at, Vector2(wide, tall))
	if word == _picked or word == _over:
		draw_rect(_boxes[word], Color(SHADE, 0.85 if word == _picked else 0.45))
	var key := book.label_for(word)
	draw_rect(Rect2(at + Vector2(8, 10), Vector2(42, 38)), INK)
	draw_rect(Rect2(at + Vector2(8, 44), Vector2(42, 5)), Words.COLORS[word])
	var w := _text.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
	_write(_text, at + Vector2(29.0 - w / 2.0, 36), key, 27, PAPER)
	_write(_display, at + Vector2(64, 39), Words.NAMES[word], 36, INK)
	_write(_text, at + Vector2(76.0 + _display.get_string_size(Words.NAMES[word], HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x, 38), Words.HINTS[word], 24, Color(INK, 0.55))
	for i in lines.size():
		_write(_text, at + Vector2(64, 68 + i * 28.0), lines[i], 25, Color(INK, 0.9))
	return tall + 14.0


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
