class_name WordPlayer
extends RefCounted
## Words of your own, in the practice hall. Saying one says every basic word in it,
## in the order and at the pace it was made with, and never sooner than your hands
## can take it. Whatever you press meanwhile waits for its turn, so words can be
## strung together. It also listens while you make a new word.

const LEAST_WAIT := 0.05
const LONGEST_WAIT := 3.0                   # thinking for longer is not part of a word

var sim: SpellSim
var book: Spellbook
var say: Callable                           # (word)
var let_go: Callable

var line: Array[Array] = []                 # [letter, seconds after it]; "" lets the spell go
var making := false
var steps: Array[String] = []
var gaps: Array[float] = []

var _next := 0.0                            # when the one in front may be said
var _said_at := 0.0
var _long := 0.0                            # how long the last step takes by itself


func busy() -> bool:
	return not line.is_empty()


func put(letter: String, wait := LEAST_WAIT) -> void:
	line.append([letter, wait])


func put_all(words: Array[Array]) -> void:
	line.append_array(words)


func update() -> void:
	while not line.is_empty() and sim.time() >= _next and _ready_for(line[0][0]):
		var now: Array = line.pop_front()
		_next = sim.time() + maxf(now[1], LEAST_WAIT)
		if now[0] == "":
			let_go.call()
		else:
			say.call(Words.from_letter(now[0]))


func _ready_for(letter: String) -> bool:
	var c := sim.casters[0]
	if letter == "" or c.heat == 0:              # it will never be cooler than this
		return true
	return c.heat + sim.cost(Words.from_letter(letter)) <= c.limit()


func stop() -> void:
	line.clear()
	_next = 0.0


## What is still to come, for the screen.
func coming() -> String:
	return " ".join(line.map(func(x: Array) -> String: return Words.NAMES[Words.from_letter(x[0])] if x[0] != "" else "and shoot"))


# --- making one ------------------------------------------------------------

func start_making() -> void:
	making = true
	steps = []
	gaps = []


## Notes a step: a letter, or "#" and the number of a word of your own.
func note(step: String) -> void:
	if not making or steps.size() >= Spellbook.LONGEST_SPELL:
		return
	if not steps.is_empty():
		gaps[-1] = snappedf(clampf(sim.time() - _said_at - _long, LEAST_WAIT, LONGEST_WAIT), 0.01)
	steps.append(step)
	gaps.append(Spellbook.START_GAP)
	_said_at = sim.time()
	_long = 0.0
	if step.begins_with("#"):
		var inside := book.unfold(book.own_by(int(step.substr(1))))
		for i in inside.size() - 1:
			_long += inside[i][1]


func told() -> String:
	return book.told({steps = steps})
