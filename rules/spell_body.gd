class_name SpellBody
extends RefCounted
## One magical thing: a loose mote, or a shell holding other things.
## Plain data. Words change these properties, and SpellSim's laws read them, so
## any mix of words means something.

enum State { RAW, FIRE, ICE, BOLT, STEAM, WATER, PLASMA, STORM }

static var _next_id := 1

var id := 0
var cast_id := 0
var caster := 0
var pos := Vector3.ZERO
var vel := Vector3.ZERO                    # in hand: relative to the aim, -Z is forward
var dead := false
var opened := false                        # must break or burst this step

# Loose mote
var state := State.RAW
var mana := 0.0

# Shell
var is_shell := false
var strength := 0.0
var pressure := 0.0
var kids: Array[SpellBody] = []
var settled := false                       # nothing inside is left to react

# Set by words
var size := 1.0
var tempo := 1.0
var spin := 0.0
var pull := 0.0
var seek := 0.0
var holes := 0
var senses := false
var drinks := false
var falls := false
var roots := false
var planted := false
var orbits := false
var bounce_time := 0.0
var wait := 0.0                            # Echo: seconds after the release

# Used while flying
var facing := Vector3.FORWARD
var angle := 0.0                           # place on its circle, or turn of its whirl
var age := 0.0
var clock := 0.0                           # beats for jets and fields
var pierced := {}                          # targets already passed through
var splinter := false                      # a flying piece of broken ice
var stuck_to := -1                         # target it sticks to
var stuck_at := Vector3.ZERO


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


## All mana inside, however deep.
func total_mana() -> float:
	if not is_shell:
		return mana
	var sum := 0.0
	for k in kids:
		sum += k.total_mana()
	return sum


## Mana in one state, however deep.
func mana_in(what: State) -> float:
	if not is_shell:
		return mana if state == what else 0.0
	var sum := 0.0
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


## Loose and spinning: a whirlwind of whatever it is made of.
func is_whirl() -> bool:
	return not is_shell and spin != 0.0


## A loose storm: it drifts, passes through things and strikes as it goes.
func is_cloud() -> bool:
	return state == State.STORM and not is_shell and spin == 0.0 and not planted and not orbits


## Loose things that keep going instead of bursting when their shell opens.
func holds_together() -> bool:
	return is_shell or spin != 0.0 or roots or orbits or seek > 0.0 or splinter or state == State.STORM


## Whirls and patches on the ground affect everything within this distance.
func reach() -> float:
	return (0.7 + 0.35 * sqrt(maxf(mana, 0.0))) * size


func half() -> SpellBody:
	var b := SpellBody.new()
	b.copy_from(self)
	b.mana = mana * 0.5
	b.strength = strength * 0.5
	b.pressure = pressure * 0.5
	for k in kids:
		b.kids.append(k.half())
	return b


func copy_from(o: SpellBody) -> void:
	cast_id = o.cast_id
	caster = o.caster
	pos = o.pos
	vel = o.vel
	state = o.state
	is_shell = o.is_shell
	size = o.size
	tempo = o.tempo
	spin = o.spin
	pull = o.pull
	seek = o.seek
	holes = o.holes
	senses = o.senses
	drinks = o.drinks
	falls = o.falls
	roots = o.roots
	orbits = o.orbits
	bounce_time = o.bounce_time
	wait = o.wait
	splinter = o.splinter
	settled = o.settled


## Takes over another body's properties. Used when two things melt together.
func blend(o: SpellBody) -> void:
	var a := total_mana()
	var share := o.total_mana() / maxf(a + o.total_mana(), 0.001)
	vel = vel.lerp(o.vel, share)
	size = lerpf(size, o.size, share)
	tempo = lerpf(tempo, o.tempo, share)
	spin = o.spin if absf(o.spin) > absf(spin) else spin
	pull = maxf(pull, o.pull)
	seek = maxf(seek, o.seek)
	holes = maxi(holes, o.holes)
	senses = senses or o.senses
	drinks = drinks or o.drinks
	falls = falls or o.falls
	roots = roots or o.roots
	orbits = orbits or o.orbits
	bounce_time = maxf(bounce_time, o.bounce_time)
	wait = minf(wait, o.wait)
	mana += o.mana
	strength += o.strength
	pressure += o.pressure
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
