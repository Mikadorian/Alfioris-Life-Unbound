extends Node2D
# Kid2D — дитина в селі (v1.2): удень бігає біля дому, по обіді грається біля криниці, увечері вдома.
# Без зіткнень і без розкладу NPC: лише малий радіус блукання навколо точки (дорога перед домом).
# На аркуші в дітей один кадр на напрямок — «хода» в Actor2D це підстрибування на 1 px.

const Actor2D = preload("res://scripts/world2d/actor2d.gd")
const Art2D = preload("res://scripts/world2d/art2d.gd")
const UITheme = preload("res://scripts/ui/ui_theme.gd")

var kid_id = ""
var data = {}
var spots = {}
var actor
var anchor = Vector2.ZERO
var target = Vector2.ZERO
var wait_t = 0.0
var speed = 42.0
var radius = 46.0
var bubble: Label
var bubble_box: PanelContainer
var bubble_t = 0.0
var chat_cd = 0.0
var interact_node
var crawl = false       # немовля в хаті

func setup(id: String, d: Dictionary, spot_map: Dictionary) -> void:
	kid_id = id
	data = d
	spots = spot_map
	var sh = Sprite.new()
	sh.texture = Art2D.sprite_tex("shadow_small")
	sh.modulate = Color(1, 1, 1, 0.45)
	sh.scale = Vector2(0.7, 0.7)
	sh.set_meta("base_scale", Vector2(0.7, 0.7))
	sh.add_to_group("blob_shadow")
	add_child(sh)
	actor = Sprite.new()
	actor.set_script(Actor2D)
	add_child(actor)
	actor.setup(str(d.get("sprite", "kid_0")))
	bubble = Label.new()
	bubble.align = Label.ALIGN_CENTER
	bubble.add_font_override("font", UITheme.font("body", 13))
	bubble.add_color_override("font_color", Color(0.18, 0.12, 0.08))
	bubble_box = PanelContainer.new()
	bubble_box.add_stylebox_override("panel", UITheme.flat(Color(0.98, 0.94, 0.84, 0.94), Color(0.45, 0.32, 0.2), 1, 6, 4))
	bubble_box.add_child(bubble)
	bubble_box.visible = false
	var broot = Node2D.new()
	broot.z_index = 60
	broot.z_as_relative = false
	add_child(broot)
	broot.add_child(bubble_box)
	var h = int(abs(hash(id)))
	speed = 36.0 + float(h % 14)
	if crawl:
		speed = 10.0
		radius = float(d.get("range", 80))
	update_place(true)

func display_name() -> String:
	return str(data.get("name_en", "")) if I18n.lang == "en" else str(data.get("name", ""))

func home_point() -> Vector2:
	var s = spots.get(str(data.get("home", "")), null)
	return Vector2(s[0], s[1]) + Vector2(0, 18) if s != null else position

# Де дитина зараз: 8–19 надворі (13–17 біля криниці), інакше вдома (сховано). У дощ і бурю — вдома.
func update_place(jump := false) -> void:
	if crawl:
		return
	var h = Game.hour()
	var w = str(Game.weather)
	var out = h >= 8 and h < 19 and not (w in ["storm"])
	visible = out
	if interact_node:
		interact_node.enabled = out
	if not out:
		return
	var a = home_point()
	if h >= 13 and h < 17 and spots.has(str(data.get("play_spot", "well"))):
		var p = spots[str(data.get("play_spot", "well"))]
		var k = int(abs(hash(kid_id))) % 6
		a = Vector2(p[0], p[1]) + Vector2(cos(k * 1.05), sin(k * 1.05)) * 34.0 + Vector2(0, 30)
	if a.distance_to(anchor) > 1.0:
		anchor = a
		if jump or position.distance_to(anchor) > 400.0:
			position = anchor
		target = anchor

func say(text: String, secs := 3.0) -> void:
	if text == "" or not visible:
		return
	bubble.text = text
	bubble_box.rect_size = Vector2.ZERO
	bubble_box.visible = true
	bubble.visible = true
	var sz = bubble_box.get_combined_minimum_size()
	bubble_box.rect_position = Vector2(-sz.x / 2.0, -52.0 - sz.y)
	bubble_t = secs

func line() -> String:
	var src: Array = data.get("lines", [])
	var w = str(Game.weather)
	if w in ["rain", "storm"] and not data.get("lines_rain", []).empty() and randf() < 0.5:
		src = data["lines_rain"]
	elif Game.season() == 3 and not data.get("lines_winter", []).empty() and randf() < 0.5:
		src = data["lines_winter"]
	if src.empty():
		return ""
	var l: Array = src[randi() % src.size()]
	return I18n.gender_text(str(l[1] if I18n.lang == "en" and l.size() > 1 else l[0]))

func _process(delta: float) -> void:
	if bubble_t > 0.0:
		bubble_t -= delta
		if bubble_t <= 0.0:
			bubble_box.visible = false
	if chat_cd > 0.0:
		chat_cd -= delta
	if not visible:
		return
	var moving = false
	if wait_t > 0.0:
		wait_t -= delta
	else:
		var d = target - position
		if d.length() < 2.0:
			wait_t = rand_range(0.8, 3.0) if not crawl else rand_range(1.5, 4.0)
			var ang = rand_range(0.0, TAU)
			target = anchor + Vector2(cos(ang), sin(ang) * (0.0 if crawl else 0.6)) * rand_range(8.0, radius)
		else:
			position += d.normalized() * min(d.length(), speed * delta)
			actor.face_vector(d)
			moving = true
	actor.animate(delta, moving, 1.4 if not crawl else 1.0)
