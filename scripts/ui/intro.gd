extends Control
# Intro — заставка при запуску: логотип автора (Mikadorian) з'являється «пікселями» від центру,
# по ньому пробігає відблиск, звучить дзвіночок; потім лого розсипається іскрами — і головне меню.
# Будь-яка клавіша / клік — пропустити.

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const LOGO = "res://assets/intro/mikadorian_logo.png"
const SOUND = "res://assets/intro/intro_chime.ogg"
const NEXT_SCENE = "res://scenes/main_menu.tscn"

export var auto_next := true     # false — для автотестів (не перемикати сцену)

var logo: TextureRect
var glow: TextureRect
var caption: Label
var mat: ShaderMaterial
var sparks_gold: CPUParticles2D
var sparks_green: CPUParticles2D
var player: AudioStreamPlayer
var t = 0.0
var leaving = false
var leave_t = 0.0
var leave_from = 1.0
var finished = false
const T_IN0 = 0.35
const T_IN1 = 1.9
const T_OUT0 = 4.0
const T_OUT1 = 5.0
const T_END = 5.4

func _ready() -> void:
	anchor_right = 1
	anchor_bottom = 1
	var bg = ColorRect.new()
	bg.color = Color(0.016, 0.014, 0.012)
	bg.anchor_right = 1
	bg.anchor_bottom = 1
	add_child(bg)
	var tex: Texture = load(LOGO)
	# м'яке сяйво позаду (адитивна копія, трохи більша)
	glow = TextureRect.new()
	glow.texture = tex
	glow.expand = true
	glow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var gm = CanvasItemMaterial.new()
	gm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = gm
	glow.modulate = Color(1, 1, 1, 0)
	add_child(glow)
	logo = TextureRect.new()
	logo.texture = tex
	logo.expand = true
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/intro_logo.shader")
	mat.set_shader_param("reveal", 0.0)
	logo.material = mat
	add_child(logo)
	caption = Label.new()
	caption.text = "представляє" if I18n.lang == "uk" else "presents"
	caption.align = Label.ALIGN_CENTER
	caption.anchor_right = 1
	var f = DynamicFont.new()
	f.font_data = load("res://assets/fonts/AlegreyaSC-Regular.ttf") if ResourceLoader.exists("res://assets/fonts/AlegreyaSC-Regular.ttf") else null
	if f.font_data:
		f.size = 26
		f.extra_spacing_char = 6
		caption.add_font_override("font", f)
	caption.add_color_override("font_color", Color(0.93, 0.8, 0.55))
	caption.modulate = Color(1, 1, 1, 0)
	add_child(caption)
	sparks_gold = _sparks(Color(1.0, 0.78, 0.3))
	sparks_green = _sparks(Color(0.3, 0.95, 0.55))
	player = AudioStreamPlayer.new()
	if ResourceLoader.exists(SOUND):
		player.stream = load(SOUND)
		player.volume_db = -4.0
	add_child(player)
	get_viewport().connect("size_changed", self, "_layout")
	_layout()

func _sparks(col: Color) -> CPUParticles2D:
	var p = CPUParticles2D.new()
	var img = Image.new()
	img.create(3, 3, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	var it = ImageTexture.new()
	it.create_from_image(img, 0)
	p.texture = it
	p.amount = 40
	p.lifetime = 2.6
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.direction = Vector2(0, -1)
	p.spread = 40
	p.gravity = Vector2(0, -12)
	p.initial_velocity = 28
	p.initial_velocity_random = 0.6
	p.scale_amount = 1.0
	p.scale_amount_random = 0.8
	var g = Gradient.new()
	g.offsets = PoolRealArray([0.0, 0.2, 0.7, 1.0])
	g.colors = PoolColorArray([Color(col.r, col.g, col.b, 0), col, Color(col.r, col.g, col.b, 0.8), Color(col.r, col.g, col.b, 0)])
	p.color_ramp = g
	var m = CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = m
	p.emitting = false
	add_child(p)
	return p

func _layout() -> void:
	var vs = get_viewport_rect().size
	var w = min(vs.x * 0.62, vs.y * 0.62 * 1.776)
	var h = w / 1.776
	var pos = Vector2((vs.x - w) / 2, (vs.y - h) / 2 - vs.y * 0.04)
	logo.rect_position = pos
	logo.rect_size = Vector2(w, h)
	glow.rect_size = Vector2(w, h) * 1.04
	glow.rect_position = pos - Vector2(w, h) * 0.02
	logo.rect_pivot_offset = Vector2(w, h) / 2
	glow.rect_pivot_offset = glow.rect_size / 2
	caption.rect_position = Vector2(0, pos.y + h + vs.y * 0.015)
	caption.rect_size = Vector2(vs.x, 40)
	for p in [sparks_gold, sparks_green]:
		p.position = pos + Vector2(w, h) / 2
		p.emission_rect_extents = Vector2(w * 0.42, h * 0.3)

func _input(event: InputEvent) -> void:
	if leaving or finished:
		return
	var skip = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventJoypadButton and event.pressed)
	if skip and t > 0.15:
		skip_intro()
		get_tree().set_input_as_handled()

func skip_intro() -> void:
	if t < T_OUT0:
		leaving = true
		leave_t = 0.0
		leave_from = _ease(clamp((t - T_IN0) / (T_IN1 - T_IN0), 0.0, 1.0))

func _process(delta: float) -> void:
	if finished:
		return
	t += delta
	if t >= T_IN0 and not player.playing and player.stream and t < T_IN0 + 0.2:
		player.play()
	if leaving:
		leave_t += delta
		_apply_out(clamp(leave_t / 0.45, 0.0, 1.0), true)
		if leave_t > 0.6:
			_finish()
		return
	# поява
	var a_in = _ease(clamp((t - T_IN0) / (T_IN1 - T_IN0), 0.0, 1.0))
	var a_out = clamp((t - T_OUT0) / (T_OUT1 - T_OUT0), 0.0, 1.0)
	if t < T_OUT0:
		mat.set_shader_param("reveal", a_in)
		mat.set_shader_param("edge_color", Color(1.0, 0.82, 0.35))
		var sc = lerp(0.9, 1.0, a_in)
		logo.rect_scale = Vector2(sc, sc)
		glow.rect_scale = Vector2(sc, sc) * 1.0
		# спалах сяйва в кінці появи, далі легке «дихання»
		var pulse = exp(-pow((t - T_IN1) * 2.2, 2.0)) * 0.55 + 0.12 * a_in * (0.5 + 0.5 * sin(t * 2.4))
		glow.modulate = Color(1, 1, 1, pulse)
		mat.set_shader_param("shine_pos", lerp(-0.6, 1.9, clamp((t - 1.7) / 1.1, 0.0, 1.0)))
		caption.modulate.a = clamp((t - 2.1) / 0.6, 0.0, 1.0)
		caption.rect_position.x = (1.0 - caption.modulate.a) * 12.0
		var on = t > T_IN0 + 0.4
		sparks_gold.emitting = on
		sparks_green.emitting = on
	else:
		_apply_out(a_out, false)
	if t >= T_END:
		_finish()

func _apply_out(k: float, fast: bool) -> void:
	# зникнення: лого розсипається від країв до центру, з зеленим краєм, легке збільшення
	var r = (1.0 - _ease(k)) * (leave_from if fast else 1.0)
	mat.set_shader_param("reveal", r)
	mat.set_shader_param("edge_color", Color(0.35, 1.0, 0.6))
	var sc = 1.0 + 0.06 * k
	logo.rect_scale = Vector2(sc, sc)
	glow.rect_scale = Vector2(sc, sc)
	glow.modulate.a = 0.25 * (1.0 - k)
	caption.modulate.a = min(caption.modulate.a, 1.0 - k * 1.6)
	if k > 0.02 and k < 0.6:
		sparks_gold.initial_velocity = 70
		sparks_green.initial_velocity = 70
	sparks_gold.emitting = k < 0.7
	sparks_green.emitting = k < 0.7

func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)

func _finish() -> void:
	if finished:
		return
	finished = true
	if auto_next:
		get_tree().change_scene(NEXT_SCENE)
