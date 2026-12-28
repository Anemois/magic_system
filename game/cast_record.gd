class_name CastRecord
extends RefCounted
## What happened to one cast, from the first word to the last spark.

var id := 0
var started := 0.0
var released := -1.0
var words: Array[Dictionary] = []          # {word, at}
var heat_line := PackedVector2Array()      # x seconds since start, y heat ratio
var hits := {}
var power := 0.0
var overheated := false
var shocked := false
var burned := false
var notes := {}
var done := false


func seconds() -> float:
	return released - started


func headline() -> String:
	if overheated:
		return "Cracked" if shocked else "Too hot"
	if hits.size() == 3:
		return "Swarm"
	if hits.size() > 0:
		return "Hit" if hits.size() == 1 else "Double hit"
	return "Burned" if burned else "Missed"


func detail() -> String:
	if overheated:
		var last: Dictionary = words[-1]
		var gap := 0.0
		var before := "nothing"
		if words.size() > 1:
			gap = last.at - words[-2].at
			before = SpellSim.WORD_NAMES[words[-2].word]
		if shocked:
			return "%s came %.2f s after a chill. Wait for the hiss to stop." % [SpellSim.WORD_NAMES[last.word], gap]
		return "%s came %.2f s after %s. Wait longer, or chill first." % [SpellSim.WORD_NAMES[last.word], gap, before]
	if hits.size() > 0:
		return "Power %.1f, cast in %.2f s" % [power, seconds()]
	if burned:
		return "The shell cracked beside you. Push it away before you let go."
	if notes.has("crack"):
		return "The shell cracked on the way. Bigger fire needs more shells."
	if notes.has("snuffed"):
		return "You chilled a cool flame and put it out."
	if notes.has("starved"):
		return "The sealed fire ran out of mana."
	if notes.has("fire_faded"):
		return "Loose fire burns out fast. Seal it in a shell."
	if notes.has("mana_faded"):
		return "Loose mana leaked away."
	if notes.has("flew_past"):
		return "It flew past."
	return "Nothing in it was burning."
