extends CenterContainer
# SettingsMenu — профіль якості, роздільність, повний екран, VSync, FPS, мова, гучність.

const UITheme = preload("res://scripts/ui/ui_theme.gd")

signal closed

var preset_opt: OptionButton
var res_opt: OptionButton
var lang_opt: OptionButton
var full_chk: CheckBox
var vsync_chk: CheckBox
var fps_chk: CheckBox
var vol: HSlider
var title: Label
var labels = {}

func _init() -> void:
	anchor_right = 1
	anchor_bottom = 1
	mouse_filter = Control.MOUSE_FILTER_STOP
	pause_mode = Node.PAUSE_MODE_PROCESS
	theme = UITheme.build()
	var p = PanelContainer.new()
	p.rect_min_size = Vector2(520, 0)
	add_child(p)
	var vb = VBoxContainer.new()
	vb.add_constant_override("separation", 10)
	p.add_child(vb)
	title = UITheme.label("", 28, "title", UITheme.GOLD)
	vb.add_child(title)
	vb.add_child(HSeparator.new())
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_constant_override("hseparation", 18)
	grid.add_constant_override("vseparation", 10)
	vb.add_child(grid)
	preset_opt = _opt(grid, "preset")
	res_opt = _opt(grid, "resolution")
	lang_opt = _opt(grid, "language")
	full_chk = _chk(grid, "fullscreen")
	vsync_chk = _chk(grid, "vsync")
	fps_chk = _chk(grid, "show_fps")
	_lab(grid, "music_volume")
	vol = HSlider.new()
	vol.min_value = 0
	vol.max_value = 1
	vol.step = 0.05
	vol.rect_min_size = Vector2(220, 24)
	grid.add_child(vol)
	var note = UITheme.label("Low ≈ 1280×720 / 30 FPS, без тіней. Medium ≈ 45 FPS. High ≈ 60 FPS.", 14, "body", Color(0.75, 0.72, 0.66))
	note.autowrap = true
	vb.add_child(note)
	var hb = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGN_END
	hb.add_constant_override("separation", 10)
	var apply = Button.new()
	apply.name = "Apply"
	apply.connect("pressed", self, "_apply")
	hb.add_child(apply)
	var back = Button.new()
	back.name = "Back"
	back.connect("pressed", self, "_back")
	hb.add_child(back)
	vb.add_child(hb)
	visible = false

func _lab(grid: GridContainer, key: String) -> void:
	var l = UITheme.label("", 19)
	labels[key] = l
	grid.add_child(l)

func _opt(grid: GridContainer, key: String) -> OptionButton:
	_lab(grid, key)
	var o = OptionButton.new()
	o.rect_min_size = Vector2(220, 36)
	grid.add_child(o)
	return o

func _chk(grid: GridContainer, key: String) -> CheckBox:
	_lab(grid, key)
	var c = CheckBox.new()
	grid.add_child(c)
	return c

func open() -> void:
	title.text = I18n.t("settings")
	for k in labels.keys():
		labels[k].text = I18n.t(k)
	_find("Apply").text = I18n.t("apply")
	_find("Back").text = I18n.t("back")
	preset_opt.clear()
	for k in ["low", "medium", "high"]:
		preset_opt.add_item(I18n.t(k))
	preset_opt.select(["low", "medium", "high"].find(Settings.preset))
	res_opt.clear()
	for r in Settings.RESOLUTIONS:
		res_opt.add_item("%d×%d" % [r.x, r.y])
	res_opt.select(Settings.resolution_index)
	lang_opt.clear()
	lang_opt.add_item("Українська")
	lang_opt.add_item("English")
	lang_opt.select(0 if Settings.language == "uk" else 1)
	full_chk.pressed = Settings.fullscreen
	vsync_chk.pressed = Settings.vsync
	fps_chk.pressed = Settings.show_fps
	vol.value = Settings.music_volume
	visible = true
	preset_opt.call_deferred("grab_focus")

func _find(n: String) -> Node:
	return find_node(n, true, false)

func _apply() -> void:
	Settings.preset = ["low", "medium", "high"][max(0, preset_opt.selected)]
	Settings.resolution_index = max(0, res_opt.selected)
	Settings.language = "uk" if lang_opt.selected == 0 else "en"
	Settings.fullscreen = full_chk.pressed
	Settings.vsync = vsync_chk.pressed
	Settings.show_fps = fps_chk.pressed
	Settings.music_volume = vol.value
	Settings.apply(true)
	open()

func _back() -> void:
	emit_signal("closed")
