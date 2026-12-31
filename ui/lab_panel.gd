class_name LabPanel
extends Control
## The lab view: the numbers inside the spell you hold or just shot, layer by
## layer from the heart outwards, what the laws did to it, and the last target.

const INK := Color("130c26")
const PAPER := Color("f3e3bd")
const DIM := Color(0.95, 0.89, 0.74, 0.62)
const HOT := Color("ff8a33")
const COLD := Color("6fdcff")
const WET := Color("3b86ff")
const STEAM := Color("dfe6f5")
const LIVE := Color("c08bff")
const FUEL := Color("ffd27a")
const RED := Color("ff3b2a")
const WIDE := 600.0
const ROW := 62.0
const BAR := 104.0
const COLUMNS := {"Heat": 124.0, "Water": 246.0, "Charge": 368.0, "Fuel": 490.0}
const COLDEST := -2.0
const HOTTEST := 3.2

var sim: SpellSim
var record: CastRecord                      # the last cast
var target: Target                          # the last one it hit
var slow := false

var _display: Font = load("res://fonts/GrenzeGotisch-Bold.woff2")
var _text: Font = load("res://fonts/Grenze-Medium.woff2")


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


## What is in the hands, or else the biggest thing left of the last cast.
func subject() -> SpellBody:
	var from: Array[SpellBody] = sim.casters[0].hand
	if from.is_empty() and record != null:
		from = sim.world.filter(func(b: SpellBody) -> bool: return b.cast_id == record.id)
	var best: SpellBody = null
	for b in from:
		if best == null or b.total_mana() > best.total_mana() + 0.05:
			best = b
	return best


func _draw() -> void:
	var b := subject()
	var layers: Array[Dictionary] = []
	if b != null:
		layers = b.layers()
	var story := record.story.size() if record != null else 0
	var lines := mini(story, 7)
	var tall := 84.0 + layers.size() * ROW + (30.0 + lines * 28.0 if lines > 0 else 0.0) + (ROW + 6.0 if target != null else 0.0) + (34.0 if b == null else 0.0)
	var at := Vector2(size.x - 48.0 - WIDE, 170.0)
	draw_rect(Rect2(at, Vector2(WIDE, tall)), Color(INK, 0.86))
	_write(_display, at + Vector2(18, 38), "Lab" + (", slow motion" if slow else ""), 32, PAPER)
	if b != null:
		for name: String in COLUMNS:
			_write(_text, at + Vector2(COLUMNS[name], 60), name, 20, DIM)
	else:
		_write(_text, at + Vector2(18, 72), "Say some words, and they show up here.", 24, DIM)
	var y := at.y + 70.0
	for i in layers.size():
		_draw_layer(layers[i], _name_of(i, layers), Vector2(at.x, y))
		y += ROW
	if b == null:
		y += 34.0
	if lines > 0:
		_write(_text, Vector2(at.x + 18, y + 20), "What happened", 20, DIM)
		y += 30.0
		for i in range(story - lines, story):
			var when := record.story_at[i]
			_write(_text, Vector2(at.x + 18, y + 18), "in your hands" if when < 0.0 else "%.1f s" % when, 22, DIM)
			_write(_text, Vector2(at.x + 150, y + 18), record.story[i], 24, PAPER)
			y += 28.0
	if target != null:
		_draw_target(Vector2(at.x, y + 4.0))


func _name_of(i: int, layers: Array[Dictionary]) -> String:
	if layers.size() == 1:
		return "Loose" if layers[0].wall == null else "Inside"
	if i == 0:
		return "Heart"
	return "Coat" if i == layers.size() - 1 else "Layer %d" % (i + 1)


func _draw_layer(layer: Dictionary, name: String, at: Vector2) -> void:
	_write(_display, at + Vector2(18, 26), name, 26, PAPER)
	var pool := Laws.Pool.new(layer.things)
	var wall: SpellBody = layer.wall
	if pool.things.is_empty():
		_write(_text, at + Vector2(COLUMNS.Heat, 24), "Empty. Heat and charge cannot cross.", 21, DIM)
	else:
		var fuel := 0.0
		for k in pool.things:
			fuel += k.mana
		_heat(at + Vector2(COLUMNS.Heat, 12), pool.temp())
		_bar(at + Vector2(COLUMNS.Water, 12), (pool.water + pool.steam) / pool.bulk / 1.5, WET)
		if pool.steam > 0.0:                       # the steam part of it, at the far end
			var whole := minf((pool.water + pool.steam) / pool.bulk / 1.5, 1.0) * BAR
			var part := whole * pool.steam / (pool.water + pool.steam)
			draw_rect(Rect2(at + Vector2(COLUMNS.Water + whole - part, 12), Vector2(part, 13)), STEAM)
		var soak := Laws.SOAKED / 1.5 * BAR           # wetter than this cannot burn
		draw_rect(Rect2(at + Vector2(COLUMNS.Water + soak, 9), Vector2(2, 19)), Color(PAPER, 0.55))
		_bar(at + Vector2(COLUMNS.Charge, 12), pool.volts() / 3.0, LIVE)
		_bar(at + Vector2(COLUMNS.Fuel, 12), fuel / pool.bulk, FUEL)
	if wall != null:                             # how close its shell is to breaking
		var share := wall.stress()
		draw_rect(Rect2(at + Vector2(18, 44), Vector2(WIDE - 36, 5)), Color(PAPER, 0.16))
		draw_rect(Rect2(at + Vector2(18, 44), Vector2((WIDE - 36) * share, 5)), HOT.lerp(RED, smoothstep(0.5, 0.9, share)))


## Zero is in the middle. The marks are where water boils and mana burns.
func _heat(at: Vector2, t: float) -> void:
	var x := func(v: float) -> float: return inverse_lerp(COLDEST, HOTTEST, clampf(v, COLDEST, HOTTEST)) * BAR
	draw_rect(Rect2(at, Vector2(BAR, 13)), Color(PAPER, 0.13))
	var zero: float = x.call(0.0)
	var end: float = x.call(t)
	draw_rect(Rect2(at + Vector2(minf(zero, end), 0), Vector2(absf(end - zero), 13)), HOT if t > 0.0 else COLD)
	draw_rect(Rect2(at + Vector2(zero - 1, -3), Vector2(2, 19)), Color(PAPER, 0.8))
	draw_rect(Rect2(at + Vector2(x.call(Laws.IGNITE) - 1, -3), Vector2(2, 19)), Color(PAPER, 0.55))


func _bar(at: Vector2, share: float, hue: Color) -> void:
	draw_rect(Rect2(at, Vector2(BAR, 13)), Color(PAPER, 0.13))
	draw_rect(Rect2(at, Vector2(BAR * clampf(share, 0.0, 1.0), 13)), hue)


func _draw_target(at: Vector2) -> void:
	draw_rect(Rect2(at + Vector2(18, 0), Vector2(WIDE - 36, 2)), Color(PAPER, 0.25))
	_write(_display, at + Vector2(18, 32), "Target", 26, PAPER)
	_heat(at + Vector2(COLUMNS.Heat, 18), target.temp)
	_bar(at + Vector2(COLUMNS.Water, 18), target.water / 1.5, WET)
	var state := ""
	if target.frozen > 0.0:
		state = "Frozen for %.1f s" % target.frozen
	elif target.burning > 0.0:
		state = "Burning for %.1f s" % target.burning
	elif target.wet > 0.05:
		state = "Wet, so charge bites harder"
	_write(_text, at + Vector2(COLUMNS.Charge, 31), state, 21, PAPER)


func _write(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
