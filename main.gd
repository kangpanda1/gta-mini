extends Node3D
## Kota Kecil: mini open-world ala GTA, low-poly, semua digambar kode.
## Jalan kaki, masuk mobil (F), tabrak-pukul warga, polisi ngejar.

const BLOCK: float = 18.0
const ROAD: float = 14.0
const CELL: float = BLOCK + ROAD
const N: int = 7
const HALF: float = CELL * float(N) * 0.5

const BLDS: Array[Mesh] = [
	preload("res://assets/bld_00.res"),
	preload("res://assets/bld_01.res"),
	preload("res://assets/bld_02.res"),
	preload("res://assets/bld_03.res"),
	preload("res://assets/bld_04.res"),
	preload("res://assets/bld_05.res"),
	preload("res://assets/bld_06.res"),
	preload("res://assets/bld_07.res"),
	preload("res://assets/bld_08.res"),
	preload("res://assets/bld_09.res"),
	preload("res://assets/bld_10.res"),
	preload("res://assets/bld_11.res"),
	preload("res://assets/bld_12.res"),
	preload("res://assets/bld_13.res"),
	preload("res://assets/bld_14.res"),
	preload("res://assets/bld_15.res"),
	preload("res://assets/bld_16.res"),
	preload("res://assets/bld_17.res"),
	preload("res://assets/bld_18.res"),
	preload("res://assets/bld_19.res"),
	preload("res://assets/bld_20.res"),
	preload("res://assets/bld_21.res"),
	preload("res://assets/bld_22.res"),
	preload("res://assets/bld_23.res")
]
const CITY_TEX := {
	"room5_D": preload("res://assets/room_05_day.jpg"),
	"room5_R": preload("res://assets/room_05_night_buildings.jpg"),
	"environment": preload("res://assets/room_05_environment_day.jpg"),
	"room5_R_Offices": preload("res://assets/room_05_day.jpg"),
	"room5_R_Offices_bars": preload("res://assets/room_05_night_buildings.jpg"),
	"room3_R_glasspane_day": preload("res://assets/Room_5_Day.jpg"),
	"room5_Add": preload("res://assets/Room_5_Day.jpg")
}
const WIN_A := preload("res://assets/win_a.jpg")
const WIN_B := preload("res://assets/win_b.jpg")
const PlayerScript := preload("res://player.gd")


func _apply_city_textures(mesh: Mesh) -> void:
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		if m is StandardMaterial3D:
			var sm := m as StandardMaterial3D
			if sm.albedo_texture == null:
				if CITY_TEX.has(sm.resource_name):
					sm.albedo_texture = CITY_TEX[sm.resource_name]
				else:
					# fallback fasad prosedural biar gedung gak polos
					sm.albedo_texture = WIN_A if i % 2 == 0 else WIN_B
					sm.uv1_triplanar = true
					sm.uv1_world_triplanar = true
					sm.uv1_scale = Vector3(0.5, 0.5, 0.5)

const CarScript := preload("res://car.gd")
const PedScript := preload("res://ped.gd")
const CopScript := preload("res://cop.gd")

var player: CharacterBody3D
var cam: Camera3D
var cam_yaw: float = 0.0
var cam_pitch: float = 0.62
var touch_ctrl: Control = null
var in_car: CharacterBody3D = null
var cars: Array = []
var peds: Array = []
var cops: Array = []
var wanted: int = 0
var score: int = 0
var calm_t: float = 0.0
var cop_spawn_t: float = 0.0
var siren_t: float = 0.0
var siren_hi: bool = false
var was_key_f: bool = false
var game_over: bool = false
var restarting: bool = false
var play_t: float = 0.0

var hp_bar: ProgressBar
var wanted_label: Label
var score_label: Label
var center_label: Label
var center_tween: Tween
var over_root: Control
var over_stats: Label
var sfx_players: Array = []
var sfx_thud: AudioStreamWAV
var sfx_crash: AudioStreamWAV
var sfx_enter: AudioStreamWAV
var sfx_siren_a: AudioStreamWAV
var sfx_siren_b: AudioStreamWAV
var engine_stream: AudioStreamWAV
var sidewalk_mat: StandardMaterial3D


func _ready() -> void:
	_build_camera()
	_build_environment()
	_build_city()
	_build_audio()
	_build_player()
	_spawn_cars()
	_spawn_peds()
	_spawn_cop(true)
	_spawn_cop(true)
	_build_hud()
	_show_center("Joystick kiri: jalan. Geser sisi kanan layar: kamera")


func _process(delta: float) -> void:
	if player == null:
		return
	_update_camera(delta)
	if game_over:
		return
	play_t += delta
	score += 1
	_update_input()
	_update_wanted(delta)
	_update_labels()


func _unhandled_input(event: InputEvent) -> void:
	if game_over and event is InputEventKey and event.pressed and event.keycode == KEY_R:
		_restart()


func _restart() -> void:
	if restarting:
		return
	restarting = true
	get_tree().reload_current_scene()


func _update_input() -> void:
	var key_f := Input.is_key_pressed(KEY_F)
	if key_f and not was_key_f:
		_toggle_car()
	was_key_f = key_f
	if touch_ctrl != null and touch_ctrl.masuk_edge:
		touch_ctrl.masuk_edge = false
		_toggle_car()


func _toggle_car() -> void:
	if in_car != null:
		_exit_car()
		return
	var best: CharacterBody3D = null
	var best_d: float = 3.4
	for c in cars:
		var d: float = player.global_position.distance_to(c.global_position)
		if d < best_d:
			best_d = d
			best = c
	if best == null:
		_show_center("Dekati mobil dulu, tekan MASUK")
		return
	in_car = best
	in_car.occupied = true
	in_car.ai = false
	in_car.set_physics_process(true)
	player.active = false
	player.visible = false
	player.col.disabled = true
	_play_sfx(sfx_enter, -6.0, 1.0)
	_show_center("Nyala mesin! GAS/BRAKE kanan, joystick kiri setir")


func _exit_car() -> void:
	if in_car == null:
		return
	in_car.occupied = false
	var side: Vector3 = in_car.global_transform.basis.x.normalized()
	player.global_position = in_car.global_position + side * 2.6 + Vector3(0.0, 0.4, 0.0)
	player.velocity = Vector3.ZERO
	player.active = true
	player.visible = true
	player.col.disabled = false
	in_car = null
	_play_sfx(sfx_enter, -8.0, 0.8)


func get_target_pos() -> Vector3:
	if in_car != null:
		return in_car.global_position
	return player.global_position


func _update_camera(delta: float) -> void:
	if Input.is_key_pressed(KEY_Q):
		cam_yaw += 2.2 * delta
	if Input.is_key_pressed(KEY_E):
		cam_yaw -= 2.2 * delta
	if touch_ctrl != null:
		var cvv: Vector2 = touch_ctrl.cam_vec
		if cvv.length() > 0.12:
			cam_yaw -= cvv.x * 2.8 * delta
			cam_pitch = clampf(cam_pitch + cvv.y * 2.0 * delta, 0.18, 1.25)
	var target: Vector3 = get_target_pos() + Vector3(0.0, 1.6, 0.0)
	var dist: float = 10.5
	var desired: Vector3 = target + Vector3(sin(cam_yaw) * cos(cam_pitch) * dist, sin(cam_pitch) * dist, cos(cam_yaw) * cos(cam_pitch) * dist)
	cam.global_position = desired
	cam.look_at(target)


func _update_wanted(delta: float) -> void:
	# spawn polisi sesuai bintang, minimal 2 patroli keliling
	cops = cops.filter(func(c: Node) -> bool: return is_instance_valid(c))
	var want_count := maxi(wanted, 2)
	if cops.size() < want_count:
		cop_spawn_t -= delta
		if cop_spawn_t <= 0.0:
			cop_spawn_t = 1.4
			_spawn_cop(wanted > 0)
	elif cops.size() > want_count:
		var c: Node = cops.pop_back()
		if is_instance_valid(c):
			c.queue_free()
	# mereda kalau polisi jauh
	if wanted > 0:
		var near := false
		for c in cops:
			if is_instance_valid(c) and c.global_position.distance_to(get_target_pos()) < 32.0:
				near = true
				break
		if near:
			calm_t = 0.0
		else:
			calm_t += delta
			if calm_t > 12.0:
				calm_t = 0.0
				wanted -= 1
				if wanted == 0:
					_show_center("Aman, polisi nyerah")
		siren_t -= delta
		if siren_t <= 0.0:
			siren_t = 0.42
			siren_hi = not siren_hi
			_play_sfx(sfx_siren_a if siren_hi else sfx_siren_b, -14.0, 1.0)


func add_wanted(n: int) -> void:
	if game_over:
		return
	var before := wanted
	wanted = clampi(wanted + n, 0, 5)
	if before == 0 and wanted > 0:
		_show_center("POLISI DIKEJAR!")


func on_chaos(points: int) -> void:
	score += points


func on_player_died() -> void:
	if game_over:
		return
	game_over = true
	_show_center("")
	over_stats.text = "Skor: %d | Tahan: %d detik | Bintang: %d" % [score, int(play_t), wanted]
	over_root.visible = true


func road_center(k: int) -> float:
	return -HALF + float(k) * CELL + ROAD * 0.5


func block_center(k: int) -> float:
	return -HALF + float(k) * CELL + ROAD + BLOCK * 0.5


func random_sidewalk_pos(kx: int = -1, kz: int = -1) -> Vector3:
	if kx < 0:
		kx = randi_range(0, N - 1)
	if kz < 0:
		kz = randi_range(0, N - 1)
	var bx := block_center(kx)
	var bz := block_center(kz)
	var edge := randi_range(0, 3)
	var off: float = BLOCK * 0.5 - 1.2
	var pos: Vector3
	if edge == 0:
		pos = Vector3(bx + randf_range(-off, off), 0.2, bz - off)
	elif edge == 1:
		pos = Vector3(bx + randf_range(-off, off), 0.2, bz + off)
	elif edge == 2:
		pos = Vector3(bx - off, 0.2, bz + randf_range(-off, off))
	else:
		pos = Vector3(bx + off, 0.2, bz + randf_range(-off, off))
	return pos


func _build_border() -> void:
	## Pagaran kota: tembok beton di tepi kota, player & mobil gak bisa keluar.
	var span: float = HALF * 2.0 + 4.0
	var h: float = 6.0
	var th: float = 3.0
	for i in 4:
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(th, h, span) if i < 2 else Vector3(span, h, th)
		shape.shape = box
		wall.add_child(shape)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box.size
		mi.mesh = bm
		mi.material_override = _mat(Color(0.52, 0.5, 0.47))
		wall.add_child(mi)
		# topi pagaran warna beda biar keliatan batasnya
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(th + 1.0, 0.5, span) if i < 2 else Vector3(span, 0.5, th + 1.0)
		cap.mesh = cm
		cap.position.y = h * 0.5 + 0.25
		cap.material_override = _mat(Color(0.85, 0.75, 0.2))
		wall.add_child(cap)
		var off := HALF + 1.0
		if i == 0:
			wall.position = Vector3(-off, h * 0.5, 0.0)
		elif i == 1:
			wall.position = Vector3(off, h * 0.5, 0.0)
		elif i == 2:
			wall.position = Vector3(0.0, h * 0.5, -off)
		else:
			wall.position = Vector3(0.0, h * 0.5, off)
		add_child(wall)


func _build_camera() -> void:
	cam = Camera3D.new()
	cam.fov = 65.0
	cam.near = 0.2
	cam.far = 600.0
	cam.position = Vector3(0.0, 8.0, 12.0)
	add_child(cam)
	cam.make_current()


func _build_environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 38.0, 0.0)
	sun.light_energy = 1.1
	add_child(sun)
	var world_env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.46, 0.85)
	sm.sky_horizon_color = Color(0.72, 0.81, 0.9)
	sm.ground_bottom_color = Color(0.3, 0.31, 0.33)
	sm.ground_horizon_color = Color(0.72, 0.81, 0.9)
	sm.sun_angle_max = 30.0
	sm.sun_curve = 0.12
	sky.sky_material = sm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.0
	world_env.environment = e
	add_child(world_env)


func _build_city() -> void:
	_build_border()
	var ground := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(CELL * float(N) + 60.0, 0.4, CELL * float(N) + 60.0)
	ground.mesh = gm
	ground.position.y = -0.2
	ground.material_override = _mat(Color(0.33, 0.34, 0.36))
	add_child(ground)
	# lantai collision: tanpa ini semua jatuh tembus dunia
	var floor_body := StaticBody3D.new()
	var fshape := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(CELL * float(N) + 60.0, 1.0, CELL * float(N) + 60.0)
	fshape.shape = fbox
	fshape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(fshape)
	add_child(floor_body)
	# aspal + marka: jalan raya di tengah (k=3) dapat marka kuning ganda,
	# jalan biasa garis putih tengah, persimpangan utama dapat zebra cross
	var city_len: float = CELL * float(N) + 60.0
	var road_mat := _mat(Color(0.24, 0.25, 0.27))
	var ave_mat := _mat(Color(0.2, 0.21, 0.23))
	var line_white := _mat(Color(0.93, 0.93, 0.9))
	var line_yellow := _mat(Color(0.85, 0.72, 0.2))
	for k in N:
		var rc: float = road_center(k)
		var ave: bool = k == 3
		var sx := MeshInstance3D.new()
		var sxm := BoxMesh.new()
		sxm.size = Vector3(city_len, 0.1, ROAD)
		sx.mesh = sxm
		sx.position = Vector3(0.0, -0.045, rc)
		sx.material_override = ave_mat if ave else road_mat
		add_child(sx)
		var sz := MeshInstance3D.new()
		var szm := BoxMesh.new()
		szm.size = Vector3(ROAD, 0.1, city_len)
		sz.mesh = szm
		sz.position = Vector3(rc, -0.049, 0.0)
		sz.material_override = ave_mat if ave else road_mat
		add_child(sz)
		if ave:
			for s in [-0.35, 0.35]:
				var yx := MeshInstance3D.new()
				var yxm := BoxMesh.new()
				yxm.size = Vector3(city_len, 0.02, 0.16)
				yx.mesh = yxm
				yx.position = Vector3(0.0, 0.006, rc + s)
				yx.material_override = line_yellow
				add_child(yx)
				var yz := MeshInstance3D.new()
				var yzm := BoxMesh.new()
				yzm.size = Vector3(0.16, 0.02, city_len)
				yz.mesh = yzm
				yz.position = Vector3(rc + s, 0.002, 0.0)
				yz.material_override = line_yellow
				add_child(yz)
			for s in [-3.5, 3.5]:
				var wx := MeshInstance3D.new()
				var wxm := BoxMesh.new()
				wxm.size = Vector3(city_len, 0.02, 0.18)
				wx.mesh = wxm
				wx.position = Vector3(0.0, 0.006, rc + s)
				wx.material_override = line_white
				add_child(wx)
				var wz := MeshInstance3D.new()
				var wzm := BoxMesh.new()
				wzm.size = Vector3(0.18, 0.02, city_len)
				wz.mesh = wzm
				wz.position = Vector3(rc + s, 0.002, 0.0)
				wz.material_override = line_white
				add_child(wz)
		else:
			var cx := MeshInstance3D.new()
			var cxm := BoxMesh.new()
			cxm.size = Vector3(city_len, 0.02, 0.22)
			cx.mesh = cxm
			cx.position = Vector3(0.0, 0.006, rc)
			cx.material_override = line_white
			add_child(cx)
			var cz := MeshInstance3D.new()
			var czm := BoxMesh.new()
			czm.size = Vector3(0.22, 0.02, city_len)
			cz.mesh = czm
			cz.position = Vector3(rc, 0.002, 0.0)
			cz.material_override = line_white
			add_child(cz)
	# zebra cross di persimpangan jalan raya tengah
	var rc_m: float = road_center(3)
	for side in 4:
		var dx: float = [1.0, -1.0, 0.0, 0.0][side]
		var dz: float = [0.0, 0.0, 1.0, -1.0][side]
		for i in 5:
			var t: float = -2.8 + 1.4 * float(i)
			var st := MeshInstance3D.new()
			var stm := BoxMesh.new()
			if absf(dx) > 0.5:
				stm.size = Vector3(2.4, 0.02, 0.7)
				st.position = Vector3(rc_m + dx * 8.5, 0.012, rc_m + t)
			else:
				stm.size = Vector3(0.7, 0.02, 2.4)
				st.position = Vector3(rc_m + t, 0.012, rc_m + dz * 8.5)
			st.mesh = stm
			st.material_override = line_white
			add_child(st)
	var palette: Array[Color] = [
		Color(0.62, 0.56, 0.5), Color(0.55, 0.58, 0.63), Color(0.68, 0.6, 0.52),
		Color(0.5, 0.56, 0.52), Color(0.72, 0.64, 0.55), Color(0.58, 0.5, 0.48)
	]
	for kx in N:
		for kz in N:
			var bx := block_center(kx)
			var bz := block_center(kz)
			# trotoar
			var sw := MeshInstance3D.new()
			var spm := BoxMesh.new()
			spm.size = Vector3(BLOCK, 0.12, BLOCK)
			sw.mesh = spm
			sw.position = Vector3(bx, -0.02, bz)
			if sidewalk_mat == null:
				sidewalk_mat = _make_sidewalk_mat()
			sw.material_override = sidewalk_mat
			add_child(sw)
			# bangunan 3-4 per petak di sub-grid 2x2, model 3D dari pack kota
			var slots: Array[Vector2] = [Vector2(-4.2, -4.2), Vector2(4.2, -4.2), Vector2(-4.2, 4.2), Vector2(4.2, 4.2)]
			var count := randi_range(3, 4)
			for i in count:
				var sp := slots[i]
				var mesh: Mesh = BLDS[randi_range(0, BLDS.size() - 1)]
				_apply_city_textures(mesh)
				var aabb := mesh.get_aabb()
				# skala anisotropik: X dan Z dipaksa nutup footprint 6.5m biar
				# gedung tinggi-tipis / panel gak jadi garis pas tingginya di-clamp
				var sc_x: float = 6.5 / maxf(aabb.size.x, 1.0)
				var sc_z: float = 6.5 / maxf(aabb.size.z, 1.0)
				var sc_y: float = 6.5 / maxf(maxf(aabb.size.x, aabb.size.z), 1.0)
				var h: float = aabb.size.y * sc_y
				if h > 15.0:
					sc_y = 15.0 / aabb.size.y
					h = 15.0
				elif h < 4.5:
					sc_y = 4.5 / aabb.size.y
					h = 4.5
				var b := StaticBody3D.new()
				b.position = Vector3(bx + sp.x + randf_range(-1.0, 1.0), 0.0, bz + sp.y + randf_range(-1.0, 1.0))
				b.rotation.y = float(randi_range(0, 3)) * PI * 0.5
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				mi.scale = Vector3(sc_x, sc_y, sc_z)
				mi.position = Vector3(0.0, -aabb.position.y * sc_y + 0.04, 0.0)
				b.add_child(mi)
				var cs := CollisionShape3D.new()
				var sh := BoxShape3D.new()
				sh.size = Vector3(6.5, h, 6.5)
				cs.shape = sh
				cs.position = Vector3(0.0, h * 0.5 + 0.04, 0.0)
				b.add_child(cs)
				add_child(b)


func _build_player() -> void:
	player = PlayerScript.new()
	player.main = self
	player.position = Vector3(road_center(3), 0.4, road_center(3))
	add_child(player)


func _spawn_cars() -> void:
	for i in 10:
		var car := CarScript.new()
		car.main = self
		if i < 2:
			# parkir dekat spawn, buat dicolong
			var rc3: float = road_center(3)
			car.position = Vector3(rc3 - 4.0 if i == 0 else rc3 + 4.0, 0.5, rc3 + (12.0 if i == 0 else -12.0))
			car.rotation.y = 0.0
			add_child(car)
			cars.append(car)
			continue
		car.ai = true
		car.ai_axis_x = randf() < 0.5
		car.ai_dir = 1 if randf() < 0.5 else -1
		var k := randi_range(0, N - 1)
		if randf() < 0.4:
			k = 3  # banyak mobil lewat jalan raya
		car.ai_speed = 12.0 if k == 3 else 8.0
		var lane_off: float = 3.5 * float(car.ai_dir) if car.ai_axis_x else -3.5 * float(car.ai_dir)
		var along := randf_range(-(road_center(N - 1) + 4.0), road_center(N - 1) + 4.0)
		car.lane = road_center(k) + lane_off
		if car.ai_axis_x:
			car.position = Vector3(along, 0.5, car.lane)
		else:
			car.position = Vector3(car.lane, 0.5, along)
		add_child(car)
		car._apply_yaw()
		cars.append(car)


func _spawn_peds() -> void:
	for i in 20:
		var ped := PedScript.new()
		ped.main = self
		var kx := randi_range(0, N - 1)
		var kz := randi_range(0, N - 1)
		ped.home = Vector2(block_center(kx), block_center(kz))
		ped.position = random_sidewalk_pos(kx, kz)
		add_child(ped)
		peds.append(ped)


func _spawn_cop(patrol: bool = false) -> void:
	var cop := CopScript.new()
	cop.main = self
	cop.patrol = patrol
	var ang := randf() * TAU
	var dist := randf_range(14.0, 24.0) if patrol else randf_range(38.0, 55.0)
	var pos := get_target_pos() + Vector3(sin(ang) * dist, 0.4, cos(ang) * dist)
	pos.x = clampf(pos.x, -HALF + 4.0, HALF - 4.0)
	pos.z = clampf(pos.z, -HALF + 4.0, HALF - 4.0)
	cop.position = pos
	add_child(cop)
	cops.append(cop)


func _build_audio() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		sfx_players.append(p)
	sfx_thud = _wav_from(_synth_noise(0.14, 16.0))
	sfx_crash = _wav_from(_synth_noise(0.3, 7.0))
	sfx_enter = _synth_tone(210.0, 0.1, "square", 10.0)
	sfx_siren_a = _synth_tone(720.0, 0.4, "sine", 4.0)
	sfx_siren_b = _synth_tone(960.0, 0.4, "sine", 4.0)
	engine_stream = _make_engine_loop()


func _play_sfx(stream: AudioStreamWAV, db: float, pitch: float) -> void:
	var chosen: AudioStreamPlayer = null
	for p in sfx_players:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = sfx_players[0]
	chosen.stream = stream
	chosen.volume_db = db
	chosen.pitch_scale = pitch
	chosen.play()


func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	hp_bar = ProgressBar.new()
	hp_bar.min_value = 0
	hp_bar.max_value = 100
	hp_bar.value = 100
	hp_bar.show_percentage = false
	hp_bar.position = Vector2(24, 20)
	hp_bar.size = Vector2(300, 22)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.1, 0.85)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.85, 0.2, 0.25)
	fill.set_corner_radius_all(4)
	hp_bar.add_theme_stylebox_override("background", bg)
	hp_bar.add_theme_stylebox_override("fill", fill)
	canvas.add_child(hp_bar)
	wanted_label = _make_label("POLISI: 0", 26, Color(0.55, 0.8, 1.0))
	wanted_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	wanted_label.offset_top = 18
	canvas.add_child(wanted_label)
	score_label = _make_label("Skor: 0", 26, Color(1, 0.95, 0.85))
	score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	score_label.offset_top = 18
	canvas.add_child(score_label)
	center_label = _make_label("", 46, Color(1, 0.9, 0.4))
	center_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	canvas.add_child(center_label)
	touch_ctrl = preload("res://touch_controls.gd").new()
	touch_ctrl.main = self
	canvas.add_child(touch_ctrl)
	var hint_text := "WASD gerak | F masuk/keluar mobil | klik/spasi pukul | Q/E kamera"
	if touch_ctrl.using_touch:
		hint_text = "kiri: joystick | kanan: MASUK mobil & PUKUL"
	var hint := _make_label(hint_text, 18, Color(0.95, 0.95, 1.0))
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	hint.offset_bottom = -14
	canvas.add_child(hint)
	over_root = CenterContainer.new()
	over_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	over_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over_root.visible = false
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	var title := _make_label("KAU TUMBANG", 60, Color(1, 0.35, 0.3))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	over_stats = _make_label("", 26, Color(0.9, 0.9, 0.95))
	over_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var btn := Button.new()
	btn.text = "Main Lagi (R)"
	btn.custom_minimum_size = Vector2(220, 48)
	btn.pressed.connect(_restart)
	var btn_center := CenterContainer.new()
	btn_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_center.add_child(btn)
	vbox.add_child(title)
	vbox.add_child(over_stats)
	vbox.add_child(btn_center)
	over_root.add_child(vbox)
	canvas.add_child(over_root)


func _show_center(text: String) -> void:
	center_label.text = text
	if center_tween != null and center_tween.is_valid():
		center_tween.kill()
	center_label.modulate.a = 1.0
	if text == "":
		return
	center_tween = create_tween()
	center_tween.tween_interval(1.4)
	center_tween.tween_property(center_label, "modulate:a", 0.0, 0.8)


func _update_labels() -> void:
	wanted_label.text = "POLISI: %d" % wanted
	score_label.text = "Skor: %d" % score
	hp_bar.value = player.hp


func _make_label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = color
	ls.outline_size = 8
	ls.outline_color = Color(0.0, 0.0, 0.0, 0.85)
	l.label_settings = ls
	l.text = text
	return l


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m


func _make_engine_loop() -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.5
	var n := int(dur * float(rate))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var v: float = sin(TAU * 40.0 * t) * 0.38 + sin(TAU * 80.0 * t) * 0.5 + sin(TAU * 120.0 * t) * 0.24 + sin(TAU * 240.0 * t) * 0.12
		v *= 0.75 + 0.25 * sin(TAU * 4.0 * t)
		data.encode_s16(i * 2, int(clampf(v * 0.5, -1.0, 1.0) * 32000.0))
	var wav := _wav_from(data)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav


func _make_sidewalk_mat() -> StandardMaterial3D:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var tile := Color(0.68, 0.67, 0.65) if ((x / 32) + (y / 32)) % 2 == 0 else Color(0.6, 0.59, 0.58)
			var c := tile
			if x % 32 < 2 or y % 32 < 2:
				c = Color(0.4, 0.4, 0.41)
			var nz := randf_range(-0.05, 0.05)
			img.set_pixel(x, y, Color(c.r + nz, c.g + nz, c.b + nz))
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	m.roughness = 0.95
	return m


func _synth_tone(freq: float, dur: float, kind: String, decay: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(dur * float(rate))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var v: float
		if kind == "square":
			v = 1.0 if fmod(t * freq, 1.0) < 0.5 else -1.0
		else:
			v = sin(TAU * freq * t)
		v *= exp(-t * decay) * 0.45
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	return _wav_from(data)


func _synth_noise(dur: float, decay: float) -> PackedByteArray:
	var rate := 22050
	var n := int(dur * float(rate))
	var data := PackedByteArray()
	data.resize(n * 2)
	var last := 0.0
	for i in n:
		var t := float(i) / float(rate)
		last = last * 0.55 + (randf() * 2.0 - 1.0) * 0.45
		var v := last * exp(-t * decay) * 0.9
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	return data


func _wav_from(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.stereo = false
	wav.data = data
	return wav
