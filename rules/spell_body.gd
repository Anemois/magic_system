class_name SpellBody
extends RefCounted
## One magical thing: either a loose mote of mana, or a shell holding other things.
## Plain data. The rules live in SpellSim.

static var _next_id := 1

var id := 0
var cast_id := 0
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var dead := false
var cracked := false

# Mote
var mana := 0.0
var hot := false

# Shell
var is_shell := false
var strength := 0.0
var pressure := 0.0
var kids: Array[SpellBody] = []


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


## Mana that is burning, however deep.
func burning_mana() -> float:
	if not is_shell:
		return mana if hot else 0.0
	var sum := 0.0
	for k in kids:
		sum += k.burning_mana()
	return sum


func half() -> SpellBody:
	var b := SpellBody.new()
	b.cast_id = cast_id
	b.pos = pos
	b.vel = vel
	b.is_shell = is_shell
	b.hot = hot
	b.mana = mana * 0.5
	b.strength = strength * 0.5
	b.pressure = pressure * 0.5
	for k in kids:
		b.kids.append(k.half())
	return b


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
