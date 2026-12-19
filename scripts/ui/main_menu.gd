extends Node
# MainMenu — живий 2D-фон села (як на референсі автора), логотип і кнопки:
# Продовжити / Нове життя / Налаштування / Автори / Вийти. Також екран створення персонажа.

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const SettingsMenu = preload("res://scripts/ui/settings_menu.gd")
const WorldScript = preload("res://scripts/world2d/world2d.gd")
const Loading = preload("res://scripts/ui/loading.gd")

var world: Node2D
var ui: Control
var menu_box: VBoxContainer
var buttons = {}
var newlife: Control
var credits: Control
var settings_menu
var clock_label: Label
var form = {}
var attrs = {}
var attr_labels = {}
var rng = RandomNumberGenerator.new()

const RACES = ["human", "elf", "dwarf", "beastfolk"]
const RACE_UK = {"human": "Людина", "elf": "Ельф", "dwarf": "Гном", "beastfolk": "Звіролюдина"}
const KINGDOMS = ["mizavala", "feriyama", "silvamori", "talassumi", "sabarema"]

func _ready() -> void:
	rng.randomize()
	get_tree().paused = false
	Game.time_running = false
	# фон: осіннє село о 14:43, як на референсі
	Game.reset_new_game({})
	Game.minutes = 14 * 60 + 43
	world = Node2D.new()
	world.set_script(WorldScript)
	world.menu_mode = true
	add_child(world)
	var cl = CanvasLayer.new()
	add_child(cl)
	ui = Control.new()
	ui.anchor_right = 1
	ui.anchor_bottom = 1
	ui.theme = UITheme.build()
	cl.add_child(ui)
	# затемнення лівої частини для читабельності
	var grad = TextureRect.new()
	grad.anchor_bottom = 1
	grad.rect_size = Vector2(620, 0)
	grad.rect_min_size = Vector2(620, 720)
	grad.expand = true
	grad.texture = _gradient_tex()
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(grad)
	_build_logo()
	_build_buttons()
	_build_clock()
	_build_newlife()
	_build_credits()
	I18n.connect("language_changed", self, "_relabel")
	_relabel()
	Music.play("menu")
	Cursors.set_world("arrow")

func _gradient_tex() -> Texture:
	var g = Gradient.new()
	g.set_color(0, Color(0.03, 0.025, 0.02, 0.78))
	g.set_color(1, Color(0.03, 0.025, 0.02, 0.0))
	var gt = GradientTexture.new()
	gt.gradient = g
	gt.width = 256
	return gt

func _build_logo() -> void:
	var vb = VBoxContainer.new()
	vb.rect_position = Vector2(70, 60)
	vb.add_constant_override("separation", -10)
	ui.add_child(vb)
	var orn = UITheme.label("✦ ─────── ❖ ─────── ✦", 18, "body", UITheme.GOLD_DIM)
	orn.align = Label.ALIGN_CENTER
	vb.add_child(orn)
	var title = UITheme.label("ALFIORIS", 92, "title", Color(0.93, 0.82, 0.58))
	title.add_color_override("font_color_shadow", Color(0.15, 0.08, 0.02, 0.9))
	title.add_constant_override("shadow_offset_x", 3)
	title.add_constant_override("shadow_offset_y", 4)
	title.align = Label.ALIGN_CENTER
	vb.add_child(title)
	var sub = UITheme.label("LIFE UNBOUND", 34, "title", Color(0.9, 0.85, 0.72))
	sub.align = Label.ALIGN_CENTER
	vb.add_child(sub)
	var orn2 = UITheme.label("─────── ❖ ───────", 18, "body", UITheme.GOLD_DIM)
	orn2.align = Label.ALIGN_CENTER
	vb.add_child(orn2)

func _build_buttons() -> void:
	menu_box = VBoxContainer.new()
	menu_box.rect_position = Vector2(140, 300)
	menu_box.add_constant_override("separation", 14)
	ui.add_child(menu_box)
	for k in ["continue", "new_life", "settings", "credits", "exit"]:
		var b = Button.new()
		b.rect_min_size = Vector2(280, 50)
		b.add_font_override("font", UITheme.font("body", 25))
		b.connect("pressed", self, "_on_btn", [k])
		menu_box.add_child(b)
		buttons[k] = b
	buttons["continue"].disabled = not Game.has_save()
	var first: Button = buttons["continue"] if Game.has_save() else buttons["new_life"]
	first.call_deferred("grab_focus")
	var ver = UITheme.label("v0.6.1 — 2D, арт автора • Godot 3.6 GLES2", 14, "body", Color(0.8, 0.75, 0.65, 0.7))
	ver.anchor_top = 1
	ver.anchor_bottom = 1
	ver.rect_position = Vector2(16, -30)
	ui.add_child(ver)

func _build_clock() -> void:
	var p = PanelContainer.new()
	p.anchor_left = 1
	p.anchor_right = 1
	p.rect_position = Vector2(-230, 16)
	ui.add_child(p)
	var vb = VBoxContainer.new()
	p.add_child(vb)
	var hb = HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGN_CENTER
	hb.add_child(UITheme.icon_rect(Data.load_icon("sun"), Vector2(26, 26)))
	clock_label = UITheme.label(Game.clock_text(), 26, "title", Color(1, 0.95, 0.85))
	hb.add_child(clock_label)
	hb.add_child(UITheme.icon_rect(Data.load_icon("sun"), Vector2(26, 26)))
	vb.add_child(hb)
	var hb2 = HBoxContainer.new()
	hb2.alignment = BoxContainer.ALIGN_CENTER
	for ic in ["leaf_autumn", "leaf_autumn", "sun"]:
		hb2.add_child(UITheme.icon_rect(Data.load_icon(ic), Vector2(30, 30)))
	vb.add_child(hb2)

func _process(delta: float) -> void:
	# годинник меню повільно йде
	Game.minutes = fmod(Game.minutes + delta * 0.5, 1440.0)
	if clock_label:
		clock_label.text = Game.clock_text()

func _relabel() -> void:
	for k in buttons.keys():
		buttons[k].text = I18n.t(k)
	if newlife:
		_relabel_newlife()
	if credits:
		credits.get_node("P/V/Text").text = I18n.t("credits_text")
		credits.get_node("P/V/Back").text = I18n.t("back")

func _on_btn(k: String) -> void:
	match k:
		"continue":
			if Game.load_game():
				Loading.go("res://scenes/world2d.tscn")
		"new_life":
			menu_box.visible = false
			_randomize_character()
			newlife.visible = true
		"settings":
			if settings_menu == null:
				settings_menu = SettingsMenu.new()
				ui.add_child(settings_menu)
				settings_menu.connect("closed", self, "_close_settings")
			menu_box.visible = false
			settings_menu.open()
		"credits":
			menu_box.visible = false
			credits.visible = true
		"exit":
			get_tree().quit()

func _close_settings() -> void:
	settings_menu.visible = false
	menu_box.visible = true
	buttons["settings"].grab_focus()

# ---------------------------------------------------------------- Нове життя
func _build_newlife() -> void:
	newlife = Control.new()
	newlife.anchor_right = 1
	newlife.anchor_bottom = 1
	ui.add_child(newlife)
	var bg = TextureRect.new()
	bg.anchor_right = 1
	bg.anchor_bottom = 1
	bg.expand = true
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.texture = load("res://assets/art/key_art.jpg")
	newlife.add_child(bg)
	var dim = ColorRect.new()
	dim.anchor_right = 1
	dim.anchor_bottom = 1
	dim.color = Color(0, 0, 0, 0.35)
	newlife.add_child(dim)
	var c = CenterContainer.new()
	c.anchor_right = 1
	c.anchor_bottom = 1
	newlife.add_child(c)
	var p = PanelContainer.new()
	p.rect_min_size = Vector2(640, 0)
	c.add_child(p)
	var vb = VBoxContainer.new()
	vb.add_constant_override("separation", 10)
	p.add_child(vb)
	form["title"] = UITheme.label("", 32, "title", UITheme.GOLD)
	vb.add_child(form["title"])
	var top = HBoxContainer.new()
	top.add_constant_override("separation", 16)
	vb.add_child(top)
	form["portrait"] = UITheme.icon_rect(null, Vector2(120, 112))
	top.add_child(form["portrait"])
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_constant_override("vseparation", 8)
	grid.add_constant_override("hseparation", 12)
	top.add_child(grid)
	form["l_name"] = UITheme.label("", 19)
	grid.add_child(form["l_name"])
	form["name"] = LineEdit.new()
	form["name"].rect_min_size = Vector2(260, 34)
	grid.add_child(form["name"])
	form["l_gender"] = UITheme.label("", 19)
	grid.add_child(form["l_gender"])
	form["gender"] = OptionButton.new()
	form["gender"].connect("item_selected", self, "_on_form_changed")
	grid.add_child(form["gender"])
	form["l_race"] = UITheme.label("", 19)
	grid.add_child(form["l_race"])
	form["race"] = OptionButton.new()
	form["race"].connect("item_selected", self, "_on_form_changed")
	grid.add_child(form["race"])
	form["l_home"] = UITheme.label("", 19)
	grid.add_child(form["l_home"])
	form["home"] = OptionButton.new()
	grid.add_child(form["home"])
	form["race_note"] = UITheme.label("", 14, "body", Color(0.85, 0.7, 0.5))
	form["race_note"].autowrap = true
	vb.add_child(form["race_note"])
	form["l_attr"] = UITheme.label("", 21, "caps", UITheme.GOLD)
	vb.add_child(form["l_attr"])
	var ag = GridContainer.new()
	ag.columns = 3
	ag.add_constant_override("hseparation", 30)
	vb.add_child(ag)
	for k in ["strength", "agility", "endurance", "mind", "charisma", "luck"]:
		var l = UITheme.label("", 18)
		attr_labels[k] = l
		ag.add_child(l)
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGN_END
	vb.add_child(hb)
	form["reroll"] = Button.new()
	form["reroll"].connect("pressed", self, "_reroll")
	hb.add_child(form["reroll"])
	form["back"] = Button.new()
	form["back"].connect("pressed", self, "_newlife_back")
	hb.add_child(form["back"])
	form["start"] = Button.new()
	form["start"].connect("pressed", self, "_start_life")
	hb.add_child(form["start"])
	newlife.visible = false

func _relabel_newlife() -> void:
	form["title"].text = I18n.t("new_life")
	form["l_name"].text = I18n.t("name")
	form["l_gender"].text = I18n.t("gender")
	form["l_race"].text = I18n.t("race")
	form["l_home"].text = I18n.t("homeland")
	form["l_attr"].text = I18n.t("attributes")
	form["reroll"].text = I18n.t("reroll")
	form["back"].text = I18n.t("back")
	form["start"].text = I18n.t("start")
	var gsel: int = max(0, form["gender"].selected)
	form["gender"].clear()
	form["gender"].add_item(I18n.t("female"))
	form["gender"].add_item(I18n.t("male"))
	form["gender"].select(gsel)
	var rsel: int = max(0, form["race"].selected)
	form["race"].clear()
	for r in RACES:
		form["race"].add_item(I18n.t("race_" + r))
	form["race"].select(rsel)
	var hsel: int = max(0, form["home"].selected)
	form["home"].clear()
	for k in KINGDOMS:
		form["home"].add_item(I18n.t("kingdom_" + k))
	form["home"].select(hsel)
	_update_attr_labels()
	_update_portrait()

func _randomize_character() -> void:
	_relabel_newlife()
	form["gender"].select(rng.randi() % 2)
	form["race"].select(0)
	form["home"].select(0)
	_pick_name()
	_reroll()
	_update_portrait()

func _pick_name() -> void:
	var g: String = "жін." if form["gender"].selected == 0 else "чол."
	var race: String = RACES[max(0, form["race"].selected)]
	var kingdom = {"human": "mizavala", "dwarf": "feriyama", "elf": "silvamori", "beastfolk": "talassumi"}[race]
	var names = Data.names_for(kingdom, RACE_UK[race], g)
	if names.empty():
		names = Data.names_for("mizavala", "Людина", g)
	for nid in Data.npcs.keys():
		names.erase(str(Data.npcs[nid].get("name", "")))
	form["name"].text = names[rng.randi() % names.size()] if names.size() > 0 else "Ейра"

func _on_form_changed(_i) -> void:
	_pick_name()
	_update_portrait()

func _update_portrait() -> void:
	var race: String = RACES[max(0, form["race"].selected)]
	var port = "portrait_f" if form["gender"].selected == 0 else "portrait_m"
	if race == "dwarf":
		port = "portrait_dwarf"
	elif race == "elf":
		port = "portrait_elf"
	form["portrait"].texture = Data.load_icon(port)
	form["race_note"].text = "" if race == "human" else I18n.t("sprite_note")

func _reroll() -> void:
	# DRAFT: 3..8 на кожен атрибут, раса дає невеликий нахил
	var race: String = RACES[max(0, form["race"].selected)]
	for k in ["strength", "agility", "endurance", "mind", "charisma", "luck"]:
		attrs[k] = rng.randi_range(3, 8)
	match race:
		"dwarf":
			attrs["strength"] += 1
			attrs["endurance"] += 1
		"elf":
			attrs["mind"] += 1
			attrs["agility"] += 1
		"beastfolk":
			attrs["agility"] += 1
			attrs["luck"] += 1
		_:
			attrs["charisma"] += 1
	_update_attr_labels()

func _update_attr_labels() -> void:
	for k in attr_labels.keys():
		attr_labels[k].text = "%s: %d" % [I18n.t("stat_" + k), int(attrs.get(k, 5))]

func _newlife_back() -> void:
	newlife.visible = false
	menu_box.visible = true
	buttons["new_life"].grab_focus()

func _start_life() -> void:
	var nm: String = form["name"].text.strip_edges()
	if nm == "":
		_pick_name()
		nm = form["name"].text
	Game.reset_new_game({
		"name": nm,
		"gender": "f" if form["gender"].selected == 0 else "m",
		"race": RACES[max(0, form["race"].selected)],
		"homeland": KINGDOMS[max(0, form["home"].selected)],
		"age": 16,
		"attributes": attrs.duplicate(),
	})
	Loading.go("res://scenes/world2d.tscn")

# ---------------------------------------------------------------- Автори
func _build_credits() -> void:
	credits = CenterContainer.new()
	credits.anchor_right = 1
	credits.anchor_bottom = 1
	ui.add_child(credits)
	var p = PanelContainer.new()
	p.name = "P"
	p.rect_min_size = Vector2(620, 0)
	credits.add_child(p)
	var vb = VBoxContainer.new()
	vb.name = "V"
	vb.add_constant_override("separation", 12)
	p.add_child(vb)
	var t = UITheme.label("", 20)
	t.name = "Text"
	t.autowrap = true
	vb.add_child(t)
	var b = Button.new()
	b.name = "Back"
	b.connect("pressed", self, "_credits_back")
	vb.add_child(b)
	credits.visible = false

func _credits_back() -> void:
	credits.visible = false
	menu_box.visible = true
