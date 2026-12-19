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
var main_box: VBoxContainer
var ctl_box: VBoxContainer
var ctl_rows = {}
var waiting = ""
var cursor_chk: CheckBox
var ctl_note: Label

func _init() -> void:
	anchor_right = 1
	anchor_bottom = 1
	mouse_filter = Control.MOUSE_FILTER_STOP
	pause_mode = Node.PAUSE_MODE_PROCESS
	theme = UITheme.build()
	var p = PanelContainer.new()
	p.rect_min_size = Vector2(520, 0)
	add_child(p)
	var outer = VBoxContainer.new()
	p.add_child(outer)
	var vb = VBoxContainer.new()
	vb.add_constant_override("separation", 10)
	outer.add_child(vb)
	main_box = vb
	_build_controls(outer)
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
	cursor_chk = _chk(grid, "cursor_style")
	var note = UITheme.label("Low ≈ 1280×720 / 30 FPS, без тіней. Medium ≈ 45 FPS. High ≈ 60 FPS.", 14, "body", Color(0.75, 0.72, 0.66))
	note.autowrap = true
	vb.add_child(note)
	var hb = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGN_END
	hb.add_constant_override("separation", 10)
	var ctl = Button.new()
	ctl.name = "Controls"
	ctl.connect("pressed", self, "_show_controls", [true])
	hb.add_child(ctl)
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
	cursor_chk.pressed = Settings.cursor_style
	_find("Controls").text = I18n.t("controls_btn")
	_show_controls(false)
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
	Settings.cursor_style = cursor_chk.pressed
	Settings.apply(true)
	Cursors.refresh()
	open()

func _back() -> void:
	emit_signal("closed")


# ---------------------------------------------------------------- Керування (перепризначення клавіш)
func _build_controls(parent: Control) -> void:
	ctl_box = VBoxContainer.new()
	ctl_box.add_constant_override("separation", 8)
	ctl_box.visible = false
	parent.add_child(ctl_box)
	var t = UITheme.label("", 28, "title", UITheme.GOLD)
	t.name = "CtlTitle"
	ctl_box.add_child(t)
	ctl_box.add_child(HSeparator.new())
	var sc = ScrollContainer.new()
	sc.rect_min_size = Vector2(560, 420)
	sc.scroll_horizontal_enabled = false
	ctl_box.add_child(sc)
	var g = GridContainer.new()
	g.columns = 2
	g.add_constant_override("hseparation", 18)
	g.add_constant_override("vseparation", 6)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(g)
	for a in Settings.REBINDABLE:
		var l = UITheme.label("", 18)
		l.rect_min_size = Vector2(250, 0)
		g.add_child(l)
		var b = Button.new()
		b.rect_min_size = Vector2(260, 34)
		b.connect("pressed", self, "_wait_key", [a])
		g.add_child(b)
		ctl_rows[a] = [l, b]
	ctl_note = UITheme.label("", 15, "body", Color(0.8, 0.76, 0.66))
	ctl_note.autowrap = true
	ctl_box.add_child(ctl_note)
	var hb = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGN_END
	hb.add_constant_override("separation", 10)
	var rs = Button.new()
	rs.name = "Reset"
	rs.connect("pressed", self, "_reset_keys")
	hb.add_child(rs)
	var bk = Button.new()
	bk.name = "CtlBack"
	bk.connect("pressed", self, "_show_controls", [false])
	hb.add_child(bk)
	ctl_box.add_child(hb)

func _show_controls(on: bool) -> void:
	waiting = ""
	main_box.visible = not on
	ctl_box.visible = on
	if on:
		_refresh_controls()
		ctl_rows[Settings.REBINDABLE[0]][1].call_deferred("grab_focus")

func _refresh_controls() -> void:
	_find("CtlTitle").text = I18n.t("controls_btn")
	_find("Reset").text = I18n.t("reset_keys")
	_find("CtlBack").text = I18n.t("back")
	if ctl_note.text == "" or waiting == "":
		ctl_note.text = I18n.t("rebind_hint")
	for a in ctl_rows.keys():
		ctl_rows[a][0].text = I18n.t("act_" + a)
		ctl_rows[a][1].text = I18n.t("press_key") if a == waiting else Settings.binds_text(a)

func _wait_key(a: String) -> void:
	waiting = a
	ctl_note.text = I18n.t("rebind_hint")
	_refresh_controls()

func _input(event: InputEvent) -> void:
	if waiting == "" or not visible:
		return
	var ev = null
	if event is InputEventKey and event.pressed and not event.echo:
		if event.scancode == KEY_ESCAPE and waiting != "pause":
			waiting = ""
			_refresh_controls()
			get_tree().set_input_as_handled()
			return
		ev = InputEventKey.new()
		ev.scancode = event.scancode
	elif event is InputEventMouseButton and event.pressed and event.button_index in [BUTTON_LEFT, BUTTON_RIGHT, BUTTON_MIDDLE, BUTTON_XBUTTON1, BUTTON_XBUTTON2]:
		# ЛКМ по самій кнопці не рахується, лише після натискання кнопки
		ev = InputEventMouseButton.new()
		ev.button_index = event.button_index
	if ev == null:
		return
	get_tree().set_input_as_handled()
	var a = waiting
	waiting = ""
	var taken = Settings.rebind(a, ev)
	ctl_note.text = I18n.t("key_moved") % [Settings.event_text(ev), I18n.t("act_" + taken)] if taken != "" else I18n.t("rebind_hint")
	_refresh_controls()

func _reset_keys() -> void:
	Settings.reset_binds()
	ctl_note.text = I18n.t("rebind_hint")
	_refresh_controls()
