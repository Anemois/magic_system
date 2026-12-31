class_name Laws
## The laws of magic. Nothing here knows the name of a reaction. Loose magic
## carries mana, heat, water, steam and charge, and these laws move them about:
##
##   1  Heat flows from hot to cold.
##   2  Hot water swells into steam, and cold steam falls back to water.
##   3  Hot, dry mana burns, which makes more heat.
##   4  Charge jumps when the gap is big enough, and more easily through water.
##      Every jump leaves heat behind. A flame lets charge leak out as heat.
##   5  Heat, steam and charge press on a shell. Too much pressure breaks it.
##
## Two more are not about matter, so they live elsewhere: a pull bends time
## (SpellBody.hurry() and Forms.bend_time()), and a shield is as strong as it is small (shield.gd).
##
## Energy only comes from words. The laws can move it and change its kind, never
## make more of it, so nothing runs for ever. tests/test_laws.gd checks that.

const TOLD: Array[String] = [               # for the spellbook
	"Heat flows from hot to cold, slowly through a shell.",
	"Hot water swells into steam. Cold steam falls back to water.",
	"Hot, dry mana burns, and that makes more heat.",
	"Charge jumps when the gap is big enough. Water helps it, ice stops it, and a flame lets it leak away.",
	"Heat, steam and charge press on a shell until it breaks.",
	"A pull bends time: what it holds runs faster, what is near it slower.",
	"A shield is as strong as it is small: half the size is twice the strength, for half the time.",
]

const FUEL := 3.0                          # heat that one mana gives when it burns
const LATENT := 1.5                        # heat it takes to boil one water
const STATIC := 0.5                        # energy of charge: this * charge² / bulk
const WATER_HOLDS := 1.5                   # water takes this much more heat to warm up than mana

const IGNITE := 0.6                        # temperatures
const BOIL := 0.5
const SOAKED := 0.3                        # with this much water per mana it cannot burn

const LEAK_RATE := 0.9                     # share of the charge per second that leaks from a flame at temperature 1
const BURN_RATE := 0.18                    # share of the mana per second, at temperature 1
const BOIL_RATE := 2.5
const STIR_RATE := 3.0                     # how fast things in one shell even out
const WALL_FLOW := 0.75                    # heat through a shell
const AIR_FLOW := 0.35                     # heat lost to the air by loose things

const GAP_WALL := 1.25                     # difference in volts that jumps through a dry shell
const GAP_OPEN := 0.6                      # and between two things in the same shell
const GAP_WET := 0.3                       # these two multiply the gap
const GAP_ICE := 2.0

const HOT_PUSH := 0.35                     # pressure per mana and degree above 1
const STEAM_PUSH := 2.0
const CHARGE_PUSH := 0.2


# --- one loose thing by itself ---------------------------------------------

## Laws 2 and 3. `log` gets the names of what changed.
static func age(m: SpellBody, dt: float, in_air: bool, log: Array[String]) -> void:
	if m.heat != 0.0 or m.steam > 0.0:
		if m.water > 0.0 or m.steam > 0.0:
			_swell(m, dt)
		if m.heat > 0.0:
			_burn(m, dt)
		if in_air:
			var t := m.temp()
			m.heat -= AIR_FLOW * t * absf(t) * m.holds() * dt
	note(m, log)


static func _swell(m: SpellBody, dt: float) -> void:
	var t := m.temp()
	if t > BOIL and m.water > 0.0:
		var most := (t - BOIL) * m.holds() / LATENT
		var d := minf(minf(m.water, most), BOIL_RATE * (t - BOIL) * (m.water + 0.1 * m.bulk()) * dt)
		m.water -= d
		m.steam += d
		m.heat -= LATENT * d
	elif t < BOIL - 0.08 and m.steam > 0.0:
		var most := (BOIL - t) * m.holds() / LATENT
		var d := minf(minf(m.steam, most), BOIL_RATE * (BOIL - t) * (m.steam + 0.1 * m.bulk()) * dt)
		m.steam -= d
		m.water += d
		m.heat += LATENT * d


static func burns(m: SpellBody) -> bool:
	return m.mana > 0.02 * m.bulk() and m.temp() >= IGNITE and m.water < SOAKED * m.mana


static func _burn(m: SpellBody, dt: float) -> void:
	if not burns(m):
		return
	var dry := 1.0 - m.water / (SOAKED * m.mana)
	var d := minf(m.mana, BURN_RATE * m.mana * dry * clampf(m.temp(), 0.6, 2.0) * dt)
	m.mana -= d
	m.smoke += d
	m.heat += FUEL * d
	if m.charge > 0.0:
		var before := m.static_energy()
		m.charge *= maxf(0.0, 1.0 - LEAK_RATE * m.temp() * dt)
		m.heat += before - m.static_energy()


## Names a change once it has happened, and updates how the thing looks.
static func note(m: SpellBody, log: Array[String]) -> void:
	var bulk := m.mana + m.smoke                # written out, because this runs most of all
	var t := m.heat / maxf(bulk + (m.water + m.steam) * WATER_HOLDS, 0.0001)
	var burning := t >= IGNITE and m.mana > 0.02 * bulk and m.water < SOAKED * m.mana
	if burning != m.lit:
		m.lit = burning
		log.append("Ignites" if burning else ("Burns out" if m.mana <= 0.02 * bulk else "Goes out"))
	var phase := 0
	if m.water + m.steam > 0.05 * bulk:
		phase = 3 if m.steam > m.water else (1 if t < 0.0 else 2)
	if phase != m.phase:
		if m.phase > 0:
			log.append("Boils" if phase == 3 else ("Dries" if phase == 0 else ("Melts" if m.phase == 1 else ("Rains" if phase == 2 else "Freezes"))))
		m.phase = phase
	m.state = m.look(t, bulk)


# --- things that touch -----------------------------------------------------

## Everything of `b` goes into `a`. No energy is lost: charge that spreads out
## leaves its difference behind as heat.
static func pour(a: SpellBody, b: SpellBody) -> void:
	var before := a.static_energy() + b.static_energy()
	a.mana += b.mana
	a.smoke += b.smoke
	a.heat += b.heat
	a.water += b.water
	a.steam += b.steam
	a.charge += b.charge
	a.heat += maxf(0.0, before - a.static_energy())


## All the loose things in one shell, taken together.
class Pool:
	var things: Array[SpellBody] = []
	var holds := 0.0
	var heat := 0.0
	var bulk := 0.0
	var charge := 0.0
	var water := 0.0
	var steam := 0.0

	func _init(from: Array[SpellBody]) -> void:
		for k in from:
			if not k.is_shell and not k.splinter:
				things.append(k)
				heat += k.heat
				bulk += k.mana + k.smoke
				charge += k.charge
				water += k.water
				steam += k.steam
		holds = bulk + (water + steam) * WATER_HOLDS

	func temp() -> float:
		return heat / maxf(holds, 0.001)

	func volts() -> float:
		return charge / maxf(bulk, 0.001)

	func add_heat(amount: float) -> void:
		if things.size() == 1:
			things[0].heat += amount
			heat += amount
			return
		for k in things:
			k.heat += amount * k.holds() / holds
		heat += amount

	func add_charge(amount: float) -> void:
		for k in things:
			k.charge += amount * k.bulk() / bulk
		charge += amount

	## How this side changes the gap that charge has to jump.
	func gap() -> float:
		if water + steam < 0.12 * bulk:
			return 1.0
		return GAP_ICE if temp() < 0.0 else GAP_WET


## Laws 1 and 4 inside one shell: its loose contents even out.
static func stir(p: Pool, dt: float, log: Array[String]) -> void:
	if p.things.size() < 2:
		return
	var share := minf(1.0, STIR_RATE * dt)
	var t := p.temp()
	var low := INF
	var high := -INF
	var fluid := 0.0
	for k in p.things:
		low = minf(low, k.volts())
		high = maxf(high, k.volts())
		fluid += k.steam + (k.water if k.heat >= 0.0 else 0.0)
	for k in p.things:
		k.heat += share * (t - k.temp()) * k.holds()
	if fluid > 0.0:                             # water and steam run together, ice stays where it is
		var water := 0.0
		var steam := 0.0
		for k in p.things:
			if k.heat >= 0.0:
				water += share * k.water
				k.water -= share * k.water
			steam += share * k.steam
			k.steam -= share * k.steam
		for k in p.things:
			var part := k.bulk() / p.bulk
			k.water += water * part
			k.steam += steam * part
	if high - low > GAP_OPEN * p.gap():
		var before := 0.0
		for k in p.things:
			before += k.static_energy()
		var level := p.volts()
		for k in p.things:
			k.charge = level * k.bulk()
			before -= k.static_energy()
		p.add_heat(maxf(before, 0.0))
		log.append("Spark")


## Laws 1 and 4 through the wall of a shell.
static func through_wall(a: Pool, b: Pool, dt: float, log: Array[String]) -> void:
	if a.things.is_empty() or b.things.is_empty():
		return                                   # an empty shell in between keeps heat and charge apart
	var least := minf(a.holds, b.holds)
	var flow := WALL_FLOW * sqrt(least) * (a.temp() - b.temp()) * dt
	flow = clampf(flow, -0.3 * least, 0.3 * least)
	a.add_heat(-flow)
	b.add_heat(flow)
	var gap := GAP_WALL * a.gap() * b.gap()
	if a.gap() < 1.0 and b.gap() < 1.0:
		gap = GAP_WALL * GAP_WET
	if absf(a.volts() - b.volts()) > gap:
		var both := a.charge + b.charge
		var before := STATIC * (a.charge * a.charge / a.bulk + b.charge * b.charge / b.bulk)
		var level := both / (a.bulk + b.bulk)
		var left := STATIC * both * level
		a.add_charge(level * a.bulk - a.charge)
		b.add_charge(level * b.bulk - b.charge)
		a.add_heat((before - left) * 0.5)
		b.add_heat((before - left) * 0.5)
		log.append("Spark")


## Law 5: how hard the loose contents press on their shell.
static func push(p: Pool) -> float:
	var t := p.temp()
	return (HOT_PUSH * maxf(0.0, t - 1.0) * p.bulk
		+ STEAM_PUSH * p.steam * (0.5 + maxf(t, 0.0))
		+ CHARGE_PUSH * p.charge * p.charge / maxf(p.bulk, 0.001))


# --- letting go ------------------------------------------------------------

## What comes out when a loose thing bursts, by kind. It can be several at once.
static func powers(m: SpellBody) -> Array[float]:
	var p: Array[float] = [0, 0, 0, 0, 0, 0, 0, 0]
	var t := m.temp()
	var bulk := m.bulk()
	var flash := minf(m.water, maxf(0.0, (t - BOIL) * m.holds() / LATENT))
	var steam := m.steam + flash
	var water := m.water - flash
	if m.charge > 0.05:
		p[SpellBody.State.BOLT] = m.charge
	if steam > 0.05:
		p[SpellBody.State.STEAM] = steam * 2.0 * (0.7 + 0.5 * maxf(t, 0.0))
	if water > 0.04 * bulk:
		if t < 0.0:
			p[SpellBody.State.ICE] = bulk * minf(1.0, water * 2.0 / bulk) * (0.6 + 0.5 * minf(-t, 2.0))
		else:
			p[SpellBody.State.WATER] = bulk * minf(1.0, water * 2.0 / bulk)
	if burns(m) or m.smoke > 0.0 and t >= IGNITE:
		p[SpellBody.State.FIRE] = 0.3 * (m.heat + FUEL * m.mana * clampf(t * 0.67, 0.3, 1.0))
	if p.max() <= 0.0:
		p[SpellBody.State.RAW] = bulk
	return p


## All the energy in something, however deep. Only words may raise it.
static func energy(b: SpellBody) -> float:
	if b.is_shell:
		var sum := 0.0
		for k in b.kids:
			sum += energy(k)
		return sum
	return b.heat + FUEL * b.mana + LATENT * b.steam + b.static_energy()
