extends Node3D
## The moving parts of the room: brass rings above the middle, and what rises out
## of the way when the camera goes up. The toon shader moves the rest.

var open := 0.0:                             # 1 when the camera is up high
	set(value):
		open = value
		$Orrery.position.y = 11.2 + HallPlan.LIFT * open
		$Banners.position.y = HallPlan.LIFT * open

@onready var rings: Array[Node3D] = [$Orrery/Ring1, $Orrery/Ring2, $Orrery/Ring3]


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	rings[0].basis = Basis(Vector3.RIGHT, 0.35) * Basis(Vector3.UP, t * 0.11)
	rings[1].basis = Basis(Vector3.BACK, 0.55) * Basis(Vector3.UP, -t * 0.17)
	rings[2].basis = Basis(Vector3.RIGHT, -0.5) * Basis(Vector3.UP, t * 0.26)
