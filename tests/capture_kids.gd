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
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(1)
	Game.set_weather("clear")
	Game.set_time(14.5)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(30), "completed")
	world._kids_reconsider()
	var w = world.info["spots"]["well"]
	world.player.position = Vector2(w[0], w[1] + 70)
	world.camera.position = world.player.position
	world.camera.reset_smoothing()
	yield(wait(120), "completed")
	world.kids["kid_yara"].say(world.kids["kid_yara"].line(), 5.0)
	yield(wait(6), "completed")
	shot("/tmp/kids_well.png")
	Game.set_time(10.0)
	world._kids_reconsider()
	var b = world.info["spots"]["bakery_door"]
	world.player.position = Vector2(b[0] + 40, b[1] + 60)
	world.camera.position = world.player.position
	world.camera.reset_smoothing()
	yield(wait(60), "completed")
	shot("/tmp/kids_bakery.png")
	for it in world.interiors:
		if str(it["e"]["role"]) == "livia" and int(it["floor"]) == 0:
			world.cur_int = it
			world.interior_rect = it["rect"]
			world.player.position = it["rect"].position + Vector2(it["e"]["spawn"][0], it["e"]["spawn"][1])
			world._set_interior(true)
			world.camera.position = it["rect"].position + it["rect"].size / 2.0
			world.camera.reset_smoothing()
	yield(wait(90), "completed")
	shot("/tmp/kids_baby.png")
	quit()
