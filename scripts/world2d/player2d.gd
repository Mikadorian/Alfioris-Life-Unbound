extends KinematicBody2D
# Player2D — рух WASD/стрілки у 8 напрямках, біг з витратою витривалості.

const Actor2D = preload("res://scripts/world2d/actor2d.gd")

signal moved

var actor
var walk_speed = 110.0
var run_speed = 190.0
var velocity = Vector2.ZERO
var input_enabled = true
var test_input = Vector2.ZERO   # для автотестів
var test_run = false

func _ready() -> void:
	var cs = CollisionShape2D.new()
	var sh = CapsuleShape2D.new()
	sh.radius = 7
	sh.height = 4
	cs.shape = sh
	cs.rotation_degrees = 90
	cs.position = Vector2(0, -3)
	add_child(cs)
	actor = Sprite.new()
	actor.set_script(Actor2D)
	add_child(actor)
	actor.setup("human_f" if Game.profile.get("gender", "f") == "f" else "human_m")
	actor.set_facing_index(int(Game.player_facing))
	# м'яка тінь під ногами
	var sh_spr = Sprite.new()
	sh_spr.texture = preload("res://scripts/world2d/art2d.gd").sprite_tex("shadow_small")
	sh_spr.show_behind_parent = true
	sh_spr.modulate = Color(1, 1, 1, 0.5)
	add_child(sh_spr)
	move_child(sh_spr, 0)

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
	var running: bool = (test_run or (input_enabled and Input.is_action_pressed("run"))) and Game.stats.get("stamina", 0.0) > 1.0 and inp.length() > 0.1
	var speed: float = run_speed if running else walk_speed
	if Game.carried_weight() > Game.carry_capacity():
		speed *= 0.6
	velocity = move_and_slide(inp * speed)
	var moving = velocity.length() > 8.0
	if inp.length() > 0.1:
		actor.face_vector(inp)
	actor.animate(delta, moving, 1.5 if running else 1.0)
	if running and moving:
		Game.stats["stamina"] = max(0.0, Game.stats["stamina"] - 9.0 * delta)
	elif not moving:
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 4.0 * delta)
	else:
		Game.stats["stamina"] = min(100.0, Game.stats["stamina"] + 1.0 * delta)
	Game.player_pos2d = position
	Game.player_facing = actor.facing
	if moving:
		emit_signal("moved")
