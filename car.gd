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
# roda: pivot buat putar (roll) + belok (steer) roda depan
var wheel_pivots: Array[Node3D] = []
var wheel_base: Array[Transform3D] = []
var wheel_axis_x: Array[Vector3] = []
var wheel_axis_y: Array[Vector3] = []
var wheel_front: Array[bool] = []
var steer_input: float = 0.0
var steer_angle: float = 0.0
var roll_acc: float = 0.0
var engine_player: AudioStreamPlayer3D
var stuck_t: float = 0.0
var last_pos: Vector3 = Vector3.ZERO


func _ready() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	_build_visual()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 1.3, 4.2)
	shape.shape = box
	shape.position = Vector3(0.0, 0.7, 0.0)
	add_child(shape)
	set_physics_process(ai)
	_setup_engine()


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
				_update_wheels(delta)
				return
			_apply_move(delta)
		_update_wheels(delta)
		return
	var touch_ctrl: Control = main.touch_ctrl
	var t: float = float(int(Input.is_key_pressed(KEY_W)) - int(Input.is_key_pressed(KEY_S)))
	var s: float = float(int(Input.is_key_pressed(KEY_A)) - int(Input.is_key_pressed(KEY_D)))
	if touch_ctrl != null:
		# mode mobil: GAS/BRAKE tombol kanan, joystick kiri cuma setir kiri/kanan
		if touch_ctrl.gas_held:
			t = 1.0
		elif touch_ctrl.brake_held:
			t = -1.0
		if absf(touch_ctrl.move_vec.x) > 0.12:
			s = -touch_ctrl.move_vec.x
	if t > 0.0:
		speed = move_toward(speed, MAX_SPEED, ACCEL * delta)
	elif t < 0.0:
		speed = move_toward(speed, -REV_SPEED, BRAKE * delta)
	else:
		speed = move_toward(speed, 0.0, 7.0 * delta)
	var steer_eff := STEER_RATE * clampf(absf(speed) / 6.0, 0.0, 1.0) * signf(speed)
	steer_input = s
	rotate_y(s * steer_eff * delta)
	_apply_move(delta)
	_update_wheels(delta)


func _apply_yaw() -> void:
	if ai_axis_x:
		rotation.y = -PI * 0.5 if ai_dir > 0 else PI * 0.5
	else:
		rotation.y = PI if ai_dir > 0 else 0.0


func _ai_drive(delta: float) -> void:
	turn_cd = maxf(turn_cd - delta, 0.0)
	# watchdog: target jalan tapi posisi gak geser (nyangkut tembok) -> balik arah
	if speed > 2.0:
		if position.distance_to(last_pos) < 0.05:
			stuck_t += delta
			if stuck_t > 1.5:
				ai_dir = -ai_dir
				turn_cd = 2.0
				stuck_t = 0.0
				var k2 := clampi(int(round((lane - main.road_center(0)) / main.CELL)), 0, main.N - 1)
				var off: float = 3.5 * float(ai_dir) if ai_axis_x else -3.5 * float(ai_dir)
				lane = main.road_center(k2) + off
		else:
			stuck_t = 0.0
	last_pos = position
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
	# ujung jaringan jalan: putar balik di persimpangan terakhir, jadi
	# mobil NPC gak masuk jalur mati deket tembok border kota
	var edge: float = main.road_center(main.N - 1) + 4.0
	if along > edge or along < -edge:
		ai_dir = -ai_dir
		turn_cd = 1.0
	# simpang: kadang belok (cuma ke jalan dalam, jalan tepi dihindari)
	if turn_cd <= 0.0:
		var j := clampi(int(round((along + main.HALF - main.ROAD * 0.5) / main.CELL)), 0, main.N - 1)
		var rc: float = main.road_center(j)
		if absf(along - rc) < 1.0 and absf(rc) <= main.HALF - 20.0 and randf() < 0.4:
			turn_cd = 2.5
			ai_axis_x = not ai_axis_x
			ai_dir = 1 if randf() < 0.5 else -1
			along = lane
			lane = rc + (3.5 * float(ai_dir) if ai_axis_x else -3.5 * float(ai_dir))
	if ai_axis_x:
		position.x += speed * float(ai_dir) * delta
		position.z = lane
	else:
		position.z += speed * float(ai_dir) * delta
		position.x = lane
	# hard clamp: mobil NPC gak bisa tembus tembok border kota
	var lim: float = main.HALF - 3.0
	position.x = clampf(position.x, -lim, lim)
	position.z = clampf(position.z, -lim, lim)
	_apply_yaw()
	# warga/polisi yang kegentol mobil lalu lintas: tumbang, gak nambah bintang
	for p in main.peds:
		if is_instance_valid(p) and not p.knocked and p.global_position.distance_to(global_position) < 2.0:
			p.knock_by_car(false)
	for cp in main.cops:
		if is_instance_valid(cp) and not cp.knocked and cp.global_position.distance_to(global_position) < 2.2:
			cp.knock_by_car(false)


func _setup_engine() -> void:
	if engine_player != null or main == null or main.engine_stream == null:
		return
	engine_player = AudioStreamPlayer3D.new()
	engine_player.stream = main.engine_stream
	engine_player.unit_size = 7.0
	engine_player.max_db = 0.0
	engine_player.volume_db = -16.0
	engine_player.stream_paused = true
	add_child(engine_player)


func _update_engine() -> void:
	_setup_engine()
	if engine_player == null:
		return
	var sp := absf(speed)
	if sp < 0.2:
		engine_player.stream_paused = true
		return
	if engine_player.stream_paused:
		engine_player.stream_paused = false
	if not engine_player.playing:
		engine_player.play()
	engine_player.pitch_scale = 0.75 + minf(sp, 16.0) / 16.0 * 0.85
	engine_player.volume_db = (-4.0 + minf(sp, 16.0) / 16.0 * 5.0) if occupied else -16.0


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


const MODEL_NAMES: Array[String] = [
	"Sedan_5A", "Sedan_6A", "Compact_3A", "Compact_4A",
	"SUV_1A", "Taxi_2A", "PickUp_2A", "Van_2A"
]
const MODEL_FLIP: bool = false
const CAR_TEX := preload("res://assets/Cars_2.jpg")


func _build_visual() -> void:
	var pick: String = MODEL_NAMES[randi_range(0, MODEL_NAMES.size() - 1)]
	var ps: PackedScene = load("res://assets/%s.fbx" % pick)
	if ps == null:
		return
	var model: Node3D = ps.instantiate()
	var aabb := _scan_model(model)
	var vis := Node3D.new()
	vis.name = "Visual"
	vis.add_child(model)
	body_root.add_child(vis)
	var x_len: float = maxf(aabb.size.x, 0.5)
	var z_len: float = maxf(aabb.size.z, 0.5)
	var s: float = 4.2 / maxf(x_len, z_len)
	vis.scale = Vector3(s, s, s)
	# Geometri asli pack ini panjang bodinya di sumbu X (AABB mesh-local bilang Z
	# karena node FBX ke-rotasi): AABB world yang dipakai, putar supaya bodi
	# sejajar -Z (arah jalan) — hidung model ternyata di -X, jadi -90 derajat (fix 180 derajat).
	if x_len > z_len:
		vis.rotation.y = -PI * 0.5
	elif MODEL_FLIP:
		vis.rotation.y = PI
	# roda nempel tanah: geser visual supaya titik terbawah model di y=0
	vis.position.y = -aabb.position.y * s + 0.02
	_collect_wheels(vis)


func _scan_model(n: Node) -> AABB:
	return _scan_model_xf(n, Transform3D.IDENTITY)


func _scan_model_xf(n: Node, xf: Transform3D) -> AABB:
	var aabb := AABB()
	var my := xf
	if n is Node3D:
		my = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			aabb = aabb.merge(_xform_aabb(mi.mesh.get_aabb(), my))
			for i in mi.mesh.get_surface_count():
				var m: Material = mi.mesh.surface_get_material(i)
				if m is StandardMaterial3D and m.albedo_texture == null:
					m.albedo_texture = CAR_TEX
	for c in n.get_children():
		aabb = aabb.merge(_scan_model_xf(c, my))
	return aabb


func _xform_aabb(a: AABB, xf: Transform3D) -> AABB:
	var out := AABB(xf * a.position, Vector3.ZERO)
	for i in 7:
		out = out.expand(xf * a.get_endpoint(i + 1))
	return out


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	m.metallic = 0.3
	return m


func _update_wheels(delta: float) -> void:
	_update_engine()
	if wheel_pivots.is_empty():
		return
	var target: float = clampf(steer_input * 0.45, -0.45, 0.45) if occupied else 0.0
	steer_angle = move_toward(steer_angle, target, 5.0 * delta)
	roll_acc = fmod(roll_acc - speed * 2.6 * delta, TAU)
	for i in wheel_pivots.size():
		var qs := Quaternion(wheel_axis_y[i], steer_angle if wheel_front[i] else 0.0)
		var qr := Quaternion(wheel_axis_x[i], roll_acc)
		wheel_pivots[i].transform = wheel_base[i] * Transform3D(Basis(qs * qr), Vector3.ZERO)


func _collect_wheels(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Node3D and String(n.name).to_lower().contains("wheel"):
			_wrap_wheel(n as Node3D)


func _wrap_wheel(w: Node3D) -> void:
	var par: Node3D = w.get_parent() as Node3D
	if par == null:
		return
	var base_local: Transform3D = w.transform
	var inv_body: Transform3D = body_root.global_transform.affine_inverse()
	var chain: Transform3D = inv_body * par.global_transform
	var pivot := Node3D.new()
	pivot.transform = base_local
	par.add_child(pivot)
	var ax: Vector3 = (chain.basis * Vector3(1.0, 0.0, 0.0)).normalized()
	var ay: Vector3 = (chain.basis * Vector3(0.0, 1.0, 0.0)).normalized()
	var front: bool = (inv_body * pivot.global_transform).origin.z < -0.3
	w.transform = Transform3D.IDENTITY
	par.remove_child(w)
	pivot.add_child(w)
	wheel_pivots.append(pivot)
	wheel_base.append(base_local)
	wheel_axis_x.append(ax)
	wheel_axis_y.append(ay)
	wheel_front.append(front)
