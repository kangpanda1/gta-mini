extends Node3D
## Kota Kecil: mini open-world ala GTA, low-poly, semua digambar kode.
## Jalan kaki, masuk mobil (F), tabrak-pukul warga, polisi ngejar.

const BLOCK: float = 18.0
const ROAD: float = 10.0
const CELL: float = BLOCK + ROAD
const N: int = 7
const HALF: float = CELL * float(N) * 0.5

const PlayerScript := preload("res://player.gd")
const CarScript := preload("res://car.gd")
const PedScript := preload("res://ped.gd")
const CopScript := preload("res://cop.gd")

var player: CharacterBody3D
var cam: Camera3D
var cam_yaw: float = 0.0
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
var dbg_done: bool = false
var build_flags: String = ""

var hp_bar: ProgressBar
var wanted_label: Label
var score_label: Label
var center_label: Label
var center_tween: Tween
var over_root: Control
var over_stats: Label
var dbg_label: Label
var sfx_players: Array = []
var sfx_thud: AudioStreamWAV
var sfx_crash: AudioStreamWAV
var sfx_enter: AudioStreamWAV
var sfx_siren_a: AudioStreamWAV
var sfx_siren_b: AudioStreamWAV


func _ready() -> void:
	_build_camera()
	_build_environment()
	_build_city()
	_build_audio()
	_build_player()
	_spawn_cars()
	_spawn_peds()
	_build_hud()
	_show_center("Selamat datang di Kota Kecil!")


func _process(delta: float) -> void:
	if player == null:
		return
	_update_camera(delta)
	if game_over:
		return
	play_t += delta
	score += 1
	if not dbg_done:
		dbg_done = true
		var meshes := 0
		for m in get_children():
			if m is MeshInstance3D:
				meshes += 1
		print("DBG direct_children=", get_child_count(), " top_meshes=", meshes)
		print("DBG cam_pos=", cam.global_position, " current=", cam.current)
		print("DBG player_pos=", player.global_position)
		var bi := 0
		for m in get_children():
			if m is StaticBody3D and bi < 3:
				bi += 1
				print("DBG building pos=", m.global_position, " vis=", m.is_visible_in_tree(), " kids=", m.get_child_count())
		var ci := 0
		for m in get_children():
			if m.get_class() == "CharacterBody3D" and m != player and ci < 2:
				ci += 1
				print("DBG body pos=", m.global_position, " vis=", m.is_visible_in_tree())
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
	in_car.set_physics_process(true)
	player.active = false
	player.visible = false
	player.col.disabled = true
	_play_sfx(sfx_enter, -6.0, 1.0)
	_show_center("Nyala mesin! joystick atas = gas")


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
	var target: Vector3 = get_target_pos() + Vector3(0.0, 1.6, 0.0)
	var desired: Vector3 = target + Vector3(sin(cam_yaw) * 9.0, 6.5, cos(cam_yaw) * 9.0)
	cam.global_position = desired
	cam.look_at(target)


func _update_wanted(delta: float) -> void:
	# spawn polisi sesuai bintang
	if cops.size() < wanted:
		cop_spawn_t -= delta
		if cop_spawn_t <= 0.0:
			cop_spawn_t = 1.4
			_spawn_cop()
	elif cops.size() > wanted:
		var c: Node = cops.pop_back()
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


func random_sidewalk_pos() -> Vector3:
	var kx := randi_range(0, N - 1)
	var kz := randi_range(0, N - 1)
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
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.5, 0.62, 0.75)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.72, 0.76, 0.8)
	e.ambient_light_energy = 0.75
	world_env.environment = e
	add_child(world_env)

	build_flags += "environment "

func _build_city() -> void:
	var ground := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(CELL * float(N) + 60.0, 0.4, CELL * float(N) + 60.0)
	ground.mesh = gm
	ground.position.y = -0.2
	ground.material_override = _mat(Color(0.2, 0.21, 0.23))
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
			spm.size = Vector3(BLOCK, 0.06, BLOCK)
			sw.mesh = spm
			sw.position = Vector3(bx, -0.01, bz)
			sw.material_override = _mat(Color(0.42, 0.43, 0.45))
			add_child(sw)
			# bangunan 3-4 per petak di sub-grid 2x2
			var slots: Array[Vector2] = [Vector2(-4.2, -4.2), Vector2(4.2, -4.2), Vector2(-4.2, 4.2), Vector2(4.2, 4.2)]
			var count := randi_range(3, 4)
			for i in count:
				var s := slots[i]
				var w := randf_range(5.5, 7.5)
				var d := randf_range(5.5, 7.5)
				var h := randf_range(4.0, 14.0)
				var b := StaticBody3D.new()
				b.position = Vector3(bx + s.x + randf_range(-1.0, 1.0), 0.0, bz + s.y + randf_range(-1.0, 1.0))
				var mi := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(w, h, d)
				mi.mesh = bm
				mi.position = Vector3(0.0, h * 0.5 + 0.04, 0.0)
				mi.material_override = _mat(palette[randi_range(0, palette.size() - 1)])
				b.add_child(mi)
				var cs := CollisionShape3D.new()
				var sh := BoxShape3D.new()
				sh.size = Vector3(w, h, d)
				cs.shape = sh
				cs.position = mi.position
				b.add_child(cs)
				add_child(b)

	build_flags += "city "

func _build_player() -> void:
	player = PlayerScript.new()
	player.main = self
	player.position = Vector3(road_center(3), 0.4, road_center(3))
	add_child(player)

	build_flags += "player "

func _spawn_cars() -> void:
	for i in 10:
		var car := CarScript.new()
		car.main = self
		var along_x := randf() < 0.5
		var k := randi_range(0, N)
		var along := randf_range(-HALF + 6.0, HALF - 6.0)
		var lane: float = road_center(k) + (2.6 if randf() < 0.5 else -2.6)
		var yaw := 0.0
		if along_x:
			car.position = Vector3(along, 0.5, lane)
			yaw = PI * 0.5 if randf() < 0.5 else -PI * 0.5
		else:
			car.position = Vector3(lane, 0.5, along)
			yaw = 0.0 if randf() < 0.5 else PI
		car.rotation.y = yaw
		add_child(car)
		cars.append(car)

	build_flags += "cars "

func _spawn_peds() -> void:
	for i in 14:
		var ped := PedScript.new()
		ped.main = self
		ped.position = random_sidewalk_pos()
		add_child(ped)
		peds.append(ped)

	build_flags += "peds "

func _spawn_cop() -> void:
	var cop := CopScript.new()
	cop.main = self
	var ang := randf() * TAU
	var dist := randf_range(38.0, 55.0)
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

	build_flags += "audio "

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
	dbg_label = _make_label("", 14, Color(0.4, 1.0, 0.4))
	dbg_label.position = Vector2(24, 50)
	canvas.add_child(dbg_label)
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

	build_flags += "hud "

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
	var objs := get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)
	var bpos := "none"
	for m in get_children():
		if m is StaticBody3D:
			bpos = str(m.global_position.snapped(Vector3(1, 1, 1)))
			break
	dbg_label.text = "flags:%s | objs_in_frame:%d | cam:%s | bld0:%s" % [build_flags, objs, str(cam.global_position.snapped(Vector3(1, 1, 1))), bpos]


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
