class_name Reactions
## What happens when two kinds of magic meet. One table for everything: inside a
## shell, in the air, on the ground, and when a blast washes over something.
## Results can react again, and that is how small steps build up to big spells.

const RAW := SpellBody.State.RAW
const FIRE := SpellBody.State.FIRE
const ICE := SpellBody.State.ICE
const BOLT := SpellBody.State.BOLT
const STEAM := SpellBody.State.STEAM
const WATER := SpellBody.State.WATER
const PLASMA := SpellBody.State.PLASMA
const STORM := SpellBody.State.STORM

const STATE_NAMES: Array[String] = ["Mana", "Fire", "Ice", "Lightning", "Steam", "Water", "Plasma", "Storm"]

## JOIN: they become `makes`. BURST: equal parts go up in steam. DOUSE: fire dies.
## SHATTER: ice flies apart. FREE: the storm's lightning gets out. LEAP: it strikes.
enum Kind { JOIN, BURST, DOUSE, SHATTER, FREE, LEAP }

## Mana does more than its share: a little of one thing changes up to this many
## times as much of the other.
const REACH := 3.0

## a, b, kind, makes, strength, name, what the spellbook says
const PAIRS: Array[Array] = [
	[FIRE, ICE, Kind.BURST, STEAM, 1.0, "Steam", "They cancel out and burst into steam, which shoves everything away."],
	[FIRE, BOLT, Kind.JOIN, PLASMA, 1.0, "Plasma", "Burns like fire, then leaps like lightning. Hard to hold."],
	[FIRE, STEAM, Kind.JOIN, STEAM, 1.5, "Scald", "The steam swells to one and a half times as much."],
	[FIRE, WATER, Kind.DOUSE, STEAM, 1.0, "Douse", "Water puts out twice as much fire, with a puff of steam."],
	[FIRE, PLASMA, Kind.JOIN, PLASMA, 1.0, "Feed", "Plasma eats the fire and grows."],
	[FIRE, STORM, Kind.FREE, BOLT, 1.0, "Dry lightning", "The heat dries the cloud and lets all its lightning out at once."],
	[ICE, BOLT, Kind.SHATTER, ICE, 1.0, "Shatter", "The ice flies apart into splinters that go through things."],
	[ICE, STEAM, Kind.JOIN, WATER, 1.0, "Condense", "Steam cools down and drops as water."],
	[ICE, WATER, Kind.JOIN, ICE, 1.0, "Freeze over", "All of it turns to ice. Works on puddles too."],
	[ICE, PLASMA, Kind.BURST, STEAM, 1.5, "Flash steam", "A much harder burst than fire and ice."],
	[ICE, STORM, Kind.SHATTER, ICE, 1.6, "Hail", "The cloud throws the ice everywhere."],
	[BOLT, STEAM, Kind.JOIN, STORM, 1.0, "Storm", "A cloud that hangs there and strikes again and again."],
	[BOLT, WATER, Kind.JOIN, STORM, 1.0, "Live water", "Charged water. A puddle shocks everyone who stands in it."],
	[BOLT, PLASMA, Kind.JOIN, PLASMA, 1.2, "Overload", "The plasma grows by a fifth."],
	[BOLT, STORM, Kind.LEAP, BOLT, 1.3, "Thunder", "The cloud lets go of everything in one strike."],
	[STEAM, WATER, Kind.JOIN, WATER, 1.0, "Rain", "Steam and water fall together as water."],
	[STEAM, PLASMA, Kind.BURST, STEAM, 1.4, "Superheat", "The steam bursts far and wide."],
	[STEAM, STORM, Kind.JOIN, STORM, 1.2, "Thunderhead", "The cloud grows by a fifth."],
	[WATER, PLASMA, Kind.BURST, STEAM, 2.0, "Boil over", "The hardest burst there is."],
	[WATER, STORM, Kind.JOIN, STORM, 1.0, "Downpour", "The water joins the storm."],
	[PLASMA, STORM, Kind.LEAP, BOLT, 1.6, "Skyfire", "One huge strike that leaps through everyone."],
]

## Things that happen to targets, shells and the floor.
const EFFECTS: Array[Array] = [
	["Conduct", "Lightning on someone soaked", "Hits much harder and jumps on almost unweakened."],
	["Frozen solid", "Ice on someone soaked", "Freezes them for twice as long."],
	["Break", "Lightning or a hard knock on someone frozen", "The ice bursts off them in splinters."],
	["Thaw", "Heat on someone frozen", "They are free, but soaked."],
	["Put out", "Water or ice on someone burning", "The flames die."],
	["Fan the flames", "Steam on someone burning", "They burn longer."],
	["Spread", "Someone burning next to someone else", "The fire jumps across."],
	["Catch fire", "A whirlwind over someone burning", "It becomes a fire tornado."],
	["Slip", "Someone on an ice floor", "They slide when pushed."],
	["Grow", "Two pools of the same kind", "They flow into one bigger pool."],
	["Clash", "Two shells from different spells", "The weaker one breaks. The other flies on, but cracked."],
	["Stuck", "A rooted shell on someone", "It sticks to them until it opens."],
]

## What a thing becomes when something washes over it: WASH[what comes][what it was].
## The words Kindle, Freeze and Charge use this too.
const WASH: Array[Array] = [
	# RAW,    FIRE,   ICE,    BOLT,   STEAM,  WATER,  PLASMA, STORM
	[RAW, FIRE, ICE, BOLT, STEAM, WATER, PLASMA, STORM],        # mana changes nothing
	[FIRE, FIRE, WATER, PLASMA, STEAM, STEAM, PLASMA, BOLT],    # fire
	[ICE, RAW, ICE, RAW, WATER, ICE, BOLT, WATER],              # ice
	[BOLT, PLASMA, ICE, BOLT, STORM, STORM, PLASMA, STORM],     # lightning (ice shatters instead)
	[RAW, FIRE, WATER, STORM, STEAM, WATER, PLASMA, STORM],     # steam
	[WATER, RAW, ICE, STORM, WATER, WATER, STEAM, STORM],       # water
	[PLASMA, PLASMA, STEAM, PLASMA, STEAM, STEAM, PLASMA, PLASMA],  # plasma
	[BOLT, PLASMA, ICE, BOLT, STORM, STORM, PLASMA, STORM],     # storm
]

static var _by_pair := {}


## The row of PAIRS for two different states, or an empty array for plain mana.
static func meet(a: SpellBody.State, b: SpellBody.State) -> Array:
	if _by_pair.is_empty():
		for p in PAIRS:
			_by_pair[p[0] * 8 + p[1]] = p
	return _by_pair.get(mini(a, b) * 8 + maxi(a, b), [])


static func count() -> int:
	return PAIRS.size() + EFFECTS.size()
