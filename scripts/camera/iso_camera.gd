extends Spatial
# IsoCamera — фіксована діагональна камера HD-2D: нахил ~52°, вузький FOV,
# плавне слідування, зум колесом, поворот Q/R кроками по 45°.

var target: Spatial
var cam: Camera
var pitch_deg = 48.0  # ізометрія: огляд згори під кутом
var yaw = PI / 4
var yaw_target = PI / 4  # діагональний (ізометричний) кут
var distance = 24.0
var distance_target = 24.0
var min_distance = 8.0
var max_distance = 34.0
var follow_speed = 6.0
var input_enabled = true

func _ready() -> void:
	cam = Camera.new()
	cam.fov = 30.0
	cam.near = 0.5
	cam.far = 80.0
	cam.current = true
	add_child(cam)
	_update_cam()

func set_far(f: float) -> void:
	if cam:
		cam.far = f

func snap() -> void:
	if target:
		translation = target.global_transform.origin
	distance = distance_target
	yaw = yaw_target
	_update_cam()

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == BUTTON_WHEEL_UP:
			distance_target = clamp(distance_target - 1.2, min_distance, max_distance)
		elif event.button_index == BUTTON_WHEEL_DOWN:
			distance_target = clamp(distance_target + 1.2, min_distance, max_distance)
	if event.is_action_pressed("cam_rotate_left"):
		yaw_target += PI / 4
	elif event.is_action_pressed("cam_rotate_right"):
		yaw_target -= PI / 4

func _process(delta: float) -> void:
	if target:
		var t = target.global_transform.origin
		translation = translation.linear_interpolate(t, clamp(delta * follow_speed, 0.0, 1.0))
	distance = lerp(distance, distance_target, clamp(delta * 8.0, 0.0, 1.0))
	yaw = lerp(yaw, yaw_target, clamp(delta * 8.0, 0.0, 1.0))
	_update_cam()

func _update_cam() -> void:
	if cam == null:
		return
	var p = deg2rad(pitch_deg)
	var offset = Vector3(0, sin(p), cos(p)) * distance
	offset = offset.rotated(Vector3.UP, yaw)
	cam.translation = offset + Vector3(0, 0.8, 0)
	cam.look_at(translation + Vector3(0, 0.8, 0), Vector3.UP)
	# look_at використовує глобальні координати; IsoCamera стоїть у корені світу
