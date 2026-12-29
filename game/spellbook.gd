class_name Spellbook
extends RefCounted
## Which key says which word, and the player's five saved spells. Kept on disk.

const SLOTS := 5
const SYMBOLS := {
	KEY_MINUS: "-", KEY_EQUAL: "=", KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_SEMICOLON: ";", KEY_APOSTROPHE: "'",
	KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/", KEY_BACKSLASH: "\\", KEY_QUOTELEFT: "`",
}
## Keys with fixed jobs
const TAKEN: Array[Key] = [KEY_ESCAPE, KEY_MINUS, KEY_EQUAL, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F11, KEY_CTRL, KEY_ALT, KEY_META]
const LAYOUT := 2                           # raise this when the default keys change

## Everything else you can put on a key. Extra mouse buttons count as keys and are
## written as negative numbers.
const ACTIONS := {
	"dash": KEY_SPACE, "book": KEY_TAB,
	"spell1": KEY_F5, "spell2": KEY_F6, "spell3": KEY_F7, "spell4": KEY_F8, "spell5": KEY_F9,
}
const ACTION_NAMES := {
	"dash": "Dash", "book": "Spellbook",
	"spell1": "Saved spell 1", "spell2": "Saved spell 2", "spell3": "Saved spell 3", "spell4": "Saved spell 4", "spell5": "Saved spell 5",
}

## For people who hold the mouse in the left hand
const RIGHT_HAND: Array[int] = [
	KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_BACKSPACE,
	KEY_Y, KEY_U, KEY_I, KEY_O, KEY_P, KEY_BRACKETLEFT,
	KEY_H, KEY_J, KEY_K, KEY_L, KEY_SEMICOLON, KEY_APOSTROPHE,
	KEY_B, KEY_N, KEY_M, KEY_COMMA, KEY_PERIOD, KEY_SLASH,
]

## Written with the letters in Words.LETTERS, with the gap after each word.
const STARTERS: Array[Array] = [
	["GKSP", [0.4, 0.3, 0.3, 0.25]],
	["GKGSSPXX", [0.5, 0.35, 0.35, 0.3, 0.3, 0.3, 0.3, 0.25]],
	["GGKUOP", [0.5, 0.5, 0.3, 0.2, 0.3, 0.25]],
	["GGZSP", [0.5, 0.45, 0.3, 0.3, 0.25]],
	["GGKSBLPXX", [0.5, 0.45, 0.35, 0.3, 0.2, 0.35, 0.35, 0.35, 0.25]],
]

static var file := "user://spellbook.json"  # tests use another one, so they never touch yours

var keys: Array[int] = []                   # 24 keys, in the order they are drawn
var words: Array[int] = []                  # the word on each key
var spells: Array[Dictionary] = []          # {spell, gaps, name}
var actions := {}                           # action -> key
var found: Array[String] = []               # reactions you have seen
var old_options := {}                       # from before there was a settings file


func _init() -> void:
	reset_keys()
	for s in STARTERS:
		spells.append({spell = s[0], gaps = s[1], name = CastRecord.name_of_words(s[0])})


func reset_keys() -> void:
	keys.assign(Words.DEFAULT_KEYS.keys())
	words.assign(Words.DEFAULT_KEYS.values())
	actions = ACTIONS.duplicate()


## The mirror image, for a mouse in the left hand.
func right_hand_keys() -> void:
	keys.assign(RIGHT_HAND)
	words.assign(Words.DEFAULT_KEYS.values())
	actions = ACTIONS.duplicate()


## True the first time.
func discover(name: String) -> bool:
	if found.has(name):
		return false
	found.append(name)
	save()
	return true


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
	if other >= 0:
		keys[other] = old
	elif second != "":
		actions[second] = old
	actions[action] = key
	save()
	return true


func keep(slot: int, record: CastRecord) -> void:
	var spell := ""
	var gaps: Array[float] = []
	for i in record.words.size():
		spell += Words.LETTERS[record.words[i].word]
		var next: float = record.words[i + 1].at if i + 1 < record.words.size() else record.seconds()
		gaps.append(snappedf(next - record.words[i].at, 0.001))
	spells[slot] = {spell = spell, gaps = gaps, name = record.title}
	save()


func save() -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({layout = LAYOUT, keys = keys, words = words, spells = spells, actions = actions, found = found}))


func load_saved() -> void:
	if not FileAccess.file_exists(file):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not data is Dictionary or not _sound(data):
		return
	spells.assign(data.spells)
	if data.get("layout") != float(LAYOUT):
		return                                   # keys from an older layout: keep the spells only
	keys.assign(data.keys.map(func(x: float) -> int: return int(x)))
	words.assign(data.words.map(func(x: float) -> int: return int(x)))
	for old: String in ["aim_speed", "height"]:
		if data.get(old) is float:
			old_options[old] = data[old]
	if data.get("actions") is Dictionary:
		for a: String in ACTIONS:
			if data.actions.get(a) is float:
				actions[a] = int(data.actions[a])
	if data.get("found") is Array:
		for name: Variant in data.found:
			if name is String and not found.has(name):
				found.append(name)


## A damaged or old file is ignored rather than half used.
func _sound(data: Dictionary) -> bool:
	if not (data.get("keys") is Array and data.get("words") is Array and data.get("spells") is Array):
		return false
	if data.keys.size() != Words.COUNT or data.words.size() != Words.COUNT or data.spells.size() != SLOTS:
		return false
	for w in Words.COUNT:
		if not data.words.has(float(w)):
			return false
	for s: Variant in data.spells:
		if not (s is Dictionary and s.get("spell") is String and s.get("gaps") is Array and s.get("name") is String and s.gaps.size() == s.spell.length()):
			return false
		for i in s.spell.length():
			if Words.from_letter(s.spell[i]) < 0:
				return false
	return true


static func key_label(key: int) -> String:
	if key < 0:
		return "Mouse %d" % (-key - 4)              # Godot's buttons 8 and 9 are Mouse 4 and 5
	return SYMBOLS.get(key, OS.get_keycode_string(key))
