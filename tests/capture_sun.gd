extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func _run() -> void:
	var Game = root.get_node("Game")
	var out = "/tmp/sun"
	var season = 1
	for a in OS.get_cmdline_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a.begins_with("--season="):
			season = int(a.substr(9))
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(season)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(40), "completed")
	var hs = [5.5, 6.5, 8.0, 10.0, 13.0, 16.0, 18.0, 19.5, 21.5, 23.0]
	for h in hs:
		Game.set_time(h)
		world.update_season()
		world.update_time()
		yield(wait(6), "completed")
		var img: Image = root.get_viewport().get_texture().get_data()
		img.flip_y()
		img.save_png("%s_%04d.png" % [out, int(h * 10)])
		var st = world.sun_state
		print("H ", h, " elev ", st.get("elev"), " shadow ", st.get("shadow"), " shear ", st.get("shear"), " str ", st.get("strength"))
	quit()
