extends Sprite
# Actor2D — анімований персонаж з аркуша (assets/art2d/sprites/char_<name>.png + .json):
# 4 напрямки (down, left, right, up), анімації idle/walk.

const Art2D = preload("res://scripts/world2d/art2d.gd")

var meta = {}
var facing = 0          # індекс у meta.directions
var anim = "idle"
var frame_t = 0.0
var cur_frame = 0

func setup(char_name: String) -> void:
	meta = Art2D.load_json("res://assets/art2d/sprites/char_%s.json" % char_name)
	if meta == null:
		meta = {"directions": ["down", "left", "right", "up"], "hframes": 5, "vframes": 4,
			"animations": {"idle": {"block": 0, "start": 0, "frames": 1, "fps": 4}, "walk": {"block": 0, "start": 1, "frames": 4, "fps": 8}}, "anchor": [11, 60]}
	texture = Art2D.tex("res://assets/art2d/sprites/char_%s.png" % char_name)
	hframes = int(meta["hframes"])
	vframes = int(meta["vframes"])
	centered = false
	var a = meta.get("anchor", [11, 60])
	offset = Vector2(-a[0], -a[1])
	_apply()

func dir_index(name: String) -> int:
	return int(max(0, meta["directions"].find(name)))

func face_vector(v: Vector2) -> void:
	if v.length() < 0.01:
		return
	var n = "down"
	if abs(v.x) > abs(v.y) * 1.1:
		n = "right" if v.x > 0 else "left"
	else:
		n = "down" if v.y > 0 else "up"
	facing = dir_index(n)

func set_facing_index(i: int) -> void:
	facing = int(clamp(i, 0, meta["directions"].size() - 1))
	_apply()

func animate(delta: float, moving: bool, speed_mul := 1.0) -> void:
	var a = "walk" if moving else "idle"
	if a != anim:
		anim = a
		frame_t = 0.0
		cur_frame = 0
	var ad: Dictionary = meta["animations"].get(anim, {"start": 0, "frames": 1, "fps": 4})
	frame_t += delta * float(ad.get("fps", 8)) * speed_mul
	cur_frame = int(frame_t) % int(max(1, ad.get("frames", 1)))
	_apply()

func _apply() -> void:
	if meta.empty():
		return
	var ad: Dictionary = meta["animations"].get(anim, {"start": 0, "frames": 1})
	var row = facing + int(ad.get("block", 0)) * meta["directions"].size()
	row = int(clamp(row, 0, vframes - 1))
	frame = int(clamp(row * hframes + int(ad.get("start", 0)) + cur_frame, 0, hframes * vframes - 1))
