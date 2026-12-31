class_name StartPage
extends Control
## The first page, and the one after a duel: where to go and how to play.

signal chose_duel(level: int)
signal chose_practice
signal chose_trainer
signal chose_settings
signal chose_quit

const INK := Color("2a1838")
const PAPER := Color("f3e3bd")
const SHADE := Color("d9c28f")
const RUBRIC := Color("a5322e")

var settings: Settings
var title := "Magic Duel"
var line := ""                              # how the last duel went
var last_level := -1

var _spots: Array[Dictionary] = []
var _display: Font = load("res://fonts/GrenzeGotisch-Bold.woff2")
var _text: Font = load("res://fonts/Grenze-Medium.woff2")

const ABOUT: Array[String] = [
	"Slow words, simple spells, poor aim. Sometimes bursts by mistake.",
	"Combines spells, leads its shots and steps aside.",
	"Fast and exact. Learns the spells you hurt it with.",
]


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP


func toggle() -> void:
	visible = not visible
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(_spots.size() - 1, -1, -1):
			if _spots[i].rect.has_point(event.position):
				_spots[i].does.call()
				queue_redraw()
				return


func _draw() -> void:
	_spots.clear()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.10, 0.62))
	var page := Rect2((size - Vector2(1560, 900)) / 2.0, Vector2(1560, 900))
	draw_rect(Rect2(page.position + Vector2(0, 12), page.size), Color(0, 0, 0, 0.5))
	draw_rect(page, PAPER)
	draw_rect(page.grow(-10), Color(RUBRIC, 0.35), false, 2.0)
	var at := page.position + Vector2(64, 124)
	_write(_display, at, title, 96, RUBRIC)
	_write(_text, at + Vector2(4, 48), line if line != "" else "The mana is in the air. Take it, shape it, and see what it does.", 30, Color(INK, 0.85))

	at = page.position + Vector2(64, 250)
	_write(_display, at, "Duel", 46, INK)
	for i in Rival.LEVELS.size():
		var r := Rect2(at + Vector2(0, 26 + i * 112), Vector2(690, 98))
		var next := last_level >= 0 and i == last_level
		_card(r, Rival.LEVELS[i].name, ABOUT[i], func() -> void: chose_duel.emit(i), next)
	_write(_text, at + Vector2(0, 396), "First to %d rounds. You say every basic word yourself." % Duel.TO_WIN, 24, Color(INK, 0.75))
	_write(_display, at + Vector2(0, 460), "Practice", 46, INK)
	_card(Rect2(at + Vector2(0, 486), Vector2(338, 98)), "The hall", "Make words, try things, endless mana.", func() -> void: chose_practice.emit())
	_card(Rect2(at + Vector2(352, 486), Vector2(338, 98)), "With a trainer", "Learn to use a shield.", func() -> void: chose_trainer.emit())

	at = page.position + Vector2(806, 250)
	_write(_display, at, "How you play", 46, INK)
	var styles := Settings.option("style")
	var say: Array[Array] = [
		["The camera is high above you.", "Right click walks to a spot. Hold left click to come down", "and aim, let go to shoot."],
		["You look through the mage's eyes. Left click shoots.", "Hold right click and draw an arrow: you keep walking that way,", "faster with a longer arrow, while the mouse looks round.", "A right click alone stops you."],
	]
	for i in 2:
		var r := Rect2(at + Vector2(0, 26 + i * 190), Vector2(690, 176))
		var on := settings.pick("style") == i
		_box(r, on)
		_write(_display, r.position + Vector2(24, 44), styles.options[i], 34, RUBRIC if on else INK)
		for n in say[i].size():
			_write(_text, r.position + Vector2(24, 76 + n * 25), say[i][n], 23, Color(INK, 0.85))
		_spots.append({rect = r, does = func() -> void: settings.put("style", i)})
	_write(_text, at + Vector2(0, 440), "You can change this at any time in the settings.", 24, Color(INK, 0.75))
	_button("Settings", Rect2(at + Vector2(0, 520), Vector2(330, 64)), func() -> void: chose_settings.emit())
	_button("Quit game", Rect2(at + Vector2(360, 520), Vector2(330, 64)), func() -> void: chose_quit.emit())


func _over(r: Rect2) -> bool:
	return r.has_point(get_local_mouse_position())


func _box(r: Rect2, on: bool) -> void:
	draw_rect(r, SHADE.lerp(PAPER, 0.0 if on else (0.35 if _over(r) else 0.6)))
	draw_rect(Rect2(r.position, Vector2(8, r.size.y)), RUBRIC if on or _over(r) else Color(INK, 0.35))


func _card(r: Rect2, name: String, about: String, does: Callable, marked := false) -> void:
	_box(r, marked)
	_write(_display, r.position + Vector2(26, 44), name, 38, RUBRIC if marked or _over(r) else INK)
	_write(_text, r.position + Vector2(26, 76), about, 24, Color(INK, 0.85))
	_spots.append({rect = r, does = does})


func _button(label: String, r: Rect2, does: Callable) -> void:
	draw_rect(Rect2(r.position + Vector2(0, 5), r.size), Color(INK, 0.6))
	draw_rect(r, RUBRIC if _over(r) else INK)
	var w := _text.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	_write(_text, r.get_center() + Vector2(-w / 2.0, 10), label, 30, PAPER)
	_spots.append({rect = r, does = does})


func _write(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
