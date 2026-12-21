extends CanvasLayer
# HUD — панель персонажа, годинник/сезон, сповіщення, хотбар, підказка дії,
# діалог, інвентар, навички, карта, пауза, приготування, налаштування, debug.

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const SettingsMenu = preload("res://scripts/ui/settings_menu.gd")

signal dialogue_choice(id)
signal cook_choice(recipe_id)
signal pause_action(action)
signal item_used(item_id)

var root: Control
var portrait: TextureRect
var name_label: Label
var sub_label: Label
var day_label: Label
var bars = {}
var clock_label: Label
var season_label: Label
var season_icon: TextureRect
var weather_label: Label
var toasts: VBoxContainer
var hotbar_slots = []
var coins_label: Label
var prompt_panel: PanelContainer
var prompt_label: Label
var book_panel: Control
var dialogue_panel: PanelContainer
var dialogue_portrait: TextureRect
var dialogue_name: Label
var dialogue_text: Label
var dialogue_options: GridContainer
var inventory_panel: PanelContainer
var inventory_grid: GridContainer
var inventory_info: Label
var weight_label: Label
var skills_panel: PanelContainer
var skills_list: VBoxContainer
var map_panel: PanelContainer
var pause_panel: PanelContainer
var cook_panel: PanelContainer
var cook_list: VBoxContainer
var settings_panel: Control
var debug_label: Label
var fade: ColorRect
var hint_label: Label
var selected_item = ""

var hotbar_icons = []
var hotbar_counts = []

func _ready() -> void:
	layer = 10
	pause_mode = Node.PAUSE_MODE_PROCESS
	root = Control.new()
	root.anchor_right = 1
	root.anchor_bottom = 1
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.build()
	add_child(root)
	_build_status()
	_build_clock()
	_build_toasts()
	_build_relations()
	_build_hotbar()
	_build_spell_label()
	_build_prompt()
	_build_dialogue()
	_build_inventory()
	_build_chest()
	_build_shop()
	_build_journal()
	_build_mirror()
	_build_tracker()
	_build_build()
	_build_skills()
	_build_map()
	_build_cook()
	_build_pause()
	_build_debug()
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.anchor_right = 1
	fade.anchor_bottom = 1
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)
	Game.connect("stats_changed", self, "refresh_stats")
	Game.connect("time_tick", self, "refresh_clock")
	Game.connect("season_changed", self, "_on_season")
	Game.connect("weather_changed", self, "_on_weather")
	Game.connect("toast", self, "show_toast")
	Game.connect("money_changed", self, "refresh_money")
	Game.connect("inventory_changed", self, "refresh_inventory")
	Game.connect("inventory_changed", self, "refresh_hotbar")
	Game.connect("skill_changed", self, "_on_skill")
	Game.connect("loyalty_changed", self, "refresh_relations")
	I18n.connect("language_changed", self, "refresh_all")
	refresh_all()

# ---------------------------------------------------------------- побудова
func _anchor(c: Control, l: float, t: float, r: float, b: float) -> void:
	c.anchor_left = l
	c.anchor_top = t
	c.anchor_right = r
	c.anchor_bottom = b

func _build_status() -> void:
	var panel = PanelContainer.new()
	panel.rect_position = Vector2(12, 10)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 10)
	panel.add_child(hb)
	var left = VBoxContainer.new()
	hb.add_child(left)
	portrait = UITheme.icon_rect(null, Vector2(92, 84))
	left.add_child(portrait)
	var vb = VBoxContainer.new()
	vb.add_constant_override("separation", 1)
	hb.add_child(vb)
	name_label = UITheme.label("", 22, "title", UITheme.GOLD)
	vb.add_child(name_label)
	sub_label = UITheme.label("", 15)
	vb.add_child(sub_label)
	day_label = UITheme.label("", 15)
	vb.add_child(day_label)
	var cols = {"health": Color(0.78, 0.18, 0.16), "stamina": Color(0.3, 0.68, 0.25), "mana": Color(0.2, 0.45, 0.85),
		"hunger": Color(0.85, 0.6, 0.18), "cleanliness": Color(0.25, 0.72, 0.78)}
	var icons = {"health": "q_heart", "stamina": "leaf_green", "mana": "crystal_blue", "hunger": "bread", "cleanliness": "water_bucket"}
	for k in Game.STAT_KEYS:
		var row = HBoxContainer.new()
		row.add_constant_override("separation", 5)
		row.add_child(UITheme.icon_rect(Data.load_icon(icons[k]), Vector2(16, 16)))
		var l = UITheme.label("", 14)
		l.rect_min_size = Vector2(92, 0)
		row.add_child(l)
		var b = UITheme.bar(cols[k], 110, 9)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		vb.add_child(row)
		bars[k] = {"bar": b, "label": l}

func _build_clock() -> void:
	var c = CenterContainer.new()
	_anchor(c, 0.5, 0, 0.5, 0)
	c.rect_position = Vector2(-200, 8)
	c.rect_size = Vector2(400, 60)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	var panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(panel)
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 10)
	hb.alignment = BoxContainer.ALIGN_CENTER
	panel.add_child(hb)
	hb.add_child(UITheme.icon_rect(Data.load_icon("sun"), Vector2(30, 30)))
	clock_label = UITheme.label("00:00", 30, "title", Color(1, 0.96, 0.86))
	hb.add_child(clock_label)
	hb.add_child(UITheme.icon_rect(Data.load_icon("moon"), Vector2(28, 28)))
	var sep = VSeparator.new()
	hb.add_child(sep)
	season_icon = UITheme.icon_rect(Data.load_icon("leaf_autumn"), Vector2(26, 26))
	hb.add_child(season_icon)
	var vb = VBoxContainer.new()
	vb.add_constant_override("separation", -4)
	season_label = UITheme.label("", 21, "caps", UITheme.INK)
	weather_label = UITheme.label("", 14, "body", Color(0.8, 0.8, 0.85))
	vb.add_child(season_label)
	vb.add_child(weather_label)
	hb.add_child(vb)

# Права панель «Стосунки»: лояльність знайомих NPC (аркуш Константи: −100…100)
var relations_box: VBoxContainer
func _build_relations() -> void:
	var p = PanelContainer.new()
	p.anchor_left = 1
	p.anchor_right = 1
	p.rect_position = Vector2(-292, 12)
	p.rect_min_size = Vector2(280, 0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(p)
	relations_box = VBoxContainer.new()
	relations_box.add_constant_override("separation", 2)
	p.add_child(relations_box)
	refresh_relations()

func refresh_relations(_a = null, _b = null) -> void:
	if relations_box == null:
		return
	for c in relations_box.get_children():
		relations_box.remove_child(c)
		c.queue_free()
	relations_box.add_child(UITheme.label(I18n.t("relations"), 18, "caps", UITheme.GOLD))
	for nid in Data.npcs.keys():
		if not Game.talked_today.has(nid) and float(Game.loyalty.get(nid, 0.0)) == 0.0:
			continue
		var d: Dictionary = Data.npcs[nid]
		var row = HBoxContainer.new()
		row.add_constant_override("separation", 6)
		row.add_child(UITheme.icon_rect(Data.load_icon("q_heart"), Vector2(16, 16)))
		var nm = UITheme.label(str(d.get("name_en", "") if I18n.lang == "en" else d.get("name", "")), 15)
		nm.rect_min_size = Vector2(76, 0)
		row.add_child(nm)
		var lo = float(Game.loyalty.get(nid, 0.0))
		nm.hint_tooltip = Society.tier_name(nid)
		var b = UITheme.bar(Color(0.85, 0.35, 0.4) if lo >= 0 else Color(0.45, 0.45, 0.5), 90, 8)
		b.min_value = -100
		b.max_value = 100
		b.value = lo
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		row.add_child(UITheme.label(Society.tier_name(nid), 13, "body", UITheme.GOLD))
		relations_box.add_child(row)
	if relations_box.get_child_count() == 1:
		relations_box.add_child(UITheme.label(I18n.t("no_relations"), 14, "body", Color(0.75, 0.72, 0.66)))
	# сповіщення — під панеллю стосунків
	if toasts:
		toasts.rect_position = Vector2(-330, 40 + relations_box.get_child_count() * 24)

func _build_toasts() -> void:
	toasts = VBoxContainer.new()
	_anchor(toasts, 1, 0, 1, 0)
	toasts.rect_position = Vector2(-330, 12)
	toasts.rect_size = Vector2(318, 10)
	toasts.alignment = BoxContainer.ALIGN_BEGIN
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toasts.add_constant_override("separation", 6)
	root.add_child(toasts)

var spell_label: Label

func _build_spell_label() -> void:
	spell_label = UITheme.label("", 16, "body", UITheme.GOLD)
	_anchor(spell_label, 0, 1, 0, 1)
	spell_label.rect_position = Vector2(14, -118)
	spell_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spell_label.visible = false
	root.add_child(spell_label)
	Spells.connect("changed", self, "_refresh_spell")
	Spells.connect("learned", self, "_on_spell_learned")
	_refresh_spell()

const ELEMENT_COLOR = {"fire": Color(1.0, 0.45, 0.12), "water": Color(0.3, 0.62, 1.0), "air": Color(0.82, 0.96, 0.9),
	"earth": Color(0.65, 0.48, 0.26), "light": Color(1.0, 0.94, 0.55), "dark": Color(0.55, 0.28, 0.78)}
var learn_overlay = null

# Анімація вивчення: затемнення, світіння кольору стихії, що розгортається, назва, рідкість, опис.
func _on_spell_learned(id: String) -> void:
	var s: Dictionary = Spells.spec(id)
	if s.empty():
		return
	if learn_overlay != null and is_instance_valid(learn_overlay):
		learn_overlay.queue_free()
	var col: Color = ELEMENT_COLOR.get(str(s.get("element", "")), UITheme.GOLD)
	var ov = Control.new()
	ov.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(dim)
	var glow = ColorRect.new()                           # м'яке коло світла без шейдерів (GLES2, слабкі ПК)
	glow.color = Color(col.r, col.g, col.b, 0.0)
	glow.rect_size = Vector2(10, 10)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(glow)
	var box = VBoxContainer.new()
	box.set_anchors_and_margins_preset(Control.PRESET_CENTER)
	box.rect_min_size = Vector2(560, 0)
	box.margin_left = -280
	box.margin_right = 280
	box.margin_top = -120
	box.margin_bottom = 120
	box.add_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t1 = UITheme.label(I18n.t("spell_learned"), 20, "body", UITheme.GOLD_DIM)
	var t2 = UITheme.label(Spells.name_of(id), 40, "title", col.lightened(0.25))
	var t3 = UITheme.label(I18n.t("rarity_" + str(s.get("rarity", "common"))), 18, "body", col)
	var t4 = UITheme.label(str(s.get("book_text", "")), 19)
	var t5 = UITheme.label("%s %d  ·  %s" % [I18n.t("mana_short"), int(s.get("mana", 0)), I18n.t("spell_close_hint")], 15, "body", UITheme.GOLD_DIM)
	for l in [t1, t2, t3, t4, t5]:
		l.align = Label.ALIGN_CENTER
		l.autowrap = true
		l.modulate.a = 0.0
		box.add_child(l)
	ov.add_child(box)
	add_child(ov)
	learn_overlay = ov
	var vs = get_viewport().get_visible_rect().size
	glow.rect_position = vs * 0.5 - Vector2(5, 5)
	var tw = Tween.new()
	ov.add_child(tw)
	tw.interpolate_property(glow, "rect_size", Vector2(10, 10), Vector2(460, 460), 1.3, Tween.TRANS_QUAD, Tween.EASE_OUT)
	tw.interpolate_property(glow, "rect_position", vs * 0.5 - Vector2(5, 5), vs * 0.5 - Vector2(230, 230), 1.3, Tween.TRANS_QUAD, Tween.EASE_OUT)
	tw.interpolate_property(glow, "color:a", 0.0, 0.22, 0.5, Tween.TRANS_LINEAR, Tween.EASE_IN)
	tw.interpolate_property(glow, "color:a", 0.22, 0.07, 1.2, Tween.TRANS_LINEAR, Tween.EASE_OUT, 0.5)
	var k = 0
	for l in [t1, t2, t3, t4, t5]:
		tw.interpolate_property(l, "modulate:a", 0.0, 1.0, 0.5, Tween.TRANS_LINEAR, Tween.EASE_IN, 0.35 + 0.4 * k)
		k += 1
	tw.interpolate_callback(self, 9.0, "_close_learn")
	tw.start()
	ov.connect("gui_input", self, "_learn_input")

func _learn_input(ev) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		_close_learn()

func _close_learn() -> void:
	if learn_overlay != null and is_instance_valid(learn_overlay):
		learn_overlay.queue_free()
	learn_overlay = null

func _exit_tree() -> void:
	if Spells.is_connected("learned", self, "_on_spell_learned"):
		Spells.disconnect("learned", self, "_on_spell_learned")
	if Spells.is_connected("changed", self, "_refresh_spell"):
		Spells.disconnect("changed", self, "_refresh_spell")

func _refresh_spell() -> void:
	if spell_label == null:
		return
	var id = Spells.selected_id()
	spell_label.visible = id != ""
	if id == "":
		return
	var sp = Spells.spec(id)
	var cdl = Spells.cooldown_left(id)
	var line = "%s  ·  %s %d" % [Spells.name_of(id), I18n.t("mana_short"), int(round(Spells.cost_of(id)))]
	if cdl > 0.0:
		line += "  ·  %.1f %s" % [cdl, I18n.t("sec_short")]
	elif not bool(sp.get("impl", false)):
		line += "  ·  " + I18n.t("spell_soon")
	spell_label.text = "[F] " + line

func _build_hotbar() -> void:
	var panel = PanelContainer.new()
	_anchor(panel, 0, 1, 0, 1)
	panel.rect_position = Vector2(12, -92)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 6)
	panel.add_child(hb)
	# порожня панель: гравець сам ставить предмети з інвентаря (кнопка «На панель» або цифра 1–5)
	for i in range(Game.HOTBAR_SIZE):
		var slot = PanelContainer.new()
		slot.rect_min_size = Vector2(60, 60)
		slot.add_stylebox_override("panel", UITheme.flat(Color(0.06, 0.05, 0.05, 0.9), UITheme.GOLD_DIM, 2, 4, 2))
		var ic = UITheme.icon_rect(null, Vector2(52, 52))
		slot.add_child(ic)
		var num = UITheme.label(str(i + 1), 13, "body", UITheme.GOLD)
		num.valign = Label.VALIGN_TOP
		slot.add_child(num)
		var cnt = UITheme.label("", 14, "title", UITheme.INK)
		cnt.align = Label.ALIGN_RIGHT
		cnt.valign = Label.VALIGN_BOTTOM
		slot.add_child(cnt)
		hb.add_child(slot)
		hotbar_slots.append(slot)
		hotbar_icons.append(ic)
		hotbar_counts.append(cnt)
	var coin_box = HBoxContainer.new()
	coin_box.add_constant_override("separation", 4)
	coin_box.add_child(UITheme.icon_rect(Data.load_icon("coin_pouch"), Vector2(34, 34)))
	coins_label = UITheme.label("0", 22, "title", UITheme.GOLD)
	coin_box.add_child(coins_label)
	coin_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(coin_box)

func _build_prompt() -> void:
	var c = CenterContainer.new()
	_anchor(c, 0, 1, 1, 1)
	c.rect_position = Vector2(0, -70)
	c.rect_size = Vector2(0, 50)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	prompt_panel = PanelContainer.new()
	prompt_panel.add_stylebox_override("panel", UITheme.flat(Color(0.06, 0.06, 0.08, 0.88), UITheme.GOLD_DIM, 2, 6, 12))
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(prompt_panel)
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 10)
	prompt_panel.add_child(hb)
	var key = UITheme.label(" E ", 20, "title", Color(0.1, 0.08, 0.05))
	key.add_stylebox_override("normal", UITheme.flat(UITheme.GOLD, UITheme.GOLD.darkened(0.3), 1, 4, 3))
	hb.add_child(key)
	prompt_label = UITheme.label("", 20)
	hb.add_child(prompt_label)
	prompt_panel.visible = false
	hint_label = UITheme.label("", 14, "body", Color(0.85, 0.82, 0.75, 0.8))
	_anchor(hint_label, 1, 1, 1, 1)
	hint_label.rect_position = Vector2(-560, -26)
	hint_label.rect_size = Vector2(550, 20)
	hint_label.align = Label.ALIGN_RIGHT
	hint_label.autowrap = false
	root.add_child(hint_label)

func _build_dialogue() -> void:
	var c = CenterContainer.new()
	_anchor(c, 0, 1, 1, 1)
	c.rect_position = Vector2(0, -330)
	c.rect_size = Vector2(0, 320)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	dialogue_panel = PanelContainer.new()
	dialogue_panel.rect_min_size = Vector2(720, 0)
	c.add_child(dialogue_panel)
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 14)
	dialogue_panel.add_child(hb)
	dialogue_portrait = UITheme.icon_rect(null, Vector2(96, 90))
	hb.add_child(dialogue_portrait)
	var vb = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_constant_override("separation", 8)
	hb.add_child(vb)
	dialogue_name = UITheme.label("", 20, "title", UITheme.GOLD)
	vb.add_child(dialogue_name)
	dialogue_text = UITheme.label("", 21)
	dialogue_text.autowrap = true
	dialogue_text.rect_min_size = Vector2(560, 0)
	vb.add_child(dialogue_text)
	dialogue_options = GridContainer.new()
	dialogue_options.columns = 2
	dialogue_options.add_constant_override("hseparation", 8)
	dialogue_options.add_constant_override("vseparation", 6)
	vb.add_child(dialogue_options)
	dialogue_panel.visible = false

func _modal(title: String, size: Vector2) -> Array:
	var c = CenterContainer.new()
	c.anchor_right = 1
	c.anchor_bottom = 1
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	var p = PanelContainer.new()
	p.rect_min_size = size
	c.add_child(p)
	var mc = MarginContainer.new()
	for side in ["left", "right", "bottom"]:
		mc.add_constant_override("margin_" + side, 10)
	p.add_child(mc)
	var vb = VBoxContainer.new()
	vb.add_constant_override("separation", 8)
	mc.add_child(vb)
	var head = HBoxContainer.new()
	var t = UITheme.label(title, 26, "title", UITheme.GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close = Button.new()
	close.text = "×"
	close.connect("pressed", self, "close_panels")
	head.add_child(close)
	vb.add_child(head)
	vb.add_child(HSeparator.new())
	p.visible = false
	p.set_meta("title_label", t)
	return [p, vb]

# ---------------------------------------------------------------- дзеркало (зовнішність)
var mirror_panel: Control
var mirror_preview: TextureRect
var mirror_hair: Label
var mirror_color: Label
var mirror_hat: Label
var mirror_off: Button
var mirror_dir = 0

func _build_mirror() -> void:
	var r = _modal(I18n.t("mirror_title"), Vector2(560, 400))
	mirror_panel = r[0]
	var vb: VBoxContainer = r[1]
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 22)
	vb.add_child(hb)
	var pv = VBoxContainer.new()
	hb.add_child(pv)
	var frame = PanelContainer.new()
	frame.rect_min_size = Vector2(176, 272)
	pv.add_child(frame)
	mirror_preview = TextureRect.new()
	mirror_preview.expand = true
	mirror_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mirror_preview.rect_min_size = Vector2(160, 264)
	frame.add_child(mirror_preview)
	var turn = Button.new()
	turn.text = I18n.t("mirror_turn")
	turn.connect("pressed", self, "_mirror_turn")
	pv.add_child(turn)
	var col = VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_constant_override("separation", 14)
	hb.add_child(col)
	mirror_hair = _mirror_row(col, I18n.t("mirror_hair"), "_mirror_hair")
	mirror_color = _mirror_row(col, I18n.t("mirror_color"), "_mirror_color")
	col.add_child(UITheme.label(I18n.t("mirror_head"), 17, "caps", UITheme.GOLD))
	mirror_hat = UITheme.label("", 16)
	mirror_hat.autowrap = true
	col.add_child(mirror_hat)
	mirror_off = Button.new()
	mirror_off.text = I18n.t("mirror_take_off")
	mirror_off.connect("pressed", self, "_mirror_take_off")
	col.add_child(mirror_off)
	var hint = UITheme.label(I18n.t("mirror_hint"), 14, "body", Color(0.8, 0.78, 0.72))
	hint.autowrap = true
	col.add_child(hint)
	var done = Button.new()
	done.text = I18n.t("mirror_done")
	done.connect("pressed", self, "close_panels")
	col.add_child(done)
	Look.connect("changed", self, "_refresh_mirror")

func _mirror_row(parent: Control, title: String, cb: String) -> Label:
	parent.add_child(UITheme.label(title, 17, "caps", UITheme.GOLD))
	var row = HBoxContainer.new()
	row.add_constant_override("separation", 8)
	parent.add_child(row)
	var a = Button.new()
	a.text = "◀"
	a.connect("pressed", self, cb, [-1])
	row.add_child(a)
	var l = UITheme.label("", 17)
	l.align = Label.ALIGN_CENTER
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var b = Button.new()
	b.text = "▶"
	b.connect("pressed", self, cb, [1])
	row.add_child(b)
	return l

func show_mirror() -> void:
	close_panels()
	mirror_dir = 0
	mirror_panel.visible = true
	_refresh_mirror()

func _mirror_hair(step: int) -> void:
	Look.cycle_hair(step)

func _mirror_color(step: int) -> void:
	Look.cycle_color(step)

func _mirror_turn() -> void:
	mirror_dir = [1, 3, 2, 0][mirror_dir]
	_refresh_mirror()

func _mirror_take_off() -> void:
	if Look.head != "":
		Look.toggle_wear(Look.head)

func _refresh_mirror() -> void:
	if mirror_panel == null or not mirror_panel.visible:
		return
	mirror_hair.text = Look.hair_name()
	mirror_color.text = I18n.t("hcolor_" + Look.hair_color)
	mirror_hat.text = Data.item_name(Look.head) if Look.head != "" else I18n.t("mirror_no_head")
	mirror_off.disabled = Look.head == ""
	var g = "f" if Game.profile.get("gender", "f") == "f" else "m"
	var tex = Look.textures_for(g).get("base", null)
	if tex == null:
		tex = load("res://assets/art2d/sprites/char_human_%s.png" % g)
	var at = AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0, mirror_dir * 66, 40, 66)
	at.flags = 0
	mirror_preview.texture = at

# ---------------------------------------------------------------- скриня (склад)
var chest_panel: Control
var chest_id = ""
var chest_left: GridContainer
var chest_right: GridContainer
var chest_info: Label

func _build_chest() -> void:
	var r = _modal(I18n.t("chest_title"), Vector2(760, 440))
	chest_panel = r[0]
	var vb: VBoxContainer = r[1]
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 24)
	vb.add_child(hb)
	for side in [0, 1]:
		var col = VBoxContainer.new()
		col.add_child(UITheme.label(I18n.t("your_items") if side == 0 else I18n.t("chest_title"), 18, "caps", UITheme.GOLD))
		var g = GridContainer.new()
		g.columns = 5
		g.add_constant_override("hseparation", 5)
		g.add_constant_override("vseparation", 5)
		col.add_child(g)
		hb.add_child(col)
		if side == 0:
			chest_left = g
		else:
			chest_right = g
	chest_info = UITheme.label(I18n.t("chest_hint"), 15)
	vb.add_child(chest_info)

# ---------------------------------------------------------------- журнал завдань і трекер
var journal_panel: Control
var journal_list: VBoxContainer
var tracker_box: VBoxContainer
var tracker_panel: PanelContainer

func _build_journal() -> void:
	var r = _modal(I18n.t("journal"), Vector2(620, 460))
	journal_panel = r[0]
	var sc = ScrollContainer.new()
	sc.rect_min_size = Vector2(600, 390)
	r[1].add_child(sc)
	journal_list = VBoxContainer.new()
	journal_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_list.add_constant_override("separation", 6)
	sc.add_child(journal_list)
	Quests.connect("changed", self, "_on_quests_changed")

func _on_quests_changed() -> void:
	refresh_tracker()
	if journal_panel and journal_panel.visible:
		refresh_journal()

func refresh_journal() -> void:
	for c in journal_list.get_children():
		c.queue_free()
	var act = Quests.active_ids()
	journal_list.add_child(UITheme.label(I18n.t("journal_active"), 19, "caps", UITheme.GOLD))
	if act.empty():
		journal_list.add_child(UITheme.label(I18n.t("journal_none"), 15, "body", Color(0.75, 0.72, 0.66)))
	for id in act:
		var q = Quests.defs[id]
		var giver = Society.full_name(str(q["giver"]))
		journal_list.add_child(UITheme.label("%s  ·  %s  ·  %s" % [Quests.t(q, "title"), I18n.t("qtype_" + str(q.get("type", "side"))), giver], 17, "title", UITheme.GOLD))
		var d = UITheme.label(Quests.t(q, "desc"), 14)
		d.autowrap = true
		d.rect_min_size = Vector2(580, 0)
		journal_list.add_child(d)
		for gi in range(q["goals"].size()):
			journal_list.add_child(UITheme.label("    " + ("+ " if Quests.goal_done(id, gi) else "• ") + Quests.goal_text(id, gi), 15, "body",
				Color(0.6, 0.85, 0.55) if Quests.goal_done(id, gi) else UITheme.INK))
		if q.has("deadline"):
			var left = int(q["deadline"]) - (Game.day_index() - int(Quests.state[id]["day"]))
			journal_list.add_child(UITheme.label("    " + I18n.t("quest_days_left") % max(0, left), 14, "body", Color(0.9, 0.6, 0.4)))
		var rw = q.get("reward", {})
		journal_list.add_child(UITheme.label("    %s: %d %s" % [I18n.t("quest_reward"), int(rw.get("money", 0)), I18n.t("coins")], 14, "body", Color(0.8, 0.74, 0.6)))
	journal_list.add_child(HSeparator.new())
	journal_list.add_child(UITheme.label(I18n.t("journal_done"), 19, "caps", UITheme.GOLD))
	for id2 in Quests.state.keys():
		var st = str(Quests.state[id2]["status"])
		if st == "done" or st == "failed":
			journal_list.add_child(UITheme.label("%s — %s" % [Quests.t(Quests.defs[id2], "title"), I18n.t("quest_" + st)], 15, "body",
				Color(0.65, 0.62, 0.55) if st == "done" else Color(0.75, 0.45, 0.4)))

func _build_tracker() -> void:
	tracker_panel = PanelContainer.new()
	tracker_panel.rect_position = Vector2(14, 222)
	tracker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tracker_panel.add_stylebox_override("panel", UITheme.flat(Color(0.05, 0.04, 0.04, 0.6), Color(0.35, 0.28, 0.18, 0.7), 1, 4, 6))
	root.add_child(tracker_panel)
	tracker_box = VBoxContainer.new()
	tracker_box.add_constant_override("separation", 0)
	tracker_panel.add_child(tracker_box)
	refresh_tracker()

# ---------------------------------------------------------------- облаштування дому (B)
var build_panel: PanelContainer
var build_items: HBoxContainer

func _world():
	var w = get_parent()
	while w and not w.has_method("on_take_from_container"):
		w = w.get_parent()
	return w

func _build_build() -> void:
	build_panel = PanelContainer.new()
	build_panel.anchor_left = 0.5
	build_panel.anchor_right = 0.5
	build_panel.anchor_top = 1.0
	build_panel.anchor_bottom = 1.0
	build_panel.margin_left = -330
	build_panel.margin_right = 330
	build_panel.margin_top = -196
	build_panel.margin_bottom = -96
	build_panel.add_stylebox_override("panel", UITheme.flat(Color(0.07, 0.05, 0.04, 0.88), Color(0.55, 0.42, 0.22), 1, 6, 8))
	build_panel.visible = false
	root.add_child(build_panel)
	var vb = VBoxContainer.new()
	vb.add_constant_override("separation", 4)
	build_panel.add_child(vb)
	vb.add_child(UITheme.label(I18n.t("build_title"), 18, "caps", UITheme.GOLD))
	var hint = UITheme.label(I18n.t("build_hint"), 13, "body", Color(0.85, 0.82, 0.74))
	hint.autowrap = true
	vb.add_child(hint)
	var sc = ScrollContainer.new()
	sc.rect_min_size = Vector2(640, 46)
	vb.add_child(sc)
	build_items = HBoxContainer.new()
	build_items.add_constant_override("separation", 4)
	sc.add_child(build_items)

func show_build(on: bool) -> void:
	build_panel.visible = on
	if on:
		refresh_build()

func refresh_build() -> void:
	if build_items == null:
		return
	for c in build_items.get_children():
		c.queue_free()
	var n = 0
	for id in Game.inventory_order:
		if Data.items.get(id, {}).has("furniture") and Game.inventory.get(id, 0) > 0:
			var b = Button.new()
			b.rect_min_size = Vector2(44, 44)
			b.icon = Data.item_icon(id)
			b.expand_icon = true
			b.hint_tooltip = "%s ×%d" % [Data.item_name(id), Game.inventory[id]]
			b.connect("pressed", self, "_on_build_item", [id])
			build_items.add_child(b)
			n += 1
	if n == 0:
		build_items.add_child(UITheme.label(I18n.t("build_no_items"), 13, "body", Color(0.7, 0.68, 0.62)))

func _on_build_item(id: String) -> void:
	var w = _world()
	if w and w.build:
		w.build.take_item(id)

var cold_label: Label

func set_cold(on: bool) -> void:
	if cold_label == null:
		cold_label = UITheme.label(I18n.t("status_cold"), 15, "body", Color(0.65, 0.85, 1.0))
		cold_label.rect_position = Vector2(46, 126)
		var ic = UITheme.icon_rect(Data.load_icon("snowflake"), Vector2(22, 22))
		ic.rect_position = Vector2(-26, -1)
		cold_label.add_child(ic)
		root.add_child(cold_label)
	cold_label.visible = on

func refresh_tracker() -> void:
	if tracker_box == null:
		return
	for c in tracker_box.get_children():
		tracker_box.remove_child(c)
		c.queue_free()
	var shown = 0
	for lines in Quests.tracker_lines():
		if shown >= 2:
			break
		shown += 1
		for i in range(lines.size()):
			tracker_box.add_child(UITheme.label(str(lines[i]), 15 if i == 0 else 13, "title" if i == 0 else "body", UITheme.GOLD if i == 0 else UITheme.INK))
	tracker_panel.visible = shown > 0

# ---------------------------------------------------------------- крамниця (купити / продати)
var shop_panel: Control
var shop_npc = ""
var shop_left: GridContainer
var shop_right: GridContainer
var shop_info: Label
var shop_money: Label
signal shop_closed

func _build_shop() -> void:
	var r = _modal(I18n.t("shop_title"), Vector2(820, 440))
	shop_panel = r[0]
	var vb: VBoxContainer = r[1]
	shop_money = UITheme.label("", 18, "body", UITheme.GOLD)
	vb.add_child(shop_money)
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 24)
	vb.add_child(hb)
	for side in [0, 1]:
		var col = VBoxContainer.new()
		col.add_child(UITheme.label(I18n.t("shop_goods") if side == 0 else I18n.t("shop_sell"), 18, "caps", UITheme.GOLD))
		var sc = ScrollContainer.new()
		sc.rect_min_size = Vector2(380, 300)
		col.add_child(sc)
		var g = GridContainer.new()
		g.columns = 5
		g.add_constant_override("hseparation", 5)
		g.add_constant_override("vseparation", 5)
		sc.add_child(g)
		hb.add_child(col)
		if side == 0:
			shop_left = g
		else:
			shop_right = g
	shop_info = UITheme.label(I18n.t("shop_hint"), 15)
	shop_info.autowrap = true
	vb.add_child(shop_info)

func show_shop(npc: String) -> void:
	close_panels()
	shop_npc = npc
	shop_panel.get_meta("title_label").text = "%s — %s" % [I18n.t("shop_title"), Society.full_name(npc)]
	shop_panel.visible = true
	shop_info.text = I18n.t("shop_hint")
	refresh_shop()

func _shop_btn(id: String, n: int, price: int, buying: bool, ok: bool) -> Button:
	var b = Button.new()
	b.rect_min_size = Vector2(70, 70)
	b.icon = Data.item_icon(id)
	b.expand_icon = true
	b.hint_tooltip = "%s — %d" % [Data.item_name(id), price]
	b.add_stylebox_override("normal", UITheme.flat(Color(0.06, 0.05, 0.05, 0.9), UITheme.GOLD_DIM if ok else Color(0.3, 0.25, 0.2), 2, 4, 4))
	b.modulate = Color(1, 1, 1) if ok else Color(0.55, 0.55, 0.55)
	b.connect("gui_input", self, "_on_shop_slot", [id, buying])
	var cnt = UITheme.label(str(n), 13, "title", UITheme.INK)
	cnt.rect_position = Vector2(4, 2)
	b.add_child(cnt)
	var pr = UITheme.label(str(price) if price > 0 else "—", 13, "title", UITheme.GOLD)
	pr.rect_position = Vector2(42, 50)
	b.add_child(pr)
	return b

func refresh_shop() -> void:
	if shop_panel == null or not shop_panel.visible:
		return
	for g in [shop_left, shop_right]:
		for c in g.get_children():
			c.queue_free()
	for id in Data.npcs[shop_npc].get("shop", []):
		if not Economy.unlocked_for(shop_npc, id):
			continue
		var q = Economy.qty(shop_npc, id)
		shop_left.add_child(_shop_btn(id, q, Economy.buy_price(shop_npc, id), true, q > 0))
	for id in Game.inventory_order:
		var sp = Economy.sell_price(shop_npc, id)
		shop_right.add_child(_shop_btn(id, Game.inventory[id], sp, false, sp > 0))
	shop_money.text = I18n.t("shop_money") % [Game.money, Economy.npc_purse(shop_npc)]

func _on_shop_slot(ev: InputEvent, id: String, buying: bool) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == BUTTON_LEFT):
		return
	var n = 5 if ev.shift else 1
	var err = Economy.buy(shop_npc, id, n) if buying else Economy.sell(shop_npc, id, n)
	if err != "":
		shop_info.text = I18n.t(err)
		if err == "out_of_stock" and not Economy.in_season(id):
			shop_info.text = I18n.t("not_in_season")
	else:
		shop_info.text = "%s: %s" % [I18n.t("bought" if buying else "sold"), Data.item_name(id)]
	refresh_shop()
	refresh_inventory()

func show_chest(cid: String) -> void:
	close_panels()
	chest_id = cid
	chest_panel.visible = true
	refresh_chest()

func _slot_btn(id: String, n: int, to_chest: bool) -> Button:
	var b = Button.new()
	b.rect_min_size = Vector2(62, 62)
	b.icon = Data.item_icon(id)
	b.expand_icon = true
	b.hint_tooltip = Data.item_name(id)
	b.add_stylebox_override("normal", UITheme.flat(Color(0.06, 0.05, 0.05, 0.9), UITheme.GOLD_DIM, 2, 4, 4))
	b.connect("gui_input", self, "_on_chest_slot", [id, to_chest])
	var cnt = UITheme.label(str(n), 14, "title", UITheme.INK)
	cnt.rect_position = Vector2(42, 40)
	b.add_child(cnt)
	return b

func refresh_chest() -> void:
	if chest_panel == null or not chest_panel.visible:
		return
	for g in [chest_left, chest_right]:
		for c in g.get_children():
			c.queue_free()
	for id in Game.inventory_order:
		chest_left.add_child(_slot_btn(id, Game.inventory[id], true))
	var cont = Game.container(chest_id)
	for id in cont.keys():
		chest_right.add_child(_slot_btn(id, cont[id], false))
	for i in range(max(0, Game.CHEST_SLOTS - cont.size())):
		var e = Panel.new()
		e.rect_min_size = Vector2(62, 62)
		e.add_stylebox_override("panel", UITheme.flat(Color(0.05, 0.045, 0.04, 0.7), Color(0.3, 0.25, 0.18), 1, 4, 2))
		chest_right.add_child(e)
	chest_info.text = "%s · %d / %d" % [I18n.t("chest_hint"), cont.size(), Game.CHEST_SLOTS]

func _on_chest_slot(ev: InputEvent, id: String, to_chest: bool) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == BUTTON_LEFT):
		return
	var all = ev.shift
	if to_chest:
		var n = Game.inventory.get(id, 0) if all else 1
		if Game.move_to_container(chest_id, id, n) == 0:
			show_toast(I18n.t("chest_full"), "q_exclaim")
	else:
		var n2 = Game.container(chest_id).get(id, 0) if all else 1
		if Game.take_from_container(chest_id, id, n2) > 0:
			var w = get_parent()
			while w and not w.has_method("on_take_from_container"):
				w = w.get_parent()
			if w:
				w.on_take_from_container(chest_id, id)
	refresh_chest()

func _build_inventory() -> void:
	var r = _modal(I18n.t("inventory"), Vector2(560, 420))
	inventory_panel = r[0]
	var vb: VBoxContainer = r[1]
	inventory_grid = GridContainer.new()
	inventory_grid.columns = 7
	inventory_grid.add_constant_override("hseparation", 6)
	inventory_grid.add_constant_override("vseparation", 6)
	vb.add_child(inventory_grid)
	inventory_info = UITheme.label("", 18)
	inventory_info.autowrap = true
	vb.add_child(inventory_info)
	var hb = HBoxContainer.new()
	var use = Button.new()
	use.name = "UseBtn"
	use.text = I18n.t("use")
	use.connect("pressed", self, "_on_use_pressed")
	hb.add_child(use)
	var tobar = Button.new()
	tobar.name = "ToBarBtn"
	tobar.text = I18n.t("to_hotbar")
	tobar.hint_tooltip = I18n.t("to_hotbar_hint")
	tobar.connect("pressed", self, "_on_to_hotbar")
	hb.add_child(tobar)
	weight_label = UITheme.label("", 16)
	weight_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weight_label.align = Label.ALIGN_RIGHT
	hb.add_child(weight_label)
	vb.add_child(hb)

func _build_skills() -> void:
	var r = _modal(I18n.t("skills"), Vector2(520, 460))
	skills_panel = r[0]
	var sc = ScrollContainer.new()
	sc.rect_min_size = Vector2(500, 380)
	r[1].add_child(sc)
	skills_list = VBoxContainer.new()
	skills_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(skills_list)

func _build_map() -> void:
	var r = _modal(I18n.t("map"), Vector2(700, 600))
	map_panel = r[0]
	var img = UITheme.icon_rect(load("res://assets/art/world_map.jpg"), Vector2(640, 520))
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r[1].add_child(img)
	# позначка «Ви тут» біля Кавасато (на карті автора — південний захід Мізавали)
	var marker = UITheme.icon_rect(Data.load_icon("q_star"), Vector2(26, 26))
	marker.rect_position = Vector2(258, 278)
	img.add_child(marker)
	var cap = UITheme.label(I18n.t("you_are_here"), 17, "body", UITheme.GOLD)
	cap.name = "Here"
	r[1].add_child(cap)

func _build_cook() -> void:
	var r = _modal(I18n.t("cook"), Vector2(560, 380))
	cook_panel = r[0]
	cook_list = r[1]

func _build_pause() -> void:
	var r = _modal(I18n.t("pause"), Vector2(360, 0))
	pause_panel = r[0]
	var vb: VBoxContainer = r[1]
	for a in ["resume", "save", "load", "settings", "main_menu", "exit"]:
		var b = Button.new()
		b.name = a
		b.text = I18n.t(a)
		b.rect_min_size = Vector2(300, 46)
		b.connect("pressed", self, "_on_pause_btn", [a])
		vb.add_child(b)
	var controls = UITheme.label(I18n.t("controls"), 12, "body", Color(0.8, 0.78, 0.72))
	controls.autowrap = true
	controls.rect_min_size = Vector2(300, 0)
	controls.name = "Controls"
	vb.add_child(controls)

func refresh_hotbar() -> void:
	for i in range(hotbar_icons.size()):
		var id = Game.hotbar[i] if i < Game.hotbar.size() else ""
		if id != "" and Game.inventory.has(id):
			hotbar_icons[i].texture = Data.item_icon(id)
			hotbar_slots[i].hint_tooltip = Data.item_name(id)
			var n = int(Game.inventory[id])
			hotbar_counts[i].text = str(n) if n > 1 else ""
		else:
			hotbar_icons[i].texture = null
			hotbar_slots[i].hint_tooltip = ""
			hotbar_counts[i].text = ""

func _on_to_hotbar() -> void:
	if selected_item != "":
		Game.assign_hotbar(Game.hotbar_selected, selected_item)
		show_toast("%s → %d" % [Data.item_name(selected_item), Game.hotbar_selected + 1], str(Data.items.get(selected_item, {}).get("icon", "")))

func _input(event: InputEvent) -> void:
	# у відкритому інвентарі цифра 1–5 ставить вибраний предмет у цю клітинку панелі
	if inventory_panel != null and inventory_panel.visible and selected_item != "":
		for i in range(Game.HOTBAR_SIZE):
			if event.is_action_pressed("hotbar_%d" % (i + 1)):
				Game.assign_hotbar(i, selected_item)
				select_hotbar(i)
				get_tree().set_input_as_handled()
				return

func _unhandled_input(event: InputEvent) -> void:
	# під час паузи світ не отримує ввід — закриваємо панелі тут
	if get_tree().paused and event.is_action_pressed("pause"):
		if settings_panel != null and settings_panel.visible:
			_on_settings_closed()
		else:
			close_panels()
		get_tree().set_input_as_handled()

func _build_debug() -> void:
	debug_label = UITheme.label("", 15, "body", Color(0.7, 1.0, 0.7))
	_anchor(debug_label, 1, 1, 1, 1)
	debug_label.rect_position = Vector2(-260, -190)
	debug_label.rect_size = Vector2(250, 120)
	debug_label.align = Label.ALIGN_RIGHT
	debug_label.visible = Settings.show_fps
	root.add_child(debug_label)

# ---------------------------------------------------------------- оновлення
func refresh_all() -> void:
	var p = Game.profile
	var race = I18n.t("race_" + str(p.get("race", "human")))
	name_label.text = str(p.get("name", ""))
	sub_label.text = "%s, %d %s · %s" % [race, Game.age_years(), I18n.t("years"), I18n.t("age_stage_" + Game.age_stage())]
	var port = "portrait_f" if p.get("gender", "f") == "f" else "portrait_m"
	if p.get("race", "") == "dwarf":
		port = "portrait_dwarf"
	elif p.get("race", "") == "elf":
		port = "portrait_elf"
	portrait.texture = Data.load_icon(port)
	hint_label.text = I18n.t("short_hint")
	for k in bars.keys():
		bars[k]["label"].text = I18n.t(k)
	for a in ["resume", "save", "load", "settings", "main_menu", "exit"]:
		var b = _find_named(pause_panel, a)
		if b:
			b.text = I18n.t(a)
	for pair in [[inventory_panel, "inventory"], [skills_panel, "skills"], [map_panel, "map"], [cook_panel, "cook"], [pause_panel, "pause"], [chest_panel, "chest_title"]]:
		pair[0].get_meta("title_label").text = I18n.t(pair[1])
	var here = _find_named(map_panel, "Here")
	if here:
		here.text = I18n.t("you_are_here")
	var ctl = _find_named(pause_panel, "Controls")
	if ctl:
		ctl.text = I18n.t("controls")
	refresh_stats()
	refresh_clock()
	refresh_money()
	refresh_inventory()
	_on_season(Game.season())
	_on_weather(Game.weather)
	select_hotbar(Game.hotbar_selected)
	refresh_hotbar()
	var tb = _find_named(inventory_panel, "ToBarBtn")
	if tb:
		tb.text = I18n.t("to_hotbar")

func _find_named(n: Node, nm: String) -> Node:
	if n.name == nm:
		return n
	for c in n.get_children():
		var r = _find_named(c, nm)
		if r:
			return r
	return null

func refresh_stats() -> void:
	for k in bars.keys():
		var b: ProgressBar = bars[k]["bar"]
		b.max_value = Game.max_stat(k)
		b.value = Game.stats.get(k, 0.0)

func refresh_clock() -> void:
	clock_label.text = Game.clock_text()
	day_label.text = "%s %d, %s · %d %s" % [I18n.t("day"), Game.day_in_season(), I18n.t(Game.season_key()), Game.year, I18n.t("year_short")]

func _on_season(_s) -> void:
	season_label.text = I18n.t(Game.season_key())
	var icons = ["flower", "sun", "leaf_autumn", "snowflake"]
	season_icon.texture = Data.load_icon(icons[Game.season()])
	refresh_clock()

func _on_weather(w) -> void:
	weather_label.text = I18n.t(str(w))

func refresh_money() -> void:
	coins_label.text = str(Game.money)

func _process(_d: float) -> void:
	if debug_label.visible:
		debug_label.text = "FPS %d\nDraw calls %d\nObjects %d\nRAM %.1f MB\nVRAM %.1f MB\n%s: %s" % [
			Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.RENDER_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			I18n.t("preset"), I18n.t(Settings.preset)]
	if int(OS.get_ticks_msec() / 250) % 4 == 0:
		refresh_stats()

func toggle_debug() -> void:
	debug_label.visible = not debug_label.visible

func select_hotbar(i: int) -> void:
	Game.hotbar_selected = i
	for j in range(hotbar_slots.size()):
		var bc = UITheme.GOLD if j == i else UITheme.GOLD_DIM
		var bg = Color(0.2, 0.15, 0.08, 0.95) if j == i else Color(0.06, 0.05, 0.05, 0.9)
		hotbar_slots[j].add_stylebox_override("panel", UITheme.flat(bg, bc, 3 if j == i else 2, 4, 2))

# ---------------------------------------------------------------- сповіщення
func show_toast(text: String, icon_name := "") -> void:
	var p = PanelContainer.new()
	p.add_stylebox_override("panel", UITheme.flat(Color(0.07, 0.06, 0.06, 0.9), UITheme.GOLD_DIM, 2, 5, 10))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb = HBoxContainer.new()
	hb.add_constant_override("separation", 8)
	p.add_child(hb)
	if icon_name != "":
		hb.add_child(UITheme.icon_rect(Data.load_icon(icon_name), Vector2(26, 26)))
	var l = UITheme.label(text, 17)
	l.autowrap = true
	l.rect_min_size = Vector2(250, 0)
	hb.add_child(l)
	toasts.add_child(p)
	while toasts.get_child_count() > 5:
		var old = toasts.get_child(0)
		toasts.remove_child(old)
		old.queue_free()
	var tw = Tween.new()
	p.add_child(tw)
	tw.interpolate_property(p, "modulate:a", 1.0, 0.0, 0.8, Tween.TRANS_LINEAR, Tween.EASE_IN, 3.2)
	tw.interpolate_callback(p, 4.1, "queue_free")
	tw.start()

# ---------------------------------------------------------------- підказка
func set_prompt(text: String) -> void:
	prompt_panel.visible = text != "" and not dialogue_panel.visible
	prompt_label.text = text

# ---------------------------------------------------------------- діалог
func show_dialogue(speaker: String, portrait_name: String, text: String, options: Array) -> void:
	dialogue_name.text = speaker
	dialogue_portrait.texture = Data.load_icon(portrait_name)
	dialogue_text.text = text
	for c in dialogue_options.get_children():
		c.queue_free()
	var icons = {"buy": "bread", "rumors": "scroll", "leave": "q_exclaim", "shop": "coin_pouch", "talk": "q_heart", "topic": "scroll", "gift": "q_heart", "work_yes": "coin", "learn_yes": "q_star"}
	for o in options:
		var b = Button.new()
		b.text = o["text"]
		var ic: String = icons.get(str(o["id"]).split(":")[0], "")
		if ic != "":
			b.icon = Data.load_icon(ic)
			b.expand_icon = false
		b.add_font_override("font", UITheme.font("body", 18))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.align = Button.ALIGN_LEFT
		b.connect("pressed", self, "_on_dialogue_btn", [o["id"]])
		dialogue_options.add_child(b)
	dialogue_panel.visible = true
	prompt_panel.visible = false
	if dialogue_options.get_child_count() > 0:
		dialogue_options.get_child(0).call_deferred("grab_focus")

func hide_dialogue() -> void:
	dialogue_panel.visible = false

func _on_dialogue_btn(id) -> void:
	emit_signal("dialogue_choice", id)

# ---------------------------------------------------------------- панелі
func any_panel_open() -> bool:
	return inventory_panel.visible or skills_panel.visible or map_panel.visible or pause_panel.visible or cook_panel.visible or (chest_panel != null and chest_panel.visible) or (shop_panel != null and shop_panel.visible) or (journal_panel != null and journal_panel.visible) or (mirror_panel != null and mirror_panel.visible) or (settings_panel != null and settings_panel.visible) or (book_panel != null and book_panel.visible)

func close_panels() -> void:
	for p in [inventory_panel, skills_panel, map_panel, pause_panel, cook_panel, chest_panel, shop_panel, journal_panel, mirror_panel]:
		if p:
			p.visible = false
	if settings_panel:
		settings_panel.visible = false
	if book_panel:
		book_panel.visible = false
	get_tree().paused = false

func toggle_panel(which: String) -> void:
	var p: Control = {"inventory": inventory_panel, "skills": skills_panel, "map": map_panel, "pause": pause_panel, "journal": journal_panel}[which]
	var was = p.visible
	close_panels()
	if not was:
		p.visible = true
		if which == "inventory":
			refresh_inventory()
		elif which == "journal":
			refresh_journal()
		elif which == "skills":
			refresh_skills()
		elif which == "pause":
			get_tree().paused = true
			var rb = pause_panel.find_node("resume", true, false)
			if rb:
				rb.call_deferred("grab_focus")

func refresh_inventory() -> void:
	if inventory_grid == null:
		return
	for c in inventory_grid.get_children():
		c.queue_free()
	for id in Game.inventory_order:
		if not Game.inventory.has(id):
			continue
		var b = Button.new()
		b.rect_min_size = Vector2(68, 68)
		b.icon = Data.item_icon(id)
		b.expand_icon = true
		b.hint_tooltip = Data.item_name(id)
		b.add_stylebox_override("normal", UITheme.flat(Color(0.06, 0.05, 0.05, 0.9), UITheme.GOLD_DIM if id != selected_item else UITheme.GOLD, 2, 4, 4))
		b.connect("pressed", self, "_on_item_pressed", [id])
		var cnt = UITheme.label(str(Game.inventory[id]), 15, "title", UITheme.INK)
		cnt.rect_position = Vector2(48, 46)
		b.add_child(cnt)
		inventory_grid.add_child(b)
	var empty = 21 - Game.inventory_order.size()
	for i in range(max(0, empty)):
		var e = Panel.new()
		e.rect_min_size = Vector2(68, 68)
		e.add_stylebox_override("panel", UITheme.flat(Color(0.05, 0.045, 0.04, 0.7), Color(0.3, 0.25, 0.18), 1, 4, 2))
		inventory_grid.add_child(e)
	weight_label.text = "%s: %.1f / %.0f" % [I18n.t("weight"), Game.carried_weight(), Game.carry_capacity()]
	if selected_item != "" and not Game.inventory.has(selected_item):
		selected_item = ""
	_update_item_info()

func _on_item_pressed(id: String) -> void:
	selected_item = id
	refresh_inventory()

func _update_item_info() -> void:
	if selected_item == "":
		inventory_info.text = ""
		return
	var it: Dictionary = Data.items.get(selected_item, {})
	var src_row = Data.row(str(it.get("source", "")), selected_item)
	var desc = ""
	if src_row.has("результат"):
		desc = str(src_row["результат"])
	elif src_row.has("де беруть"):
		desc = str(src_row["де беруть"])
	elif src_row.has("де знаходять"):
		desc = str(src_row["де знаходять"])
	var rar = Data.row("rarity", str(it.get("rarity", "common")))
	inventory_info.text = "%s ×%d — %s. %s" % [Data.item_name(selected_item), Game.inventory.get(selected_item, 0), str(rar.get("назва", "")), desc]

func _on_use_pressed() -> void:
	if selected_item != "":
		emit_signal("item_used", selected_item)

func refresh_skills() -> void:
	for c in skills_list.get_children():
		c.queue_free()
	var attr_box = GridContainer.new()
	attr_box.columns = 3
	for k in ["strength", "agility", "endurance", "mind", "charisma", "luck"]:
		attr_box.add_child(UITheme.label("%s: %d" % [I18n.t("stat_" + k), int(Game.attributes.get(k, 0))], 17, "body", UITheme.GOLD))
	skills_list.add_child(attr_box)
	skills_list.add_child(HSeparator.new())
	var group = ""
	for r in Data.canon.get("skills", []):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		if str(r.get("група", "")) != group:
			group = str(r.get("група", ""))
			skills_list.add_child(UITheme.label(I18n.t("group_" + group) if I18n.has("group_" + group) else group, 19, "caps", UITheme.GOLD))
		var id = str(r.get("id", ""))
		var v = float(Game.skills.get(id, 0.0))
		var row = HBoxContainer.new()
		var l = UITheme.label(Data.skill_name(id), 16)
		l.rect_min_size = Vector2(200, 0)
		row.add_child(l)
		var b = UITheme.bar(Color(0.75, 0.6, 0.3), 140, 9)
		b.value = v
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
		row.add_child(UITheme.label("  %.2f  %s" % [v, Data.skill_level_title(v)], 15))
		skills_list.add_child(row)
		_perk_row(id)

const Progression = preload("res://scripts/systems/progression.gd")
var _perk_data = null

func _perk_row(id: String) -> void:
	if _perk_data == null:
		_perk_data = Progression.data()
	var lines = Progression.perk_lines(id, _perk_data)
	if lines.empty():
		return
	var got = []
	var nxt = ""
	for pl in lines:
		if pl[2]:
			got.append(pl[1])
		elif nxt == "":
			nxt = "%s %d: %s" % [I18n.t("next_perk"), pl[0], pl[1]]
	var txt = ""
	if got.size() > 0:
		txt = I18n.t("perk_has") + " " + str(got[got.size() - 1])
	if nxt != "":
		txt += ("   ·   " if txt != "" else "") + nxt
	var pl2 = UITheme.label("      " + txt, 13, "body", Color(0.8, 0.74, 0.6))
	pl2.autowrap = true
	skills_list.add_child(pl2)

func _on_skill(_id, _v) -> void:
	if skills_panel.visible:
		refresh_skills()

func show_cook(recipes: Array, title := "", verb := "") -> void:
	close_panels()
	cook_panel.get_meta("title_label").text = title if title != "" else I18n.t("cook")
	while cook_list.get_child_count() > 2:
		var c = cook_list.get_child(2)
		cook_list.remove_child(c)
		c.queue_free()
	for r in recipes:
		var hb = HBoxContainer.new()
		hb.add_constant_override("separation", 10)
		hb.add_child(UITheme.icon_rect(Data.item_icon(r["id"]), Vector2(40, 40)))
		var l = UITheme.label("%s\n%s" % [r["name"], r["needs"]], 16, "body", UITheme.INK if r["ok"] else Color(0.65, 0.55, 0.5))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap = true
		hb.add_child(l)
		var b = Button.new()
		b.text = verb if verb != "" else I18n.t("cook")
		b.disabled = not r["ok"]
		b.connect("pressed", self, "_on_cook_btn", [r["id"]])
		hb.add_child(b)
		cook_list.add_child(hb)
	cook_panel.visible = true

func _on_cook_btn(id) -> void:
	emit_signal("cook_choice", id)

func _on_pause_btn(a: String) -> void:
	if a == "settings":
		_open_settings()
		return
	emit_signal("pause_action", a)

func _open_settings() -> void:
	pause_panel.visible = false
	if settings_panel == null:
		settings_panel = SettingsMenu.new()
		root.add_child(settings_panel)
		settings_panel.connect("closed", self, "_on_settings_closed")
	settings_panel.open()

func _on_settings_closed() -> void:
	settings_panel.visible = false
	pause_panel.visible = true
	debug_label.visible = Settings.show_fps

# ---------------------------------------------------------------- перехід
func fade_to(alpha: float, time := 0.35) -> void:
	var tw = Tween.new()
	add_child(tw)
	tw.interpolate_property(fade, "color:a", fade.color.a, alpha, time)
	tw.start()
	yield(tw, "tween_all_completed")
	tw.queue_free()
