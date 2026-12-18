extends Spatial
# SpriteActor — 2D-персонаж у 3D-світі (HD-2D), керований даними.
#
# Кожен аркуш має поруч JSON з тим самим ім'ям (assets/sprites/<name>.json):
# {
#   "directions": ["down","left","right","up"]        — 4 або 8 напрямків (down, down_left, left, up_left, up, up_right, right, down_right)
#   "hframes": 5, "vframes": 4,                        — сітка аркуша
#   "animations": { "idle": {"block":0,"start":0,"frames":1,"fps":4,"loop":true},
#                   "walk": {"block":0,"start":1,"frames":4,"fps":8,"loop":true} }
# }
# block — номер вертикального блоку (блок = по рядку на кожен напрямок), start — перший стовпець.
# Анімації, яких немає в аркуші, беруть запасну (FALLBACK), тож нові анімації з генератора
# додаються лише JSON-ом, без змін коду.
#
# Шари (модульний одяг): add_layer("res://.../cloak.png") — аркуш із ТІЄЮ САМОЮ сіткою, кадрами
# і точкою опори; кадр шару завжди збігається з кадром тіла.

const FALLBACK = {"run": "walk", "sprint": "run", "gather": "idle", "craft": "idle", "read": "idle",
	"sit": "idle", "fish": "idle", "attack": "idle", "hit": "idle", "death": "idle"}
const DIRS8 = ["down", "down_left", "left", "up_left", "up", "up_right", "right", "down_right"]
const DIRS4 = ["down", "left", "right", "up"]
enum Dir { DOWN, LEFT, RIGHT, UP }

var sprite: Sprite3D
var shadow: MeshInstance
var ghost: Sprite3D
var layers = []
var meta = {}
var directions = ["down", "left", "right", "up"]
var facing = Dir.DOWN          # індекс у DIRS4 (для збереження гри)
var facing_name = "down"
var anim = "idle"
var anim_time = 0.0
var moving = false
var light_tint = Color(1, 1, 1)
var speed_mul = 1.0

static func shadow_mesh() -> Mesh:
	var m = QuadMesh.new()
	m.size = Vector2(0.9, 0.55)
	return m

static func shadow_material() -> SpatialMaterial:
	var img = Image.new()
	img.create(32, 32, false, Image.FORMAT_RGBA8)
	img.lock()
	for y in range(32):
		for x in range(32):
			var d = Vector2(x - 15.5, y - 15.5).length() / 15.5
			img.set_pixel(x, y, Color(0, 0, 0, clamp(0.55 * (1.0 - d * d), 0.0, 1.0)))
	img.unlock()
	var t = ImageTexture.new()
	t.create_from_image(img, Texture.FLAG_FILTER)
	var m = SpatialMaterial.new()
	m.albedo_texture = t
	m.flags_transparent = true
	m.flags_unshaded = true
	return m

static func load_meta(sheet_path: String) -> Dictionary:
	var jp = sheet_path.get_basename() + ".json"
	var f = File.new()
	if f.file_exists(jp) and f.open(jp, File.READ) == OK:
		var r = JSON.parse(f.get_as_text())
		f.close()
		if r.error == OK and typeof(r.result) == TYPE_DICTIONARY:
			return r.result
	# типовий формат v0.1: 4 напрямки × (idle + 4 кадри ходьби)
	return {"directions": ["down", "left", "right", "up"], "hframes": 5, "vframes": 4,
		"animations": {"idle": {"block": 0, "start": 0, "frames": 1, "fps": 4, "loop": true},
			"walk": {"block": 0, "start": 1, "frames": 4, "fps": 8, "loop": true}}}

func _make_sprite(tex: Texture, px: float) -> Sprite3D:
	var s = Sprite3D.new()
	s.texture = tex
	s.hframes = int(meta.get("hframes", 5))
	s.vframes = int(meta.get("vframes", 4))
	s.pixel_size = px
	s.billboard = SpatialMaterial.BILLBOARD_FIXED_Y
	s.centered = true
	s.offset = Vector2(0, tex.get_height() / s.vframes / 2.0 - 5)
	s.shaded = false
	s.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	return s

func setup(sheet_path: String, pixel_size := 0.012, shadow_mat: Material = null) -> void:
	meta = load_meta(sheet_path)
	directions = meta.get("directions", directions)
	sprite = _make_sprite(load(sheet_path), pixel_size)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	add_child(sprite)
	shadow = MeshInstance.new()
	shadow.mesh = shadow_mesh()
	shadow.material_override = shadow_mat if shadow_mat else shadow_material()
	shadow.rotation_degrees = Vector3(-90, 0, 0)
	shadow.translation = Vector3(0, 0.03, 0)
	shadow.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	_update_frame()

# Модульний шар (одяг, зачіска, зброя). Порядок додавання = порядок малювання.
func add_layer(layer_path: String) -> Sprite3D:
	var tex: Texture = load(layer_path)
	if tex == null:
		push_warning("layer not found: " + layer_path)
		return null
	var l = _make_sprite(tex, sprite.pixel_size)
	l.render_priority = layers.size() + 1
	l.transparent = true
	add_child(l)
	layers.append(l)
	_update_frame()
	return l

func clear_layers() -> void:
	for l in layers:
		l.queue_free()
	layers.clear()

# Напівпрозорий силует поверх геометрії — видно персонажа за дахом/стіною
func enable_ghost() -> void:
	ghost = _make_sprite(sprite.texture, sprite.pixel_size)
	ghost.no_depth_test = true
	ghost.transparent = true
	ghost.modulate = Color(0.75, 0.85, 1.0, 0.32)
	add_child(ghost)
	_update_frame()

# Напрямок руху у світі → напрямок спрайта з урахуванням повороту камери (4 або 8 секторів)
func face_world_dir(dir: Vector3, cam_yaw: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var local = dir.rotated(Vector3.UP, -cam_yaw)
	if directions.size() >= 8:
		var ang = atan2(-local.x, local.z)
		var idx = int(round(ang / (PI / 4)))
		idx = ((idx % 8) + 8) % 8
		facing_name = DIRS8[idx]
	else:
		if abs(local.x) > abs(local.z):
			facing_name = "right" if local.x > 0 else "left"
		else:
			facing_name = "down" if local.z > 0 else "up"
	if DIRS4.has(facing_name):
		facing = DIRS4.find(facing_name)

func set_facing_index(i: int) -> void:
	facing = int(clamp(i, 0, 3))
	facing_name = DIRS4[facing]
	_update_frame()

func play(name: String, mul := 1.0) -> void:
	var resolved = resolve_anim(name)
	if resolved != anim:
		anim = resolved
		anim_time = 0.0
	speed_mul = mul

func resolve_anim(name: String) -> String:
	var anims: Dictionary = meta.get("animations", {})
	var n = name
	var guard = 0
	while not anims.has(n) and guard < 6:
		n = FALLBACK.get(n, "idle")
		guard += 1
	return n if anims.has(n) else "idle"

func has_anim(name: String) -> bool:
	return meta.get("animations", {}).has(name)

# Сумісний виклик: рух → walk/run, спокій → idle
func animate(delta: float, is_moving: bool, mul := 1.0) -> void:
	moving = is_moving
	if is_moving:
		var want = "run" if mul > 1.2 else "walk"
		play(want, 1.0 if has_anim(want) else mul)
	elif anim in ["walk", "run", "sprint"] or not has_anim(anim):
		play("idle")
	anim_time += delta * speed_mul
	_update_frame()

func current_frame() -> int:
	var anims: Dictionary = meta.get("animations", {})
	var a: Dictionary = anims.get(anim, {"block": 0, "start": 0, "frames": 1, "fps": 4, "loop": true})
	var n = int(max(1, int(a.get("frames", 1))))
	var f = int(anim_time * float(a.get("fps", 8)))
	if a.get("loop", true):
		f = f % n
	else:
		f = int(min(f, n - 1))
	var di = directions.find(facing_name)
	if di < 0:
		di = directions.find(_nearest_dir(facing_name))
		if di < 0:
			di = 0
	var row = int(a.get("block", 0)) * directions.size() + di
	return row * int(meta.get("hframes", 5)) + int(a.get("start", 0)) + f

func _nearest_dir(n: String) -> String:
	var map = {"down_left": "left", "down_right": "right", "up_left": "left", "up_right": "right"}
	return map.get(n, "down")

func _update_frame() -> void:
	if sprite == null:
		return
	var fr = current_frame()
	sprite.frame = fr
	sprite.modulate = light_tint
	for l in layers:
		l.frame = fr
		l.modulate = light_tint
	if ghost:
		ghost.frame = fr

func set_light_tint(c: Color) -> void:
	light_tint = c
	_update_frame()
