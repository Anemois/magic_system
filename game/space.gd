class_name Space
## Converts between the flat rule world and the 3D hall.

const HAND_HEIGHT := 1.25
const UNITS_PER_METRE := 48.0


static func to_3d(p: Vector2, height := HAND_HEIGHT) -> Vector3:
	var d := (p - SpellSim.HAND) / UNITS_PER_METRE
	return Vector3(d.y, height, -d.x)


static func dir_to_3d(v: Vector2) -> Vector3:
	return Vector3(v.y, 0.0, -v.x) / UNITS_PER_METRE
