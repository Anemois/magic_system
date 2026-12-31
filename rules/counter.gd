class_name Counter
## Spells of two mages that meet in the air. They go off, or the stronger one goes
## on. There is no list of what beats what. For stopping a spell with your hands,
## see shield.gd.

const TURNS := 1.6                         # how much heavier a whirl must be to turn a sealed spell away


## How big a spell is in the air, for meeting another one.
static func girth(b: SpellBody) -> float:
	return (0.2 + 0.11 * sqrt(b.total_mana())) * lerpf(1.0, b.size, 0.6)


## Magic of two mages that touches. True if the first one is gone.
static func meet(sim: SpellSim, a: SpellBody, b: SpellBody) -> bool:
	var low := a.planted and not a.wills()       # lying on the floor
	var lower := b.planted and not b.wills()
	if low and lower:
		if a.is_shell or b.is_shell or not a.covers(b.pos, b.reach() * 0.5):
			return false
		sim._join(a, b)                             # two pools run together
		return a.dead
	if a.is_wave() or b.is_wave():
		return false                                # they have their own way of meeting
	var near := girth(a) + girth(b)
	for x: SpellBody in [a, b]:
		if x.is_whirl():
			near = maxf(near, x.reach() * 0.8)
	if low or lower:
		var lying := a if low else b
		var other := b if low else a
		if lying.is_shell or lying.stands() or other.pos.y > 0.5 or not lying.covers(other.pos):
			return false
		if other.is_shell:
			sim._warm_through(other, lying, 0.03)
			return false
	elif a.pos.distance_squared_to(b.pos) > near * near:
		return false
	if a.swallows() and sim._swallow(a, b):
		return false
	if b.swallows() and sim._swallow(b, a):
		return true
	if a.is_shell and b.is_shell:
		if not a.opened and not b.opened:
			sim._clash(a, b)
		return false
	if a.is_shell != b.is_shell:
		var shell := a if a.is_shell else b
		var loose := b if a.is_shell else a
		if shell.opened or loose.opened:
			return false
		sim._wash(shell, loose.state, loose.bulk() * 0.8)
		sim._crack(shell, loose.bulk() * 0.3)
		sim._react("Clash", shell.pos.lerp(loose.pos, 0.5), shell.cast_id)
		if loose.is_whirl():                         # it is carried round, if it is light enough
			var grip := clampf(loose.bulk() / (TURNS * maxf(shell.total_mana(), 0.1)), 0.0, 1.0)
			shell.vel = shell.vel.lerp(Vector3(-(shell.pos.z - loose.pos.z), 0.4, shell.pos.x - loose.pos.x).normalized() * 8.0, 0.12 * grip)
			var spent := minf(loose.bulk(), shell.total_mana() * 0.12)      # and that costs the whirl as much as it weighs
			sim._give_back(loose.pos, spent)
			loose.spend(spent)
		elif loose.splinter:
			loose.dead = true
			sim._give_back(loose.pos, loose.bulk())
		else:
			_pop(sim, loose)
		return a.dead
	if a.splinter or b.splinter:
		return false
	var small := a if a.bulk() < b.bulk() else b
	sim._join(a, b)
	if small.dead:
		sim._react("Clash", small.pos, small.cast_id)
	return a.dead


## Loose magic goes off where it is.
static func _pop(sim: SpellSim, b: SpellBody) -> void:
	b.dead = true
	sim._burst(Laws.powers(b), b, b.pos, 1.0, b.size)
