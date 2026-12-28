class_name EffectPool
extends Node3D
## Every effect is created on the loading frame and reused, so nothing is
## spawned during a fight.

const SCENES := {
	"gather": ["res://fx/gather.tscn", 6],
	"chill": ["res://fx/chill.tscn", 5],
	"ignite": ["res://fx/ignite.tscn", 4],
	"snap": ["res://fx/snap.tscn", 6],
	"shards": ["res://fx/shards.tscn", 8],
	"fizzle": ["res://fx/fizzle.tscn", 6],
	"explosion": ["res://fx/explosion.tscn", 8],
	"pages": ["res://fx/pages.tscn", 3],
	"scorch": ["res://fx/scorch.tscn", 10],
}

static var density := 1.0

var _pools := {}


func _ready() -> void:
	for key: String in SCENES:
		var scene: PackedScene = load(SCENES[key][0])
		var list: Array[Effect] = []
		for i: int in SCENES[key][1]:
			var e: Effect = scene.instantiate()
			add_child(e)
			list.append(e)
		_pools[key] = list


func play(key: String, at: Vector3, size := 1.0, amount := 1.0) -> void:
	var list: Array = _pools[key]
	var oldest: Effect = list[0]
	for e: Effect in list:
		if e.is_free():
			e.play(at, size, amount)
			return
		if e._left < oldest._left:
			oldest = e
	oldest.play(at, size, amount)


## Shows every effect once, far from the player, so all shaders are ready.
func warm_up(at: Vector3) -> void:
	for key: String in _pools:
		_pools[key][0].play(at, 0.05)
