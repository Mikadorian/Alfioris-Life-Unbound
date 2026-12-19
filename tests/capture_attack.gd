extends SceneTree
# Кадри атаки палицею (уповільнено) для перевірки: --out=DIR
var out_dir := "user://attack_frames"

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
	Game.set_time(11.0)
	var world = load("res://scenes/world2d.tscn").instance()
	root.add_child(world)
	Game.time_running = false
	yield(wait(10), "completed")
	var p = world.player
	var i = 0
	for d in [Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1)]:
		p.position = Vector2(1290, 980)
		world.camera.position = p.position + Vector2(0, -20)
		world.camera.reset_smoothing()
		p.actor.face_vector(d)
		yield(wait(5), "completed")
		Engine.time_scale = 0.12
		p.test_attack = true
		for k in range(14):
			yield(wait(1), "completed")
			grab("a%03d" % i)
			i += 1
		Engine.time_scale = 1.0
		yield(wait(20), "completed")
	quit()
