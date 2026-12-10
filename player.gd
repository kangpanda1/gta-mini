extends CharacterBody3D
## Pemain jalan kaki: WASD/joystick, pukul warga, kena gepuk polisi.

signal health_changed(hp: int, max_hp: int)
signal died

const SPEED: float = 5.2
const ACCEL: float = 14.0
const GRAVITY: float = 20.0
const MAX_HP: int = 100
const PUNCH_RANGE: float = 2.4
const PUNCH_ARC_COS: float = 0.25
const PUNCH_DUR: float = 0.32
const PUNCH_HIT_FROM: float = 0.2
const PUNCH_HIT_TO: float = 0.55

var main: Node3D
var hp: int = MAX_HP
var active: bool = true
var col: CollisionShape3D
var punch_t: float = -1.0
var punch_hit_done: bool = false
var was_punch: bool = false
var walk_phase: float = 0.0
var invuln_t: float = 0.0

var body_root: Node3D
var arm_pivot: Node3D
var torso_mat: StandardMaterial3D


func _ready() -> void:
	_build_body()


func _build_body() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.6, 0.7, 0.34)
	torso.mesh = tm
	torso.position = Vector3(0.0, 1.05, 0.0)
	torso_mat = _plain_mat(Color(0.85, 0.3, 0.25))
	torso.material_override = torso_mat
	body_root.add_child(torso)
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.34, 0.34, 0.34)
	head.mesh = hm
	head.position = Vector3(0.0, 1.6, 0.0)
	head.material_override = _plain_mat(Color(0.9, 0.75, 0.6))
	body_root.add_child(head)
	var legs := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.5, 0.7, 0.3)
	legs.mesh = lm
	legs.position = Vector3(0.0, 0.35, 0.0)
	legs.material_override = _plain_mat(Color(0.2, 0.25, 0.4))
	body_root.add_child(legs)
	arm_pivot = Node3D.new()
	arm_pivot.position = Vector3(0.0, 1.3, 0.0)
	body_root.add_child(arm_pivot)
	var arm := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.18, 0.55, 0.18)
	arm.mesh = am
	arm.position = Vector3(0.0, -0.25, 0.3)
	arm.material_override = _plain_mat(Color(0.9, 0.75, 0.6))
	arm_pivot.add_child(arm)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.7
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	add_child(shape)
	col = shape


func _physics_process(delta: float) -> void:
	if not active:
		return
	invuln_t = maxf(invuln_t - delta, 0.0)
	if main.game_over:
		velocity.x = move_toward(velocity.x, 0.0, ACCEL * delta)
		velocity.z = move_toward(velocity.z, 0.0, ACCEL * delta)
		velocity.y -= GRAVITY * delta
		move_and_slide()
		return
	var touch_ctrl: Control = main.touch_ctrl
	var punch_now: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SPACE) or (touch_ctrl != null and touch_ctrl.pukul_held)
	if punch_now and not was_punch and punch_t < 0.0:
		punch_t = 0.0
		punch_hit_done = false
		main._play_sfx(main.sfx_thud, -10.0, 1.2)
	was_punch = punch_now
	if punch_t >= 0.0:
		punch_t += delta
		var t := clampf(punch_t / PUNCH_DUR, 0.0, 1.0)
		arm_pivot.rotation.x = lerpf(-0.4, -2.1, t)
		if t >= PUNCH_HIT_FROM and t <= PUNCH_HIT_TO and not punch_hit_done:
			punch_hit_done = true
			_do_punch_hit()
		if punch_t >= PUNCH_DUR:
			punch_t = -1.0
			arm_pivot.rotation.x = -0.4
	var in_x := float(int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)))
	var in_y := float(int(Input.is_key_pressed(KEY_W)) - int(Input.is_key_pressed(KEY_S)))
	if touch_ctrl != null and touch_ctrl.move_vec.length() > 0.08:
		in_x = touch_ctrl.move_vec.x
		in_y = -touch_ctrl.move_vec.y
	var fwd := Vector3(-sin(main.cam_yaw), 0.0, -cos(main.cam_yaw))
	var right := Vector3(cos(main.cam_yaw), 0.0, -sin(main.cam_yaw))
	var wish := fwd * float(in_y) + right * float(in_x)
	if wish.length() > 1.0:
		wish = wish.normalized()
	velocity.x = move_toward(velocity.x, wish.x * SPEED, ACCEL * delta)
	velocity.z = move_toward(velocity.z, wish.z * SPEED, ACCEL * delta)
	velocity.y -= GRAVITY * delta
	move_and_slide()
	var pos := global_position
	var flat := Vector2(pos.x, pos.z)
	if flat.length() > main.HALF - 2.0:
		flat = flat.normalized() * (main.HALF - 2.0)
		global_position = Vector3(flat.x, pos.y, flat.y)
	if wish.length() > 0.1:
		body_root.rotation.y = lerp_angle(body_root.rotation.y, atan2(wish.x, wish.z), 12.0 * delta)
		walk_phase += delta * 9.0
		body_root.position.y = absf(sin(walk_phase)) * 0.06
	else:
		body_root.position.y = lerpf(body_root.position.y, 0.0, 10.0 * delta)


func _do_punch_hit() -> void:
	var fwd := Vector3(-sin(body_root.rotation.y), 0.0, -cos(body_root.rotation.y))
	var hit_any := false
	for p in main.peds:
		if not is_instance_valid(p) or p.knocked:
			continue
		var to: Vector3 = p.global_position - global_position
		to.y = 0.0
		if to.length() <= PUNCH_RANGE and fwd.dot(to.normalized()) > PUNCH_ARC_COS:
			p.knock()
			hit_any = true
	if hit_any:
		main.on_chaos(100)
		main.add_wanted(1)
		main._play_sfx(main.sfx_crash, -12.0, 1.6)


func take_damage(amount: int, from_pos: Vector3) -> void:
	if invuln_t > 0.0 or main.game_over:
		return
	invuln_t = 0.5
	hp = maxi(hp - amount, 0)
	health_changed.emit(hp, MAX_HP)
	torso_mat.albedo_color = Color(1.0, 0.6, 0.6)
	var timer := get_tree().create_timer(0.15)
	timer.timeout.connect(_unflash)
	if hp <= 0:
		died.emit()
		main.on_player_died()


func _unflash() -> void:
	torso_mat.albedo_color = Color(0.85, 0.3, 0.25)


func _plain_mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	return m
