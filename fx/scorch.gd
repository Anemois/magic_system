extends Effect
## A burn mark on the floor that glows, cools and fades.

func _started(_size: float) -> void:
	rotation.y = randf() * TAU
	$Mark.set_instance_shader_parameter("seed", randf() * 40.0)


func _process(delta: float) -> void:
	super(delta)
	if visible:
		$Mark.set_instance_shader_parameter("age", 1.0 - _left / seconds)
