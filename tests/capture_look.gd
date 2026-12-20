extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func shot(path: String) -> void:
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png(path)
func _run() -> void:
	var Game = root.get_node("Game")
	var Look = root.get_node("Look")
	var g = "m"
	for a in OS.get_cmdline_args():
		if a.begins_with("--g="):
			g = a.substr(4)
	Game.reset_new_game({"name": "Ейра" if g == "f" else "Ейрон", "gender": g})
	Game.set_season(1)
	Game.set_weather("clear")
	Game.set_time(11.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(60), "completed")
	var p = world.player
	var looks = [[-1, "natural", ""], [3, "natural", ""], [44, "natural", "hat_w_12"], [30, "blonde", "hat_a_1"], [54, "red", "hat_a_6"]]
	var i = 0
	for l in looks:
		Look.set_hair(l[0])
		Look.hair_color = l[1]
		Look.head = ""
		if l[2] != "":
			Game.add_item(l[2], 1, false)
			Look.toggle_wear(l[2])
		Look.emit_signal("changed")
		p.actor.set_facing_index(0)
		yield(wait(4), "completed")
		shot("/tmp/look_%s_%d.png" % [g, i])
		i += 1
	world.hud.show_mirror()
	yield(wait(6), "completed")
	shot("/tmp/look_%s_mirror.png" % g)
	quit()
