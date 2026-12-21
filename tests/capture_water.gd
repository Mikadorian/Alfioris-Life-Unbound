extends SceneTree
# Знімки вогняних заклинань у світі (xvfb + GLES2). Запуск див. у README/історії.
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
func _run() -> void:
	var Game = root.get_node("Game")
	var Spells = root.get_node("Spells")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.time_running = false
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	yield(wait(10), "completed")
	Game.set_time(12.0)
	world.player.position = world.info["spots"]["camp_west"] + Vector2(0, 60)
	world.camera.position = world.player.position
	world.camera.reset_smoothing()
	yield(wait(40), "completed")
	for id in ["fireball", "fire_wall", "meteor", "flame_shield", "phoenix_breath", "water_spear", "frost_ring", "living_spring", "whirlpool", "cleansing_rain"]:
		Spells.learn(id)
	world.hud._close_learn()
	yield(wait(5), "completed")
	var shots = {"water_spear": [0.1, 0.3, 0.5], "frost_ring": [0.15, 0.35, 0.6], "living_spring": [0.3, 1.5], "whirlpool": [0.2, 1.0, 2.0], "cleansing_rain": [0.5, 2.0]}
	for id in shots.keys():
		Spells.cd.clear()
		Game.stats["mana"] = 200.0
		Spells.try_cast(id)
		var t0 = OS.get_ticks_msec()
		for tt in shots[id]:
			while (OS.get_ticks_msec() - t0) < int(tt * 1000.0):
				yield(self, "idle_frame")
			grab("%s_%d" % [id, int(tt * 100)])
		yield(wait(90), "completed")
		world.hud._close_learn()
	print("done")
	quit()
