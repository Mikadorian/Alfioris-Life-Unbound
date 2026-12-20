extends SceneTree
var out_dir := "/tmp/ui"
func _initialize() -> void:
	Directory.new().make_dir_recursive(out_dir)
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func shot(name: String) -> void:
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png("%s/%s.png" % [out_dir, name])
func _run() -> void:
	var Game = root.get_node("Game")
	var I18n = root.get_node("I18n")
	for lang in ["uk", "en"]:
		I18n.set_lang(lang)
		Game.reset_new_game({"name": "Ейра", "gender": "f"})
		Game.set_season(1)
		Game.set_time(11.0)
		for it in ["bread", "apple", "fish_trout", "wood", "axe", "sword_iron", "cloth", "coal"]:
			Game.add_item(it, 2, false)
		Game.loyalty["smith_ormond"] = 40.0
		var world = load("res://scenes/world2d.tscn").instance()
		root.add_child(world)
		Game.time_running = false
		yield(wait(20), "completed")
		var H = world.hud
		for p in ["inventory", "skills", "journal", "map", "pause"]:
			H.toggle_panel(p)
			yield(wait(6), "completed")
			shot("%s_%s" % [lang, p])
			H.close_panels()
		H.show_shop("smith_ormond")
		yield(wait(6), "completed")
		shot(lang + "_shop")
		H.close_panels()
		world.open_station("workbench")
		yield(wait(6), "completed")
		shot(lang + "_craft")
		H.close_panels()
		world._start_dialogue("smith_ormond")
		yield(wait(6), "completed")
		shot(lang + "_dialogue")
		world._end_dialogue()
		world.queue_free()
		yield(wait(5), "completed")
	quit()
