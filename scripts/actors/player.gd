extends KinematicBody
# Player — рух відносно камери, біг (витрачає витривалість), без ковзання.

const SpriteActor = preload("res://scripts/actors/sprite_actor.gd")

signal moved

var actor
var walk_speed = 3.2
var run_speed = 5.6
var velocity = Vector3.ZERO
var cam_yaw = 0.0
var input_enabled = true
var test_input = Vector2.ZERO   # для автотестів
var test_run = false

func _ready() -> void:
	var cs = CollisionShape.new()
	var shape = CapsuleShape.new()
	shape.radius = 0.3
	shape.height = 0.9
	cs.shape = shape
	cs.rotation_degrees = Vector3(90, 0, 0)
	cs.translation = Vector3(0, 0.75, 0)
	add_child(cs)
	actor = Spatial.new()
	actor.set_script(SpriteActor)
	add_child(actor)
	var sheet: String = "res://assets/sprites/human_f.png" if Game.profile.get("gender", "f") == "f" else "res://assets/sprites/human_m.png"
	actor.setup(sheet, 0.0122)
	actor.set_facing_index(int(Game.player_facing))
	actor.enable_ghost()

func _physics_process(delta: float) -> void:
	var inp = test_input
	if input_enabled and test_input == Vector2.ZERO:
		inp = Vector2(
			Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
			Input.get_action_strength("move_down") - Input.get_action_strength("move_up"))
	if not input_enabled and test_input == Vector2.ZERO:
		inp = Vector2.ZERO
	if inp.length() > 1.0:
		inp = inp.normalized()
	var dir = Vector3(inp.x, 0, inp.y).rotated(Vector3.UP, cam_yaw)
	var running: bool = (test_run or (input_enabled and Input.is_action_pressed("run"))) and Game.stats.get("stamina", 0.0) > 1.0 and dir.length() > 0.1
	var speed: float = run_speed if running else walk_speed
	if Game.carried_weight() > Game.carry_capacity():
		speed *= 0.6
	var target = dir * speed
	velocity.x = target.x
	velocity.z = target.z
	velocity.y = -9.8 * 0.1
	velocity = move_and_slide(velocity, Vector3.UP, true)
	translation.y = 0.0
	var moving = Vector2(velocity.x, velocity.z).length() > 0.2
	if dir.length() > 0.1:
		actor.face_world_dir(dir, cam_yaw)
	actor.animate(delta, moving, 1.5 if running else 1.0)
	if running and moving:
		Game.stats["stamina"] = max(0.0, Game.stats["stamina"] - 9.0 * delta)
	elif not moving:
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 4.0 * delta)
	else:
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 1.0 * delta)
	Game.player_pos = translation
	Game.player_facing = actor.facing
	if moving:
		emit_signal("moved")
