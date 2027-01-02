extends SceneTree
## Run: godot --headless -s tests/test_duel.gd
## Mana in the air, mages that can be hit, and the opponent.

const Duels := preload("res://tests/duels.gd")

var failed := 0


func _init() -> void:
	_air()
	_kept()
	_bodies()
	_rival()
	print("FAILED: %d" % failed if failed else "duels work")
	quit(1 if failed else 0)


func check(label: String, ok: bool, more := "") -> void:
	print(("ok    " if ok else "FAIL  ") + label + ("  (%s)" % more if more != "" else ""))
	if not ok:
		failed += 1


func _say(sim: SpellSim, words: String, who := 0) -> void:
	for letter in words:
		sim.say(Words.from_letter(letter), who)
		sim.casters[who].heat = 0
		sim.casters[who].chill = 0


func _run(sim: SpellSim, seconds: float) -> void:
	for i in int(seconds * SpellSim.HZ):
		sim.step()


func _air() -> void:
	var sim := Duels.room()
	var middle := Vector3(0, 0, 0)
	var edge := Vector3(-10.5, 0, 14)
	check("the air is richest over the star", sim.air.offer(middle, 99.0) > 2.0 * sim.air.offer(edge, 99.0), "%.1f against %.1f" % [sim.air.offer(middle, 99.0), sim.air.offer(edge, 99.0)])
	var c := sim.casters[0]
	c.pos = Vector3(0, 0, 6)
	var got: Array[float] = []
	for i in 6:
		_say(sim, "G")
		got.append(c.hand[0].mana - (0.0 if i == 0 else got.reduce(func(a: float, b: float) -> float: return a + b)))
	check("a first Gather is a full one", got[0] == SpellSim.GATHER_MANA)
	check("and the air runs thin", got[5] < 0.75 * got[0], ", ".join(got.map(func(x: float) -> String: return "%.1f" % x)))
	var left := sim.air.offer(c.pos, 99.0)
	c.hand = []
	_run(sim, 10.0)
	check("it flows back in ten seconds", sim.air.offer(c.pos, 99.0) > left + 0.5 * (Air.new(sim.bounds).offer(c.pos, 99.0) - left), "%.1f to %.1f" % [left, sim.air.offer(c.pos, 99.0)])
	c.pos = Vector3(8.0, 0, 6)
	check("a few steps away there is more at once", sim.air.offer(c.pos, 4.0) > 2.0)
	sim = Duels.room()
	sim.air.cells.fill(0.01)
	_say(sim, "G")
	check("no mana, no spell", sim.casters[0].hand.is_empty() and sim.events[-1].share == 0.0)
	sim.air = null
	_say(sim, "GGGGGGGG")
	check("the practice hall never runs out", sim.casters[0].hand[0].mana == 32.0)


static func _all_mana(sim: SpellSim) -> float:
	var sum := sim.air.total()
	for c in sim.casters:
		for b in c.hand:
			sum += b.total_mana()
	for b in sim.world:
		sum += b.total_mana()
	return sum


## Mana is never made or lost, whatever is cast.
func _kept() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	var where := ""
	for n in 250:
		var sim := Duels.room()
		var start := _all_mana(sim)
		var spell := "G"
		for i in rng.randi_range(3, 14):
			spell += "GGGKKFFZZSSSJXVOROVJCP"[rng.randi_range(0, 21)]
		_say(sim, spell + "P")
		sim.casters[0].aim = Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.1, 0.1), -1).normalized()
		sim.release()
		_run(sim, 6.0)
		var off := absf(_all_mana(sim) - start)
		if off > worst:
			worst = off
			where = spell + "P"
	check("mana goes round and none gets lost", worst < 0.05, "worst %.3f of %.0f, %s" % [worst, Duels.room().air.total(), where])
	var sim := Duels.room()
	var there := sim.casters[1].pos
	sim.casters[0].aim = (sim.targets[1].center() - sim.casters[0].hand_pos()).normalized()
	var before := sim.air.offer(there, 99.0)
	_say(sim, "GGGKSSP")
	sim.release()
	_run(sim, 1.9)
	check("what you throw at them is theirs to gather", sim.air.offer(there, 99.0) > before + 0.5, "%.1f to %.1f" % [before, sim.air.offer(there, 99.0)])


func _bodies() -> void:
	var sim := Duels.room()
	sim.casters[0].aim = (sim.targets[1].center() - sim.casters[0].hand_pos()).normalized()
	_say(sim, "GKSP")
	sim.release()
	_run(sim, 2.2)
	check("a fireball hurts the other mage", sim.targets[1].health < Duels.HEALTH - 2.0 and sim.targets[0].health == Duels.HEALTH, "%.1f left" % sim.targets[1].health)
	check("sets them alight and pushes them", sim.targets[1].burning > 0.0 and sim.casters[1].pos.distance_to(Vector3(0, 0, -6)) > 0.3)
	var slow := sim.casters[1]
	slow.heat = 1000
	sim.casters[0].heat = 1000
	_run(sim, 0.25)
	check("burning hands cool slower", slow.heat > sim.casters[0].heat + 100, "%d against %d" % [slow.heat, sim.casters[0].heat])
	for i in 8:
		sim.say(Words.Id.CHILL, 1)
		_run(sim, 0.05)
	check("Chill puts you out", sim.targets[1].burning <= 0.0)

	sim = Duels.room()
	sim.targets[1].temp = -1.5
	sim.targets[1].water = 0.5
	check("frozen legs do not walk", sim.casters[1].stuck())
	var cold := sim.targets[1].frozen
	_say(sim, "GKKK", 1)
	check("Kindle thaws you", sim.targets[1].frozen < 0.5 * cold, "%.1f s to %.1f s" % [cold, sim.targets[1].frozen])

	sim = Duels.room()
	_say(sim, "GZSP")
	sim.casters[0].aim = Vector3.RIGHT
	sim.release()
	_run(sim, 1.0)
	check("your own lightning leaves you alone", sim.targets[0].health == Duels.HEALTH)
	sim = Duels.room()
	_say(sim, "GKRP")
	sim.casters[0].aim = Vector3(0, -1, -0.05).normalized()
	sim.release()
	_run(sim, 1.0)
	sim.casters[0].pos = sim.world[0].pos if sim.world.size() > 0 else Vector3.ZERO
	_run(sim, 1.0)
	check("so does fire you put on the floor", sim.targets[0].health == Duels.HEALTH)
	sim = Duels.room()
	for i in 12:
		sim.say(Words.Id.GATHER)
	check("but a spell that bursts in your hands does not", sim.targets[0].health < Duels.HEALTH, "%.1f left" % sim.targets[0].health)

	sim = Duels.room()
	sim.targets[1].health = 1.0
	sim.casters[0].aim = (sim.targets[1].center() - sim.casters[0].hand_pos()).normalized()
	_say(sim, "GGKSP")
	sim.release()
	var fell := 0
	for i in 400:
		sim.step()
		for e in sim.events:
			fell += int(e.type == "beaten")
		sim.events.clear()
	check("someone without health is beaten, once", fell == 1 and sim.targets[1].beaten())

	sim = Duels.room()
	sim.casters[0].aim = (sim.targets[1].center() - sim.casters[0].hand_pos()).normalized()
	_say(sim, "GGKSSVP")
	sim.release()
	_run(sim, 0.9)
	sim.dash(1)
	check("a dash shakes off what follows you", sim.world.all(func(b: SpellBody) -> bool: return b.pull == 0) and not sim.world.is_empty())


func _rival() -> void:
	var a := Duels.fight(1, 0, 3)
	var b := Duels.fight(1, 0, 3)
	check("the same duel twice is the same duel", a.time == b.time and a.harm == b.harm, "%.1f s, %.1f harm" % [a.time, a.harm])
	var wins := 0
	for i in 8:
		wins += int(Duels.fight(2, 0, i + 50).winner == 0)
	check("a Master beats an Apprentice", wins >= 7, "%d of 8" % wins)
	var sim := Duels.room()
	var r := Rival.new(sim, sim.casters[1], sim.casters[0], 2, 1, func() -> int: return 1)
	check("it learns what hurt it", r.study("GGKSGFFZZSRP") and not r.study("GGKSGFFZZSRP") and r.learned.size() == 1)
	check("companions too, but nothing that only drops", r.study("GKSJV") and not r.study("GKS"))
	var easy := Rival.new(sim, sim.casters[1], sim.casters[0], 0, 1, func() -> int: return 1)
	check("and only a Master does", not easy.study("GGKSGFFZZSRP"))
	r.awake = true
	r.ready_for_round()
	var stayed := true
	for i in 60 * 40:
		r.update(1.0 / 60.0)
		sim.step()
		sim.step()
		var p := sim.casters[1].pos
		stayed = stayed and is_finite(p.x) and absf(p.x) <= HallPlan.SHELF_FACE and absf(p.z) <= HallPlan.HALF_LONG
		sim.events.clear()
	check("it stays inside the hall", stayed)

	# It does not cut off its own beam, and keeps it on you
	sim = Duels.room()
	for t in sim.targets:
		t.heal(1000.0)
	sim.casters[0].pos = Vector3(2.0, 0, 3.0)
	sim.casters[1].pos = Vector3(2.0, 0, -4.0)
	r = Rival.new(sim, sim.casters[1], sim.casters[0], 2, 1, func() -> int: return 7)
	r.awake = true
	r.ready_for_round()
	r.plan = "GGKJPP"
	var poured := 0.0
	var harm := 0.0
	for i in 60 * 6:
		sim.casters[0].pos.x = 2.0 + 2.0 * sin(i / 60.0 * 2.0)
		r.update(1.0 / 60.0)
		sim.step()
		sim.step()
		if sim.world.any(func(b: SpellBody) -> bool: return b.streams):
			poured += 1.0 / 60.0
			harm = 1000.0 - sim.targets[0].health
		elif poured > 0.0:
			break
	check("its beam runs until it is used up", poured > 1.0, "%.2f s" % poured)
	check("and stays on somebody who walks", harm > 2.5, "%.1f harm" % harm)
