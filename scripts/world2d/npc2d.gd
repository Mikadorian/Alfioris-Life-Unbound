extends Node2D
# NPC2D — розклад із data/game/npcs.json, хода дорогами між точками (spots) 2D-карти.

const Actor2D = preload("res://scripts/world2d/actor2d.gd")
const Art2D = preload("res://scripts/world2d/art2d.gd")
const Held2D = preload("res://scripts/world2d/held2d.gd")
const UITheme = preload("res://scripts/ui/ui_theme.gd")
var held: Sprite
var jitter = Vector2.ZERO
var bobber: Sprite
var bob_t = 0.0

var npc_id = ""
var data = {}
var spots = {}
var road_x = 1280.0
var road_y = 840.0
var actor
var path = []
var speed = 60.0
var current_spot = ""
var hidden_at_home = false
var talking = false
var body: StaticBody2D
var interact_node
var bubble: Label
var bubble_box: PanelContainer
var bubble_t = 0.0
var chat_cd = 0.0
var flinch_t = 0.0
var greeted_day = -1
var marker: Sprite
var marker_name = ""
var rivers = []          # смуги річок [x0,x1]: переходити їх лише мостом на східно-західній дорозі

func setup(id: String, d: Dictionary, spot_map: Dictionary, rx: float, ry: float) -> void:
	npc_id = id
	data = d
	spots = spot_map
	road_x = rx
	road_y = ry
	var sh_spr = Sprite.new()
	sh_spr.texture = Art2D.sprite_tex("shadow_small")
	sh_spr.modulate = Color(1, 1, 1, 0.5)
	sh_spr.add_to_group("blob_shadow")
	add_child(sh_spr)
	actor = Sprite.new()
	actor.set_script(Actor2D)
	add_child(actor)
	actor.setup(str(d.get("sprite", "human_m")))
	held = Sprite.new()
	held.set_script(Held2D)
	actor.add_child(held)
	held.set_item(str(d.get("held", "")))
	var hh = abs(hash(id))
	jitter = Vector2(int(hh % 29) - 14, int(hh / 29 % 17) - 8)
	bobber = Sprite.new()
	bobber.texture = Art2D.sprite_tex("bobber")
	bobber.visible = false
	add_child(bobber)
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
	marker = Sprite.new()
	marker.position = Vector2(0, -70)
	marker.scale = Vector2(0.45, 0.45)
	marker.visible = false
	broot.add_child(marker)
	body = StaticBody2D.new()
	var cs = CollisionShape2D.new()
	var c = CircleShape2D.new()
	c.radius = 7
	cs.shape = c
	cs.position = Vector2(0, -3)
	body.add_child(cs)
	add_child(body)
	teleport_to(_spot_key(_entry_for_hour(Game.hour())))

func _spot_key(entry: Dictionary) -> String:
	var s: String = entry.get("spot", "")
	if s == "home":
		return str(data.get("home_spot", "baker_home"))
	return s

# Розклад з урахуванням погоди, сезону й візитів (профіль Society): гроза — усі вдома;
# дощ — відпочинок на вулиці замінюється домом; узимку рибалка не рибалить; щодня один візит до сусіда.
func _entry_for_hour(h: int) -> Dictionary:
	var e = _base_entry(h)
	if e.empty() or e.get("hidden", false):
		return e
	if Game.weather == "storm":
		return {"spot": "home", "hidden": true, "shelter": true}
	var leisure = not e.has("work") and str(e.get("spot", "")) in ["square", "well", "market"]
	if Game.weather == "rain" and leisure:
		return {"spot": "home", "hidden": true, "shelter": true}
	if Game.season() == 3 and str(e.get("work", "")) == "fish":
		return {"spot": "market"}
	var v = Society.profile(npc_id).get("visit", {})
	if not v.empty() and int(v["hour"]) == h and Game.weather != "rain":
		return {"spot": str(v["spot"]), "visit": true}
	return e

func _base_entry(h: int) -> Dictionary:
	for e in data.get("schedule", []):
		var a = int(e["from"])
		var b = int(e["to"])
		if a < b:
			if h >= a and h < b:
				return e
		else:
			if h >= a or h < b:
				return e
	return {}

func teleport_to(spot: String) -> void:
	if not spots.has(spot):
		return
	current_spot = spot
	position = spots[spot] + jitter
	path = []
	_apply_hidden()

func _apply_hidden() -> void:
	var e = _entry_for_hour(Game.hour())
	hidden_at_home = e.get("hidden", false) and path.empty() and current_spot == _spot_key(e)
	visible = not hidden_at_home
	body.get_child(0).disabled = hidden_at_home
	if interact_node:
		interact_node.enabled = not hidden_at_home

func on_hour(h: int) -> void:
	var target = _spot_key(_entry_for_hour(h))
	if target == "" or target == current_spot or not spots.has(target):
		_apply_hidden()
		return
	go_to(target)

# Найближча точка на одній з двох доріг (вертикальна x=road_x або горизонтальна y=road_y)
func _road_point(p: Vector2) -> Vector2:
	if abs(p.x - road_x) < abs(p.y - road_y):
		return Vector2(road_x + clamp(p.x - road_x, -18, 18), p.y)
	return Vector2(p.x, road_y + clamp(p.y - road_y, -18, 18))

func go_to(target: String) -> void:
	var a: Vector2 = position
	var b: Vector2 = spots[target]
	var ra = _road_point(a)
	var rb = _road_point(b)
	path = [ra]
	var a_ew = abs(ra.y - road_y) <= 18.5 and abs(ra.x - road_x) > 18.5
	var b_ew = abs(rb.y - road_y) <= 18.5 and abs(rb.x - road_x) > 18.5
	if a_ew != b_ew:
		path.append(Vector2(road_x, road_y))
	elif a_ew and b_ew == false:
		pass
	path.append(rb)
	path.append(b + jitter)
	path = _route_bridges(a, path)
	current_spot = target
	visible = true
	body.get_child(0).disabled = false
	if interact_node:
		interact_node.enabled = true

func _zone(x: float) -> int:
	var z = 0
	for r in rivers:
		if x > (float(r[0]) + float(r[1])) / 2.0:
			z += 1
	return z

# Не ходити по воді: між берегами через річку — тільки через міст (дорога y = road_y)
func _route_bridges(start: Vector2, pts: Array) -> Array:
	if rivers.empty():
		return pts
	var out = []
	var cur = start
	for p in pts:
		if _zone(cur.x) != _zone(p.x):
			out.append(Vector2(cur.x, road_y))
			out.append(Vector2(p.x, road_y))
		out.append(p)
		cur = p
	return out

func _work_entry() -> Dictionary:
	var e = _entry_for_hour(Game.hour())
	if path.empty() and current_spot == _spot_key(e):
		return e
	return {}

func _physics_process(delta: float) -> void:
	var we = _work_entry() if not talking else {}
	held.working = we.get("work", "") in ["hammer", "gather"]
	if we.has("face") and not talking:
		actor.face_vector(Vector2(we["face"][0], we["face"][1]))
	# рибалка: поплавок у воді перед ним
	bobber.visible = we.get("work", "") == "fish" and visible and Game.season() != 3
	if bobber.visible:
		bob_t += delta
		bobber.position = Vector2(44, -2 + (3.0 if fmod(bob_t, 6.0) > 5.2 else sin(bob_t * 2.0)))
	held.tick(delta, str(actor.meta["directions"][actor.facing]))
	if talking or path.empty():
		actor.animate(delta, false)
		return
	var tgt: Vector2 = path[0]
	var d = tgt - position
	if d.length() < 2.0:
		path.pop_front()
		if path.empty():
			_apply_hidden()
			actor.set_facing_index(0)
		return
	var step: Vector2 = d.normalized() * min(speed * delta, d.length())
	position += step
	actor.face_vector(step)
	actor.animate(delta, true)

func say(text: String, secs := 3.0, lift := 0.0) -> void:
	if text == "" or not visible:
		return
	bubble.text = text
	bubble_box.rect_size = Vector2.ZERO
	bubble_box.visible = true
	bubble.visible = true
	var sz = bubble_box.get_combined_minimum_size()
	bubble_box.rect_position = Vector2(-sz.x / 2.0, -74.0 - sz.y - lift)
	bubble_t = secs

func flinch(dir: Vector2) -> void:
	flinch_t = 0.25
	actor.modulate = Color(1, 0.6, 0.6)
	position += dir.normalized() * 4.0

func _process(delta: float) -> void:
	if bubble_t > 0.0:
		bubble_t -= delta
		if bubble_t <= 0.0:
			bubble.visible = false
			bubble_box.visible = false
	if chat_cd > 0.0:
		chat_cd -= delta
	if marker_name != "":
		marker.position.y = -70 + sin(OS.get_ticks_msec() / 250.0) * 2.5
		marker.visible = visible and not bubble_box.visible
	if flinch_t > 0.0:
		flinch_t -= delta
		if flinch_t <= 0.0:
			actor.modulate = Color(1, 1, 1)

func set_marker(icon: String) -> void:
	if icon == marker_name:
		return
	marker_name = icon
	marker.visible = icon != ""
	if icon != "":
		marker.texture = Data.load_icon(icon)

func is_idle() -> bool:
	return visible and path.empty() and not talking

func face_towards(p: Vector2) -> void:
	actor.face_vector(p - position)
	actor.animate(0, false)
