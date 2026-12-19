extends Node2D
# Creature2D — заєць/лисиця: блукає в межах зони, тікає від гравця.

const Art2D = preload("res://scripts/world2d/art2d.gd")

var creature_id = "hare"
var area = Rect2()
var sprite: Sprite
var target = Vector2.ZERO
var speed = 40.0
var flee_speed = 170.0
var wait = 0.0
var hop = 0.0
var hop_height = 4.0
var player: Node2D
var rng = RandomNumberGenerator.new()
var scared = 0.0
var flash = 0.0

# Влучання палицею: тварина відскакує й довго тікає.
func hit(from: Vector2) -> void:
	scared = 4.0
	flash = 0.25
	var away = (position - from).normalized()
	if away == Vector2.ZERO:
		away = Vector2.RIGHT
	position += away * 10.0
	target = position + away * 220.0
	target.x = clamp(target.x, area.position.x, area.end.x)
	target.y = clamp(target.y, area.position.y, area.end.y)
	wait = 0.0

func setup(id: String, zone: Rect2, seed_v: int) -> void:
	creature_id = id
	area = zone
	rng.seed = seed_v
	var sh = Sprite.new()
	sh.texture = Art2D.sprite_tex("shadow_small")
	sh.modulate = Color(1, 1, 1, 0.4)
	sh.scale = Vector2(0.8, 0.8)
	add_child(sh)
	sprite = Sprite.new()
	sprite.texture = Art2D.sprite_tex("char_" + id)
	sprite.centered = false
	sprite.offset = Vector2(-sprite.texture.get_width() / 2.0, -sprite.texture.get_height() + 1)
	add_child(sprite)
	if id == "fox":
		hop_height = 0.0
		speed = 55.0
	position = _random_point()
	target = _random_point()

func _random_point() -> Vector2:
	return Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))

func _physics_process(delta: float) -> void:
	var sp = speed
	if flash > 0.0:
		flash -= delta
		sprite.modulate = Color(1, 0.55, 0.55) if flash > 0.0 else Color(1, 1, 1)
	if scared > 0.0:
		scared -= delta
		sp = flee_speed * 1.15
	elif player and player.is_inside_tree():
		var to_p: Vector2 = player.global_position - global_position
		if to_p.length() < 130.0:
			target = position - to_p.normalized() * 160.0
			target.x = clamp(target.x, area.position.x, area.end.x)
			target.y = clamp(target.y, area.position.y, area.end.y)
			sp = flee_speed
			wait = 0.0
	if wait > 0.0:
		wait -= delta
		sprite.position.y = 0.0
		return
	var d = target - position
	if d.length() < 4.0:
		wait = rng.randf_range(1.0, 4.0)
		target = _random_point()
		return
	var step = d.normalized() * sp * delta
	position += step
	if abs(step.x) > 0.001:
		sprite.flip_h = step.x > 0
	hop += delta * sp * 0.12
	sprite.position.y = -abs(sin(hop)) * hop_height
