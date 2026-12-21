extends Reference
# UITheme — спільна тема інтерфейсу: темна бронза, старе золото, пергамент (документ 03, розділ UI).

const GOLD = Color(0.86, 0.72, 0.42)
const GOLD_DIM = Color(0.6, 0.48, 0.26)
const INK = Color(0.93, 0.89, 0.8)
const PANEL = Color(0.09, 0.08, 0.075, 0.92)
const NAVY = Color(0.1, 0.12, 0.17, 0.95)

static func _c() -> Dictionary:
	if not Engine.has_meta("ui_cache"):
		Engine.set_meta("ui_cache", {})
	return Engine.get_meta("ui_cache")

static func font(kind: String, size: int) -> DynamicFont:
	var key = "%s_%d" % [kind, size]
	var _cache = _c()
	if _cache.has(key):
		return _cache[key]
	var f = DynamicFont.new()
	var path = "res://assets/fonts/Alegreya-Regular.ttf"
	if kind == "title":
		path = "res://assets/fonts/AlegreyaSC-Bold.ttf"
	elif kind == "kurale":
		path = "res://assets/fonts/Kurale-Regular.ttf"
	elif kind == "calli":
		path = "res://assets/fonts/MarckScript-Regular.ttf"
	elif kind == "pangolin":
		path = "res://assets/fonts/Pangolin-Regular.ttf"
	elif kind == "caps":
		path = "res://assets/fonts/AlegreyaSC-Regular.ttf"
	f.font_data = load(path)
	f.size = size
	f.use_filter = true
	f.use_mipmaps = false
	_cache[key] = f
	return f

static func panel_style(kind := "dark") -> StyleBox:
	var sb = StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/icons/panel_dark.png" if kind == "dark" else "res://assets/ui/icons/panel_parchment.png")
	sb.margin_left = 14
	sb.margin_right = 14
	sb.margin_top = 14
	sb.margin_bottom = 14
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb

static func flat(bg: Color, border: Color, bw := 2, radius := 4, pad := 8) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad * 0.6
	sb.content_margin_bottom = pad * 0.6
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 3
	return sb

static func build() -> Theme:
	var _cache = _c()
	if _cache.has("theme"):
		return _cache["theme"]
	var t = Theme.new()
	t.default_font = font("body", 20)
	# кнопки як на референсі меню: темно-синій фон, золота рамка
	t.set_stylebox("normal", "Button", flat(NAVY, GOLD_DIM, 2, 6, 14))
	t.set_stylebox("hover", "Button", flat(Color(0.16, 0.17, 0.22, 0.97), GOLD, 2, 6, 14))
	t.set_stylebox("pressed", "Button", flat(Color(0.22, 0.18, 0.12, 0.97), GOLD, 2, 6, 14))
	t.set_stylebox("disabled", "Button", flat(Color(0.1, 0.1, 0.12, 0.7), Color(0.35, 0.3, 0.22), 2, 6, 14))
	t.set_stylebox("focus", "Button", flat(Color(0, 0, 0, 0), GOLD, 2, 6, 14))
	t.set_color("font_color", "Button", INK)
	t.set_color("font_color_hover", "Button", Color(1, 0.95, 0.8))
	t.set_color("font_color_pressed", "Button", GOLD)
	t.set_color("font_color_disabled", "Button", Color(0.5, 0.48, 0.44))
	t.set_font("font", "Button", font("caps", 22))
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("panel", "Panel", panel_style())
	t.set_stylebox("panel", "PanelContainer", panel_style())
	t.set_stylebox("normal", "LineEdit", flat(Color(0.06, 0.06, 0.07, 0.95), GOLD_DIM, 1, 3, 8))
	t.set_color("font_color", "LineEdit", INK)
	t.set_stylebox("normal", "OptionButton", flat(NAVY, GOLD_DIM, 2, 4, 10))
	t.set_stylebox("hover", "OptionButton", flat(Color(0.16, 0.17, 0.22, 0.97), GOLD, 2, 4, 10))
	t.set_stylebox("pressed", "OptionButton", flat(NAVY, GOLD, 2, 4, 10))
	t.set_stylebox("focus", "OptionButton", flat(Color(0, 0, 0, 0), GOLD, 2, 4, 10))
	t.set_color("font_color", "OptionButton", INK)
	t.set_font("font", "OptionButton", font("body", 19))
	t.set_stylebox("panel", "PopupMenu", flat(Color(0.08, 0.08, 0.1, 0.98), GOLD_DIM, 2, 4, 8))
	t.set_font("font", "PopupMenu", font("body", 19))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_color", "CheckBox", INK)
	t.set_color("font_color_hover", "CheckBox", Color(1, 0.95, 0.8))
	t.set_color("font_color_pressed", "CheckBox", GOLD)
	t.set_font("font", "CheckBox", font("body", 19))
	t.set_stylebox("slider", "HSlider", flat(Color(0.05, 0.05, 0.06), GOLD_DIM, 1, 3, 2))
	t.set_stylebox("grabber_area", "HSlider", flat(GOLD_DIM, GOLD_DIM, 1, 3, 2))
	t.set_stylebox("panel", "TooltipPanel", flat(Color(0.08, 0.08, 0.1, 0.97), GOLD_DIM, 1, 3, 6))
	_cache["theme"] = t
	return t

static func label(text: String, size := 20, kind := "body", color := INK) -> Label:
	var l = Label.new()
	l.text = text
	l.add_font_override("font", font(kind, size))
	l.add_color_override("font_color", color)
	l.add_color_override("font_color_shadow", Color(0, 0, 0, 0.6))
	l.add_constant_override("shadow_offset_x", 1)
	l.add_constant_override("shadow_offset_y", 1)
	return l

static func icon_rect(tex: Texture, size: Vector2) -> TextureRect:
	var r = TextureRect.new()
	r.texture = tex
	r.expand = true
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.rect_min_size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func bar(color: Color, w := 130.0, h := 10.0) -> ProgressBar:
	var b = ProgressBar.new()
	b.rect_min_size = Vector2(w, h)
	b.percent_visible = false
	b.max_value = 100
	b.add_stylebox_override("bg", flat(Color(0.05, 0.04, 0.04, 0.9), Color(0.3, 0.25, 0.18), 1, 3, 0))
	b.add_stylebox_override("fg", flat(color, color.darkened(0.3), 1, 3, 0))
	return b
