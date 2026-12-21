extends SceneTree
var out_dir := "/home/claude/shots_priest"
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
	Game.time_running = false
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	yield(wait(10), "completed")
	Game.set_time(12.0)
	var pr = world.npcs["priest_anselm"]
	pr.teleport_to("church_door")
	world.player.position = pr.position + Vector2(60, 10)
	yield(wait(90), "completed")
	grab("priest_out")
	world._enter_house(13)
	yield(wait(50), "completed")
	var r = world.interior_of(13, 0)["rect"]
	world.player.position = r.position + Vector2(540, 470)
	yield(wait(40), "completed")
	grab("church_props")
	print("DONE priest at ", pr.position, " visible=", pr.visible)
	quit()
