extends SceneTree
var out_dir := "user://talk"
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
	Game.set_time(11.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(20), "completed")
	var n = world.npcs["baker_teobald"]
	world.player.position = n.position + Vector2(0, 30)
	world.camera.position = world.player.position
	world.camera.reset_smoothing()
	yield(wait(10), "completed")
	world._start_dialogue("baker_teobald")
	world._on_dialogue_choice("talk")
	yield(wait(10), "completed")
	grab("t1_topics")
	world._start_topic("baker_teobald", "holiday")
	yield(wait(10), "completed")
	grab("t2_answer")
	quit()
