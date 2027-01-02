class_name Words
## The twelve basic words. Each changes one plain thing about what you hold: how
## much there is, how hot, wet or charged it is, what is round it, and how it is
## pushed, pulled, turned or held. Everything else is a combination.
##
## Numbers and names live here; what a word does is in SpellSim._apply().

enum Id { GATHER, KINDLE, FREEZE, CHARGE, CHILL, SHELL, PIERCE, SPLIT, PUSH, PULL, SPIN, ROOT }

const COUNT := 12

const NAMES: Array[String] = ["Gather", "Kindle", "Freeze", "Charge", "Chill", "Shell", "Pierce", "Split", "Push", "Pull", "Spin", "Root"]

## One letter each, for writing spells down in tests and saved files.
const LETTERS := "GKFZCSJXPVOR"

## Heat added by saying the word. One gather is 1200, the limit is 1800, and
## standing still cools 2400 per second.
const HEAT: Array[int] = [1200, 840, 840, 840, 0, 600, 480, 600, 600, 600, 480, 480]

const GROUPS := {
	"Matter": [Id.GATHER, Id.KINDLE, Id.FREEZE, Id.CHARGE],
	"Hands": [Id.CHILL, Id.SHELL, Id.PIERCE, Id.SPLIT],
	"Motion": [Id.PUSH, Id.PULL, Id.SPIN, Id.ROOT],
}

const COLORS: Array[Color] = [
	Color("7fb8ff"), Color("ffb13d"), Color("a5f0ff"), Color("d3a6ff"),
	Color("7ff0f0"), Color("d9f1ff"), Color("ff8a6b"), Color("ff9d6b"),
	Color("ffe08a"), Color("b48cff"), Color("6fe3d0"), Color("c9a06a"),
]

const HINTS: Array[String] = [
	"adds mana", "adds heat", "adds cold and water", "adds charge",
	"cools your hand", "a wall round it", "a hole in it", "halves it",
	"away from you", "towards each other", "round and round", "holds it to the ground",
]

const LAWS: Array[String] = [
	"Takes 4 mana from the air where you stand. Mana holds heat and charge, and it is the fuel that burns. More than three are heavy: you walk and cool slower. After a Shell, a Gather starts a new layer: the next words go to that one.",
	"Everything loose gets one degree hotter. Hot, dry mana burns and heats itself. Ice melts, and hot water swells into steam.",
	"Everything loose gets colder and draws water from the air. Wet mana cannot burn. Holding something cold also cools your hands.",
	"Everything loose gets one volt more. Charge leaps to whoever is near, and jumps between charged things that stand close to each other. Every jump leaves heat behind.",
	"Cools your hand over 0.2 seconds. Add heat before it sinks in and you get a shock. It also takes some heat out of the outer layer.",
	"Puts one wall round everything you hold. It opens when it hits something or when the pressure wins. Two walls are thicker than one. With empty hands it is a shield, and Pull makes that smaller and stronger.",
	"A hole. Loose magic streams out of your hands and follows your aim: the more there is, the longer, until your next word or a dash. Sealed magic leaks out, and if it also pulls, it leaks towards whatever comes near.",
	"Every piece becomes two halves, side by side.",
	"Throws it forward. A wall keeps it together on the way; loose magic spreads into a wave. After Root it cannot fly, so it grows out of the ground.",
	"Draws things together. Loose pieces in your hand melt into one, and what is in a shell is squeezed. Thrown, it bends towards others and they towards it. Not thrown, it is drawn to you and stays by your side.",
	"Turns it. Loose magic becomes a whirlwind, a shell flies in a curve and scatters. What is drawn to you and turns, circles you.",
	"Holds it to the ground where it lands. Loose magic becomes a pool, a shell becomes a trap that opens when someone comes near.",
]

## Four keys in three rows, under the left hand. The tiles on screen sit the same way.
const DEFAULT_KEYS := {
	KEY_Q: Id.PIERCE, KEY_W: Id.SPLIT, KEY_E: Id.CHILL, KEY_R: Id.SPIN,
	KEY_A: Id.PUSH, KEY_S: Id.SHELL, KEY_D: Id.KINDLE, KEY_F: Id.GATHER,
	KEY_Z: Id.ROOT, KEY_X: Id.FREEZE, KEY_C: Id.CHARGE, KEY_V: Id.PULL,
}


static func from_letter(letter: String) -> int:
	return LETTERS.find(letter)
