extends CharacterBody3D
## Mobil low-poly: parkir sampai dimasuki, arcade drive sederhana.

const MAX_SPEED: float = 16.0
const REV_SPEED: float = 6.0
const ACCEL: float = 9.0
const BRAKE: float = 16.0
const STEER_RATE: float = 2.1

var main: Node3D
var occupied: bool = false
var speed: float = 0.0
var body_root: Node3D


func _ready() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	var palette: Array[Color] = [
		Color(0.8, 0.2, 0.2), Color(0.2, 0.35, 0.75), Color(0.9, 0.75, 0.2),
		Color(0.85, 0.85, 0.88), Color(0.2, 0.6, 0.3), Color(0.3, 0.3, 0.34)
	]
	var col := palette[randi_range(0, palette.size() - 1)]
	var chassis := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.9, 0.75, 4.2)
	chassis.mesh = cm
	chassis.position = Vector3(0.0, 0.62, 0.0)
	chassis.material_override = _mat(col)
	body_root.add_child(chassis)
	var cabin := MeshInstance3D.new()
	var cbm := BoxMesh.new()
	cbm.size = Vector3(1.7, 0.6, 2.0)
	cabin.mesh = cbm
	cabin.position = Vector3(0.0, 1.25, -0.2)
	cabin.material_override = _mat(Color(0.25, 0.28, 0.32))
	body_root.add_child(cabin)
	for wx in [-0.85, 0.85]:
		for wz in [-1.4, 1.4]:
			var wheel := MeshInstance3D.new()
			var wm := CylinderMesh.new()
			wm.top_radius = 0.36
			wm.bottom_radius = 0.36
			wm.height = 0.24
			wheel.mesh = wm
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(wx, 0.36, wz)
			wheel.material_override = _mat(Color(0.1, 0.1, 0.12))
			body_root.add_child(wheel)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.3, 4.2)
	shape.shape = box
	shape.position = Vector3(0.0, 0.7, 0.0)
	add_child(shape)
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	if main.game_over:
		return
	if not occupied:
		# nyuut habis keluar mobil
		speed = move_toward(speed, 0.0, BRAKE * delta)
		if speed == 0.0:
			set_physics_process(false)
			return
		_apply_move(delta)
		return
	var touch_ctrl: Control = main.touch_ctrl
	var t: float = float(int(Input.is_key_pressed(KEY_W)) - int(Input.is_key_pressed(KEY_S)))
	var s: float = float(int(Input.is_key_pressed(KEY_A)) - int(Input.is_key_pressed(KEY_D)))
	if touch_ctrl != null and touch_ctrl.move_vec.length() > 0.12:
		t = -touch_ctrl.move_vec.y
		s = -touch_ctrl.move_vec.x
	if t > 0.0:
		speed = move_toward(speed, MAX_SPEED, ACCEL * delta)
	elif t < 0.0:
		speed = move_toward(speed, -REV_SPEED, BRAKE * delta)
	else:
		speed = move_toward(speed, 0.0, 7.0 * delta)
	var steer_eff := STEER_RATE * clampf(absf(speed) / 6.0, 0.0, 1.0) * signf(speed)
	rotate_y(s * steer_eff * delta)
	_apply_move(delta)


func _apply_move(delta: float) -> void:
	velocity = -transform.basis.z * speed
	velocity.y = -4.0
	move_and_slide()
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var other := c.get_collider()
		if other != null and other.has_method("knock_by_car"):
			other.knock_by_car()
			main.on_chaos(100)
			main.add_wanted(1)
			main._play_sfx(main.sfx_crash, -8.0, 1.0)
			speed *= 0.55
		elif other is StaticBody3D:
			if absf(speed) > 5.0:
				main._play_sfx(main.sfx_crash, -10.0, randf_range(0.8, 1.1))
			speed *= 0.3
	var pos := global_position
	var flat := Vector2(pos.x, pos.z)
	if flat.length() > main.HALF - 1.5:
		flat = flat.normalized() * (main.HALF - 1.5)
		global_position = Vector3(flat.x, pos.y, flat.y)
		speed *= 0.5


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	m.metallic = 0.3
	return m
