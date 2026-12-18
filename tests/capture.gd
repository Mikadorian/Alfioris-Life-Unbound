extends SceneTree
# Візуальна перевірка: рендерить ключові стани гри у PNG (потрібне вікно/GPU або Xvfb+Mesa).
#   godot --path . -s res://tests/capture.gd  -- --out=/шлях/до/папки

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

func _run() -> void:
	var Game = root.get_node("Game")
	var Settings = root.get_node("Settings")
	Settings.preset = "medium"
	Settings.apply(false)
	# 1. меню
	var menu = load("res://scenes/main_menu.tscn").instance()
	root.add_child(menu)
	yield(wait(40), "completed")
	yield(shot("01_main_menu"), "completed")
	menu._on_btn("new_life")
	yield(wait(10), "completed")
	yield(shot("02_new_life"), "completed")
	menu.queue_free()
	yield(wait(2), "completed")
	# 2. світ, осінь 16:42
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.minutes = 16 * 60 + 42
	Game.player_pos = Vector3(1.5, 0, -1.2)
	var world = load("res://scenes/world.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(30), "completed")
	Game.emit_signal("toast", "Лояльність: Теобальд +2", "q_heart")
	Game.emit_signal("toast", "Навичка: Землеробство +0.02", "scroll")
	world._process(0.016)
	yield(wait(20), "completed")
	yield(shot("03_autumn_day"), "completed")
	# діалог з пекарем
	var baker = world.npcs["baker_teobald"]
	world.player.translation = baker.translation + Vector3(-1.2, 0, 0.6)
	world.camera.snap()
	yield(wait(5), "completed")
	world._start_dialogue("baker_teobald")
	yield(wait(10), "completed")
	yield(shot("04_dialogue_baker"), "completed")
	world._end_dialogue()
	# 3. ніч
	world.player.translation = Vector3(-1.5, 0, 1.0)
	world.camera.snap()
	Game.set_time(22.0)
	yield(wait(20), "completed")
	yield(shot("05_autumn_night"), "completed")
	# 4. зима, 18:30
	Game.set_season(3)
	Game.set_weather("snow")
	Game.set_time(15.5)
	yield(wait(60), "completed")
	yield(shot("06_winter_snow"), "completed")
	# 5. весна, дощ
	Game.set_season(0)
	Game.set_weather("rain")
	Game.set_time(11.0)
	world.player.translation = Vector3(-22, 0, -1)
	world.camera.snap()
	yield(wait(40), "completed")
	yield(shot("07_spring_rain_garden"), "completed")
	# 6. літо, сад
	Game.set_season(1)
	Game.set_weather("clear")
	Game.set_time(9.5)
	world.player.translation = Vector3(26, 0, -2.5)
	world.camera.snap()
	yield(wait(30), "completed")
	yield(shot("08_summer_orchard"), "completed")
	# 7. інтер'єр
	Game.set_season(2)
	Game.set_time(19.0)
	world._set_interior(true)
	world.player.translation = world.info["interior_spawn"]
	world.camera.snap()
	yield(wait(30), "completed")
	yield(shot("09_home_interior"), "completed")
	world._open_cooking()
	yield(wait(5), "completed")
	yield(shot("10_cooking"), "completed")
	world.hud.close_panels()
	world._set_interior(false)
	# 8. інвентар, навички, карта
	world.player.translation = Vector3(-1, 0, 1)
	world.camera.snap()
	Game.set_time(13.0)
	for it in ["bread", "carrot", "onion", "cabbage", "stone", "mint", "water_clean"]:
		Game.add_item(it, 2, false)
	world.hud.toggle_panel("inventory")
	world.hud._on_item_pressed("bread")
	yield(wait(8), "completed")
	yield(shot("11_inventory"), "completed")
	world.hud.toggle_panel("skills")
	yield(wait(8), "completed")
	yield(shot("12_skills"), "completed")
	world.hud.toggle_panel("map")
	yield(wait(8), "completed")
	yield(shot("13_world_map"), "completed")
	world.hud.close_panels()
	world.hud.toggle_panel("pause")
	world.hud._open_settings()
	yield(wait(8), "completed")
	yield(shot("14_settings"), "completed")
	world.hud.close_panels()
	# 9. Low профіль
	Settings.preset = "low"
	Settings.apply(false)
	Game.set_time(16.7)
	yield(wait(20), "completed")
	world.hud.toggle_debug()
	yield(wait(30), "completed")
	yield(shot("15_low_preset_debug"), "completed")
	var f := File.new()
	f.open("%s/fps.txt" % out_dir, File.WRITE)
	f.store_string(PoolStringArray(fps_log).join("\n"))
	f.close()
	quit(0)
