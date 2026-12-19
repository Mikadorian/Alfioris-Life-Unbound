extends SceneTree
var out_dir := "user://loading"
func _initialize() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	Directory.new().make_dir_recursive(out_dir)
	call_deferred("_run")
func _run() -> void:
	var Game = root.get_node("Game")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	load("res://scripts/ui/loading.gd").go("res://scenes/world2d.tscn")
	var t0 = OS.get_ticks_msec()
	var f = File.new()
	f.open("%s/times.txt" % out_dir, File.WRITE)
	var i = 0
	while OS.get_ticks_msec() - t0 < 6000:
		yield(self, "idle_frame")
		if true:
			var img: Image = root.get_viewport().get_texture().get_data()
			img.flip_y()
			f.store_line(str(OS.get_ticks_msec() - t0))
			img.save_png("%s/l%03d.png" % [out_dir, i])
		i += 1
	f.close()
	quit()
