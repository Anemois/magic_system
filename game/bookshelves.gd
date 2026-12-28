extends MultiMeshInstance3D
## Fills the shelves with about 2,500 books in one draw call.

const COLORS: Array[Color] = [Color("8c2f4e"), Color("2f6f7a"), Color("3b4f9c"), Color("b06a35"), Color("6b3f86"), Color("35705a"), Color("a63d3d"), Color("cfa75f")]

@export var book_material: Material


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var spots: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		for shelf in 6:
			var middle := 3.0 - shelf * 4.0
			for row in 8:
				var z := middle - 1.5
				while z < middle + 1.42:
					var w := rng.randf_range(0.06, 0.14)
					if rng.randf() < 0.05:
						z += rng.randf_range(0.12, 0.4)
						continue
					var h := rng.randf_range(0.40, 0.58)
					var lean := rng.randf_range(0.10, 0.22) if rng.randf() < 0.06 else 0.0
					var turn := Basis(Vector3.RIGHT, lean) * Basis.from_scale(Vector3(rng.randf_range(0.34, 0.46), h, w * 0.94))
					spots.append(Transform3D(turn, Vector3(side * 5.84, 0.16 + row * 0.7 + h / 2.0, z + w / 2.0)))
					z += w
	var shape := BoxMesh.new()
	shape.material = book_material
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
	multimesh = mm
