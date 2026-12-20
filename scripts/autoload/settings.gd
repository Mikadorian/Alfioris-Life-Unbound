extends Node
# Settings — профілі Low/Medium/High (з документа 04), роздільність, повний екран, мова.
# Зберігається у user://settings.cfg

signal changed

const PATH = "user://settings.cfg"
const RESOLUTIONS = [Vector2(1280, 720), Vector2(1600, 900), Vector2(1920, 1080)]

# Параметри профілів — таблиця «Графічні профілі» з 04_Cloud_Master_Prompt
const PRESETS = {
	"low":    {"msaa": 0, "shadows": false, "view_distance": 45.0, "decor": 0.35, "particles": 0.25, "lights": false, "fps_cap": 30, "smoke": false},
	"medium": {"msaa": 2, "shadows": true,  "view_distance": 65.0, "decor": 0.7,  "particles": 0.6,  "lights": false,  "fps_cap": 45, "smoke": true},
	"high":   {"msaa": 4, "shadows": true,  "view_distance": 90.0, "decor": 1.0,  "particles": 1.0,  "lights": true,  "fps_cap": 60, "smoke": true},
}

var preset = "medium"
var resolution_index = 0
var fullscreen = false
var vsync = true
var show_fps = false
var language = "uk"
var music_volume = 0.6
var ui_scale = 1.0
var cursor_style = true      # курсори автора (false — системний)

# Дії, які гравець може перепризначити (порядок — як у меню)
const REBINDABLE = ["build", "move_up", "move_down", "move_left", "move_right", "run", "sneak", "lie", "interact", "attack", "use_held",
	"inventory", "skills", "journal", "map", "pause", "quicksave", "quickload", "hotbar_1", "hotbar_2", "hotbar_3", "hotbar_4", "hotbar_5"]
var default_binds = {}       # дія -> [події] з project.godot (для «Скинути»)

func _ready() -> void:
	for a in REBINDABLE:
		if InputMap.has_action(a):
			default_binds[a] = InputMap.get_action_list(a).duplicate()
	load_settings()
	apply(false)

func p(key: String):
	return PRESETS[preset][key]

func load_settings() -> void:
	var cf = ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	preset = cf.get_value("graphics", "preset", preset)
	if not PRESETS.has(preset):
		preset = "medium"
	resolution_index = int(clamp(cf.get_value("graphics", "resolution_index", resolution_index), 0, RESOLUTIONS.size() - 1))
	fullscreen = cf.get_value("graphics", "fullscreen", fullscreen)
	vsync = cf.get_value("graphics", "vsync", vsync)
	show_fps = cf.get_value("graphics", "show_fps", show_fps)
	language = cf.get_value("general", "language", language)
	music_volume = cf.get_value("audio", "music_volume", music_volume)
	ui_scale = cf.get_value("general", "ui_scale", ui_scale)
	cursor_style = cf.get_value("general", "cursor_style", cursor_style)
	for a in REBINDABLE:
		if cf.has_section_key("controls", a):
			_set_binds(a, cf.get_value("controls", a))

func save_settings() -> void:
	var cf = ConfigFile.new()
	cf.set_value("graphics", "preset", preset)
	cf.set_value("graphics", "resolution_index", resolution_index)
	cf.set_value("graphics", "fullscreen", fullscreen)
	cf.set_value("graphics", "vsync", vsync)
	cf.set_value("graphics", "show_fps", show_fps)
	cf.set_value("general", "language", language)
	cf.set_value("general", "ui_scale", ui_scale)
	cf.set_value("audio", "music_volume", music_volume)
	cf.set_value("general", "cursor_style", cursor_style)
	for a in REBINDABLE:
		if InputMap.has_action(a):
			cf.set_value("controls", a, _get_binds(a))
	cf.save(PATH)

func apply(save := true) -> void:
	I18n.set_lang(language)
	Engine.target_fps = int(p("fps_cap"))
	# згладжування країв (FXAA, дешеве пост-згладжування) — вимкнено на Low.
	# MSAA не використовуємо: на частині старих iGPU з GLES2 воно дає чорний екран.
	var vp: Viewport = get_viewport()
	if vp:
		vp.msaa = Viewport.MSAA_DISABLED
		vp.fxaa = int(p("msaa")) > 0
	OS.vsync_enabled = vsync
	# Low: кадр завжди малюється в 1280×720 і масштабується на вікно (менше пікселів для слабкої відеокарти).
	if get_tree():
		var mode = SceneTree.STRETCH_MODE_VIEWPORT if preset == "low" else SceneTree.STRETCH_MODE_2D
		get_tree().set_screen_stretch(mode, SceneTree.STRETCH_ASPECT_EXPAND, Vector2(1280, 720))
	if OS.get_name() != "Server" and not _is_headless():
		OS.window_fullscreen = fullscreen
		if not fullscreen:
			var r: Vector2 = RESOLUTIONS[resolution_index]
			var screen = OS.get_screen_size()
			if screen.x > 0 and (r.x > screen.x or r.y > screen.y):
				r = screen * 0.9
			OS.window_size = r
			OS.center_window()
	var bus = AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(bus, linear2db(max(music_volume, 0.0001)))
	if save:
		save_settings()
	emit_signal("changed")

func _is_headless() -> bool:
	return VisualServer.get_video_adapter_name() == "" or OS.has_feature("Server")


# ---------------- Керування: збереження як рядки "key:<scancode>" / "mouse:<кнопка>"
func _get_binds(a: String) -> Array:
	var out = []
	for e in InputMap.get_action_list(a):
		if e is InputEventKey:
			out.append("key:%d" % e.scancode)
		elif e is InputEventMouseButton:
			out.append("mouse:%d" % e.button_index)
	return out

func _set_binds(a: String, arr) -> void:
	if not InputMap.has_action(a) or typeof(arr) != TYPE_ARRAY:
		return
	InputMap.action_erase_events(a)
	for t in arr:
		var parts = str(t).split(":")
		if parts.size() != 2:
			continue
		if parts[0] == "key":
			var k = InputEventKey.new()
			k.scancode = int(parts[1])
			InputMap.action_add_event(a, k)
		elif parts[0] == "mouse":
			var m = InputEventMouseButton.new()
			m.button_index = int(parts[1])
			InputMap.action_add_event(a, m)

# Призначити нову клавішу дії (замінює основну); якщо клавіша зайнята іншою дією — забирає її звідти.
func rebind(a: String, ev: InputEvent) -> String:
	var taken = ""
	for other in REBINDABLE:
		if other != a and InputMap.has_action(other) and InputMap.action_has_event(other, ev):
			InputMap.action_erase_event(other, ev)
			taken = other
	var keep = []
	for e in InputMap.get_action_list(a):
		# основна (перша клавіатурна) замінюється, додаткові (миша тощо) лишаються
		if (ev is InputEventKey and e is InputEventKey) or (ev is InputEventMouseButton and e is InputEventMouseButton):
			continue
		keep.append(e)
	InputMap.action_erase_events(a)
	InputMap.action_add_event(a, ev)
	for e in keep:
		InputMap.action_add_event(a, e)
	save_settings()
	return taken

func reset_binds() -> void:
	for a in default_binds.keys():
		InputMap.action_erase_events(a)
		for e in default_binds[a]:
			InputMap.action_add_event(a, e)
	save_settings()

static func event_text(e) -> String:
	if e is InputEventKey:
		return OS.get_scancode_string(e.scancode)
	if e is InputEventMouseButton:
		return {1: "ЛКМ", 2: "ПКМ", 3: "СКМ", 4: "Колесо↑", 5: "Колесо↓"}.get(e.button_index, "Миша %d" % e.button_index)
	return "?"

func binds_text(a: String) -> String:
	var t = []
	for e in InputMap.get_action_list(a):
		t.append(event_text(e))
	return PoolStringArray(t).join(" / ") if t.size() > 0 else "—"
