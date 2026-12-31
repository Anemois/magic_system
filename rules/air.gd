class_name Air
extends RefCounted
## The mana in the air of a duel. Gather pulls it out of the air around you, it
## runs thin, and what is around flows back in. None of it is ever lost: mana from
## a spell returns to the air wherever the spell ends, so what you throw at someone
## is theirs to gather. It is thickest over the star in the middle of the hall.

const CELL := 1.5                          # metres
const REACH := 2.6                         # how far a Gather pulls
const THIN := 0.42                         # mana per square metre at the walls
const RICH := 0.95                         # and this much more over the star
const RICH_WIDE := 5.0
const GRAB := 0.32                         # a Gather gets this share of what is in reach
const SPREAD := 0.7                        # how fast it evens out, square metres per second
const LEAST := 0.3                         # less than this cannot be gathered

var from := Vector2.ZERO
var wide := 0
var long := 0
var cells := PackedFloat32Array()          # mana in each square
var rest := PackedFloat32Array()           # and how much it settles at


func _init(room: AABB) -> void:
	from = Vector2(room.position.x, room.position.z)
	wide = ceili(room.size.x / CELL)
	long = ceili(room.size.z / CELL)
	rest.resize(wide * long)
	for i in rest.size():
		var p := middle(i)
		rest[i] = (THIN + RICH * exp(-p.length_squared() / (RICH_WIDE * RICH_WIDE * 2.0))) * CELL * CELL
	settle()


func settle() -> void:
	cells = rest.duplicate()


func middle(i: int) -> Vector2:
	return from + Vector2(i % wide + 0.5, i / wide + 0.5) * CELL


func total() -> float:
	var sum := 0.0
	for c in cells:
		sum += c
	return sum


## Calls `each` with the squares in reach of a spot and how much they count.
func _around(at: Vector3) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var here := (Vector2(at.x, at.z) - from) / CELL
	var r := ceili(REACH / CELL)
	for y in range(maxi(int(here.y) - r, 0), mini(int(here.y) + r + 1, long)):
		for x in range(maxi(int(here.x) - r, 0), mini(int(here.x) + r + 1, wide)):
			var d := (Vector2(x + 0.5, y + 0.5) - here).length() * CELL
			var part := clampf((REACH + 0.5 - d) / 1.0, 0.0, 1.0)
			if part > 0.0:
				out.append(Vector2(y * wide + x, part))
	return out


## The mana a Gather would get here.
func offer(at: Vector3, most: float) -> float:
	var sum := 0.0
	for s in _around(at):
		sum += cells[int(s.x)] * s.y
	var got := minf(most, sum * GRAB)
	return got if got >= LEAST else 0.0


func take(at: Vector3, most: float) -> float:
	var spots := _around(at)
	var sum := 0.0
	for s in spots:
		sum += cells[int(s.x)] * s.y
	var got := minf(most, sum * GRAB)
	if got < LEAST:
		return 0.0
	for s in spots:
		cells[int(s.x)] -= got * cells[int(s.x)] * s.y / sum
	return got


func give(at: Vector3, amount: float) -> void:
	if amount <= 0.0:
		return
	var here := (Vector2(at.x, at.z) - from) / CELL - Vector2(0.5, 0.5)
	var x := clampi(floori(here.x), 0, wide - 2)
	var y := clampi(floori(here.y), 0, long - 2)
	var f := (here - Vector2(x, y)).clamp(Vector2.ZERO, Vector2.ONE)
	var i := y * wide + x
	cells[i] += amount * (1.0 - f.x) * (1.0 - f.y)
	cells[i + 1] += amount * f.x * (1.0 - f.y)
	cells[i + wide] += amount * (1.0 - f.x) * f.y
	cells[i + wide + 1] += amount * f.x * f.y


## Flows from full squares to empty ones. What leaves one arrives in the next.
func step(dt: float) -> void:
	var share := SPREAD * dt / (CELL * CELL)
	var full := PackedFloat32Array()
	full.resize(cells.size())
	for i in cells.size():
		full[i] = cells[i] / rest[i]
	for y in long:
		var row := y * wide
		for x in wide:
			var i := row + x
			if x + 1 < wide:
				var flow := (full[i] - full[i + 1]) * minf(rest[i], rest[i + 1]) * share
				cells[i] -= flow
				cells[i + 1] += flow
			if y + 1 < long:
				var flow := (full[i] - full[i + wide]) * minf(rest[i], rest[i + wide]) * share
				cells[i] -= flow
				cells[i + wide] += flow
