extends Control
## Virtual controller Kota Kecil: joystick kiri, MASUK mobil + PUKUL kanan.
## Tahan banting soal index sentuhan: di web mobile, engine bisa kirim index
## yang tidak konsisten per jari (bug iOS web), jadi peran ditentukan dari
## zona layar dan semua kontrol dilepas saat jumlah jari aktif balik ke nol.
## Di desktop tetap bisa pakai mouse (klik-tahan sisi kiri = joystick).

const JOY_R: float = 90.0
const MASUK_R: float = 62.0
const PUKUL_R: float = 78.0
const MOUSE_IDX: int = -100

var main: Node = null
var move_vec: Vector2 = Vector2.ZERO
var pukul_held: bool = false
var masuk_edge: bool = false
# mode mobil: tombol GAS/BRAKE kanan, joystick kiri jadi setir
var gas_held: bool = false
var brake_held: bool = false
var _gas_idx: int = -1
var _brake_idx: int = -1
var using_touch: bool = false

var _joy_active: bool = false
var _joy_idx: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _pukul_idx: int = -1
var _fingers: int = 0
var cam_vec: Vector2 = Vector2.ZERO
var _cam_active: bool = false
var _cam_idx: int = -1
var _cam_origin: Vector2 = Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	using_touch = DisplayServer.is_touchscreen_available()
	visible = true


func _masuk_center() -> Vector2:
	return Vector2(size.x - 110.0, size.y - 290.0)


func _pukul_center() -> Vector2:
	return Vector2(size.x - 130.0, size.y - 130.0)


func _gas_center() -> Vector2:
	return Vector2(size.x - 130.0, size.y - 140.0)


func _brake_center() -> Vector2:
	return Vector2(size.x - 272.0, size.y - 140.0)


func in_car_mode() -> bool:
	return main != null and main.in_car != null


func _in_joy_zone(p: Vector2) -> bool:
	return p.x < size.x * 0.5 and p.y > 110.0


func _release_all() -> void:
	_joy_active = false
	_joy_idx = -1
	move_vec = Vector2.ZERO
	pukul_held = false
	_pukul_idx = -1
	gas_held = false
	brake_held = false
	_gas_idx = -1
	_brake_idx = -1
	_cam_active = false
	_cam_idx = -1
	cam_vec = Vector2.ZERO
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_fingers = 0
		_release_all()


func _update_drag(p: Vector2) -> void:
	if not _joy_active:
		return
	var v := p - _joy_origin
	if v.length() > JOY_R:
		v = v.normalized() * JOY_R
	move_vec = v / JOY_R
	queue_redraw()


func _update_cam_drag(p: Vector2) -> void:
	if not _cam_active:
		return
	var v := p - _cam_origin
	if v.length() > JOY_R:
		v = v.normalized() * JOY_R
	cam_vec = v / JOY_R
	queue_redraw()


func _is_emulated(ev: InputEvent) -> bool:
	return ev.device == InputEvent.DEVICE_ID_EMULATION


func _press(p: Vector2, idx: int) -> void:
	if in_car_mode():
		if p.distance_to(_gas_center()) <= MASUK_R + 16.0:
			gas_held = true
			_gas_idx = idx
		elif p.distance_to(_brake_center()) <= MASUK_R + 16.0:
			brake_held = true
			_brake_idx = idx
		elif p.distance_to(_masuk_center()) <= 46.0 + 14.0:
			masuk_edge = true
		elif _in_joy_zone(p) and not _joy_active:
			_joy_active = true
			_joy_idx = idx
			_joy_origin = p
			move_vec = Vector2.ZERO
		elif p.x >= size.x * 0.5 and p.y > 110.0 and not _cam_active:
			_cam_active = true
			_cam_idx = idx
			_cam_origin = p
			cam_vec = Vector2.ZERO
		queue_redraw()
		return
	if p.distance_to(_masuk_center()) <= MASUK_R + 14.0:
		masuk_edge = true
	elif p.distance_to(_pukul_center()) <= PUKUL_R + 16.0:
		pukul_held = true
		_pukul_idx = idx
	elif _in_joy_zone(p) and not _joy_active:
		_joy_active = true
		_joy_idx = idx
		_joy_origin = p
		move_vec = Vector2.ZERO
	elif p.x >= size.x * 0.5 and p.y > 110.0 and not _cam_active:
		_cam_active = true
		_cam_idx = idx
		_cam_origin = p
		cam_vec = Vector2.ZERO
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_fingers += 1
			if main != null and main.game_over:
				main._restart()
			else:
				_press(t.position, t.index)
		else:
			_fingers = maxi(0, _fingers - 1)
			if _fingers == 0:
				_release_all()
			elif t.index == _joy_idx:
				_joy_active = false
				_joy_idx = -1
				move_vec = Vector2.ZERO
				queue_redraw()
			elif t.index == _pukul_idx:
				pukul_held = false
				_pukul_idx = -1
				queue_redraw()
			elif t.index == _gas_idx:
				gas_held = false
				_gas_idx = -1
				queue_redraw()
			elif t.index == _brake_idx:
				brake_held = false
				_brake_idx = -1
				queue_redraw()
			elif t.index == _cam_idx:
				_cam_active = false
				_cam_idx = -1
				cam_vec = Vector2.ZERO
				queue_redraw()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _joy_active and (sd.index == _joy_idx or sd.position.x < size.x * 0.5):
			_update_drag(sd.position)
		elif _cam_active and (sd.index == _cam_idx or sd.position.x >= size.x * 0.5):
			_update_cam_drag(sd.position)
	elif event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index != MOUSE_BUTTON_LEFT:
			return
		if _is_emulated(b) and _fingers > 0:
			return  # jalur sentuhan asli yang lagi pegang kendali
		if b.pressed:
			if main != null and main.game_over:
				return
			_press(b.position, MOUSE_IDX)
		else:
			_release_all()
	elif event is InputEventMouseMotion:
		var d := event as InputEventMouseMotion
		if _joy_active and (_joy_idx == MOUSE_IDX or _is_emulated(d)):
			_update_drag(d.position)
		elif _cam_active and (_cam_idx == MOUSE_IDX or _is_emulated(d)):
			_update_cam_drag(d.position)


func _draw() -> void:
	if not visible:
		return
	var f := ThemeDB.fallback_font
	# joystick
	var base := _joy_origin if _joy_active else Vector2(160.0, size.y - 170.0)
	draw_circle(base, JOY_R, Color(1.0, 1.0, 1.0, 0.06))
	draw_arc(base, JOY_R, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.4), 2.0)
	draw_circle(base + move_vec * JOY_R, 34.0, Color(1.0, 1.0, 1.0, 0.3))
	# joystick kamera (kanan atas)
	if size.y > 640.0:
		var cc := Vector2(size.x - 130.0, size.y - 470.0)
		draw_circle(cc, 70.0, Color(1.0, 1.0, 1.0, 0.05))
		draw_arc(cc, 70.0, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.3), 2.0)
		draw_circle(cc + cam_vec * 70.0, 26.0, Color(1.0, 1.0, 1.0, 0.25))
		draw_string(f, cc + Vector2(-70.0, -78.0), "KAMERA", HORIZONTAL_ALIGNMENT_CENTER, 140.0, 15, Color(1.0, 1.0, 1.0, 0.55))
	if in_car_mode():
		# mode mobil: TURUN kecil di atas, GAS + BRAKE di kanan
		var mc2 := _masuk_center()
		draw_circle(mc2, 46.0, Color(0.2, 0.45, 0.85, 0.4))
		draw_arc(mc2, 46.0, 0.0, TAU, 40, Color(0.7, 0.85, 1.0, 0.6), 2.5)
		draw_string(f, mc2 + Vector2(-46.0, 6.0), "TURUN", HORIZONTAL_ALIGNMENT_CENTER, 92.0, 16, Color(0.9, 0.95, 1.0, 0.95))
		var gc := _gas_center()
		var g_col := Color(0.2, 0.75, 0.3, 0.55) if gas_held else Color(0.2, 0.75, 0.3, 0.3)
		draw_circle(gc, MASUK_R + 18.0, g_col)
		draw_arc(gc, MASUK_R + 18.0, 0.0, TAU, 48, Color(0.7, 1.0, 0.8, 0.65), 3.0)
		draw_string(f, gc + Vector2(-MASUK_R - 18.0, 8.0), "GAS", HORIZONTAL_ALIGNMENT_CENTER, (MASUK_R + 18.0) * 2.0, 24, Color(0.9, 1.0, 0.9, 0.95))
		var bc := _brake_center()
		var b_col := Color(0.9, 0.45, 0.15, 0.55) if brake_held else Color(0.9, 0.45, 0.15, 0.3)
		draw_circle(bc, MASUK_R, b_col)
		draw_arc(bc, MASUK_R, 0.0, TAU, 48, Color(1.0, 0.85, 0.7, 0.65), 2.5)
		draw_string(f, bc + Vector2(-MASUK_R, 7.0), "BRAKE", HORIZONTAL_ALIGNMENT_CENTER, MASUK_R * 2.0, 20, Color(1.0, 0.95, 0.9, 0.95))
		return
	# tombol MASUK / TURUN mobil
	var mc := _masuk_center()
	var masuk_txt := "TURUN" if (main != null and main.in_car != null) else "MASUK"
	draw_circle(mc, MASUK_R, Color(0.2, 0.45, 0.85, 0.4))
	draw_arc(mc, MASUK_R, 0.0, TAU, 40, Color(0.7, 0.85, 1.0, 0.6), 2.5)
	draw_string(f, mc + Vector2(-MASUK_R, 7.0), masuk_txt, HORIZONTAL_ALIGNMENT_CENTER, MASUK_R * 2.0, 20, Color(0.9, 0.95, 1.0, 0.95))
	# tombol PUKUL
	var pc := _pukul_center()
	var pk_col := Color(0.85, 0.25, 0.25, 0.45) if pukul_held else Color(0.85, 0.25, 0.25, 0.25)
	draw_circle(pc, PUKUL_R, pk_col)
	draw_arc(pc, PUKUL_R, 0.0, TAU, 48, Color(1.0, 0.8, 0.7, 0.65), 2.5)
	draw_string(f, pc + Vector2(-PUKUL_R, 7.0), "PUKUL", HORIZONTAL_ALIGNMENT_CENTER, PUKUL_R * 2.0, 22, Color(1.0, 0.95, 0.9, 0.95))
