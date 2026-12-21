extends SceneTree
var out_dir := "/home/claude/shots_altar"
func _initialize() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	Directory.new().make_dir_recursive(out_dir)
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func grab(name: String) -> void:
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png("%s/%s.png" % [out_dir, name])
func _run() -> void:
	var Game = root.get_node("Game")
	Game.reset_new_game({"name": "Ейра", "gender": "f", "gift": {"tier": 2, "elements": ["fire", "dark"], "revealed": false}})
	Game.time_running = false
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	yield(wait(10), "completed")
	Game.set_time(12.0)
	var ap = world.altar_sp.position
	world.player.position = ap + Vector2(-20, 50)
	world.camera.position = ap
	world.camera.reset_smoothing()
	yield(wait(30), "completed")
	grab("idle")
	world._use_altar()
	var t0 = OS.get_ticks_msec()
	for tt in [1.6, 4.8]:
		while (OS.get_ticks_msec() - t0) < tt * 1000.0:
			yield(wait(2), "completed")
		grab("t%d" % int(tt * 10))
	print("DONE altar_t=", world.altar_t, " revealed=", Game.gift_revealed())
	quit()
