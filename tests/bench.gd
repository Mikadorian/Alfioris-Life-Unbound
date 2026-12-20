extends SceneTree
# Замір продуктивності на трьох профілях: середній і мінімальний FPS, пам'ять, вузли, об'єкти.
func _initialize() -> void:
	call_deferred("_run")
func wait(n: int) -> void:
	for i in range(n):
		yield(self, "idle_frame")
func measure(world, pos: Vector2, frames: int) -> Array:
	world.player.position = pos
	world.camera.position = pos
	world.camera.reset_smoothing()
	yield(wait(20), "completed")
	var times = []
	var t0 = OS.get_ticks_usec()
	for i in range(frames):
		yield(self, "idle_frame")
		var t1 = OS.get_ticks_usec()
		times.append(float(t1 - t0) / 1000.0)
		t0 = t1
	print("   process %.1f ms, physics %.1f ms, draw calls %d, items %d" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_2D_ITEMS_IN_FRAME)])
	times.sort()
	var avg = 0.0
	for t in times:
		avg += t
	avg /= times.size()
	var p95 = times[int(times.size() * 0.95)]
	return [1000.0 / avg, 1000.0 / p95]
func _run() -> void:
	var Game = root.get_node("Game")
	var Settings = root.get_node("Settings")
	var out = File.new()
	out.open("/tmp/bench.txt", File.WRITE)
	for preset in ["low", "medium", "high"]:
		Settings.preset = preset
		Settings.apply(false)
		Engine.target_fps = 0
		OS.vsync_enabled = false
		Game.reset_new_game({"name": "Ейра", "gender": "f"})
		Game.set_season(2)
		Game.set_weather("rain")
		Game.set_time(19.0)
		var world = load("res://scenes/world2d.tscn").instance()
		root.add_child(world)
		Game.time_running = true
		yield(wait(30), "completed")
		var a = yield(measure(world, Vector2(1280, 840), 240), "completed")
		var b = yield(measure(world, Vector2(1560, 640), 240), "completed")
		world._enter_house(3)
		yield(wait(40), "completed")
		var c = yield(measure(world, world.player.position, 200), "completed")
		var line = "%s: square %.0f fps (p95 %.0f) | waterfall %.0f (p95 %.0f) | interior %.0f (p95 %.0f) | static mem %.0f MB | tex mem %.0f MB | nodes %d | objects %d" % [preset,
			a[0], a[1], b[0], b[1], c[0], c[1], OS.get_static_memory_usage() / 1048576.0,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT)]
		print(line)
		out.store_line(line)
		world.queue_free()
		yield(wait(10), "completed")
	out.close()
	quit()
