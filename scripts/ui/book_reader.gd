extends Control
# Читалка книг: розгорнута книга (спрайти автора), два аркуші на розворот, анімація перегортання з 20 кадрів.
# ← / → (A / D, пробіл), клік по лівій/правій половині — гортати; Tab — інша книга; Esc — закрити.
signal closed
signal other_book
signal reached_end(book_id)

const UITheme = preload("res://scripts/ui/ui_theme.gd")
const FRAMES = 20
const FPS = 24.0
const SCALE = 1.8
const FRAME_SIZE = Vector2(520, 345)
# поля аркушів у координатах кадру (ліва/права сторінка)
const PAGE_L = Rect2(66, 78, 182, 236)
const PAGE_R = Rect2(272, 78, 182, 236)

var book: Dictionary = {}
var vpages: Array = []     # віртуальні сторінки: 0 — титул, далі тексти
var spread = 0
var anim = false
var anim_t = 0.0
var anim_dir = 1
var anim_a = 0             # розворот «до» (кадр 0)
var anim_b = 0             # розворот «після» (кадр 19)
var seen_end = false
var tex = []
var pic: TextureRect
var lab_l: Label
var lab_r: Label
var num_l: Label
var num_r: Label
var hint: Label
var shade: ColorRect
var wear: TextureRect
const WEAR_POS = Vector2(60, 72)
const WEAR_SIZE = Vector2(400, 250)

func _ready() -> void:
	visible = false
	set_anchors_and_margins_preset(Control.PRESET_WIDE)
	mouse_filter = Control.MOUSE_FILTER_STOP
	pause_mode = Node.PAUSE_MODE_PROCESS
	shade = ColorRect.new()
	shade.color = Color(0.03, 0.02, 0.02, 0.72)
	shade.set_anchors_and_margins_preset(Control.PRESET_WIDE)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	for i in range(FRAMES):
		tex.append(load("res://assets/ui/book/bf%02d.png" % i))
	pic = TextureRect.new()
	pic.expand = true
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.rect_size = FRAME_SIZE * SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pic)
	wear = TextureRect.new()
	wear.texture = load("res://assets/ui/book/worn.png")
	wear.expand = true
	wear.stretch_mode = TextureRect.STRETCH_SCALE
	wear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wear.visible = false
	lab_l = _mk_label(PAGE_L, 21)
	lab_r = _mk_label(PAGE_R, 21)
	num_l = _mk_num(PAGE_L)
	num_r = _mk_num(PAGE_R)
	add_child(wear)
	hint = Label.new()
	hint.add_font_override("font", UITheme.font("body", 17))
	hint.add_color_override("font_color", Color(0.85, 0.78, 0.62))
	hint.align = Label.ALIGN_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	connect("visibility_changed", self, "_on_vis")
	get_viewport().connect("size_changed", self, "_layout")
	_layout()

func _mk_label(r: Rect2, sz: int) -> Label:
	var l = Label.new()
	l.autowrap = true
	l.align = Label.ALIGN_FILL
	l.add_font_override("font", UITheme.font("body", sz))
	l.add_color_override("font_color", Color(0.30, 0.20, 0.12))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _mk_num(r: Rect2) -> Label:
	var l = Label.new()
	l.align = Label.ALIGN_CENTER
	l.add_font_override("font", UITheme.font("caps", 15))
	l.add_color_override("font_color", Color(0.38, 0.27, 0.17))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l

func _layout() -> void:
	var vs = get_viewport_rect().size
	var o = Vector2((vs.x - FRAME_SIZE.x * SCALE) / 2.0, (vs.y - FRAME_SIZE.y * SCALE) / 2.0 - 14.0)
	pic.rect_position = o
	wear.rect_position = o + WEAR_POS * SCALE
	wear.rect_size = WEAR_SIZE * SCALE
	for pair in [[lab_l, PAGE_L], [lab_r, PAGE_R]]:
		var r: Rect2 = pair[1]
		pair[0].rect_position = o + r.position * SCALE
		pair[0].rect_size = Vector2(r.size.x * SCALE, r.size.y * SCALE - 26)
	num_l.rect_position = o + Vector2(PAGE_L.position.x, PAGE_L.end.y - 4) * SCALE - Vector2(0, 8)
	num_l.rect_size = Vector2(PAGE_L.size.x * SCALE, 22)
	num_r.rect_position = o + Vector2(PAGE_R.position.x, PAGE_R.end.y - 4) * SCALE - Vector2(0, 8)
	num_r.rect_size = Vector2(PAGE_R.size.x * SCALE, 22)
	hint.rect_position = Vector2(0, o.y + FRAME_SIZE.y * SCALE + 4)
	hint.rect_size = Vector2(vs.x, 26)

func open_book(b: Dictionary, can_switch: bool) -> void:
	book = b
	vpages = [{"title": str(b.get("title", ""))}]
	for t in b.get("pages", []):
		vpages.append({"text": str(t)})
	spread = 0
	anim = false
	seen_end = false
	wear.visible = not bool(b.get("hand", false))   # затерті старі книги; рукописні — чисті
	hint.text = I18n.t("book_hint_sw") if can_switch else I18n.t("book_hint")
	visible = true
	_show_static()
	_check_end()

func spreads() -> int:
	return int(ceil(vpages.size() / 2.0))

func _page_text(i: int) -> String:
	if i < 0 or i >= vpages.size():
		return ""
	var p = vpages[i]
	if p.has("title"):
		return "\n\n\n\n" + str(p["title"]).to_upper()
	return str(p["text"])

func _page_num(i: int) -> String:
	return "" if i <= 0 or i >= vpages.size() else str(i)

func _apply_page(lab: Label, num: Label, i: int, alpha: float) -> void:
	lab.text = _page_text(i)
	var title = i == 0
	var hand = bool(book.get("hand", false))   # щоденники, листи, нотатки — Pangolin; фоліанти й бестіарії — Kurale
	# фоліанти, гримуари, бестіарії — каліграфічний Marck Script; щоденники й листи — Pangolin
	var kind = "pangolin" if hand else "calli"
	lab.add_font_override("font", UITheme.font(kind, (30 if hand else 34) if title else (23 if hand else 24)))
	lab.align = Label.ALIGN_CENTER if title else (Label.ALIGN_LEFT if not hand else Label.ALIGN_FILL)
	# затерті старі книги: чорнило трохи блідіше, місцями ніби стерте
	lab.modulate = Color(1, 1, 1, alpha * (1.0 if hand else 0.78))
	num.text = _page_num(i)
	num.modulate.a = alpha

func _show_static() -> void:
	pic.texture = tex[0]
	_apply_page(lab_l, num_l, spread * 2, 1.0)
	_apply_page(lab_r, num_r, spread * 2 + 1, 1.0)

func _check_end() -> void:
	if not seen_end and spread * 2 + 1 >= vpages.size() - 1:
		seen_end = true
		emit_signal("reached_end", str(book.get("id", "")))

func turn(dir: int) -> void:
	if anim or not visible:
		return
	var ns = spread + dir
	if ns < 0 or ns >= spreads():
		return
	anim = true
	anim_t = 0.0
	anim_dir = dir
	if dir > 0:
		anim_a = spread
		anim_b = ns
	else:
		anim_a = ns
		anim_b = spread
	spread = ns

func _process(delta: float) -> void:
	if not visible or not anim:
		return
	anim_t += delta
	var idx = int(anim_t * FPS)
	if idx >= FRAMES - 1:
		anim = false
		_show_static()
		_check_end()
		return
	var f = idx if anim_dir > 0 else FRAMES - 1 - idx
	pic.texture = tex[f]
	var p = float(f) / float(FRAMES - 1)
	# аркуш, що летить, закриває текст: ліва сторінка — стара до p≈0.4, нова з p≈0.8; права — стара до 0.2, нова з 0.45
	if p < 0.5:
		_apply_page(lab_l, num_l, anim_a * 2, clamp((0.5 - p) * 10.0, 0.0, 1.0))
	else:
		_apply_page(lab_l, num_l, anim_b * 2, clamp((p - 0.8) * 6.0, 0.0, 1.0))
	if p < 0.3:
		_apply_page(lab_r, num_r, anim_a * 2 + 1, clamp(1.0 - p * 5.0, 0.0, 1.0))
	else:
		_apply_page(lab_r, num_r, anim_b * 2 + 1, clamp((p - 0.45) * 5.0, 0.0, 1.0))

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.scancode:
			KEY_RIGHT, KEY_D, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				turn(1)
				get_tree().set_input_as_handled()
			KEY_LEFT, KEY_A, KEY_BACKSPACE:
				turn(-1)
				get_tree().set_input_as_handled()
			KEY_TAB:
				emit_signal("other_book")
				get_tree().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == BUTTON_LEFT:
		var vs = get_viewport_rect().size
		turn(1 if event.position.x > vs.x / 2.0 else -1)
		get_tree().set_input_as_handled()

func _on_vis() -> void:
	if not visible:
		emit_signal("closed")
