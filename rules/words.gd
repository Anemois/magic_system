class_name Words
## Every word a mage can say. Numbers and names live here; what a word does to
## a spell is in SpellSim._apply().

enum Id {
	GATHER, KINDLE, FREEZE, CHARGE,
	CHILL, BRACE, FUSE, SLOW, HASTE,
	SHELL, PIERCE, SENSE, DELAY, DRINK,
	PUSH, LIFT, SPIN, SEEK, ROOT, ORBIT,
	PULL, SPLIT, ECHO, WIDEN,
}

const COUNT := 24

const NAMES: Array[String] = [
	"Gather", "Kindle", "Freeze", "Charge",
	"Chill", "Brace", "Fuse", "Slow", "Haste",
	"Shell", "Pierce", "Sense", "Delay", "Drink",
	"Push", "Lift", "Spin", "Seek", "Root", "Orbit",
	"Pull", "Split", "Echo", "Widen",
]

## One letter each, for writing spells down in tests and saved files.
const LETTERS := "GKFZCBUWHSJNDTPLOERQVXYI"

## Heat added by saying the word. One gather is 1200, the normal limit is 1800,
## and standing still cools 2400 per second.
const HEAT: Array[int] = [
	1200, 840, 840, 840,
	0, 360, 360, 480, 480,
	600, 480, 480, 480, 480,
	600, 600, 480, 480, 480, 480,
	480, 600, 480, 480,
]

const GROUPS := {
	"Matter": [Id.GATHER, Id.KINDLE, Id.FREEZE, Id.CHARGE],
	"Steady": [Id.CHILL, Id.BRACE, Id.FUSE, Id.SLOW, Id.HASTE],
	"Shells": [Id.SHELL, Id.PIERCE, Id.SENSE, Id.DELAY, Id.DRINK],
	"Motion": [Id.PUSH, Id.LIFT, Id.SPIN, Id.SEEK, Id.ROOT, Id.ORBIT],
	"Shape": [Id.PULL, Id.SPLIT, Id.ECHO, Id.WIDEN],
}

const COLORS: Array[Color] = [
	Color("7fb8ff"), Color("ffb13d"), Color("a5f0ff"), Color("d3a6ff"),
	Color("7ff0f0"), Color("e8d9a8"), Color("ff9fc0"), Color("8fa8e0"), Color("fff27a"),
	Color("d9f1ff"), Color("ff8a6b"), Color("9cf08a"), Color("ffd0a0"), Color("70e0b0"),
	Color("ffe08a"), Color("bfe6ff"), Color("6fe3d0"), Color("ff7fa8"), Color("c9a06a"), Color("b9c4ff"),
	Color("b48cff"), Color("ff9d6b"), Color("ffc9e6"), Color("a8e39a"),
]

const HINTS: Array[String] = [
	"adds mana", "sets alight", "turns to ice", "turns to lightning",
	"cools your hand", "raises the limit", "melts into one", "slows its time", "speeds its time",
	"seals it", "makes a hole", "opens when near", "bounces, then opens", "eats magic",
	"throws it", "tosses it up", "makes it whirl", "hunts a target", "sticks where it lands", "circles you",
	"draws things in", "halves in space", "halves in time", "spreads it out",
]

const LAWS: Array[String] = [
	"Adds 4 mana to your hands. Loose mana leaks slowly and takes on whatever touches it: fire, ice or lightning.",
	"Loose mana catches fire. Fire burns fast when loose and builds pressure when sealed. Ice melts back into mana.",
	"Loose mana turns to ice. Ice keeps almost forever and freezes what it hits. Ice and fire together make steam, which takes up a lot of room.",
	"Loose mana turns to lightning. It leaps to the nearest target, then the next, losing half each time.",
	"Cools your hand over 0.2 seconds. Add heat before it sinks in and you get a shock. It also lets some pressure out of a shell, so a steady rhythm of chills can hold a spell for as long as you like. With cool hands it puts loose fire out.",
	"Your hands bear more heat until you let go, and the outer shell gets thicker. The extra heat shrinks with each Brace in the same spell.",
	"Loose things of one kind become a single body, and so do shells. One big flame burns no faster than one small flame.",
	"Time runs slower for it: burning, pressure, movement and timers. Good for long spells.",
	"Time runs faster for it. Undo a Slow just before you let go.",
	"Seals everything in your hands. A shell opens when it hits something or when the pressure inside wins.",
	"A pierced shell leaks its contents as a jet, and the jet pushes it along. A pierced loose thing passes through what it hits.",
	"It opens by itself when a target comes near.",
	"It bounces off everything for one second, then opens. Say it again for one more second.",
	"It swallows loose magic that touches it, and grows. Explosions make its shell stronger.",
	"Throws it forward. Say it again for more speed.",
	"Tosses it up. From then on it has weight, so it comes down, and hits harder the faster it falls.",
	"A loose whirl holds itself together, carries off what is near and keeps burning. A spinning shell curves and scatters in a spiral.",
	"It turns towards the nearest target.",
	"It falls and sticks where it lands. Loose fire becomes burning ground. A shell becomes a trap, and the ground steadies it as your hands do.",
	"It circles you instead of leaving, as steady as in your hands. Press Space with empty hands to send it off.",
	"Targets and loose magic are drawn towards it.",
	"Every piece becomes two halves, side by side. Too small to halve means it stays whole.",
	"Every piece becomes two halves, one leaving a moment later.",
	"Wider and thinner: more reach, less bite.",
]

## Right-hand layout: the tiles on screen sit where the keys do.
const DEFAULT_KEYS := {
	KEY_6: Id.PIERCE, KEY_7: Id.SENSE, KEY_8: Id.DELAY, KEY_9: Id.DRINK, KEY_0: Id.ORBIT, KEY_MINUS: Id.ROOT,
	KEY_Y: Id.ECHO, KEY_U: Id.SPLIT, KEY_I: Id.SPIN, KEY_O: Id.WIDEN, KEY_P: Id.PULL, KEY_BRACKETLEFT: Id.SEEK,
	KEY_H: Id.CHILL, KEY_J: Id.GATHER, KEY_K: Id.KINDLE, KEY_L: Id.SHELL, KEY_SEMICOLON: Id.PUSH, KEY_APOSTROPHE: Id.LIFT,
	KEY_B: Id.BRACE, KEY_N: Id.FREEZE, KEY_M: Id.CHARGE, KEY_COMMA: Id.FUSE, KEY_PERIOD: Id.SLOW, KEY_SLASH: Id.HASTE,
}


static func from_letter(letter: String) -> int:
	return LETTERS.find(letter)
