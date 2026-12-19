extends SceneTree
# Кадри анімації води/водоспаду/диму для відео-перевірки: --out=DIR (PNG + times.txt).
var out_dir := "user://water_frames"

func _initialize() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	Directory.new().make_dir_recursive(out_dir)
	call_deferred("_run")

func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")

func _run() -> void:
	var Game = root.get_node("Game")
	var Settings = root.get_node("Settings")
	Settings.preset = "medium"
	Settings.apply(false)
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(2)
	Game.set_time(8.5)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	world.player.position = Vector2(1560, 640)
	world.camera.position = Vector2(1560, 600)
	world.camera.reset_smoothing()
	yield(wait(40), "completed")
	var f = File.new()
	f.open("%s/times.txt" % out_dir, File.WRITE)
	var t0 = OS.get_ticks_msec()
	for i in range(110):
		yield(self, "idle_frame")
		var img: Image = root.get_viewport().get_texture().get_data()
		img.flip_y()
		img.save_png("%s/f%04d.png" % [out_dir, i])
		f.store_line(str(OS.get_ticks_msec() - t0))
	f.close()
	quit()
