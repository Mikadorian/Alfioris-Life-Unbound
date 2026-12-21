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
	yield(wait(6), "completed")
	grab("01_day_village")
	Game.set_time(6.5)
	yield(wait(6), "completed")
	grab("02_sunrise")
	Game.set_time(19.5)
	yield(wait(6), "completed")
	grab("03_dusk")
	Game.set_time(23.0)
	yield(wait(6), "completed")
	grab("04_night")
	Game.set_time(12.0)
	var it = load("res://scripts/world2d/interactable2d.gd").new()
	it.params = {"book_seed": 3}
	world._read_book(it)
	yield(wait(5), "completed")
	grab("05_book_page")
	world.hud.book_panel.turn(1)
	yield(wait(60), "completed")
	grab("06_book_next")
	world.hud.close_panels()
	yield(wait(3), "completed")
	at(world, "hunt_spot")
	yield(wait(10), "completed")
	grab("07_hunt_spot")
	at(world, "forest_edge")
	yield(wait(10), "completed")
	grab("08_forest_edge")
	at(world, "quarry")
	yield(wait(10), "completed")
	grab("09_quarry")
	at(world, "herb_spot")
	yield(wait(10), "completed")
	grab("10_herb_spot")
	print("done")
	quit()
