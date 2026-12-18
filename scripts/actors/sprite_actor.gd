extends Spatial
# SpriteActor — 2D піксельний персонаж у 3D світі (HD-2D).
# Аркуш: 4 рядки (вниз, вліво, вправо, вгору) × 5 кадрів (0 — idle, 1..4 — ходьба).

const ROWS = 4
const FRAMES = 5
enum Dir { DOWN, LEFT, RIGHT, UP }

var sprite: Sprite3D
var shadow: MeshInstance
var facing = Dir.DOWN
var moving = false
var anim_time = 0.0
var anim_speed = 8.0
var light_tint = Color(1, 1, 1)
var ghost: Sprite3D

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

func setup(sheet_path: String, pixel_size := 0.028, shadow_mat: Material = null) -> void:
	sprite = Sprite3D.new()
	sprite.texture = load(sheet_path)
	sprite.hframes = FRAMES
	sprite.vframes = ROWS
	sprite.pixel_size = pixel_size
	sprite.billboard = SpatialMaterial.BILLBOARD_FIXED_Y
	sprite.centered = true
	sprite.offset = Vector2(0, sprite.texture.get_height() / ROWS / 2.0 - 5)
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	add_child(sprite)
	shadow = MeshInstance.new()
	shadow.mesh = shadow_mesh()
	shadow.material_override = shadow_mat if shadow_mat else shadow_material()
	shadow.rotation_degrees = Vector3(-90, 0, 0)
	shadow.translation = Vector3(0, 0.03, 0)
	shadow.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	add_child(shadow)
	_update_frame()

# Напівпрозорий силует поверх геометрії — видно персонажа за дахом/стіною (дешевше за фейд дахів)
func enable_ghost() -> void:
	ghost = Sprite3D.new()
	ghost.texture = sprite.texture
	ghost.hframes = sprite.hframes
	ghost.vframes = sprite.vframes
	ghost.pixel_size = sprite.pixel_size
	ghost.billboard = sprite.billboard
	ghost.offset = sprite.offset
	ghost.shaded = false
	ghost.no_depth_test = true
	ghost.transparent = true
	ghost.modulate = Color(0.75, 0.85, 1.0, 0.32)
	ghost.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	add_child(ghost)
	_update_frame()

# напрямок у світових координатах → напрямок спрайта з урахуванням повороту камери
func face_world_dir(dir: Vector3, cam_yaw: float) -> void:
	if dir.length_squared() < 0.0001:
		return
	var local = dir.rotated(Vector3.UP, -cam_yaw)
	if abs(local.x) > abs(local.z):
		facing = Dir.RIGHT if local.x > 0 else Dir.LEFT
	else:
		facing = Dir.DOWN if local.z > 0 else Dir.UP

func animate(delta: float, is_moving: bool, speed_mul := 1.0) -> void:
	moving = is_moving
	if moving:
		anim_time += delta * anim_speed * speed_mul
	else:
		anim_time = 0.0
	_update_frame()

func _update_frame() -> void:
	if sprite == null:
		return
	var f = 0
	if moving:
		f = 1 + int(anim_time) % 4
	sprite.frame = facing * FRAMES + f
	sprite.modulate = light_tint
	if ghost:
		ghost.frame = sprite.frame

func set_light_tint(c: Color) -> void:
	light_tint = c
	if sprite:
		sprite.modulate = c
