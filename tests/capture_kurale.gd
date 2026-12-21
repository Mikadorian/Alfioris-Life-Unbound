extends SceneTree
var out_dir := "user://book"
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
	Game.set_time(12.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	var it = load("res://scripts/world2d/interactable2d.gd").new()
	it.params = {"book_seed": 3}
	world._read_book(it)
	yield(wait(5), "completed")
	var bk = {}
	for x in world._books():
		if x["id"] == "golden_chronicle":
			bk = x
	world.hud.book_panel.open_book(bk, true)
	world.hud.book_panel.turn(1)
	yield(wait(60), "completed")
	grab("b0")
	world.hud.book_panel.turn(1)
	yield(wait(8), "completed")
	grab("b_mid")
	yield(wait(40), "completed")
	grab("b1")
	world.hud.book_panel.turn(1)
	yield(wait(60), "completed")
	grab("b2")
	world.hud.book_panel.turn(-1)
	yield(wait(60), "completed")
	print("flag ", Game.world_flags.keys().size(), " panel_open ", world.hud.any_panel_open())
	world.hud.close_panels()
	yield(wait(3), "completed")
	print("closed reading=", world.reading, " pose=", world.player.reading_pose)
	quit()
