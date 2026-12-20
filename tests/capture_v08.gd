extends SceneTree
var out_dir := "user://v08"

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
	var img: Image = root.get_viewport().get_texture().get_data()
	img.flip_y()
	img.save_png("%s/%s.png" % [out_dir, name])

func _run() -> void:
	var Game = root.get_node("Game")
	var Settings = root.get_node("Settings")
	Settings.preset = "medium"
	Settings.apply(false)
	Game.reset_new_game({"name": "Ейра", "gender": "f"})
	Game.set_season(1)
	Game.set_time(18.5)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	var p = world.player
	var houses = [0, 1, 2, 3, 4, 6, 8, 9]
	for hi in houses:
		world._enter_house(hi)
		yield(wait(40), "completed")
		shot("house_%02d_%s" % [hi, world.cur_int["e"]["role"]])
	# дім: сісти, почитати, галерея
	world._enter_house(0)
	yield(wait(40), "completed")
	for it in world.interactables:
		if is_instance_valid(it) and it.kind == "sit" and world.interior_rect.has_point(it.position):
			world.interact(it)
			break
	yield(wait(20), "completed")
	shot("sit")
	p.set_sitting(false)
	for it in world.interactables:
		if is_instance_valid(it) and it.kind == "read" and world.interior_rect.has_point(it.position):
			p.position = it.position + Vector2(0, 8)
			world.interact(it)
			break
	yield(wait(20), "completed")
	shot("read")
	world._on_dialogue_choice("book:close")
	world._enter_house(0, 1)
	yield(wait(40), "completed")
	p.position += Vector2(260, 0)
	yield(wait(20), "completed")
	shot("gallery")
	world._enter_house(0, 0)
	yield(wait(40), "completed")
	var pp = world.interior_rect.position
	p.position = world.cur_int["rect"].position + Vector2(400, 470)
	yield(wait(10), "completed")
	shot("behind_pillar")
	# атаки
	world._exit_house()
	yield(wait(40), "completed")
	Game.set_time(11.0)
	world.update_time()
	for w in [["sword_iron", Vector2.RIGHT], ["staff_wood", Vector2.LEFT], ["bow_simple", Vector2.DOWN], ["club_stone", Vector2.RIGHT]]:
		Game.add_item(w[0], 1, false)
		Game.assign_hotbar(0, w[0])
		Game.hotbar_selected = 0
		p.actor.face_vector(w[1])
		yield(wait(3), "completed")
		p.attack()
		yield(wait(3), "completed")
		shot("atk_" + w[0])
		yield(wait(30), "completed")
	quit()
