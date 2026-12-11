extends CharacterBody3D
## Polisi: ngejar pemain, gepuk kalau dapet. Tabrak mobil = tumbang.

const SPEED: float = 5.6
const HIT_RANGE: float = 1.7
const HIT_COOLDOWN: float = 0.9
const HIT_DAMAGE: int = 9

var main: Node3D
var patrol: bool = false
var pdir := Vector3.ZERO
var knocked: bool = false
var knock_t: float = 0.0
var hit_cd: float = 0.0
var body_root: Node3D


func _ready() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.6, 0.7, 0.34)
	torso.mesh = tm
	torso.position = Vector3(0.0, 1.05, 0.0)
	torso.material_override = _mat(Color(0.15, 0.25, 0.65))
	body_root.add_child(torso)
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.34, 0.34, 0.34)
	head.mesh = hm
	head.position = Vector3(0.0, 1.6, 0.0)
	head.material_override = _mat(Color(0.15, 0.4, 0.85))
	body_root.add_child(head)
	var legs := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.5, 0.7, 0.3)
	legs.mesh = lm
	legs.position = Vector3(0.0, 0.35, 0.0)
	legs.material_override = _mat(Color(0.1, 0.12, 0.2))
	body_root.add_child(legs)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.7
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	add_child(shape)


func _physics_process(delta: float) -> void:
	if knocked:
		knock_t -= delta
		if knock_t <= 0.0:
			queue_free()
		return
	if main.game_over or main.player == null:
		return
	hit_cd = maxf(hit_cd - delta, 0.0)
	if main.wanted <= 0 and patrol:
		_patrol_walk(delta)
		return
	var to: Vector3 = main.get_target_pos() - global_position
	to.y = 0.0
	var dist := to.length()
	if dist > 0.1:
		var wish := to / dist
		velocity.x = wish.x * SPEED
		velocity.z = wish.z * SPEED
	velocity.y = -8.0
	move_and_slide()
	# jangan nyangkut nempel tembok border pas ngejar
	var cp := global_position
	if absf(cp.x) > main.HALF - 4.0 or absf(cp.z) > main.HALF - 4.0:
		global_position = Vector3(clampf(cp.x, -(main.HALF - 4.0), main.HALF - 4.0), cp.y, clampf(cp.z, -(main.HALF - 4.0), main.HALF - 4.0))
	body_root.rotation.y = atan2(to.x, to.z)
	if dist < HIT_RANGE and hit_cd <= 0.0:
		hit_cd = HIT_COOLDOWN
		main.player.take_damage(HIT_DAMAGE, global_position)
		main._play_sfx(main.sfx_thud, -6.0, 0.9)


func _patrol_walk(delta: float) -> void:
	if pdir == Vector3.ZERO:
		_pick_pdir()
	velocity = pdir * 2.0
	velocity.y = -8.0
	move_and_slide()
	if get_slide_collision_count() > 0:
		_pick_pdir()
	var p := global_position
	if absf(p.x) > main.HALF - 3.0 or absf(p.z) > main.HALF - 3.0:
		pdir = -pdir
		global_position = Vector3(clampf(p.x, -(main.HALF - 3.0), main.HALF - 3.0), p.y, clampf(p.z, -(main.HALF - 3.0), main.HALF - 3.0))
	body_root.rotation.y = atan2(pdir.x, pdir.z)


func _pick_pdir() -> void:
	var d := randi_range(0, 3)
	if d == 0:
		pdir = Vector3(1, 0, 0)
	elif d == 1:
		pdir = Vector3(-1, 0, 0)
	elif d == 2:
		pdir = Vector3(0, 0, 1)
	else:
		pdir = Vector3(0, 0, -1)
	body_root.rotation.y = atan2(pdir.x, pdir.z)


func knock_by_car(by_player: bool = true) -> void:
	if knocked:
		return
	knocked = true
	knock_t = 6.0
	body_root.rotation.x = PI * 0.5
	body_root.position.y = 0.5
	if by_player:
		main.on_chaos(150)
		main.add_wanted(1)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.8
	return m
