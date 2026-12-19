extends SceneTree
# Візуальна перевірка 2D-світу: рендерить ключові стани у PNG (Xvfb+Mesa або справжній GPU).
#   godot --path . -s res://tests/capture.gd --out=/шлях

var out_dir := "user://captures"
var fps_log := []

func _initialize() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("--out="):
			out_dir = a.substr(6)
	Directory.new().make_dir_recursive(out_dir)
	call_deferred("_run")

func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")

func shot(name: String) -> void:
	yield(wait(3), "completed")
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png("%s/%s.png" % [out_dir, name])
	fps_log.append("%s: %d fps, %d draw calls" % [name, Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_DRAW_CALLS_IN_FRAME)])
	print("captured ", name)

func place(world, p: Vector2) -> void:
	world.player.position = p
	world.camera.position = p + Vector2(0, -20)
	world.camera.reset_smoothing()

func _run() -> void:
	var Game = root.get_node("Game")
	var Settings = root.get_node("Settings")
	Settings.preset = "medium"
	Settings.apply(false)
	var only = ""
	for a in OS.get_cmdline_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	if only == "" or only == "menu":
		var menu = load("res://scenes/main_menu.tscn").instance()
		root.add_child(menu)
		yield(wait(40), "completed")
		yield(shot("01_main_menu"), "completed")
		menu.queue_free()
		yield(wait(2), "completed")
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.minutes = 16 * 60 + 42
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	place(world, Vector2(1205, 905))
	Game.emit_signal("toast", "Лояльність: Теобальд +2", "q_heart")
	yield(wait(30), "completed")
	yield(shot("03_autumn_day"), "completed")
	if only == "quick":
		_finish()
		return
	var baker = world.npcs["baker_teobald"]
	place(world, baker.position + Vector2(-30, 14))
	yield(wait(5), "completed")
	world._start_dialogue("baker_teobald")
	yield(wait(10), "completed")
	yield(shot("04_dialogue_baker"), "completed")
	world._end_dialogue()
	place(world, Vector2(1300, 930))
	Game.set_time(22.0)
	yield(wait(20), "completed")
	yield(shot("05_autumn_night"), "completed")
	Game.set_season(3)
	Game.set_weather("snow")
	Game.set_time(15.5)
	yield(wait(60), "completed")
	yield(shot("06_winter_snow"), "completed")
	Game.set_season(0)
	Game.set_weather("rain")
	Game.set_time(11.0)
	place(world, Vector2(760, 820))
	yield(wait(40), "completed")
	yield(shot("07_spring_rain_garden"), "completed")
	Game.set_season(1)
	Game.set_weather("clear")
	Game.set_time(13.0)
	place(world, Vector2(1930, 900))
	yield(wait(20), "completed")
	yield(shot("08_summer_market"), "completed")
	Game.set_season(2)
	Game.set_time(9.5)
	place(world, Vector2(1290, 560))
	yield(wait(20), "completed")
	yield(shot("09_autumn_waterfall_morning"), "completed")
	world._set_interior(true)
	place(world, world.info["interior_spawn"])
	world.camera.position = world.interior_rect.position + world.interior_rect.size / 2.0
	world.camera.reset_smoothing()
	Game.set_time(20.0)
	yield(wait(20), "completed")
	yield(shot("10_interior_evening"), "completed")
	world._set_interior(false)
	place(world, Vector2(1205, 905))
	Game.set_time(14.0)
	world.hud.toggle_panel("inventory")
	yield(wait(10), "completed")
	yield(shot("11_inventory"), "completed")
	world.hud.close_panels()
	_finish()

func _finish() -> void:
	var f = File.new()
	f.open("%s/fps2d.txt" % out_dir, File.WRITE)
	f.store_string("\n".join(fps_log))
	f.close()
	quit()
