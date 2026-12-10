extends Control
## Virtual controller Kota Kecil: joystick kiri, MASUK mobil + PUKUL kanan.
## Selalu tampil; di HP lewat sentuhan, di desktop juga bisa pakai mouse.

const JOY_R: float = 90.0
const MASUK_R: float = 62.0
const PUKUL_R: float = 78.0
const MOUSE_IDX: int = -100

var main: Node = null
var move_vec: Vector2 = Vector2.ZERO
var pukul_held: bool = false
var masuk_edge: bool = false
var using_touch: bool = false

var _joy_idx: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _pukul_idx: int = -1
var _masuk_idx: int = -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	using_touch = DisplayServer.is_touchscreen_available()
	visible = true


func _masuk_center() -> Vector2:
	return Vector2(size.x - 110.0, size.y - 290.0)


func _pukul_center() -> Vector2:
	return Vector2(size.x - 130.0, size.y - 130.0)


func _release(idx: int) -> void:
	if idx == _joy_idx:
		_joy_idx = -1
		move_vec = Vector2.ZERO
	elif idx == _pukul_idx:
		_pukul_idx = -1
		pukul_held = false
	elif idx == _masuk_idx:
		_masuk_idx = -1


func _release_everything() -> void:
	_joy_idx = -1
	move_vec = Vector2.ZERO
	_pukul_idx = -1
	pukul_held = false
	_masuk_idx = -1
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_everything()


func _press(p: Vector2, idx: int) -> void:
	if p.distance_to(_masuk_center()) <= MASUK_R + 14.0:
		_masuk_idx = idx
		masuk_edge = true
	elif p.distance_to(_pukul_center()) <= PUKUL_R + 16.0:
		_pukul_idx = idx
		pukul_held = true
	elif p.x < size.x * 0.5 and p.y > 110.0:
		_joy_idx = idx
		_joy_origin = p
		move_vec = Vector2.ZERO
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if main != null and main.game_over:
			if t.pressed:
				main._restart()
			return
		if t.pressed:
			_press(t.position, t.index)
		else:
			_release(t.index)
			queue_redraw()
	elif event is InputEventMouseButton:
		var b := event as InputEventMouseButton
		if b.button_index != MOUSE_BUTTON_LEFT:
			return
		if b.pressed:
			if main != null and main.game_over:
				return
			_press(b.position, MOUSE_IDX)
		else:
			_release(MOUSE_IDX)
			queue_redraw()
	elif event is InputEventMouseMotion:
		var d := event as InputEventMouseMotion
		if _joy_idx == MOUSE_IDX:
			var v := d.position - _joy_origin
			if v.length() > JOY_R:
				v = v.normalized() * JOY_R
			move_vec = v / JOY_R
			queue_redraw()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_idx:
			var v2 := sd.position - _joy_origin
			if v2.length() > JOY_R:
				v2 = v2.normalized() * JOY_R
			move_vec = v2 / JOY_R
			queue_redraw()


func _draw() -> void:
	if not visible:
		return
	var f := ThemeDB.fallback_font
	# joystick
	var base := _joy_origin if _joy_idx >= 0 else Vector2(160.0, size.y - 170.0)
	draw_circle(base, JOY_R, Color(1.0, 1.0, 1.0, 0.06))
	draw_arc(base, JOY_R, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.4), 2.0)
	draw_circle(base + move_vec * JOY_R, 34.0, Color(1.0, 1.0, 1.0, 0.3))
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
