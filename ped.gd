extends CharacterBody3D
## Warga: jalan santai di trotoar, kegdepuk = tumbang lalu bangkit lagi.

const SPEED: float = 1.3
const REVIVE_DELAY: float = 8.0

var main: Node3D
var knocked: bool = false
var dir := Vector3.ZERO
var timer: float = 0.0
var body_root: Node3D


func _ready() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	var shirt := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.45, 0.6, 0.28)
	shirt.mesh = sm
	shirt.position = Vector3(0.0, 1.0, 0.0)
	var palette: Array[Color] = [
		Color(0.9, 0.85, 0.3), Color(0.4, 0.7, 0.9), Color(0.85, 0.5, 0.75),
		Color(0.6, 0.85, 0.5), Color(0.9, 0.6, 0.3)
	]
	shirt.material_override = _mat(palette[randi_range(0, palette.size() - 1)])
	body_root.add_child(shirt)
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.28, 0.28, 0.28)
	head.mesh = hm
	head.position = Vector3(0.0, 1.45, 0.0)
	head.material_override = _mat(Color(0.9, 0.75, 0.6))
	body_root.add_child(head)
	var legs := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.38, 0.65, 0.24)
	legs.mesh = lm
	legs.position = Vector3(0.0, 0.33, 0.0)
	legs.material_override = _mat(Color(0.25, 0.25, 0.3))
	body_root.add_child(legs)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.5
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.8, 0.0)
	add_child(shape)
	_pick_dir()


func _pick_dir() -> void:
	var d := randi_range(0, 3)
	if d == 0:
		dir = Vector3(1, 0, 0)
	elif d == 1:
		dir = Vector3(-1, 0, 0)
	elif d == 2:
		dir = Vector3(0, 0, 1)
	else:
		dir = Vector3(0, 0, -1)


func _physics_process(delta: float) -> void:
	if knocked:
		timer -= delta
		if timer <= 0.0:
			_revive()
		return
	velocity = dir * SPEED
	velocity.y = -4.0
	move_and_slide()
	if get_slide_collision_count() > 0:
		var old := dir
		_pick_dir()
		if dir == old:
			dir = -old
	var p := global_position
	if absf(p.x) > main.HALF - 2.0 or absf(p.z) > main.HALF - 2.0:
		dir = -dir
		global_position = Vector3(clampf(p.x, -(main.HALF - 2.0), main.HALF - 2.0), p.y, clampf(p.z, -(main.HALF - 2.0), main.HALF - 2.0))
	body_root.rotation.y = atan2(dir.x, dir.z)


func knock() -> void:
	if knocked:
		return
	knocked = true
	timer = REVIVE_DELAY
	body_root.rotation.x = PI * 0.5
	body_root.position.y = 0.2


func knock_by_car(by_player: bool = true) -> void:
	if knocked:
		return
	knocked = true
	timer = REVIVE_DELAY
	body_root.rotation.x = PI * 0.5
	body_root.position.y = 0.5


func _revive() -> void:
	knocked = false
	body_root.rotation.x = 0.0
	body_root.position.y = 0.0
	global_position = main.random_sidewalk_pos()
	_pick_dir()


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	return m
