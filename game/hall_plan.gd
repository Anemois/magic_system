class_name HallPlan
## Measurements of the hall, shared by the mesh builder, the rules and the
## camera, so what you see is what a spell hits.

const HALF_WIDE := 13.0                    # wall to middle
const HALF_LONG := 24.0
const HIGH := 17.0
const SHELF_FACE := 12.2                   # how far out you can walk or fly
const ELBOW := 0.3                         # or your hand would be in the books, and every spell burst there
const COLUMN_X := 8.0
const COLUMN_RADIUS := 0.42
const COLUMN_HIGH := 9.4
const GALLERY_Y := 6.3
const GALLERY_EDGE := 10.7
const BAY := 6.0
const SLICES := 4

## How a part of the hall makes way for the high camera: the roof rises, columns
## in front of you sink, and the gallery slides into the wall.
enum Part { FIXED, ROOF, COLUMN, GALLERY }
const LIFT := 9.0

const START := Vector3(0.0, 0.0, 13.0)

## x, z of the reading tables. They stop the mage, not spells.
const TABLES: Array[Vector2] = [Vector2(-10.4, 6.0), Vector2(10.4, 0.0), Vector2(-10.4, -12.0), Vector2(10.4, -18.0), Vector2(10.4, 18.0), Vector2(-10.4, 18.0)]

## home x, home z, path x, path z. A path makes the dummy slide back and forth.
const TARGETS: Array[Vector4] = [
	Vector4(0.0, 2.0, 0, 0), Vector4(-2.3, 1.6, 0, 0), Vector4(2.3, 1.6, 0, 0),
	Vector4(-5.2, -4.5, 0, 0), Vector4(5.2, -4.5, 0, 0),
	Vector4(0.0, -8.0, 4.0, 0), Vector4(-3.0, -14.0, 0, 0), Vector4(3.0, -14.0, 0, 0),
	Vector4(0.0, -18.5, 5.0, 0),
]

const LANTERNS: Array[Vector3] = [
	Vector3(-4.6, 6.6, 15), Vector3(4.6, 6.6, 9), Vector3(-4.6, 6.6, 3), Vector3(4.6, 6.6, -3),
	Vector3(-4.6, 6.6, -9), Vector3(4.6, 6.6, -15),
]
## Small lamps under the gallery light the side aisles.
const AISLE_LAMPS: Array[Vector3] = [
	Vector3(-10.4, 3.9, 6), Vector3(10.4, 3.9, 0), Vector3(-10.4, 3.9, -12), Vector3(10.4, 3.9, -18), Vector3(10.4, 3.9, 18), Vector3(-10.4, 3.9, 18),
]


static func slice_of(z: float) -> int:
	return clampi(floori((z + HALF_LONG) / (HALF_LONG * 2.0) * SLICES), 0, SLICES - 1)


static func column_rows() -> Array[float]:
	var out: Array[float] = []
	for k in 8:
		out.append(-21.0 + k * BAY)
	return out


## x, z and radius, as the rules want them.
static func pillars() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for z in column_rows():
		for side: float in [-1.0, 1.0]:
			out.append(Vector3(side * COLUMN_X, z, COLUMN_RADIUS))
	return out


static func bounds() -> AABB:
	return AABB(Vector3(-SHELF_FACE, -1.0, -HALF_LONG + 0.6), Vector3(SHELF_FACE * 2.0, HIGH - 0.5, HALF_LONG * 2.0 - 1.2))


## Pushes a walking thing out of walls, columns and tables.
static func keep_inside(p: Vector3, radius: float) -> Vector3:
	p.x = clampf(p.x, -SHELF_FACE + radius + ELBOW, SHELF_FACE - radius - ELBOW)
	p.z = clampf(p.z, -HALF_LONG + 2.2 + radius, HALF_LONG - 2.4 - radius)
	for c in pillars():
		p = _push_out(p, Vector2(c.x, c.y), COLUMN_RADIUS + 0.12 + radius)
	for t in TABLES:
		var near := Vector2(p.x, clampf(p.z, t.y - 0.9, t.y + 0.9))
		p = _push_out(p, Vector2(t.x, near.y), 0.65 + radius)
	return p


static func _push_out(p: Vector3, center: Vector2, gap: float) -> Vector3:
	var away := Vector2(p.x, p.z) - center
	var d := away.length()
	if d >= gap:
		return p
	away = away / d if d > 0.001 else Vector2.RIGHT
	return Vector3(center.x + away.x * gap, p.y, center.y + away.y * gap)
