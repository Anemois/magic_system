class_name FloorMemory
extends SubViewport
## What magic did to the floor: burnt, frozen or charged. It is one small picture of
## the whole hall that is never wiped, only faded, so a hundred marks cost the same
## as none. The floor, the columns and the walls read it.

const SIZE := Vector2(27.0, 49.0)           # metres, as in hall.tscn
const FINE := 8.0                           # pixels for each metre
const FADES := Vector3(0.075, 0.085, 0.30)  # per second: burnt, frost, charge

var _marks: Array[Array] = []
var _owed := Vector3.ZERO
var _fade := ColorRect.new()
var _brush := Node2D.new()
var _white: Texture2D
var _quiet := 99.0                          # seconds since the last mark


func _ready() -> void:
	size = Vector2i(SIZE * FINE)
	disable_3d = true
	transparent_bg = false
	render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var black := ColorRect.new()                 # the first picture is empty
	black.color = Color.BLACK
	black.size = size
	add_child(black)
	get_tree().create_timer(0.2).timeout.connect(black.queue_free)
	_fade.size = size
	_fade.material = ShaderMaterial.new()
	_fade.material.shader = load("res://shaders/fade.gdshader")
	add_child(_fade)
	_brush.material = ShaderMaterial.new()
	_brush.material.shader = load("res://shaders/brush.gdshader")
	_brush.draw.connect(_paint)
	add_child(_brush)
	var dot := Image.create_empty(2, 2, false, Image.FORMAT_RGBA8)
	dot.fill(Color.WHITE)
	_white = ImageTexture.create_from_image(dot)
	RenderingServer.global_shader_parameter_set("scar_map", get_texture())


## Leaves a mark. `what` has the amounts of burn, frost and charge in r, g and b.
func mark(at: Vector3, radius: float, what: Color, strong := 1.0) -> void:
	if _marks.size() < 60 and radius > 0.05:
		_marks.append([Vector2(at.x, at.z), radius, Color(what.r, what.g, what.b, clampf(strong, 0.0, 1.0))])
		_quiet = 0.0


## The mark a kind of magic leaves.
static func trace(state: int) -> Color:
	match state:
		SpellBody.State.FIRE: return Color(1.0, 0.0, 0.0)
		SpellBody.State.PLASMA: return Color(1.0, 0.0, 0.8)
		SpellBody.State.ICE: return Color(0.0, 1.0, 0.0)
		SpellBody.State.BOLT: return Color(0.25, 0.0, 1.0)
		SpellBody.State.STORM: return Color(0.0, 0.35, 0.8)
	return Color(0, 0, 0)


func wipe() -> void:
	mark(Vector3.ZERO, 90.0, Color(0, 0, 0))


func _process(delta: float) -> void:
	_quiet += delta
	var awake := _quiet < 16.0
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if awake else SubViewport.UPDATE_DISABLED
	if not awake:
		return
	_owed += FADES * delta * 255.0
	var off := _owed.floor()
	_owed -= off
	_fade.material.set_shader_parameter("less", off / 255.0)
	_brush.queue_redraw()


func _paint() -> void:
	for m in _marks:
		var r: float = m[1] * FINE
		var at: Vector2 = (m[0] / SIZE + Vector2(0.5, 0.5)) * Vector2(size)
		_brush.draw_texture_rect(_white, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, m[2])
	_marks.clear()
