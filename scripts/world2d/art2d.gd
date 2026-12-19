extends Reference
# Art2D — завантаження 2D-графіки (assets/art2d) з «піксельним» фільтром і маніфестом якорів.

const MANIFEST = "res://assets/art2d/sprites.json"
const SPR_DIR = "res://assets/art2d/sprites/"

static func manifest() -> Dictionary:
	if Engine.has_meta("art2d_manifest"):
		return Engine.get_meta("art2d_manifest")
	var f = File.new()
	var m = {}
	if f.open(MANIFEST, File.READ) == OK:
		var r = JSON.parse(f.get_as_text())
		f.close()
		if r.error == OK:
			m = r.result
	Engine.set_meta("art2d_manifest", m)
	return m

static func tex(path: String) -> Texture:
	# фільтр і міпмапи вимкнені в .import (чіткий піксель-арт)
	return load(path) as Texture

static func sprite_tex(name: String) -> Texture:
	return tex(SPR_DIR + name + ".png")

static func has(name: String) -> bool:
	return manifest().has(name)

static func anchor(name: String) -> Vector2:
	var e: Dictionary = manifest().get(name, {})
	var a = e.get("anchor", [0, 0])
	return Vector2(a[0], a[1])

static func entry(name: String) -> Dictionary:
	return manifest().get(name, {})

static func load_json(path: String):
	var f = File.new()
	if f.open(path, File.READ) != OK:
		return null
	var r = JSON.parse(f.get_as_text())
	f.close()
	return r.result if r.error == OK else null

# Спрайт з якорем на землі (position = точка стояння; YSort сортує за нею)
static func make_sprite(name: String) -> Sprite:
	var s = Sprite.new()
	s.centered = false
	set_sprite(s, name)
	return s

static func set_sprite(s: Sprite, name: String) -> void:
	s.texture = sprite_tex(name)
	var e: Dictionary = entry(name)
	var hf = int(e.get("hframes", 1))
	if s.hframes != hf:
		s.frame = 0
		s.hframes = hf
	s.offset = -anchor(name)
	s.set_meta("art", name)
	s.set_meta("sway", hf > 1)
