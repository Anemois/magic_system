extends SceneTree
## A table of what happens when one layer sits in another. Rows add words to the
## heart, columns to the coat. Useful when changing the numbers in laws.gd.
## Run: godot --headless -s tests/layers.gd -- GK K SGF F S
## That is: heart GK, plus a K per row, then SGF, plus an F per column, then S.

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() < 5:
		a = PackedStringArray(["GK", "K", "SGF", "F", "S"])
	for row in (1 if a[1] == "" else 4):
		for column in 5:
			var spell := a[0] + a[1].repeat(row) + a[2] + a[3].repeat(column) + a[4]
			print("%-18s %s" % [spell, left_alone(spell)])
	quit()


## Says the words without heat, lets it hang in the air and tells its story.
static func left_alone(spell: String, seconds := 15.0) -> String:
	var sim := SpellSim.new()
	var c := sim.casters[0]
	c.pos = Vector3(0, 0, 0)
	for i in spell.length():
		sim.say(Words.from_letter(spell[i]))
		c.heat = 0
		c.chill = 0
	sim.release()
	for b in sim.world:                           # here it hangs in the air
		b.falls = false
	var out := PackedStringArray()
	var from := sim.time()
	for n in int(seconds * SpellSim.HZ):
		sim.events.clear()
		sim.step()
		for e in sim.events:
			var name := ""
			match e.type:
				"change": name = e.name
				"crack": name = "CRACK"
				"blast": name = ["raw", "fire", "ice", "bolt", "steam", "water", "plasma", "storm"][e.state] + " blast %.1f" % e.power
				"faded": name = "fades"
				"arc", "spark": name = "lightning %.1f" % e.power
			if name != "":
				out.append("%s %.1f" % [name, sim.time() - from])
		if sim.world.is_empty():
			break
	return ", ".join(out)
