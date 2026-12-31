class_name Spellbook
extends RefCounted
## Which key says which word, the words the player made, and the reactions they
## found. Kept on disk.
##
## A word of your own is a list of steps. A step is a basic word or another word of
## your own, so small finds become parts of bigger ones. Your own words only work
## in the practice hall.

const MOST_OWN := 40
const DEEPEST := 6                          # words in words in words
const MOST_FINDS := 80
const LONGEST_NAME := 28
const MOST_WORDS := 240                     # basic words in one of your own, all the way down
const LONGEST_SPELL := 60
const SYMBOLS := {
	KEY_MINUS: "-", KEY_EQUAL: "=", KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_SEMICOLON: ";", KEY_APOSTROPHE: "'",
	KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/", KEY_BACKSLASH: "\\", KEY_QUOTELEFT: "`",
}
## Keys with fixed jobs
const TAKEN: Array[Key] = [KEY_ESCAPE, KEY_MINUS, KEY_EQUAL, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F11, KEY_CTRL, KEY_ALT, KEY_META]
const LAYOUT := 4                           # raise this when the default keys change

## Everything else you can put on a key. Extra mouse buttons count as keys and are
## written as negative numbers.
const ACTIONS := {
	"dash": KEY_SPACE, "book": KEY_TAB, "lab": KEY_F10, "record": KEY_QUOTELEFT,
}
const ACTION_NAMES := {
	"dash": "Dash", "book": "Spellbook", "lab": "Lab view", "record": "Make a word",
}

## For people who hold the mouse in the left hand
const RIGHT_HAND: Array[int] = [
	KEY_U, KEY_I, KEY_O, KEY_P,
	KEY_J, KEY_K, KEY_L, KEY_SEMICOLON,
	KEY_M, KEY_COMMA, KEY_PERIOD, KEY_SLASH,
]

## Words of your own to begin with: name, steps, key. "#Orbit" is the word above it.
const STARTERS: Array[Array] = [
	["Orbit", ["V", "O"], KEY_1],
	["Wake", ["S", "J", "V"], KEY_2],
	["Fireball", ["G", "K", "S", "P"], KEY_F5],
	["Fire beam", ["G", "G", "K", "J", "P", "P"], KEY_F6],
	["Fire spirit", ["G", "G", "K", "#Wake"], KEY_F7],
	["Ice wall", ["G", "G", "F", "R", "P"], KEY_F8],
	["Thunder twister", ["G", "Z", "#Orbit", "X", "G", "G", "K", "O", "P"], KEY_F9],
]
const START_GAP := 0.3

static var file := "user://spellbook.json"  # tests use another one, so they never touch yours

var keys: Array[int] = []                   # 12 keys, in the order they are drawn
var words: Array[int] = []                  # the word on each key
var own: Array[Dictionary] = []             # {id, name, steps, gaps, key}; a step is a letter or "#id", key 0 is none
var actions := {}                           # action -> key
var finds: Array[Dictionary] = []           # reactions, newest first: {name, spell, gaps, story, power}
var _ready_to_save := false


func _init() -> void:
	reset_keys()
	give_starters()
	_ready_to_save = true


func give_starters() -> void:
	for s in STARTERS:
		var steps: Array[String] = []
		var gaps: Array[float] = []
		for step: String in s[1]:
			steps.append(step if step.length() == 1 else "#%d" % own_called(step.substr(1)).id)
			gaps.append(START_GAP)
		make(s[0], steps, gaps, s[2])


func reset_keys() -> void:
	keys.assign(Words.DEFAULT_KEYS.keys())
	words.assign(Words.DEFAULT_KEYS.values())
	actions = ACTIONS.duplicate()
	_make_way()


## The mirror image, for a mouse in the left hand.
func right_hand_keys() -> void:
	keys.assign(RIGHT_HAND)
	words.assign(Words.DEFAULT_KEYS.values())
	actions = ACTIONS.duplicate()
	_make_way()


func _make_way() -> void:
	for w in own:
		if keys.has(w.key) or action_for(w.key) != "":
			w.key = 0


# --- words of your own ------------------------------------------------------

## Adds a word, or changes the one with this id. Returns it, or an empty dictionary
## if it would contain itself.
func make(name: String, steps: Array[String], gaps: Array[float], key := 0, id := 0) -> Dictionary:
	var w := own_by(id)
	if steps.is_empty() or w.is_empty() and own.size() >= MOST_OWN:
		return {}
	for s in steps:
		if s.begins_with("#") and (id > 0 and reaches(int(s.substr(1)), id) or depth_of(int(s.substr(1))) >= DEEPEST):
			return {}
	if unfold({steps = steps, gaps = gaps}).size() >= MOST_WORDS:
		return {}
	if w.is_empty():
		id = 1
		for o in own:
			id = maxi(id, o.id + 1)
		w = {id = id, name = "", steps = steps, gaps = gaps, key = 0, quick = false}
		own.append(w)
	w.name = clean(name) if clean(name) != "" else "Word %d" % w.id
	w.steps = steps
	w.gaps = gaps
	if key != 0:
		bind_own(w.id, key)
	save()
	return w


func own_by(id: int) -> Dictionary:
	for w in own:
		if w.id == id:
			return w
	return {}


func own_called(name: String) -> Dictionary:
	for w in own:
		if w.name == name:
			return w
	return {}


func own_on(key: int) -> Dictionary:
	if key == 0:
		return {}
	for w in own:
		if w.key == key:
			return w
	return {}


## True if `inside` is this word or somewhere in it. Looks into each word only once,
## so a file with words that go round in circles cannot hang the game.
func reaches(id: int, inside: int, seen := {}) -> bool:
	if id == inside:
		return true
	if seen.has(id):
		return false
	seen[id] = true
	for s: String in own_by(id).get("steps", []):
		if s.begins_with("#") and reaches(int(s.substr(1)), inside, seen):
			return true
	return false


func depth_of(id: int, known := {}) -> int:
	if known.has(id):
		return known[id]
	var most := 0
	var w := own_by(id)
	if not w.is_empty():
		for s: String in w.steps:
			if s.begins_with("#"):
				most = maxi(most, depth_of(int(s.substr(1)), known))
	known[id] = most + 1
	return most + 1


## All the basic words in it, with the seconds after each: [[letter, gap], ...]
## Stops at MOST_WORDS: ten words in ten words in ten words would soon be a million.
func unfold(w: Dictionary, known := {}) -> Array[Array]:
	var out: Array[Array] = []
	for i in w.steps.size():
		if out.size() >= MOST_WORDS:
			break
		var step: String = w.steps[i]
		var gap: float = 0.05 if w.get("quick", false) else w.gaps[i]
		if step.begins_with("#"):
			var id := int(step.substr(1))
			if not known.has(id):
				known[id] = [] if own_by(id).is_empty() else unfold(own_by(id), known)
			for x: Array in known[id]:
				out.append([x[0], x[1]])
			if not out.is_empty():
				out[-1][1] = gap
		else:
			out.append([step, gap])
	if out.size() > MOST_WORDS:
		out.resize(MOST_WORDS)
	return out


func letters(w: Dictionary) -> String:
	return "".join(unfold(w).map(func(x: Array) -> String: return x[0]))


## "Gather Gather Kindle + Wake"
func told(w: Dictionary) -> String:
	var parts := PackedStringArray()
	for step: String in w.steps:
		parts.append(own_by(int(step.substr(1))).get("name", "?") if step.begins_with("#") else Words.NAMES[Words.from_letter(step)])
	return " ".join(parts)


## The least time it takes with cool hands, standing still.
func quickest(w: Dictionary) -> float:
	var sim := SpellSim.new()
	var c := sim.casters[0]
	for l in letters(w):
		var word := Words.from_letter(l)
		while c.heat > 0 and c.heat + sim.cost(word) > c.limit():
			sim.step()
		sim.say(word)
		for i in 6:                              # nobody is faster than this
			sim.step()
	return sim.time()


## Puts it on a key. Basic words and fixed keys stay where they are.
func bind_own(id: int, key: int) -> bool:
	if TAKEN.has(key) or keys.has(key) or action_for(key) != "":
		return false
	var there := own_on(key)
	if not there.is_empty():
		there.key = 0
	own_by(id).key = key
	save()
	return true


## Bigger words that used it get its steps instead, so they still work.
func forget_own(id: int) -> void:
	var gone := own_by(id)
	for w in own:
		var steps: Array[String] = []
		var gaps: Array[float] = []
		for i in w.steps.size():
			if w.steps[i] == "#%d" % id:
				for n in gone.steps.size():
					steps.append(gone.steps[n])
					gaps.append(gone.gaps[n] if n < gone.steps.size() - 1 else w.gaps[i])
			else:
				steps.append(w.steps[i])
				gaps.append(w.gaps[i])
		w.steps = steps
		w.gaps = gaps
	own.erase(gone)
	save()


# --- reactions the player found --------------------------------------------

## Writes a cast down if nothing like it is in the book. `anyway` is for casts the
## player asks to keep. Returns true if it is new.
func write_down(r: CastRecord, anyway := false) -> bool:
	var spell := r.spelled()
	for f in finds:
		if f.spell == spell and f.story.is_empty():    # a friend's recipe, cast for the first time
			f.story = r.story.duplicate()
			f.power = r.power
			save()
			return false
		if f.spell == spell if anyway else f.story == r.story:
			if r.power > f.power and f.name == "" and not anyway:
				f.merge({spell = spell, gaps = r.gaps(), power = r.power}, true)      # keep the strongest version
				save()
			return false
	if spell.length() > LONGEST_SPELL:
		return false
	finds.push_front({name = "", spell = spell, gaps = r.gaps(), story = r.story.duplicate(), power = r.power})
	for i in range(finds.size() - 1, -1, -1):      # the oldest one without a name makes room
		if finds.size() <= MOST_FINDS:
			break
		if finds[i].name == "" or i == finds.size() - 1 and finds.all(func(f: Dictionary) -> bool: return f.name != ""):
			finds.remove_at(i)
	save()
	return true


## Keeps the best result of a spell that is in the book.
func stronger(r: CastRecord) -> void:
	var spell := r.spelled()
	for f in finds:
		if f.spell == spell and r.power > f.power:
			f.power = r.power
			save()


func forget(i: int) -> void:
	finds.remove_at(i)
	save()


func call_it(i: int, name: String) -> void:
	finds[i].name = clean(name)
	save()


## The player's own name for a spell, if they gave it one.
func own_name(spell: String) -> String:
	for f in finds:
		if f.spell == spell and f.name != "":
			return f.name
	for w in own:
		if letters(w) == spell:
			return w.name
	return ""


static func clean(name: String) -> String:
	return name.replace("[", "").replace("]", "").strip_escapes().strip_edges().left(LONGEST_NAME)


## A line to send to a friend: the name, the words as letters, and the seconds
## between them in hundredths. "Cinder Egg [GGKKSBGFSP 45 45 40 ...]"
static func to_code(f: Dictionary) -> String:
	var line: String = (f.name if f.name != "" else "No name yet") + " [" + f.spell
	for g: float in f.gaps:
		line += " %d" % roundi(g * 100.0)
	return line + "]"


## Reads such a line. Empty if it is not one.
static func from_code(line: String) -> Dictionary:
	line = line.strip_edges()
	var open := line.find("[")
	if open < 0 or not line.ends_with("]") or line.length() > 500:
		return {}
	var parts := line.substr(open + 1, line.length() - open - 2).strip_edges().split(" ", false)
	if parts.is_empty() or parts[0].length() > LONGEST_SPELL or parts.size() != parts[0].length() + 1:
		return {}
	var gaps: Array[float] = []
	for i in parts[0].length():
		if Words.from_letter(parts[0][i]) < 0 or not parts[i + 1].is_valid_int():
			return {}
		gaps.append(clampf(int(parts[i + 1]) / 100.0, 0.05, 6.0))
	var name := clean(line.left(open))
	return {name = "" if name == "No name yet" else name, spell = parts[0], gaps = gaps, story = [] as Array[String], power = 0.0}


## Adds a friend's recipe. Its story stays empty until you cast it yourself.
func learn(line: String) -> bool:
	var f := from_code(line)
	if f.is_empty() or finds.any(func(x: Dictionary) -> bool: return x.spell == f.spell and x.name == f.name):
		return false
	finds.push_front(f)
	save()
	return true


# --- keys ------------------------------------------------------------------


func action_for(key: int) -> String:
	var name: Variant = actions.find_key(key)
	return name if name != null else ""


func word_for(key: int) -> int:
	var i := keys.find(key)
	return words[i] if i >= 0 else -1


func label_for(word: int) -> String:
	return key_label(keys[words.find(word)])


## Puts a word on another key. Whatever was there moves to the word's old key.
func bind(word: int, key: int) -> bool:
	if TAKEN.has(key):
		return false
	var mine := words.find(word)
	var other := keys.find(key)
	var action := action_for(key)
	if not own_on(key).is_empty():
		own_on(key).key = 0
	if other >= 0:
		words[mine] = words[other]
		words[other] = word
	else:
		if action != "":
			actions[action] = keys[mine]
		keys[mine] = key
	save()
	return true


func bind_action(action: String, key: int) -> bool:
	if TAKEN.has(key):
		return false
	var old: int = actions[action]
	var other := keys.find(key)
	var second := action_for(key)
	if not own_on(key).is_empty():
		own_on(key).key = 0
	if other >= 0:
		keys[other] = old
	elif second != "":
		actions[second] = old
	actions[action] = key
	save()
	return true


func save() -> void:
	if not _ready_to_save:                       # the starters must not write over your file
		return
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({layout = LAYOUT, keys = keys, words = words, own = own, actions = actions, finds = finds}))


func load_saved() -> void:
	if not FileAccess.file_exists(file):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not data is Dictionary or not _sound(data):
		return
	if data.get("layout") != float(LAYOUT):       # from when there were 24 words: keep a copy, start anew
		DirAccess.copy_absolute(file, file.get_basename() + "_old.json")
		return
	for f: Variant in data.finds:
		if f is Dictionary and f.get("name") is String and f.get("gaps") is Array and f.get("spell") is String and f.get("story") is Array and f.get("power") is float:
			var checked := from_code(to_code(f))      # the same rules as for a friend's line
			if not checked.is_empty() and finds.size() < MOST_FINDS:
				checked.power = f.power
				for line: Variant in f.story:
					if line is String:
						checked.story.append(line.left(24))
				finds.append(checked)
	keys.assign(data.keys.map(func(x: float) -> int: return int(x)))
	words.assign(data.words.map(func(x: float) -> int: return int(x)))
	if data.get("actions") is Dictionary:
		for a: String in ACTIONS:
			if data.actions.get(a) is float:
				actions[a] = int(data.actions[a])
	own.clear()
	for w: Variant in data.own:
		if w is Dictionary and w.get("name") is String and w.get("id") is float and w.get("key") is float and w.get("steps") is Array and w.get("gaps") is Array:
			_load_own(w)
	for w in own:                                 # a step that leads nowhere is left out
		for i in range(w.steps.size() - 1, -1, -1):
			if w.steps[i].begins_with("#") and (own_by(int(w.steps[i].substr(1))).is_empty() or reaches(int(w.steps[i].substr(1)), w.id)):
				w.steps.remove_at(i)
				w.gaps.remove_at(i)


func _load_own(w: Dictionary) -> void:
	var steps: Array[String] = []
	var gaps: Array[float] = []
	if w.steps.size() != w.gaps.size() or w.steps.size() > LONGEST_SPELL or own.size() >= MOST_OWN or not own_by(int(w.id)).is_empty():
		return
	for i in w.steps.size():
		var s: Variant = w.steps[i]
		if not (s is String and w.gaps[i] is float) or not (s.length() == 1 and Words.from_letter(s) >= 0 or s.begins_with("#") and s.substr(1).is_valid_int()):
			return
		steps.append(s)
		gaps.append(clampf(w.gaps[i], 0.05, 6.0))
	own.append({id = int(w.id), name = clean(w.name), steps = steps, gaps = gaps, key = int(w.key), quick = w.get("quick") == true})


## A damaged file is ignored rather than half used.
func _sound(data: Dictionary) -> bool:
	if data.get("layout") != float(LAYOUT):
		return data.get("layout") is float
	if not (data.get("keys") is Array and data.get("words") is Array and data.get("own") is Array and data.get("finds") is Array):
		return false
	if data.keys.size() != Words.COUNT or data.words.size() != Words.COUNT:
		return false
	for w in Words.COUNT:
		if not data.words.has(float(w)):
			return false
	var used := {}
	for k: Variant in data.keys:                  # twelve different keys (mouse buttons are below 0)
		if not k is float or k == 0.0 or absf(k) > 1.0e9 or used.has(int(k)):
			return false
		used[int(k)] = true
	return true


static func key_label(key: int) -> String:
	if key < 0:
		return "Mouse %d" % (-key - 4)              # Godot's buttons 8 and 9 are Mouse 4 and 5
	return SYMBOLS.get(key, OS.get_keycode_string(key))
