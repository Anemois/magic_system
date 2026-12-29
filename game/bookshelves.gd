extends Node3D
## Fills the shelves with about 9,000 books with four draw calls.

const COLORS: Array[Color] = [Color("8c2f4e"), Color("2f6f7a"), Color("3b4f9c"), Color("b06a35"), Color("6b3f86"), Color("35705a"), Color("a63d3d"), Color("cfa75f")]

@export var book_material: Material


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var slices: Array[Array] = []
	for i in HallPlan.SLICES:
		slices.append([])
	var rows := HallPlan.column_rows()
	var half := (HallPlan.BAY - 0.7) / 2.0
	for side: float in [-1.0, 1.0]:
		for bay in rows.size() - 1:
			var middle := rows[bay] + HallPlan.BAY / 2.0
			var spots: Array = slices[HallPlan.slice_of(middle)]
			for level: float in [0.0, HallPlan.GALLERY_Y + 0.15]:
				for row in 8:
					for part: float in [-1.0, 0.0]:       # an upright stands in the middle
						_fill(spots, rng, side, level + 0.16 + row * 0.7, middle + part * half + 0.08, middle + (part + 1.0) * half - 0.08)
	var shape := BoxMesh.new()
	shape.material = book_material
	for spots in slices:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = shape
		mm.instance_count = spots.size()
		for i in spots.size():
			mm.set_instance_transform(i, spots[i])
			var c := COLORS[rng.randi() % COLORS.size()].darkened(rng.randf() * 0.35).srgb_to_linear()
			c.a = 0.0
			mm.set_instance_color(i, c)
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)


func _fill(spots: Array, rng: RandomNumberGenerator, side: float, y: float, from: float, to: float) -> void:
	var z := from
	while z < to - 0.1:
		var w := rng.randf_range(0.075, 0.17)
		if rng.randf() < 0.06:
			z += rng.randf_range(0.12, 0.45)
			continue
		var h := rng.randf_range(0.40, 0.58)
		var lean := rng.randf_range(0.10, 0.22) if rng.randf() < 0.06 else 0.0
		var turn := Basis(Vector3.RIGHT, lean) * Basis.from_scale(Vector3(rng.randf_range(0.34, 0.46), h, w * 0.94))
		spots.append(Transform3D(turn, Vector3(side * 12.64, y + h / 2.0, z + w / 2.0)))
		z += w
