extends Node
# Look — зовнішність героя: зачіска (70 стилів з аркуша автора), колір волосся, головний убір.
# Збирає аркуші анімацій героя на льоту: «лисий» аркуш + волосся + убір у кожному кадрі
# (положення голови в кадрах пораховано заздалегідь: assets/art2d/look/<g>_heads.json).
# Стан зберігається (Game.register_saver). hair = -1 — рідна зачіска з аркуша героя.

signal changed

const DIR = "res://assets/art2d/look/"
const DIRS = ["down", "left", "right", "up"]
const HAIR_COUNT = 70
const COLORS = ["natural", "black", "dark", "chestnut", "red", "blonde", "ash", "white"]
const RAMPS = {
	"black": [Color8(18, 16, 20), Color8(48, 44, 52), Color8(96, 92, 104)],
	"dark": [Color8(36, 22, 16), Color8(76, 48, 34), Color8(128, 92, 70)],
	"chestnut": [Color8(58, 28, 18), Color8(122, 66, 40), Color8(186, 120, 80)],
	"red": [Color8(84, 24, 14), Color8(176, 66, 30), Color8(238, 140, 80)],
	"blonde": [Color8(120, 82, 40), Color8(206, 164, 92), Color8(250, 226, 160)],
	"ash": [Color8(64, 60, 58), Color8(132, 126, 120), Color8(196, 192, 186)],
	"white": [Color8(130, 128, 132), Color8(206, 204, 208), Color8(250, 250, 252)],
}

var hair = -1
var hair_color = "natural"
var head = ""            # id предмета-убору або ""

var _heads = {}          # gender -> json
var _index = {}          # atlas_index.json
var _atlas_img = {}      # "hair_095" -> Image
var _bald_img = {}       # "m/base" -> Image
var _cache_key = ""
var _cache = {}          # sheet key -> ImageTexture

func _ready() -> void:
	_index = _load_json(DIR + "atlas_index.json")
	Game.register_saver("look", self)
	Game.connect("inventory_changed", self, "_on_inventory")

func _load_json(p: String):
	var f = File.new()
	if f.open(p, File.READ) != OK:
		return {}
	var r = JSON.parse(f.get_as_text())
	f.close()
	return r.result if r.error == OK else {}

# ---------------------------------------------------------------- стан
func save_state() -> Dictionary:
	return {"hair": hair, "color": hair_color, "head": head}

func load_state(d: Dictionary) -> void:
	hair = int(d.get("hair", -1))
	hair_color = str(d.get("color", "natural"))
	head = str(d.get("head", ""))
	if not COLORS.has(hair_color):
		hair_color = "natural"
	if hair >= HAIR_COUNT or hair < -1:
		hair = -1
	_cache_key = ""
	emit_signal("changed")

func reset_state() -> void:
	hair = -1
	hair_color = "natural"
	head = ""
	_cache_key = ""
	emit_signal("changed")

func is_default() -> bool:
	return hair == -1 and head == ""

func set_hair(i: int) -> void:
	hair = int(clamp(i, -1, HAIR_COUNT - 1))
	emit_signal("changed")

func cycle_hair(step: int) -> void:
	var n = hair + step
	if n >= HAIR_COUNT:
		n = -1
	elif n < -1:
		n = HAIR_COUNT - 1
	set_hair(n)

func cycle_color(step: int) -> void:
	var i = (COLORS.find(hair_color) + step + COLORS.size()) % COLORS.size()
	hair_color = COLORS[i]
	emit_signal("changed")

func is_wearable(id: String) -> bool:
	return str(Data.items.get(id, {}).get("wear", "")) == "head"

func toggle_wear(id: String) -> bool:
	if not is_wearable(id):
		return false
	if head == id:
		head = ""
		Game.emit_signal("toast", I18n.t("took_off") % Data.item_name(id), str(Data.items[id].get("icon", "")))
	else:
		if not Game.has_item(id):
			return false
		head = id
		Game.emit_signal("toast", I18n.t("put_on") % Data.item_name(id), str(Data.items[id].get("icon", "")))
	emit_signal("changed")
	return true

func head_is_warm() -> bool:
	return head != "" and bool(Data.items.get(head, {}).get("warm", false))

func _on_inventory() -> void:
	if head != "" and not Game.has_item(head):
		head = ""
		emit_signal("changed")

func hat_key(id: String) -> String:
	# hat_a_6 -> "a_6"
	return str(Data.items.get(id, {}).get("look", ""))

# ---------------------------------------------------------------- збирання аркушів
func _img(path: String) -> Image:
	var t = load(path)
	if t == null:
		return null
	var im: Image = t.get_data()
	if im == null:
		return null
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	return im

func _atlas(kind: String, cl: String) -> Image:
	var k = kind + "_" + cl
	if not _atlas_img.has(k):
		_atlas_img[k] = _img(DIR + k + ".png")
	return _atlas_img[k]

func heads(g: String) -> Dictionary:
	if not _heads.has(g):
		_heads[g] = _load_json(DIR + g + "_heads.json")
	return _heads[g]

# Перефарбовує шматок волосся: яскравість пікселя -> трикольорова шкала.
func _recolor(im: Image) -> void:
	if hair_color == "natural" or not RAMPS.has(hair_color):
		return
	var r: Array = RAMPS[hair_color]
	im.lock()
	for y in range(im.get_height()):
		for x in range(im.get_width()):
			var c = im.get_pixel(x, y)
			if c.a < 0.05:
				continue
			var l = clamp((c.r * 0.3 + c.g * 0.59 + c.b * 0.11) * 1.6, 0.0, 1.0)
			var o: Color
			if l < 0.5:
				o = r[0].linear_interpolate(r[1], l * 2.0)
			else:
				o = r[1].linear_interpolate(r[2], (l - 0.5) * 2.0)
			o.a = c.a
			im.set_pixel(x, y, o)
	im.unlock()

func _piece(kind: String, id: String, cl: String, view: String, rot: int, pieces: Dictionary):
	var key = "%s|%s|%s|%s|%d" % [kind, id, cl, view, rot]
	if pieces.has(key):
		return pieces[key]
	var e = _index.get(kind, {}).get(cl, {}).get("%s|%s|%d" % [id, view, rot], null)
	var res = null
	if e != null:
		var a = _atlas(kind, cl)
		if a:
			var sub = a.get_rect(Rect2(e[0], e[1], e[2], e[3]))
			if kind == "hair":
				_recolor(sub)
			res = {"img": sub, "ox": float(e[4]), "oy": float(e[5]), "clip": float(e[6]) if e.size() > 6 else -999.0}
	pieces[key] = res
	return res

# Повертає {sheet_key: Texture} для героя статі g; порожньо — використовувати рідні аркуші.
func textures_for(g: String) -> Dictionary:
	if is_default():
		return {}
	var hk = hat_key(head) if head != "" else ""
	var ck = "%s|%d|%s|%s" % [g, hair, hair_color, hk]
	if ck == _cache_key:
		return _cache
	var H = heads(g)
	var out = {}
	var pieces = {}
	for sk in H.keys():
		var S: Dictionary = H[sk]
		var base: Image
		if hair >= 0:
			var bk = g + "/" + sk
			if not _bald_img.has(bk):
				_bald_img[bk] = _img(DIR + str(S["bald"]))
			base = _bald_img[bk]
		else:
			base = _img(_orig_path(g, sk))
		if base == null:
			continue
		var im: Image = base.duplicate()
		var fw = int(S["fw"])
		var fh = int(S["fh"])
		var hf = int(S["hf"])
		var frames: Array = S["frames"]
		for i in range(frames.size()):
			var fr: Array = frames[i]
			var r = i / hf
			var c = i % hf
			var view = DIRS[clamp(r, 0, 3)]
			var bx = c * fw + float(fr[0])
			var by = r * fh + float(fr[1])
			var cl = str(fr[2])
			var rot = int(fr[3])
			var hat = _piece("hat", hk, cl, view, rot, pieces) if hk != "" else null
			if hair >= 0:
				var hp = _piece("hair", str(hair), cl, view, rot, pieces)
				if hp != null:
					var src: Image = hp["img"]
					var cut = 0
					if hat != null and rot == 0:
						cut = int(clamp(round(hat["clip"] - hp["oy"]), 0, src.get_height()))
					if cut < src.get_height():
						im.blend_rect(src, Rect2(0, cut, src.get_width(), src.get_height() - cut), Vector2(round(bx + hp["ox"]), round(by + hp["oy"] + cut)))
			if hat != null:
				var hs: Image = hat["img"]
				im.blend_rect(hs, Rect2(0, 0, hs.get_width(), hs.get_height()), Vector2(round(bx + hat["ox"]), round(by + hat["oy"])))
		var t = ImageTexture.new()
		t.create_from_image(im, 0)
		out[sk] = t
	_cache_key = ck
	_cache = out
	return out

func _orig_path(g: String, sk: String) -> String:
	if sk == "base":
		return "res://assets/art2d/sprites/char_human_%s.png" % g
	return "res://assets/art2d/sprites/%s.png" % str(heads(g)[sk].get("png", "char_human_%s_%s" % [g, sk]))

func hair_name() -> String:
	return I18n.t("hair_original") if hair < 0 else I18n.t("hair_style") % (hair + 1)
