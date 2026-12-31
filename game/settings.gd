class_name Settings
extends RefCounted
## Every option of the game in one list. The settings page, the saved file and
## the game itself all read from here, so a new option is one new line.

enum Kind { SLIDER, CHOICE, HEADING }

const TABS: Array[String] = ["Mouse", "Camera", "Sound", "Picture", "Keys"]

## `when` greys an option out unless another option has one of the listed values,
## or the one in `also` does.
const LIST: Array[Dictionary] = [
	{tab = "Mouse", key = "aim_speed", name = "Aiming speed", kind = Kind.SLIDER, from = 0.1, to = 3.0, step = 0.05, start = 1.0, unit = "%", help = "How fast the mouse turns you while you aim. The keys - and = change it too."},
	{tab = "Mouse", key = "turn_speed", name = "View turning speed", kind = Kind.SLIDER, from = 0.2, to = 3.0, step = 0.05, start = 1.0, unit = "%", when = ["style", [0]], help = "For turning the high view with the middle button held."},
	{tab = "Mouse", key = "arrow", name = "Arrow for full speed", kind = Kind.SLIDER, from = 0.06, to = 0.40, step = 0.01, start = 0.16, unit = "%", when = ["style", [1]], help = "How far you draw to walk at full speed, as a share of the screen height."},
	{tab = "Mouse", key = "invert", name = "Up and down", kind = Kind.CHOICE, options = ["Normal", "Reversed"], start = 0, help = "Which way you look when the mouse moves up."},
	{tab = "Mouse", key = "swap", name = "Buttons", kind = Kind.CHOICE, options = ["Right walks, left shoots", "Left walks, right shoots"], start = 0, help = "Swap the two mouse buttons."},

	{tab = "Camera", key = "style", name = "How you play", kind = Kind.CHOICE, options = ["High camera, click to walk", "First person, draw to walk"], start = 1, help = "First person: hold right click and draw an arrow. You keep walking that way when you let go. A right click alone stops you."},
	{tab = "Camera", key = "aim_view", name = "Where you aim from", kind = Kind.CHOICE, options = ["Behind the shoulder", "First person", "Stay up high"], start = 0, when = ["style", [0]], help = "Where the camera goes while you hold the button."},
	{tab = "Camera", key = "quick", name = "Quick click", kind = Kind.CHOICE, options = ["Comes down, then shoots", "Shoots from up high"], start = 0, when = ["aim_view", [0, 1]], help = "With the second choice, a quick click shoots at the pointer at once and only holding brings the camera down."},
	{tab = "Camera", key = "hold_time", name = "Hold before coming down", kind = Kind.SLIDER, from = 0.05, to = 0.6, step = 0.01, start = 0.18, unit = " s", when = ["quick", [1]], help = "How long you hold the button before the camera comes down."},
	{tab = "Camera", key = "drop_time", name = "Time to come down", kind = Kind.SLIDER, from = 0.05, to = 0.7, step = 0.01, start = 0.20, unit = " s", when = ["aim_view", [0, 1]], help = "Longer is calmer, shorter is faster."},
	{tab = "Camera", key = "rise_time", name = "Time to go back up", kind = Kind.SLIDER, from = 0.05, to = 1.2, step = 0.01, start = 0.42, unit = " s", when = ["aim_view", [0, 1]], help = "Longer is calmer, shorter is faster."},
	{tab = "Camera", key = "after_shot", name = "After a shot", kind = Kind.CHOICE, options = ["Keep facing your target", "Turn back"], start = 0, when = ["aim_view", [0, 1]], help = "Which way the high view faces once it is up again."},
	{tab = "Camera", key = "high_fov", name = "Field of view up high", kind = Kind.SLIDER, from = 30.0, to = 80.0, step = 1.0, start = 50.0, unit = "°", when = ["style", [0]], help = "Bigger shows more of the hall."},
	{tab = "Camera", key = "height", name = "Height of the high view", kind = Kind.SLIDER, from = 0.6, to = 1.5, step = 0.05, start = 1.0, unit = "%", when = ["style", [0]], help = "The mouse wheel changes this too."},
	{tab = "Camera", key = "shoulder_fov", name = "Field of view behind the shoulder", kind = Kind.SLIDER, from = 40.0, to = 100.0, step = 1.0, start = 54.0, unit = "°", when = ["aim_view", [0]], help = "Bigger shows more to the sides."},
	{tab = "Camera", key = "shoulder", name = "Shoulder", kind = Kind.CHOICE, options = ["Right", "Left"], start = 0, when = ["aim_view", [0]], help = "Which shoulder you look over."},
	{tab = "Camera", key = "first_fov", name = "Field of view in first person", kind = Kind.SLIDER, from = 50.0, to = 110.0, step = 1.0, start = 75.0, unit = "°", when = ["aim_view", [1]], also = ["style", [1]], help = "Bigger shows more to the sides."},
	{tab = "Camera", key = "shake", name = "Camera shake", kind = Kind.SLIDER, from = 0.0, to = 1.5, step = 0.05, start = 1.0, unit = "%", help = "How much explosions move the camera."},

	{tab = "Sound", key = "volume", name = "Volume", kind = Kind.SLIDER, from = 0.0, to = 1.0, step = 0.01, start = 0.5, unit = "%", help = "Everything together."},
	{tab = "Sound", key = "effects", name = "Spells and hits", kind = Kind.SLIDER, from = 0.0, to = 1.0, step = 0.01, start = 1.0, unit = "%", help = "Words, explosions and everything they hit."},
	{tab = "Sound", key = "ambience", name = "Hall and humming", kind = Kind.SLIDER, from = 0.0, to = 1.0, step = 0.01, start = 1.0, unit = "%", help = "The wind in the hall and the hum of the spell in your hands."},

	{tab = "Picture", key = "quality", name = "Quality", kind = Kind.CHOICE, options = ["Low", "Medium", "High"], start = 1, help = "The strongest setting on a weak graphics card. F1 changes it too."},
	{tab = "Picture", key = "fullscreen", name = "Window", kind = Kind.CHOICE, options = ["Window", "Full screen"], start = 0, help = "F11 changes it too."},
	{tab = "Picture", key = "vsync", name = "Match the monitor", kind = Kind.CHOICE, options = ["Off", "On"], start = 1, help = "On stops the picture from tearing. Off reacts a little faster."},
	{tab = "Picture", key = "fps", name = "Frame limit", kind = Kind.CHOICE, options = ["None", "60", "120", "144", "240"], start = 0, help = "A limit keeps the PC cooler and quieter."},
	{tab = "Picture", key = "flashes", name = "Impact flashes", kind = Kind.CHOICE, options = ["Off", "On"], start = 1, help = "Black and white frames for the biggest blasts, and lightning in the window. Off also makes flashes softer."},
	{tab = "Picture", key = "guides", name = "Heat guide", kind = Kind.CHOICE, options = ["Off", "On"], start = 1, help = "The heat line, and dimmed tiles for words that would burst the spell."},
	{tab = "Picture", key = "names", name = "What happens, in words", kind = Kind.CHOICE, options = ["Off", "On"], start = 1, help = "Shows \"Melts\", \"Boils\" and so on where it happens. The lab always does."},
	{tab = "Picture", key = "stats", name = "Speed numbers", kind = Kind.CHOICE, options = ["Off", "On"], start = 0, help = "F3 changes it too."},
]

static var file := "user://settings.json"   # tests use another one

signal changed(key: String)

var values := {}
var was_saved := false


func _init() -> void:
	for o in LIST:
		values[o.key] = o.start


static func option(key: String) -> Dictionary:
	for o in LIST:
		if o.key == key:
			return o
	return {}


static func on_tab(tab: String) -> Array[Dictionary]:
	return LIST.filter(func(o: Dictionary) -> bool: return o.tab == tab)


func num(key: String) -> float:
	return values[key]


func pick(key: String) -> int:
	return int(values[key])


func on(key: String) -> bool:
	return int(values[key]) == 1


## False when another option makes this one pointless.
func matters(o: Dictionary) -> bool:
	if not o.has("when") or o.has("also") and o.also[1].has(pick(o.also[0])):
		return true
	return o.when[1].has(pick(o.when[0])) and matters(option(o.when[0]))


func put(key: String, value: float, keep := true) -> void:
	var o := option(key)
	if o.kind == Kind.SLIDER:
		value = clampf(snappedf(value, o.step), o.from, o.to)
	else:
		value = posmod(roundi(value), o.options.size())
	if is_equal_approx(values[key], value):
		return
	values[key] = value
	changed.emit(key)
	if keep:
		save()


func reset(tab: String) -> void:
	for o in on_tab(tab):
		put(o.key, o.start, false)
	save()


func shown(o: Dictionary) -> String:
	if o.kind == Kind.CHOICE:
		return o.options[pick(o.key)]
	var v := num(o.key)
	if o.unit == "%":
		return "%d%%" % roundi(v * 100.0)
	return ("%.2f" % v if o.step < 0.1 else "%d" % roundi(v)) + o.unit


func save() -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(values, "\t"))


## Values that are missing, damaged or out of range keep their starting value.
func load_saved() -> void:
	if not FileAccess.file_exists(file):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not data is Dictionary:
		return
	was_saved = true
	for o in LIST:
		var v: Variant = data.get(o.key)
		if not v is float:
			continue
		if o.kind == Kind.SLIDER:
			values[o.key] = clampf(v, o.from, o.to)
		elif v >= 0.0 and v < o.options.size():
			values[o.key] = int(v)
