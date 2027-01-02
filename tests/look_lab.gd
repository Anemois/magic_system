extends SceneTree
## Shows magic side by side, away from any fight, to judge how it looks. Run it with
## tools/lab.sh name 1280x720 30 40 --held=GK,GGGKK,GGGGGGKK
##   --held=...    spells in the hand, next to each other, seen from close by
##   --fly=...     the same spells flying across the view
##   --blast=1:4.8:0.92,1:18:1.48     state:power:radius, one after another at --every
##   --show=fork,strike,let_go,draw_in,change,gather,...  other effects, one after another
##   --cam=x,y,z,tx,ty,tz,fov         where to look from
##   --wait=0.6                       seconds before the first thing happens

var game: Node3D
var time := 0.0


func _init() -> void:
	_run()


func _arg(key: String, other := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.trim_prefix("--%s=" % key)
	return other


func _run() -> void:
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.set_process(false)
	game.get_node("Screen").visible = false
	game.mage.visible = false
	var many := _arg("held") + _arg("fly")
	var cam := Camera3D.new()
	cam.near = 0.1
	cam.far = 75.0
	root.add_child(cam)
	var c := _arg("cam", "0,1.45,15,0,1.35,10,38" if many != "" else "0,1.74,12.5,0,1.2,2,75").split_floats(",")
	cam.fov = c[6]
	cam.look_at_from_position(Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]))
	var ink: Node3D = game.rig.camera.get_node("InkLines")
	ink.reparent(cam, false)
	cam.make_current()
	RenderingServer.global_shader_parameter_set("open_view", Vector4(0, 0, 0, 0))
	game.hall.open = 0.0
	var things: Array[Array] = []                  # body, held, spell
	for held in [true, false]:
		for spell in _arg("held" if held else "fly").split(",", false):
			var sim := SpellSim.new()
			sim.casters[0].pos = Vector3(0, 0, 0)
			for l in spell:
				sim.say(Words.from_letter(l))
				sim.casters[0].heat = 0
				sim.casters[0].chill = 0
			things.append([sim.casters[0].hand[0], held])
	var wait := float(_arg("wait", "0.3"))
	var every := float(_arg("every", "0.9"))
	var blasts := _arg("blast").split(",", false)
	var shows := _arg("show").split(",", false)
	var done := 0
	var where := _arg("at", "0,1.2,2").split_floats(",")
	var at := Vector3(where[0], where[1], where[2])
	var apart := float(_arg("apart", "1.5"))
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var most := 0
	var spent := 0.0
	var frames := 0
	while true:
		await process_frame
		frames += 1
		if frames > 5:                                 # what it costs, for --print
			most = maxi(most, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			spent += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			if _arg("print") != "" and frames % 20 == 0:
				print("COST frames %d, most draw calls %d, graphics %.1f ms on average" % [frames, most, spent / (frames - 5)])
		var delta: float = game.get_process_delta_time()
		time += delta
		game.painter.begin(things.size(), maxi(things.size(), 1))
		for i in things.size():
			var b: SpellBody = things[i][0]
			var x := (i - (things.size() - 1) / 2.0) * apart
			if things[i][1]:
				game.painter.paint(b, Vector3(x, 1.35, 10.0), Vector3.ZERO, true, delta)
			else:
				var far := fposmod(time * 12.0, 14.0) - 7.0
				b.vel = Vector3(12, 0, 0)
				game.painter.paint(b, Vector3(far, 2.0 - i * 0.7 + 0.15 * sin(far), 9.0), Vector3.ZERO, false, delta)
		if time > wait + done * every:
			if done < blasts.size():
				var x := blasts[done].split_floats(":")
				_blast(at, x)
			elif done < blasts.size() + shows.size():
				_show(shows[done - blasts.size()], at)
			done += 1
		game.painter.finish()
		game._update_screen(delta)


func _blast(at: Vector3, x: PackedFloat64Array) -> void:
	game.sim.events.clear()
	game._show({type = "blast", pos = at, power = x[1], radius = x[2], state = int(x[0]), burned = {}, hit = {}, cast_id = -1})


func _show(what: String, at: Vector3) -> void:
	var fx: Fx = game.fx
	match what:
		"fork": fx.fork(at + Vector3(-4, 1, 0), at + Vector3(4, 0, 0), 0.12)
		"strike": fx.strike(at, 9.0)
		"arc": game._show_arc({from = at + Vector3(0, 0, 8), to = at, power = 12.0, first = true})
		"gather": fx.gather(at)
		"chill": fx.chill(at)
		"shards": fx.shards(at)
		"fizzle": fx.fizzle(at)
		"dash": fx.dash(at * Vector3(1, 0, 1), Vector3.RIGHT)
		"snap": fx.snap(at, Color(0.4, 0.7, 1.0))
		_:
			if what.begins_with("change"): fx.change(at, int(what.right(1)))
			if what.begins_with("let_go"): fx.let_go(at, at * Vector3(1, 0, 1), Vector3.FORWARD, int(what.right(1)), 12.0)
