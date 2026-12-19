extends SceneTree
var out_dir := "user://ctl"
func _initialize() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	call_deferred("_run")
func _run() -> void:
	var m = load("res://scenes/main_menu.tscn").instance()
	root.add_child(m)
	for i in range(20):
		yield(self, "idle_frame")
	var sm = load("res://scripts/ui/settings_menu.gd").new()
	var cl = CanvasLayer.new()
	cl.layer = 50
	root.add_child(cl)
	cl.add_child(sm)
	sm.open()
	for i in range(5):
		yield(self, "idle_frame")
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png(out_dir + "/settings.png")
	sm._show_controls(true)
	sm._wait_key("interact")
	for i in range(5):
		yield(self, "idle_frame")
	img = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png(out_dir + "/controls.png")
	quit()
