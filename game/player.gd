class_name Player
extends Node
## The right hand: the mouse walks and aims. Up high, right click sends the mage
## to a spot and the cursor shows where you point. Holding left click brings the
## camera down to aim, and letting go shoots.
##
## In first person the mouse looks round and left click shoots. While right click is
## held, the mouse draws an arrow from the middle of the screen instead. Let go, and
## you keep walking that way, faster with a longer arrow, while the mouse looks
## round again. The way stays the same in the hall, so the arrow turns on the screen
## as you turn. Right click starts it anew, so a click alone stops you.

const PACE := 5.2
const HEAVY := 30.0                        # a big spell in your hands slows you down
const PACE_CASTING := 3.9                   # slower with a spell in your hands
const PACE_AIMING := 2.7                    # and slower still while you aim
const DASH_SPEED := 17.0
const DASH_TIME := 0.20
const DASH_REST := 3.2                      # seconds until one comes back
const DASHES := 2
const LINGER := 0.16                        # stays down this long to see the shot leave
const AIM_SPEED := 0.0020                   # radians per pixel of mouse movement
const TURN_SPEED := 0.0045
const BODY := 0.4
const ARROW_REST := 0.14                    # an arrow shorter than this share is none
const ARROW_WAITS := 0.15                   # seconds that your legs wait for a new arrow

signal dashed(way: Vector3)
signal fired
signal went_down
signal went_up(cursor: Vector2)

var caster: Caster
var targets: Array[Target] = []
var rig: CameraRig
var mage: Mage
var velocity := Vector3.ZERO
var cursor := Vector2.ZERO                  # where the pointer is on the screen
var goal := Vector3.INF                     # where the mage is walking to
var walk_held := false                      # right button down: the goal follows the cursor
var turning := false                        # middle button down: the mouse turns the view
var aiming := false
var aim_scale := 1.0                        # this and the next few come from the settings
var turn_scale := 1.0
var upside_down := false
var stay_high := false                      # never come down to aim
var quick_shots := false                    # a quick click shoots from up high
var hold_time := 0.18
var sim: SpellSim                          # for ice walls in the way
var first := false                          # always first person, with an arrow to walk
var drawing := false                        # right button held: the mouse draws the arrow
var walk_way := Vector3.ZERO                # where the arrow takes you, up to 1 long
var arrow_long := 0.16                      # share of the screen height for full speed
var held := false                           # between rounds you cannot walk
var point := Vector3.ZERO                   # what the cursor or crosshair is on
var over: Target                            # the dummy it is on, if any

var _pen := Vector2.ZERO                    # the arrow while you draw it, up to 1 long
var _drawn := 0.0                           # seconds since you began it
var _let_go := false
var _held := 0.0                            # how long the button has been down up high
var _linger := 0.0
var _dash_left := 0.0
var dashes := float(DASHES)                 # how many are left
var _dash_way := Vector3.ZERO
var _stuck := 0.0
var _posts: Array[Vector3] = []             # x, z, radius of what you walk round


func setup(from: Vector3) -> void:
	caster.pos = from
	rig.follow = from
	cursor = _screen() * Vector2(0.5, 0.35)
	for p in HallPlan.pillars():
		_posts.append(Vector3(p.x, p.y, p.z + 0.12 + BODY))
	for t in HallPlan.TABLES:
		for z: float in [-0.9, 0.0, 0.9]:
			_posts.append(Vector3(t.x, t.y + z, 0.66 + BODY))
	update(0.001)


## Puts the mage somewhere else at once, for the start of a round.
func place(at: Vector3, yaw: float) -> void:
	caster.pos = at
	caster.yaw = yaw
	velocity = Vector3.ZERO
	goal = Vector3.INF
	walk_held = false
	stand()
	_dash_left = 0.0
	dashes = DASHES
	cancel()
	rig.follow = at
	rig.yaw = yaw
	rig.pitch = -0.04 if first else rig.pitch
	cursor = _screen() * Vector2(0.5, 0.35)


func use_first_person(on: bool) -> void:
	cancel()
	first = on
	stand()
	goal = Vector3.INF
	walk_held = false
	rig.stay_low(on)


func _screen() -> Vector2:
	return get_viewport().get_visible_rect().size


# --- mouse -----------------------------------------------------------------

func move_mouse(at: Vector2, by: Vector2) -> void:
	if first and drawing:
		_pen = (_pen + by / arrow_pixels()).limit_length(1.0)
	elif rig.want_low:
		if aiming or first:
			rig.yaw -= by.x * AIM_SPEED * aim_scale
			rig.pitch = clampf(rig.pitch - by.y * AIM_SPEED * aim_scale * (-1.0 if upside_down else 1.0), -1.1, 0.75)
	elif turning:
		rig.yaw -= by.x * TURN_SPEED * turn_scale
	else:
		cursor = at


## Forgets the arrow.
func stand() -> void:
	drawing = false
	_pen = Vector2.ZERO
	walk_way = Vector3.ZERO


## How long an arrow for full speed is, in window pixels.
func arrow_pixels() -> float:
	return maxf(arrow_long * get_window().size.y, 20.0)


## The arrow as it is on the screen now: up is forward, 1 is full speed.
func arrow() -> Vector2:
	if drawing and (_pen.length() > ARROW_REST or _drawn >= ARROW_WAITS):
		return _pen
	var there := Basis(Vector3.UP, -rig.yaw) * walk_way
	return Vector2(there.x, there.z)


func _drawn_way() -> Vector3:
	var share := clampf((_pen.length() - ARROW_REST) / (0.95 - ARROW_REST), 0.0, 1.0)
	var flat := _pen.normalized() * share
	return Basis(Vector3.UP, rig.yaw) * Vector3(flat.x, 0.0, flat.y)


## Right button. Up high it calls the shot off while you aim.
func press_walk(down: bool) -> void:
	if first:
		drawing = down
		if down:
			_pen = Vector2.ZERO
			_drawn = 0.0
		else:
			walk_way = _drawn_way()
		return
	if down and aiming:
		cancel()
		return
	walk_held = down and not rig.want_low
	if walk_held:
		_look_under_cursor()
		walk_to(_floor_under(cursor))


func walk_to(spot: Vector3) -> void:
	goal = HallPlan.keep_inside(Vector3(spot.x, 0.0, spot.z), BODY)
	_stuck = 0.0


func press_aim() -> void:
	if aiming:
		return
	walk_held = false                          # keeps walking to the last spot
	aiming = true
	_let_go = false
	_linger = 0.0
	_held = 0.0
	if not (stay_high or quick_shots or first):
		_come_down()


func _come_down() -> void:
	if not rig.want_low:
		_look_under_cursor()
		rig.drop_to(over.center() if over != null else point + Vector3.UP * 1.0)
		went_down.emit()


## The shot leaves now, or as soon as the camera is down.
func let_go() -> void:
	if aiming:
		_let_go = true


## Back up without shooting. The spell stays in your hands.
func cancel() -> void:
	if first:
		aiming = false
		_let_go = false
	elif aiming or rig.want_low:
		aiming = false
		_let_go = false
		if rig.want_low:
			_go_up()


func _go_up() -> void:
	_linger = 0.0
	rig.rise()
	cursor = rig.high_screen(over.center() if over != null else point, _screen())
	cursor = cursor.clamp(Vector2(40, 40), _screen() - Vector2(40, 40))
	went_up.emit(cursor)


func dash() -> bool:
	if dashes < 1.0 or _dash_left > 0.0 or held or not caster.can_dash():
		return false
	var there: Vector3
	if rig.want_low:                            # no cursor down here: along your walk, or away
		there = velocity if velocity.length() > 0.6 else -rig.ahead()
	else:
		there = _floor_under(cursor) - caster.pos
	there.y = 0.0
	if there.length() < 0.2:
		return false
	_dash_way = there.normalized()
	_dash_left = DASH_TIME
	dashes -= 1.0
	if goal != Vector3.INF and (goal - caster.pos).dot(_dash_way) < 0.0:
		goal = Vector3.INF                      # do not run straight back
	dashed.emit(_dash_way)
	return true


## How fast somebody walks with what they have in their hands.
static func pace_of(c: Caster) -> float:
	if c.hand.is_empty() and c.shield == null:
		return PACE
	return PACE_CASTING * HEAVY / (HEAVY + maxf(0.0, c.carries() - SpellSim.LIGHT))


# --- every frame -----------------------------------------------------------

func update(delta: float) -> void:
	delta = minf(delta, 0.1)
	dashes = minf(DASHES, dashes + delta / DASH_REST)
	if drawing:
		_drawn += delta
		if _pen.length() > ARROW_REST or _drawn >= ARROW_WAITS:      # until then the old one counts
			walk_way = _drawn_way()
	if walk_held:
		walk_to(_floor_under(cursor))
	_walk(delta)
	rig.follow = rig.follow.lerp(caster.pos, 1.0 - exp(-16.0 * delta))
	rig.update(delta)
	if rig.want_low:
		_look_ahead()
	else:
		_look_under_cursor()
	_face(delta)
	mage.position = caster.pos
	mage.rotation.y = caster.yaw
	mage.visible = rig.near > 0.6 or rig.first_person
	mage.look_through(rig.first_person and rig.low > 0.55)
	mage.walk = Basis(Vector3.UP, -caster.yaw) * velocity
	_aim()

	if aiming and not rig.want_low:              # still up high
		_held += delta
		if _let_go:
			aiming = false
			_let_go = false
			fired.emit()
		elif quick_shots and not stay_high and _held >= hold_time:
			_come_down()
	elif aiming and _let_go and rig.is_down():
		aiming = false
		_let_go = false
		_linger = 0.0 if first else LINGER
		fired.emit()
	elif _linger > 0.0:
		_linger -= delta
		if _linger <= 0.0:
			_go_up()


func _walk(delta: float) -> void:
	var wish := Vector3.ZERO
	if held or caster.stuck():
		pass
	elif first:
		wish = walk_way * pace_of(caster)
	elif goal != Vector3.INF:
		var left := Vector2(goal.x - caster.pos.x, goal.z - caster.pos.z).length()
		if left < 0.12:
			goal = Vector3.INF
		else:
			var pace := PACE_AIMING if rig.want_low or aiming else pace_of(caster)
			wish = _way_to(goal) * minf(pace, left * 9.0)
	wish *= caster.tempo                         # slow and fast magic does this to your legs
	if _dash_left > 0.0:
		_dash_left -= delta
		velocity = _dash_way * DASH_SPEED
	else:
		velocity = velocity.lerp(wish, 1.0 - exp(-16.0 * delta))
	var before := caster.pos
	caster.pos = HallPlan.keep_inside(caster.pos + velocity * delta, BODY)
	if sim != null and not sim.solids.is_empty():
		caster.pos = sim.out_of_walls(caster.pos, BODY)
	for t in targets:                            # round the dummies, not through them
		if t.pos.y < 0.8 and absf(caster.pos.y - t.pos.y) < 1.5:
			caster.pos = HallPlan._push_out(caster.pos, Vector2(t.pos.x, t.pos.z), 0.85)
	velocity = ((caster.pos - before) / maxf(delta, 0.0001)).limit_length(DASH_SPEED)
	caster.moving = velocity.length() > 0.6
	_stuck = _stuck + delta if goal != Vector3.INF and velocity.length() < 0.4 else 0.0
	if _stuck > 0.4 and not walk_held:
		goal = Vector3.INF


## Straight to the spot, or past the side of the first thing in the way.
func _way_to(spot: Vector3) -> Vector3:
	var from := Vector2(caster.pos.x, caster.pos.z)
	var to := Vector2(spot.x, spot.z)
	for turn in 2:                               # going round one thing can meet another
		var hit := _first_post(from, to)
		if hit == Vector3.INF:
			break
		var c := Vector2(hit.x, hit.y)
		var dir := (to - from).normalized()
		var side := 1.0 if dir.cross(c - from) < 0.0 else -1.0
		to = c + dir.orthogonal() * -side * hit.z * 1.12
	var way := to - from
	return Vector3(way.x, 0.0, way.y).normalized()


func _first_post(from: Vector2, to: Vector2) -> Vector3:
	var best := Vector3.INF
	var length := from.distance_to(to)
	var dir := (to - from) / maxf(length, 0.001)
	var soonest := length - 0.05
	var posts := _posts.duplicate()
	for t in targets:
		if t.pos.y < 0.8 and t.owner != caster.index:
			posts.append(Vector3(t.pos.x, t.pos.z, 0.86))
	for p: Vector3 in posts:
		var c := Vector2(p.x, p.y) - from
		var along := c.dot(dir)
		var off := absf(dir.cross(c))
		if along <= 0.0 or off >= p.z * 0.97:
			continue
		var start := along - sqrt(p.z * p.z - off * off)
		if start < soonest:
			soonest = start
			best = p
	return best


## Empty hands look where they walk. A spell in hand looks where you point.
func _face(delta: float) -> void:
	var facing := caster.yaw
	if rig.want_low:
		facing = rig.yaw
	elif not caster.hand.is_empty():
		var to := point - caster.pos
		if Vector2(to.x, to.z).length() > 0.5:
			facing = atan2(-to.x, -to.z)
	elif velocity.length() > 0.8:
		facing = atan2(-velocity.x, -velocity.z)
	caster.yaw = lerp_angle(caster.yaw, facing, 1.0 - exp(-(30.0 if rig.want_low else 13.0) * delta))


# --- pointing --------------------------------------------------------------

func _floor_under(at: Vector2) -> Vector3:
	var eye := rig.camera.project_ray_origin(at)
	var way := rig.camera.project_ray_normal(at)
	var far := minf(-eye.y / way.y, 45.0) if way.y < -0.02 else 45.0
	var p := eye + way * far
	return Vector3(clampf(p.x, -HallPlan.SHELF_FACE, HallPlan.SHELF_FACE), 0.0, clampf(p.z, -HallPlan.HALF_LONG + 0.6, HallPlan.HALF_LONG - 0.6))


func _look_under_cursor() -> void:
	point = _floor_under(cursor)
	over = _target_on(rig.camera.project_ray_origin(cursor), rig.camera.project_ray_normal(cursor), 0.5)
	if over != null:
		point = over.pos


## Down low: what the middle of the screen covers.
func _look_ahead() -> void:
	var eye := rig.camera.global_position
	var way := rig.ahead()
	over = _target_on(eye, way, 0.36)
	var far := 14.0
	if over != null:
		far = (over.center() - eye).dot(way)
	elif way.y < -0.03:
		far = minf((0.3 - eye.y) / way.y, 30.0)
	point = eye + way * far


## The nearest dummy whose body the ray passes within `wide` of.
func _target_on(eye: Vector3, way: Vector3, wide: float) -> Target:
	var best: Target = null
	var least := 60.0
	for t in targets:
		var pair := Geometry3D.get_closest_points_between_segments(eye, eye + way * 60.0, t.pos + Vector3(0, 0.35, 0), t.pos + Vector3(0, Target.HEIGHT - 0.2, 0))
		var along := eye.distance_to(pair[0])
		if pair[0].distance_to(pair[1]) < wide and along > 1.5 and along < least:
			least = along
			best = t
	return best


func _aim() -> void:
	var at := point
	if over != null and not rig.want_low:
		at = over.center()
	elif not rig.want_low:
		at += Vector3.UP * 0.9                   # chest height above the spot you point at
	var to := at - caster.hand_pos()
	if to.length() > 0.4:
		caster.aim = to.normalized()
		caster.aim_distance = to.length()
