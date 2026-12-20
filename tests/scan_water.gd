extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "physics_frame")
func _run() -> void:
	var Game = root.get_node("Game")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(1)
	Game.set_time(0.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(5), "completed")
	var bad = {}
	for h in range(0, 24):
		Game.set_time(float(h))
		for id in world.npcs.keys():
			world.npcs[id].on_hour(h)
		for s in range(60):
			yield(wait(10), "completed")
			for id in world.npcs.keys():
				var n = world.npcs[id]
				if n.visible and world.is_water(n.position):
					bad[id + "@" + n.current_spot] = n.position
	print("WATER_NPCS ", bad)
	quit()
