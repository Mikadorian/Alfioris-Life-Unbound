extends Sprite
# Held2D — предмет у руці (ГГ і НПС): спрайт з assets/art2d/held, повертається й віддзеркалюється
# за напрямком погляду; при ударі робить помах. Ручка — нижній лівий кут картинки.

var item = ""
var swing = -1.0          # -1 — немає помаху, 0..1 — фаза
var work_t = 0.0
var working = false       # НПС працює (періодичний помах)

func set_item(id: String) -> void:
	item = id
	var nm = id
	if Data.items.has(id):
		nm = str(Data.items[id].get("held", Data.items[id].get("icon", id)))
	var p = "res://assets/art2d/held/%s.png" % nm
	if id == "" or not ResourceLoader.exists(p):
		texture = null
		visible = false
		return
	texture = load(p)
	centered = false
	visible = true

func start_swing() -> void:
	swing = 0.0

func tick(delta: float, facing: String, speed := 4.5) -> void:
	if texture == null:
		return
	var rot = -18.0
	if swing >= 0.0:
		swing += delta * speed
		var k = clamp(swing, 0.0, 1.0)
		rot = lerp(-75.0, 45.0, k * k * (3.0 - 2.0 * k))
		if swing >= 1.0:
			swing = -1.0
	elif working:
		work_t += delta
		var ph = fmod(work_t, 1.4)
		if ph < 0.35:
			rot = lerp(-60.0, 35.0, ph / 0.35)
		elif ph < 0.6:
			rot = 35.0
		else:
			rot = lerp(35.0, -18.0, (ph - 0.6) / 0.8)
	show_behind_parent = facing == "up"
	match facing:
		"left":
			flip_h = true
			position = Vector2(-6, -22)
			offset = Vector2(-27, -27)
			rotation_degrees = -rot
		"up":
			flip_h = false
			position = Vector2(-7, -25)
			offset = Vector2(-3, -27)
			rotation_degrees = rot - 10.0
		"down":
			flip_h = false
			position = Vector2(8, -20)
			offset = Vector2(-3, -27)
			rotation_degrees = rot + 15.0
		_:
			flip_h = false
			position = Vector2(6, -22)
			offset = Vector2(-3, -27)
			rotation_degrees = rot
