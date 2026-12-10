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
# AI lalu lintas
var ai: bool = false
var ai_speed: float = 8.0
var ai_axis_x: bool = true
var ai_dir: int = 1
var lane: float = 0.0
var turn_cd: float = 0.0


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
	set_physics_process(ai)


func _physics_process(delta: float) -> void:
	if main.game_over:
		return
	if not occupied:
		if ai:
			_ai_drive(delta)
		else:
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


func _apply_yaw() -> void:
	if ai_axis_x:
		rotation.y = -PI * 0.5 if ai_dir > 0 else PI * 0.5
	else:
		rotation.y = PI if ai_dir > 0 else 0.0


func _ai_drive(delta: float) -> void:
	turn_cd = maxf(turn_cd - delta, 0.0)
	# antre di belakang mobil lain / mobil pemain di depan
	var target: float = ai_speed
	for other in main.cars:
		if other == self or not is_instance_valid(other):
			continue
		if other.ai:
			if other.ai_axis_x != ai_axis_x or other.ai_dir != ai_dir:
				continue
			if absf((other.position.z if ai_axis_x else other.position.x) - lane) > 1.5:
				continue
		elif main.in_car != other:
			continue
		var gap: float = ((other.position.x - position.x) if ai_axis_x else (other.position.z - position.z)) * float(ai_dir)
		if gap > 0.5 and gap < 8.0:
			target = minf(target, maxf(0.0, gap - 4.0) * 2.5)
	# pemain jalan kaki juga halangan, mobil nungguin
	if main.in_car == null and is_instance_valid(main.player):
		var gap_p: float = ((main.player.position.x - position.x) if ai_axis_x else (main.player.position.z - position.z)) * float(ai_dir)
		if absf((main.player.position.z if ai_axis_x else main.player.position.x) - lane) < 1.8 and gap_p > 0.5 and gap_p < 8.0:
			target = minf(target, maxf(0.0, gap_p - 4.0) * 2.5)
	speed = move_toward(speed, target, ACCEL * delta)
	if speed < 0.05:
		return
	var along: float = position.z if ai_axis_x else position.x
	# ujung kota: putar balik
	if along > main.HALF - 8.0 or along < -(main.HALF - 8.0):
		ai_dir = -ai_dir
		turn_cd = 1.0
	# simpang: kadang belok
	if turn_cd <= 0.0:
		var j := clampi(int(round((along + main.HALF - main.ROAD * 0.5) / main.CELL)), 0, main.N - 1)
		var rc: float = main.road_center(j)
		if absf(along - rc) < 1.0 and randf() < 0.4:
			turn_cd = 2.5
			ai_axis_x = not ai_axis_x
			ai_dir = 1 if randf() < 0.5 else -1
			along = lane
			lane = rc + (2.2 * float(ai_dir) if ai_axis_x else -2.2 * float(ai_dir))
	if ai_axis_x:
		position.x += speed * float(ai_dir) * delta
		position.z = lane
	else:
		position.z += speed * float(ai_dir) * delta
		position.x = lane
	_apply_yaw()
	# warga/polisi yang kegentol mobil lalu lintas: tumbang, gak nambah bintang
	for p in main.peds:
		if is_instance_valid(p) and not p.knocked and p.global_position.distance_to(global_position) < 2.0:
			p.knock_by_car(false)
	for cp in main.cops:
		if is_instance_valid(cp) and not cp.knocked and cp.global_position.distance_to(global_position) < 2.2:
			cp.knock_by_car(false)


func _apply_move(delta: float) -> void:
	velocity = -transform.basis.z * speed
	velocity.y = -4.0
	move_and_slide()
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var other := c.get_collider()
		# lantai/ground bukan tabrakan
		if other == null or absf(c.get_normal().y) > 0.7:
			continue
		if other.has_method("knock_by_car"):
			other.knock_by_car(occupied)
			if occupied:
				main.on_chaos(100)
				main.add_wanted(1)
				main._play_sfx(main.sfx_crash, -8.0, 1.0)
			speed *= 0.55
		elif other is StaticBody3D or other is CharacterBody3D:
			if occupied and absf(speed) > 5.0:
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
