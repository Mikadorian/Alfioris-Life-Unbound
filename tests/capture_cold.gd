extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func _run() -> void:
	var Game = root.get_node("Game")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(3)
	Game.set_weather("snow")
	Game.set_time(15.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(90), "completed")
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png("/tmp/cold.png")
	quit()
