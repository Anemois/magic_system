extends SceneTree
func _init():
	for dir in ["rules","game","ui","fx"]:
		for f in DirAccess.get_files_at("res://"+dir):
			if f.ends_with(".gd"):
				var s = load("res://%s/%s" % [dir,f])
				if s == null or not s.can_instantiate(): print("BAD ", f)
	quit()
