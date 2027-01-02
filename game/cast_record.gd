class_name CastRecord
extends RefCounted
## What happened to one cast, from the first word to the last spark. Also gives
## spells their names.

## One and many, by state: mana, fire, ice, lightning, steam, water, plasma, storm
const BALLS := [["Mana ball", "mana balls"], ["Fireball", "fireballs"], ["Ice ball", "ice balls"], ["Ball lightning", "lightning balls"], ["Steam bomb", "steam bombs"],
	["Water ball", "water balls"], ["Plasma ball", "plasma balls"], ["Storm in a bottle", "bottled storms"]]
const WHIRLS := [["Whirlwind", "whirlwinds"], ["Fire tornado", "fire tornadoes"], ["Blizzard", "blizzards"], ["Thunderstorm", "thunderstorms"], ["Steam devil", "steam devils"],
	["Waterspout", "waterspouts"], ["Plasma vortex", "plasma vortices"], ["Hurricane", "hurricanes"]]
const LOOSE := [["Mana", "mana drops"], ["Flame", "flames"], ["Frost", "frost shards"], ["Spark", "sparks"], ["Steam", "steam puffs"],
	["Water", "water drops"], ["Plasma", "plasma sparks"], ["Storm cloud", "storm clouds"]]
const GROUND := [["Mana pool", "mana pools"], ["Burning ground", "burning grounds"], ["Frozen ground", "frozen grounds"], ["Tesla coil", "tesla coils"], ["Steam vent", "steam vents"],
	["Puddle", "puddles"], ["Plasma pool", "plasma pools"], ["Live water", "live pools"]]
const TRAPS := [["Mana trap", "mana traps"], ["Fire trap", "fire traps"], ["Ice trap", "ice traps"], ["Shock trap", "shock traps"], ["Steam trap", "steam traps"],
	["Water trap", "water traps"], ["Plasma trap", "plasma traps"], ["Storm trap", "storm traps"]]
const HALOS := [["Mana halo", "mana halos"], ["Fire halo", "fire halos"], ["Ice halo", "ice halos"], ["Spark halo", "spark halos"], ["Steam halo", "steam halos"],
	["Water halo", "water halos"], ["Plasma halo", "plasma halos"], ["Storm halo", "storm halos"]]
const ROCKETS := [["Mana jet", "mana jets"], ["Fire rocket", "fire rockets"], ["Frost sprayer", "frost sprayers"], ["Spark thrower", "spark throwers"], ["Steam rocket", "steam rockets"],
	["Water cannon", "water cannons"], ["Plasma rocket", "plasma rockets"], ["Storm rocket", "storm rockets"]]

const BEAMS := [["Mana beam", "mana beams"], ["Fire beam", "fire beams"], ["Ice beam", "ice beams"], ["Lightning beam", "lightning beams"], ["Steam jet", "steam jets"],
	["Water jet", "water jets"], ["Plasma beam", "plasma beams"], ["Storm beam", "storm beams"]]
const WAVES := [["Shockwave", "shockwaves"], ["Wall of fire", "walls of fire"], ["Avalanche", "avalanches"], ["Rolling thunder", "rolling thunders"], ["Rolling steam", "steam waves"],
	["Tidal wave", "tidal waves"], ["Plasma wave", "plasma waves"], ["Storm front", "storm fronts"]]
const ORBS := [["Mana orb", "mana orbs"], ["Fire orb", "fire orbs"], ["Ice orb", "ice orbs"], ["Spark orb", "spark orbs"], ["Steam orb", "steam orbs"],
	["Water orb", "water orbs"], ["Plasma orb", "plasma orbs"], ["Storm orb", "storm orbs"]]
const PILLARS := [["Standing mana", "standing mana"], ["Pillar of fire", "pillars of fire"], ["Ice pillar", "ice pillars"], ["Lightning rod", "lightning rods"], ["Geyser", "geysers"],
	["Fountain", "fountains"], ["Pillar of plasma", "pillars of plasma"], ["Storm pillar", "storm pillars"]]
const WALLS := [["Veil of mana", "veils of mana"], ["Curtain of fire", "curtains of fire"], ["Ice wall", "ice walls"], ["Wall of lightning", "walls of lightning"], ["Wall of steam", "walls of steam"],
	["Waterfall", "waterfalls"], ["Wall of plasma", "walls of plasma"], ["Storm wall", "storm walls"]]
const SPIRITS := [["Mana spirit", "mana spirits"], ["Fire spirit", "fire spirits"], ["Ice spirit", "ice spirits"], ["Spark spirit", "spark spirits"], ["Steam spirit", "steam spirits"],
	["Water spirit", "water spirits"], ["Plasma spirit", "plasma spirits"], ["Storm spirit", "storm spirits"]]

var id := 0
var started := 0.0
var released := -1.0
var words: Array[Dictionary] = []          # {word, at}
var heat_line := PackedVector2Array()      # x seconds since start, y heat ratio
var title := "Nothing"
var hits := {}
var power := 0.0
var overheated := false
var broken_by := 0                         # see Caster: below zero it was not a word
var shocked := false
var burned := false
var notes := {}
var shown_power := -1.0                    # what the last shown result said
var done := false                          # reported for good
var written := false                       # looked up in the notebook
var story: Array[String] = []              # what the laws did with it, in order
var story_at: Array[float] = []            # seconds after the shot, below zero in the hand
const LONGEST_STORY := 14
const KINDS := ["mana", "fire", "ice", "spark", "steam", "water", "plasma", "storm"]


func seconds() -> float:
	return released - started


## Adds a line to the story. A swarm doing the same thing counts once.
func tell(name: String, at: float) -> void:
	if story.size() < LONGEST_STORY and (story.is_empty() or story[-1] != name):
		story.append(name)
		story_at.append(at)


func spelled() -> String:
	var out := ""
	for w in words:
		out += Words.LETTERS[w.word]
	return out


func gaps() -> Array[float]:
	var out: Array[float] = []
	for i in words.size():
		var next: float = words[i + 1].at if i + 1 < words.size() else maxf(seconds(), words[i].at)
		out.append(snappedf(next - words[i].at, 0.001))
	return out


func headline() -> String:
	if overheated:
		return "Cracked" if shocked else ("Shaken loose" if broken_by == Caster.BY_HIT else "Too hot")
	if notes.has("held_too_long") and hits.is_empty():
		return "Held too long"
	return title


func detail() -> String:
	if overheated and broken_by == Caster.BY_HIT:
		return "A hit burst it in your hands. The more you hold, the more it shakes."
	if overheated and broken_by == Caster.BY_DASH:
		return "You dashed with hot hands. A dash is a word's worth of heat, more with full hands."
	if overheated:
		var last: Dictionary = words[-1]
		var gap := 0.0
		var before := "nothing"
		if words.size() > 1:
			gap = last.at - words[-2].at
			before = Words.NAMES[words[-2].word]
		if shocked:
			return "%s came %.2f s after a chill. Wait for the hiss to stop." % [Words.NAMES[last.word], gap]
		return "%s came %.2f s after %s. Wait longer, or chill first." % [Words.NAMES[last.word], gap, before]
	if hits.size() > 0:
		return "Hit %d, power %.1f, cast in %.2f s" % [hits.size(), power, seconds()]
	if notes.has("held_too_long"):
		return "It cracked in your hands. Shoot sooner, or chill it while you aim."
	if burned:
		return "It burst beside you. Push it away before you let go."
	if notes.has("crack"):
		return "It cracked in the air. Say Shell twice, chill it, or put cold round it."
	if notes.has("snuffed"):
		return "You chilled a cool flame and put it out."
	if notes.has("starved"):
		return "The sealed fire ran out of mana."
	if notes.has("fire_faded"):
		return "Loose fire burns out fast. Seal it, or hold it close with Pull."
	if notes.has("mana_faded"):
		return "Loose mana leaked away."
	return "It hit nothing."


## False for a spell with nothing in it, which is not worth a report.
func has_gather() -> bool:
	return words.any(func(w: Dictionary) -> bool: return w.word == Words.Id.GATHER)


## Names a spell after what is in the hands when it is let go. What was finished
## first goes inside what was made after it: "Fire tornado with spark orbs".
static func name_of(hand: Array[SpellBody]) -> String:
	if hand.is_empty():
		return "Nothing"
	var outside := hand.filter(func(b: SpellBody) -> bool: return not b.done and b.can_hold())
	var inside := hand.filter(func(b: SpellBody) -> bool: return b.done)
	if outside.is_empty() and not inside.is_empty() and inside.size() < hand.size():      # nothing can carry them yet
		var newest := hand.filter(func(b: SpellBody) -> bool: return not b.done)
		return _called(_biggest(newest), newest.size()) + " and " + _called(_biggest(inside), inside.size()).to_lower()
	if outside.is_empty():
		outside = hand
		inside = []
	var b := _biggest(outside)
	var name := _called(b, outside.size())
	if not b.is_shell:
		inside.append_array(b.kids)
	if not inside.is_empty():
		name += " with " + _called(_biggest(inside), inside.size()).to_lower()
	return name


static func _biggest(things: Array) -> SpellBody:
	var b: SpellBody = things[0]
	for h: SpellBody in things:
		if h.total_mana() > b.total_mana() + 0.01:
			b = h
	return b


static func _called(b: SpellBody, n: int) -> String:
	var how := ""
	if b.wills() and b.roots:
		how = "Standing"
	elif b.roams():
		how = "Roaming"
	elif b.bound() and not b.lives() and not b.circles():
		how = "Floating"
	elif b.pull > 0 and b.pushed > 0:
		how = "Hunting"
	elif b.is_shell and b.spin != 0.0 and not b.bound() and not b.roots:
		how = "Curving"
	var noun := _noun(b)
	var many := "Swarm of " if n > 4 else ("Volley of " if n > 2 else ("Twin " if n == 2 else ""))
	var name: String = noun[0] if n == 1 else noun[1]
	if how != "":
		name = how + " " + name.to_lower()
	name = many + (name.to_lower() if many != "" else name)
	return name[0].to_upper() + name.substr(1)


static func _noun(b: SpellBody) -> Array:
	var state := int(b.main_state())
	if b.is_whirl():
		return WHIRLS[state]
	if b.wills():
		return SPIRITS[state]
	if b.roots:
		return TRAPS[state] if b.is_shell else (GROUND[state] if b.rise == 0 else (PILLARS[state] if b.rise == 1 else WALLS[state]))
	if b.lives():
		return SPIRITS[state]
	if b.circles():
		return HALOS[state] if b.is_shell else ORBS[state]
	if not b.is_shell:
		if b.holes > 0 and b.pull == 0:
			return BEAMS[state]
		if b.bound():
			return ORBS[state]
		if b.splinter:
			return ["Ice splinter", "ice splinters"]
		return WAVES[state] if b.pushed > 0 and b.pull == 0 else LOOSE[state]
	if b.holes > 0:
		return ROCKETS[state]
	var inner := b
	while inner.is_shell and inner.kids.size() > 0:
		inner = _biggest(inner.kids)
	if inner.is_whirl() or inner.lives() or inner.circles():
		var held := _noun(inner)
		return ["Bottled " + held[0].to_lower(), "bottled " + held[1]]
	var both := _heart_and_coat(b)
	return BALLS[state] if both == "" else [both, both.to_lower().replace(" heart", " hearts")]


## "Fire heart in ice", or nothing if it is the same all the way through.
static func _heart_and_coat(b: SpellBody) -> String:
	var kinds: Array[int] = []
	for l in b.layers():
		if not l.things.is_empty():
			kinds.append(l.things[0].state)
	if kinds.size() < 2 or kinds[0] == kinds[-1]:
		return ""
	return "%s heart in %s" % [KINDS[kinds[0]].capitalize(), KINDS[kinds[-1]]]


## The same, for a written-down spell.
static func name_of_words(spell: String) -> String:
	return name_of(said(spell))


## What these words make, said one by one with cool hands.
static func said(spell: String) -> Array[SpellBody]:
	var sim := SpellSim.new()
	for i in spell.length():
		sim.say(Words.from_letter(spell[i]))
		sim.casters[0].heat = 0
		sim.casters[0].chill = 0
	return sim.casters[0].hand
