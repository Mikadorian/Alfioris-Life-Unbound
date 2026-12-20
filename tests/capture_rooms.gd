extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func _run() -> void:
	var Game = root.get_node("Game")
	var out = "/tmp/rooms"
	for a in OS.get_cmdline_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_time(12.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(40), "completed")
	var houses = {}
	for it in world.interiors:
		houses[it["house"]] = true
	for h in houses.keys():
		for fl in [0, 1]:
			var ii = world.interior_of(h, fl)
			if ii == null:
				continue
			world.cur_int = ii
			world.interior_rect = ii["rect"]
			world.player.position = ii["rect"].position + Vector2(ii["e"]["spawn"][0], ii["e"]["spawn"][1]) if ii["e"].has("spawn") else ii["rect"].position + ii["rect"].size * Vector2(0.5, 0.85)
			world._set_interior(true)
			world.camera.position = ii["rect"].position + ii["rect"].size / 2.0
			world.camera.reset_smoothing()
			yield(wait(20), "completed")
			var img: Image = root.get_viewport().get_texture().get_data()
			img.flip_y()
			img.save_png("%s_h%d_f%d.png" % [out, h, fl])
	quit()
