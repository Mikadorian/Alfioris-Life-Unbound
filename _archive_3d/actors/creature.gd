extends Spatial
# Creature — проста істота (заєць, лисиця з аркуша Істоти): блукає в межах зони,
# тікає від гравця. Бойова система — наступні етапи.

var creature_id = "hare"
var area = Rect2()
var sprite: Sprite3D
var shadow: MeshInstance
var target = Vector3.ZERO
var speed = 1.2
var flee_speed = 5.0
var wait = 0.0
var hop = 0.0
var player: Spatial
var rng = RandomNumberGenerator.new()
var hop_height = 0.18

func setup(id: String, tex_path: String, pixel_size: float, zone: Rect2, shadow_mat: Material, seed_v: int) -> void:
	creature_id = id
	area = zone
	rng.seed = seed_v
	sprite = Sprite3D.new()
	sprite.texture = load(tex_path)
	sprite.pixel_size = pixel_size
	sprite.billboard = SpatialMaterial.BILLBOARD_FIXED_Y
	sprite.offset = Vector2(0, sprite.texture.get_height() / 2.0)
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.cast_shadow = GeometryInstance.SHADOW_CASTING_SETTING_OFF
	add_child(sprite)
	shadow = MeshInstance.new()
	var q = QuadMesh.new()
	q.size = Vector2(0.7, 0.4) * (pixel_size / 0.0078)
	shadow.mesh = q
	shadow.material_override = shadow_mat
	shadow.rotation_degrees = Vector3(-90, 0, 0)
	shadow.translation = Vector3(0, 0.03, 0)
	add_child(shadow)
	if id == "fox":
		hop_height = 0.0
		speed = 1.6
	translation = _random_point()
	target = _random_point()

func _random_point() -> Vector3:
	return Vector3(rng.randf_range(area.position.x, area.end.x), 0, rng.randf_range(area.position.y, area.end.y))

func _physics_process(delta: float) -> void:
	var sp = speed
	var to_player = Vector3.ZERO
	if player:
		to_player = player.global_transform.origin - translation
		to_player.y = 0
	if player and to_player.length() < 4.0:
		# тікає
		target = translation - to_player.normalized() * 5.0
		target.x = clamp(target.x, area.position.x, area.end.x)
		target.z = clamp(target.z, area.position.y, area.end.y)
		sp = flee_speed
		wait = 0.0
	if wait > 0.0:
		wait -= delta
		sprite.translation.y = 0.0
		return
	var d = target - translation
	d.y = 0
	if d.length() < 0.2:
		wait = rng.randf_range(1.0, 4.0)
		target = _random_point()
		return
	var step = d.normalized() * sp * delta
	translation += step
	# спрайт дивиться вліво; дзеркалимо, якщо біжить праворуч на екрані
	var cam = get_viewport().get_camera()
	var yaw = cam.global_transform.basis.get_euler().y if cam else 0.0
	var local = step.rotated(Vector3.UP, -yaw)
	if abs(local.x) > 0.001:
		sprite.flip_h = local.x > 0
	hop += delta * sp * 4.0
	sprite.translation.y = abs(sin(hop)) * hop_height

func set_light_tint(c: Color) -> void:
	if sprite:
		sprite.modulate = c
