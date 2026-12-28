class_name SpellClock
extends RefCounted
## Runs the rules in equal 1/120 s steps, however uneven the frames are, and
## applies each key press at the moment it was pressed.

const LONGEST_FRAME := 0.25                # after a long freeze, drop time instead of catching up

var sim: SpellSim
var _queue: Array[Dictionary] = []
var _skipped := 0.0


func _init(for_sim: SpellSim) -> void:
	sim = for_sim


## `action` runs inside the rules at `time` (in seconds, same clock as advance).
func press(time: float, action: Callable) -> void:
	_queue.append({time = time - _skipped, action = action})


func advance(now: float) -> void:
	now -= _skipped
	var late := now - sim.time() - LONGEST_FRAME
	if late > 0.0:
		_skipped += late
		now -= late
	while sim.time() + SpellSim.DT <= now:
		sim.step()
		while not _queue.is_empty() and _queue[0].time <= sim.time():
			var next: Dictionary = _queue.pop_front()
			next.action.call()
