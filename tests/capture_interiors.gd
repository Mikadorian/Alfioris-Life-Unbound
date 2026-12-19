extends SceneTree
var out_dir := "user://ints"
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
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_time(20.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	for hi in [0, 1, 2, 3]:
		Game.unlocked["door_h%d" % hi] = Game.day_index()
		world._enter_house(hi, 0)
		yield(wait(30), "completed")
		world.player.test_input = Vector2(1, -0.3)
		yield(wait(50), "completed")
		world.player.test_input = Vector2.ZERO
		yield(wait(5), "completed")
		grab("h%d_f0" % hi)
		world._enter_house(hi, 1)
		yield(wait(30), "completed")
		world.player.test_input = Vector2(1, 0)
		yield(wait(40), "completed")
		world.player.test_input = Vector2.ZERO
		yield(wait(5), "completed")
		grab("h%d_f1" % hi)
		world._exit_house()
		yield(wait(30), "completed")
	quit()
