extends Sprite
# Actor2D — анімований персонаж з аркуша (assets/art2d/sprites/char_<name>.png + .json):
# 4 напрямки (down, left, right, up), анімації idle/walk.

const Art2D = preload("res://scripts/world2d/art2d.gd")

var meta = {}
var facing = 0          # індекс у meta.directions
var anim = "idle"
var frame_t = 0.0
var cur_frame = 0
var base = {}           # основний аркуш (texture/hframes/vframes/offset)
var sheets = {}         # додаткові аркуші анімацій (attack…)
var one_shot = ""       # анімація, що грає один раз (атака)
var one_shot_done = true
var hold_anim = ""       # поза, що тримається (сидіння)

signal one_shot_frame(anim, frame)
signal one_shot_finished(anim)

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
	base = {"texture": texture, "hframes": hframes, "vframes": vframes, "offset": offset}
	sheets = {}
	for k in meta.get("sheets", {}).keys():
		var sd: Dictionary = meta["sheets"][k]
		var t = Art2D.tex("res://assets/art2d/sprites/%s.png" % sd["png"])
		if t:
			var an = sd.get("anchor", a)
			sheets[k] = {"texture": t, "hframes": int(sd["hframes"]), "vframes": int(sd["vframes"]), "offset": Vector2(-an[0], -an[1])}
	_apply()

var _orig_tex = {}

# Підміна текстур (зовнішність героя): d = {"base": Texture, "<sheet>": Texture}; порожньо — рідні.
func set_textures(d: Dictionary) -> void:
	if _orig_tex.empty():
		_orig_tex["base"] = base.get("texture")
		for k in sheets.keys():
			_orig_tex[k] = sheets[k]["texture"]
	var bt = d.get("base", _orig_tex.get("base"))
	if bt:
		base["texture"] = bt
	for k in sheets.keys():
		var t = d.get(k, _orig_tex.get(k))
		if t:
			sheets[k]["texture"] = t
	texture = null
	_apply()

func has_anim(name: String) -> bool:
	return meta.get("animations", {}).has(name) and (not meta["animations"][name].has("sheet") or sheets.has(meta["animations"][name]["sheet"]))

func play_once(name: String) -> bool:
	if not has_anim(name):
		return false
	anim = name
	one_shot = name
	one_shot_done = false
	frame_t = 0.0
	cur_frame = 0
	_apply()
	emit_signal("one_shot_frame", name, 0)
	return true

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
	if not one_shot_done:
		var od: Dictionary = meta["animations"][one_shot]
		var prev = cur_frame
		frame_t += delta * float(od.get("fps", 12))
		cur_frame = int(frame_t)
		if cur_frame >= int(od.get("frames", 1)):
			one_shot_done = true
			var n = one_shot
			one_shot = ""
			anim = ""
			emit_signal("one_shot_finished", n)
		else:
			if cur_frame != prev:
				emit_signal("one_shot_frame", one_shot, cur_frame)
			_apply()
			return
	var a = "walk" if moving else "idle"
	if hold_anim != "" and has_anim(hold_anim):
		a = hold_anim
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
	var sh: Dictionary = sheets.get(ad.get("sheet", ""), base)
	if not sh.empty() and texture != sh["texture"] and sh["texture"] != null:
		texture = sh["texture"]
		hframes = sh["hframes"]
		vframes = sh["vframes"]
		offset = sh["offset"]
	var row = facing + int(ad.get("block", 0)) * meta["directions"].size()
	row = int(clamp(row, 0, vframes - 1))
	frame = int(clamp(row * hframes + int(ad.get("start", 0)) + cur_frame, 0, hframes * vframes - 1))
