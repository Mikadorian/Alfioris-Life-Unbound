extends SceneTree
var out_dir := "/home/claude/shots"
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
func at(world, sp: String) -> void:
	world.player.position = world.info["spots"][sp] + Vector2(0, 30)
	world.camera.reset_smoothing()
func _run() -> void:
	var Game = root.get_node("Game")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.time_running = false
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	yield(wait(10), "completed")
	Game.set_time(12.0)
	for sp in ["camp_east", "camp_west", "stash_north"]:
		world.player.position = world.info["spots"][sp] + Vector2(0, 40)
		world.camera.position = world.player.position
		world.camera.reset_smoothing()
		yield(wait(70), "completed")
		print(sp, " player ", world.player.position, " cam ", world.camera.get_camera_screen_center())
		grab("site_" + sp)
	print("done")
	quit()
