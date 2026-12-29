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
const FALLING := [["Falling mana", "falling mana"], ["Meteor", "meteors"], ["Hailstone", "hailstones"], ["Falling spark", "falling sparks"], ["Falling steam", "falling steam"],
	["Falling water", "raindrops"], ["Falling star", "falling stars"], ["Falling storm", "falling storms"]]
const ROCKETS := [["Mana jet", "mana jets"], ["Fire rocket", "fire rockets"], ["Frost sprayer", "frost sprayers"], ["Spark thrower", "spark throwers"], ["Steam rocket", "steam rockets"],
	["Water cannon", "water cannons"], ["Plasma rocket", "plasma rockets"], ["Storm rocket", "storm rockets"]]

var id := 0
var started := 0.0
var released := -1.0
var words: Array[Dictionary] = []          # {word, at}
var heat_line := PackedVector2Array()      # x seconds since start, y heat ratio
var title := "Nothing"
var hits := {}
var power := 0.0
var overheated := false
var shocked := false
var burned := false
var notes := {}
var shown_power := -1.0                    # what the last shown result said


func seconds() -> float:
	return released - started


func headline() -> String:
	if overheated:
		return "Cracked" if shocked else "Too hot"
	if notes.has("held_too_long") and hits.is_empty():
		return "Held too long"
	return title


func detail() -> String:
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
		return "It cracked in the air. Brace it, chill it, or add a shell."
	if notes.has("snuffed"):
		return "You chilled a cool flame and put it out."
	if notes.has("starved"):
		return "The sealed fire ran out of mana."
	if notes.has("fire_faded"):
		return "Loose fire burns out fast. Seal it, spin it or fuse it."
	if notes.has("mana_faded"):
		return "Loose mana leaked away."
	return "It hit nothing."


## False for a lone Brace, which is not worth a report.
func has_gather() -> bool:
	return words.any(func(w: Dictionary) -> bool: return w.word == Words.Id.GATHER)


## Names a spell after what is in the hands when it is let go.
static func name_of(hand: Array[SpellBody]) -> String:
	if hand.is_empty():
		return "Nothing"
	var b := hand[0]
	var echoes := false
	for h in hand:
		echoes = echoes or h.wait > 0.0
		if h.total_mana() > b.total_mana() + 0.01:
			b = h
	var inner := b
	while inner.is_shell and inner.kids.size() > 0:
		inner = inner.kids[0]
	var state := int(b.main_state())
	var noun: Array = LOOSE[state]
	if b.is_whirl():
		noun = WHIRLS[state]
	elif b.orbits:
		noun = HALOS[state]
	elif b.roots:
		noun = TRAPS[state] if b.is_shell else GROUND[state]
	elif b.is_shell and b.holes > 0:
		noun = ROCKETS[state]
	elif b.falls:
		noun = FALLING[state]
	elif b.is_shell and inner.is_whirl():
		noun = ["Bottled " + WHIRLS[state][0].to_lower(), "bottled " + WHIRLS[state][1]]
	elif not b.is_shell and b.splinter:
		noun = ["Ice splinter", "ice splinters"]
	elif b.is_shell and b.mana_in(SpellBody.State.FIRE) > 0.3 and b.mana_in(SpellBody.State.ICE) > 0.3:
		noun = ["Twin-heart ball", "twin-heart balls"]
	elif b.is_shell:
		noun = BALLS[state]
	var how: Array[String] = []
	if b.seek > 0.0: how.append("Hunting")
	if b.pull > 0.0: how.append("Pulling")
	if b.bounce_time > 0.0: how.append("Bouncing")
	if b.drinks: how.append("Hungry")
	if b.senses and not b.roots: how.append("Watching")
	if b.is_shell and b.spin != 0.0: how.append("Curving")
	if b.size > 1.1: how.append("Wide")
	if b.tempo > 1.3: how.append("Quick")
	elif b.tempo < 0.5: how.append("Slow")
	how.resize(mini(how.size(), 2))
	var n := hand.size()
	var many := "Stream of " if echoes and n > 1 else ("Swarm of " if n > 4 else ("Volley of " if n > 2 else ("Twin " if n == 2 else "")))
	var name: String = many + " ".join(how).to_lower() + (" " if how.size() > 0 else "") + noun[1] if n > 1 else " ".join(how).to_lower() + (" " if how.size() > 0 else "") + (noun[0].to_lower() if how.size() > 0 else noun[0])
	return name[0].to_upper() + name.substr(1)


## The same, for a written-down spell.
static func name_of_words(spell: String) -> String:
	var sim := SpellSim.new()
	for i in spell.length():
		sim.say(Words.from_letter(spell[i]))
		sim.casters[0].heat = 0
		sim.casters[0].chill = 0
	return name_of(sim.casters[0].hand)
