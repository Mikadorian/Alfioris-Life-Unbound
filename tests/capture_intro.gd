extends SceneTree
# Кадри заставки (для перевірки): --out=/папка ; зберігає кадри кожні 0.1 с
var out_dir = "user://intro"
func _initialize():
	for a in OS.get_cmdline_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	Directory.new().make_dir_recursive(out_dir)
	call_deferred("_run")
func _run():
	var intro = load("res://scenes/intro.tscn").instance()
	intro.auto_next = false
	root.add_child(intro)
	intro.set_process(false)
	var i = 0
	var t = 0.0
	while t < 5.5:
		intro._process(1.0 / 30.0)
		t += 1.0 / 30.0
		for k in range(2):
			yield(self, "idle_frame")
		var img = root.get_viewport().get_texture().get_data()
		img.flip_y()
		img.save_png("%s/f_%04d.png" % [out_dir, i])
		i += 1
	quit()
