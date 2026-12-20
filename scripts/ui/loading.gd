extends CanvasLayer
# Екран завантаження (арт автора): фон-картина за часом доби збереження, дерев'яна рамка,
# золота смуга реального прогресу, лисичка біжить по смузі (на 100% — зупиняється з ліхтариком).
# Використання: Loading.go("res://scenes/world2d.tscn") — замість change_scene.

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const DIR = "res://assets/ui/loading/"
const MIN_TIME = 1.6
const TIPS = [
	["C або Ctrl — скрадатися: зайці й лисиці не помітять тебе здалеку.", "C or Ctrl — sneak: hares and foxes won't notice you from afar."],
	["J — журнал завдань. Над жителем зі справою для тебе — «!».", "J — quest journal. Villagers with a task for you show a «!»."],
	["«Торгувати» в розмові відкриває крамницю: можна і купити, і продати.", "«Trade» in a conversation opens the shop: buy and sell."],
	["Скриня вдома — твій склад. Shift+клік перекладає все одразу.", "The chest at home is your storage. Shift+click moves everything."],
	["Уночі хати зачинені. Відмичка відчинить замок, але сусіди можуть побачити.", "Houses are locked at night. A lockpick opens them, but neighbours may see."],
	["Кожен житель любить свої подарунки. Спитай «Розкажи про себе».", "Each villager has favourite gifts. Ask «Tell me about yourself»."],
	["Книги на полицях вчать рецептів — дочитай до кінця.", "Books on the shelves teach recipes — read to the last page."],
	["Узимку надворі холодно: зігрійся біля вогню або вдома.", "Winter is cold outside: warm up by a fire or indoors."],
	["F5 — швидке збереження, F9 — завантаження.", "F5 — quick save, F9 — quick load."],
	["Стара сокира й вудка лежать у скрині вдома. Кайло продає коваль Ормонд.", "An old axe and rod are in your chest at home. Ormond the smith sells pickaxes."],
	["Ковадло, верстак і прядка — для ремесла. Рецепти відкриваються з рівнем.", "Anvil, workbench and spinning wheel are for crafting. Recipes unlock with skill."],
	["L — лягти просто на землю: витривалість відновлюється швидше.", "L — lie down on the ground: stamina recovers faster."],
	["Кожна навичка відкриває переваги — подивися у вікні навичок (K).", "Every skill unlocks perks — see the skills window (K)."],
]

var target = ""
var progress = 0.0
var shown = 0.0
var t = 0.0
var stage = 0
var loader: ResourceInteractiveLoader
var packed: PackedScene
var inst: Node
var bar_clip: Control
var fill: TextureRect
var head: TextureRect
var fox: TextureRect
var lantern_tex: Texture
var run_tex: Texture
var root_c: Control
var bg: TextureRect
var tip: Label
var pct: Label
var done = false
const BAR_X0 = 46
const BAR_X1 = 733

static func go(scene_path: String) -> void:
	var tree = Engine.get_main_loop() as SceneTree
	var l = CanvasLayer.new()
	l.set_script(load("res://scripts/ui/loading.gd"))
	l.target = scene_path
	tree.root.add_child(l)
	var old = tree.current_scene
	if old:
		old.queue_free()

func _ready() -> void:
	layer = 60
	pause_mode = Node.PAUSE_MODE_PROCESS
	root_c = Control.new()
	root_c.anchor_right = 1
	root_c.anchor_bottom = 1
	root_c.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root_c)
	var black = ColorRect.new()
	black.color = Color(0, 0, 0)
	black.anchor_right = 1
	black.anchor_bottom = 1
	root_c.add_child(black)
	bg = TextureRect.new()
	bg.texture = load(DIR + _bg_name() + ".jpg")
	bg.expand = true
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.anchor_right = 1
	bg.anchor_bottom = 1
	root_c.add_child(bg)
	# світлячки
	var ff = CPUParticles2D.new()
	ff.amount = 26
	ff.lifetime = 5.0
	ff.preprocess = 5.0
	ff.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ff.emission_rect_extents = Vector2(640, 220)
	ff.position = Vector2(640, 470)
	ff.gravity = Vector2(0, -4)
	ff.direction = Vector2(0, -1)
	ff.spread = 180
	ff.initial_velocity = 10
	ff.initial_velocity_random = 0.8
	ff.scale_amount = 2.2
	var g = Gradient.new()
	g.set_color(0, Color(1, 0.95, 0.5, 0))
	g.set_color(1, Color(1, 0.95, 0.5, 0))
	g.add_point(0.3, Color(1, 0.95, 0.55, 0.9))
	g.add_point(0.7, Color(1, 0.9, 0.45, 0.7))
	ff.color_ramp = g
	root_c.add_child(ff)
	# рамка з прогресом
	var frame_tex: Texture = load(DIR + "frame.png")
	var box = Control.new()
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 1
	box.anchor_bottom = 1
	box.margin_left = -frame_tex.get_width() / 2
	box.margin_top = -frame_tex.get_height() - 70
	root_c.add_child(box)
	var frame = TextureRect.new()
	frame.texture = frame_tex
	box.add_child(frame)
	bar_clip = Control.new()
	bar_clip.rect_clip_content = true
	bar_clip.rect_position = Vector2(BAR_X0, 42)
	bar_clip.rect_size = Vector2(0, 51)
	box.add_child(bar_clip)
	fill = TextureRect.new()
	fill.texture = load(DIR + "fill.png")
	fill.expand = true
	fill.stretch_mode = TextureRect.STRETCH_TILE
	fill.rect_size = Vector2(BAR_X1 - BAR_X0, 51)
	bar_clip.add_child(fill)
	head = TextureRect.new()
	head.texture = load(DIR + "head.png")
	var mat = CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	head.material = mat
	box.add_child(head)
	var lant = TextureRect.new()
	lant.texture = load(DIR + "lantern.png")
	lant.rect_position = Vector2(BAR_X1 + 2, -14)
	box.add_child(lant)
	run_tex = load(DIR + "fox_run.png")
	lantern_tex = load(DIR + "fox_lantern.png")
	fox = TextureRect.new()
	fox.texture = run_tex
	box.add_child(fox)
	pct = Label.new()
	pct.align = Label.ALIGN_CENTER
	pct.rect_position = Vector2(0, frame_tex.get_height() - 4)
	pct.rect_size = Vector2(frame_tex.get_width(), 24)
	pct.add_font_override("font", UITheme.font("title", 20))
	pct.add_color_override("font_color", UITheme.GOLD)
	box.add_child(pct)
	tip = Label.new()
	tip.anchor_right = 1
	tip.anchor_top = 1
	tip.anchor_bottom = 1
	tip.margin_top = -46
	tip.align = Label.ALIGN_CENTER
	tip.add_font_override("font", UITheme.font("body", 19))
	tip.add_color_override("font_color", Color(0.98, 0.94, 0.84))
	tip.add_color_override("font_color_shadow", Color(0, 0, 0, 0.85))
	tip.add_constant_override("shadow_offset_x", 2)
	tip.add_constant_override("shadow_offset_y", 2)
	randomize()
	var tp = TIPS[randi() % TIPS.size()]
	tip.text = tp[1] if I18n.lang == "en" else I18n.gender_text(tp[0])
	root_c.add_child(tip)
	_layout()
	loader = ResourceLoader.load_interactive(target)

func _bg_name() -> String:
	var h = int(fmod(float(Game.minutes), 1440.0) / 60.0) if "minutes" in Game else 17
	if h >= 21 or h < 5:
		return "bg_night"
	if h < 11:
		return "bg_dawn"
	return "bg_dusk"

func _layout() -> void:
	var w = (BAR_X1 - BAR_X0) * shown
	bar_clip.rect_size = Vector2(w, 51)
	head.rect_position = Vector2(BAR_X0 + w - head.texture.get_width() * 0.62, 42 + 25 - head.texture.get_height() / 2)
	head.modulate = Color(1, 1, 1, 0.75 + 0.25 * sin(t * 9.0)) if shown < 0.999 else Color(1, 1, 1, 0)
	var bob = -abs(sin(t * 11.0)) * 4.0 if not done else 0.0
	var fx = BAR_X0 + w - fox.texture.get_width() * 0.75
	fox.rect_position = Vector2(fx, 30 - fox.texture.get_height() + bob)
	if not done:
		fox.rect_scale = Vector2(1, 1.0 - 0.06 * abs(cos(t * 11.0)))
	pct.text = "%d%%" % int(round(shown * 100.0))

func _process(delta: float) -> void:
	t += delta
	bg.rect_scale = Vector2(1, 1) * (1.0 + t * 0.006)
	bg.rect_pivot_offset = bg.rect_size / 2.0
	match stage:
		0:
			if loader:
				var err = loader.poll()
				var n = max(1, loader.get_stage_count())
				progress = 0.6 * float(loader.get_stage()) / n
				if err == ERR_FILE_EOF:
					packed = loader.get_resource()
					loader = null
					progress = 0.65
					stage = 1
				elif err != OK:
					push_error("loading failed: " + target)
					stage = 9
		1:
			if shown >= 0.64:
				stage = 2
		2:
			# побудова світу блокує кадр — смуга показує 65% перед цим
			inst = packed.instance()
			get_tree().root.add_child(inst)
			get_tree().current_scene = inst
			get_tree().paused = true
			progress = 1.0
			stage = 3
		3:
			if shown >= 0.999 and t >= MIN_TIME:
				done = true
				fox.texture = lantern_tex
				fox.rect_scale = Vector2(1, 1)
				stage = 4
				_finish()
	var spd = 0.9 if stage < 3 else 1.6
	shown = move_toward(shown, progress, delta * spd)
	if stage <= 1 and t < MIN_TIME:
		shown = min(shown, t / MIN_TIME * 0.6)
	_layout()

func _finish() -> void:
	yield(get_tree().create_timer(0.35, true), "timeout")
	var tw = Tween.new()
	tw.pause_mode = Node.PAUSE_MODE_PROCESS
	add_child(tw)
	tw.interpolate_property(root_c, "modulate:a", 1.0, 0.0, 0.45)
	tw.start()
	yield(tw, "tween_all_completed")
	get_tree().paused = false
	queue_free()
