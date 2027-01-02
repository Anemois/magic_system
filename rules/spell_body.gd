class_name SpellBody
extends RefCounted
## One magical thing: something loose, or a shell holding other things.
## Plain data. Words change these properties, and the laws read them, so any mix
## of words means something.

## How loose magic looks. This follows from its heat, water and charge: the laws
## never ask for it.

enum State { RAW, FIRE, ICE, BOLT, STEAM, WATER, PLASMA, STORM }

static var _next_id := 1

var id := 0
var cast_id := 0
var caster := 0
var pos := Vector3.ZERO
var vel := Vector3.ZERO                    # in hand: relative to the aim, -Z is forward
var dead := false
var opened := false                        # must break or burst this step

# Loose magic. All of these are amounts, so half of it has half of each.
var mana := 0.0                            # not burned yet
var smoke := 0.0                           # mana that has burned
var heat := 0.0                            # below zero is cold
var water := 0.0
var steam := 0.0
var charge := 0.0
var state := State.RAW                     # its look, kept up to date by Laws.note()
var lit := false                           # for noticing changes
var phase := 0
var beat := 0                              # steps since the laws last looked at it

var plain := false                         # fresh mana that no word has touched yet

# Shell
var is_shell := false
var strength := 0.0
var pressure := 0.0
var pool: Laws.Pool                        # its loose contents, added up at the last look
var room := 1.0                            # a shell round a shell has more room for steam
var kids: Array[SpellBody] = []

# Set by words
var pushed := 0                            # these four count how often the word was said
var pull := 0
var spin := 0.0
var holes := 0
var roots := false
var rise := 0                              # pushes after the root: it grows instead of flying
var done := false                          # a finished layer: words go to the one after it

# Used once it is let go
var size := 1.0                            # loose magic spreads as it flies
var tempo := 1.0                           # drops from a hole drift slowly
var free := false                          # out of the hands
var falls := false                         # nothing holds it up
var planted := false                       # in the ground
var holder: SpellBody                      # what it stays with, if that is not its mage
var held_at := Vector3.INF                 # where that was a moment ago
var here := 1.0                            # how fast time runs where it is
var streams := false                       # a beam out of its mage's hands
var line := 0.0                            # how long that beam is
var flow := 0.0                            # mana per second it uses up
var prey: RefCounted                       # the target or magic it is after
var facing := Vector3.FORWARD
var angle := 0.0                           # place on its circle, or turn of its whirl
var turns := 1.0                           # which way round somebody it goes, if it was sent away
var age := 0.0
var clock := 0.0                           # beats for jets and fields
var throw_clock := 0.0                     # and for letting go of what it holds
var pierced := {}                          # targets already passed through
var splinter := false                      # a flying piece of broken ice


func _init() -> void:
	id = _next_id
	_next_id += 1


static func mote(amount: float) -> SpellBody:
	var b := SpellBody.new()
	b.mana = amount
	return b


static func shell(contents: Array[SpellBody], shell_strength: float) -> SpellBody:
	var b := SpellBody.new()
	b.is_shell = true
	b.strength = shell_strength
	b.kids = contents
	return b


## How much of it there is, burned or not.
func bulk() -> float:
	return mana + smoke


## Heat it takes to warm it by one degree.
func holds() -> float:
	return mana + smoke + (water + steam) * Laws.WATER_HOLDS


func temp() -> float:
	return heat / maxf(holds(), 0.0001)


func volts() -> float:
	return charge / maxf(bulk(), 0.0001)


func static_energy() -> float:
	return Laws.STATIC * charge * charge / maxf(bulk(), 0.0001)


func look(t: float, all: float) -> State:
	var wet := water + steam > 0.12 * all
	var live := charge > 0.35 * all
	if t >= Laws.IGNITE and water < Laws.SOAKED * mana + 0.02 * smoke and steam < 0.4 * all:
		return State.PLASMA if live else State.FIRE
	if wet:
		if t < 0.0 and water >= steam:
			return State.ICE
		if live:
			return State.STORM
		return State.STEAM if steam > water else State.WATER
	if live:
		return State.BOLT
	return State.FIRE if t >= Laws.IGNITE else State.RAW


## Everything about it grows or shrinks together.
func scale_by(f: float) -> void:
	mana *= f
	smoke *= f
	heat *= f
	water *= f
	steam *= f
	charge *= f


## Uses up this much of it.
func spend(amount: float) -> void:
	scale_by(maxf(0.0, 1.0 - amount / maxf(bulk(), 0.0001)))


## Takes a share out as a new loose thing.
func take_out(share: float) -> SpellBody:
	var b := SpellBody.new()
	b.mana = mana
	b.smoke = smoke
	b.heat = heat
	b.water = water
	b.steam = steam
	b.charge = charge
	b.state = state
	b.lit = lit
	b.phase = phase
	b.cast_id = cast_id
	b.caster = caster
	b.scale_by(share)
	scale_by(1.0 - share)
	return b


## All mana inside, burned or not, however deep.
func total_mana() -> float:
	var sum := 0.0 if is_shell else bulk()
	for k in kids:
		sum += k.total_mana()
	return sum


## Mana in one state, however deep.
func mana_in(what: State) -> float:
	var sum := bulk() if not is_shell and state == what else 0.0
	for k in kids:
		sum += k.mana_in(what)
	return sum


## The state that most of its mana is in.
func main_state() -> State:
	if not is_shell:
		return state
	var best := State.RAW
	var most := 0.0
	for s in range(1, 8):
		var m := mana_in(s)
		if m > most:
			most = m
			best = s
	return best


## Its layers, from the heart outwards: what lies loose in each, and the wall
## round it. Follows the biggest shell inside.
func layers() -> Array[Dictionary]:
	var loose: Array[SpellBody] = []
	if not is_shell:
		loose.append(self)
		return [{things = loose, wall = null}]
	var inner: SpellBody = null
	for k in kids:
		if not k.is_shell:
			loose.append(k)
		elif inner == null or k.total_mana() > inner.total_mana():
			inner = k
	var out: Array[Dictionary] = []
	if inner != null:
		out = inner.layers()
	out.append({things = loose, wall = self})
	return out


# --- what it is, from what was said ----------------------------------------
# None of these is a kind of spell. Each is a plain question about a mix of words.

## Pulled but not thrown: it is drawn to whoever holds it, and stays with them.
func bound() -> bool:
	return pull > 0 and pushed == 0 and not roots and not splinter


## Bound and turning: it goes round them.
func circles() -> bool:
	return bound() and spin != 0.0


## Pulled and thrown: it bends towards others.
func hunts() -> bool:
	return pull > 0 and pushed > 0 and not planted and not wills()


## Loose and turning: a whirlwind of whatever it is made of.
func is_whirl() -> bool:
	return not is_shell and spin != 0.0 and not bound()


## Loose and thrown: nothing holds it together, so it spreads into a wave.
func is_wave() -> bool:
	return free and not is_shell and pushed > 0 and spin == 0.0 and not (planted or roots or streams or splinter)


## A loose storm that nobody threw hangs in the air and strikes.
func is_cloud() -> bool:
	return state == State.STORM and not is_shell and spin == 0.0 and pushed == 0 and not (planted or roots or bound() or streams)


## Loose things that keep going instead of bursting when their shell opens.
func holds_together() -> bool:
	return is_shell or spin != 0.0 or roots or pull > 0 or splinter or not kids.is_empty() or state == State.STORM


## It pulls and has a hole, so loose magic that touches it goes in.
func swallows() -> bool:
	return is_shell and holes > 0 and pull > 0


## Sealed, with a hole and a pull: it leaks towards whoever comes near, wherever it is.
func wills() -> bool:
	return is_shell and holes > 0 and pull > 0 and not kids.is_empty()


## The same, and thrown: it goes off and stays near somebody else.
func roams() -> bool:
	return wills() and pushed > 0 and not roots


## Lets go of what it is made of by itself, a piece at a time: it looks alive.
func lives() -> bool:
	return wills() or bound() and not is_shell and not kids.is_empty()


## What the next layer can be built round. A wave or a beam cannot carry anything.
func can_hold() -> bool:
	return not is_shell and (spin != 0.0 or roots or pull > 0)


## What is drawn together runs faster inside.
func hurry() -> float:
	return 1.0 + 0.5 * pull


## Rooted and grown: a wall.
func stands() -> bool:
	return planted and rise > 0 and not is_shell


## Nothing gets through ice.
func is_solid() -> bool:
	return stands() and state == State.ICE


func tall() -> float:
	return 1.3 + 0.55 * rise


## Half the width of a wall, and half its thickness.
func breadth() -> float:
	return (0.6 + 0.26 * sqrt(maxf(bulk(), 0.0))) * (0.8 + 0.3 * rise)


func depth() -> float:
	return 0.38


## A patch of ground or a whirl: something you can be inside of.
func is_field() -> bool:
	return not is_shell and (planted or spin != 0.0) or is_cloud()


## Whirls and patches on the ground affect everything within this distance.
func reach() -> float:
	return (0.7 + 0.35 * sqrt(maxf(bulk(), 0.0))) * size


## True if this place on the floor is in it, or closer than `more`.
func covers(p: Vector3, more := 0.0) -> bool:
	var to := p - pos
	if not stands():
		return to.x * to.x + to.z * to.z < (reach() + more) * (reach() + more)
	if to.y > tall():
		return false
	var ahead := to.x * facing.x + to.z * facing.z
	var across := to.x * -facing.z + to.z * facing.x
	return absf(across) < breadth() + more and absf(ahead) < depth() + more


## Everything in it now belongs to this mage.
func give_to(who: int, cast: int) -> void:
	caster = who
	cast_id = cast
	pierced.clear()
	prey = null
	for k in kids:
		k.give_to(who, cast)


## How hot it feels from outside.
func skin() -> float:
	return pool.temp() if is_shell and pool != null else temp()


## Part of it, however deep. The rest stays. Walls are not things you can halve
## without making them thinner, unless `whole_walls`.
func slice(share: float, whole_walls := false) -> SpellBody:
	var b := SpellBody.new()
	b.copy_from(self)
	b.mana = mana
	b.smoke = smoke
	b.heat = heat
	b.water = water
	b.steam = steam
	b.charge = charge
	b.scale_by(share)
	scale_by(1.0 - share)
	b.strength = strength if whole_walls else strength * share
	b.pressure = pressure if whole_walls else pressure * share
	if not whole_walls:
		strength *= 1.0 - share
		pressure *= 1.0 - share
	for k in kids:
		b.kids.append(k.slice(share, whole_walls))
	return b


func copy_from(o: SpellBody) -> void:
	cast_id = o.cast_id
	caster = o.caster
	pos = o.pos
	vel = o.vel
	state = o.state
	lit = o.lit
	phase = o.phase
	room = o.room
	is_shell = o.is_shell
	pushed = o.pushed
	pull = o.pull
	spin = o.spin
	holes = o.holes
	roots = o.roots
	rise = o.rise
	size = o.size
	tempo = o.tempo
	free = o.free
	falls = o.falls
	done = o.done
	splinter = o.splinter


## Two loose things in the hand become one, with what was said to either.
func blend(o: SpellBody) -> void:
	vel = vel.lerp(o.vel, o.bulk() / maxf(bulk() + o.bulk(), 0.001))
	pushed = maxi(pushed, o.pushed)
	pull = maxi(pull, o.pull)
	spin = o.spin if absf(o.spin) > absf(spin) else spin
	holes = maxi(holes, o.holes)
	roots = roots or o.roots
	rise = maxi(rise, o.rise)
	Laws.pour(self, o)
	kids.append_array(o.kids)


## How close the outer shell is to cracking, 0 to 1.
func stress() -> float:
	return clampf(pressure / strength, 0.0, 1.0) if is_shell and strength > 0.0 else 0.0


## Number of shells around the innermost contents.
func shell_depth() -> int:
	if not is_shell:
		return 0
	var deepest := 0
	for k in kids:
		deepest = maxi(deepest, k.shell_depth())
	return deepest + 1


## Pieces inside, for the size limits.
func count() -> int:
	var n := 1
	for k in kids:
		n += k.count()
	return n
