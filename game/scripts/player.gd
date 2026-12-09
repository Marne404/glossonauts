extends CharacterBody3D
## Ego-Perspektive: WASD gehen, Maus umschauen, Esc gibt die Maus frei. Sichtbare Arme und Hände.

const Items := preload("res://scripts/items.gd")
const SPEED := 2.4
const MOUSE_SENS := 0.002
const GRAVITY := 9.8
## Ruhelage der Hände relativ zur Kamera (links, rechts)
const REST := [Vector3(-0.33, -0.34, -0.5), Vector3(0.28, -0.3, -0.55)]

var camera: Camera3D
var pitch := 0.0
var touch: Node = null   # touch_controls.gd (optional, nur auf Touch-Geräten)
var hands: Array[Node3D] = []
var hand_goal := Vector3.INF   # Weltpunkt, nach dem die rechte Hand greift
var hand_time := 0.0
var skin := Color("f1c9a0")
var _arm_meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.6, 0)
	add_child(camera)
	camera.current = true
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	collision_mask = 9 # feste Geometrie und geöffnete Türen (Physik-Layer 4)
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	for i in 2:
		var hand := Node3D.new()
		hand.position = REST[i]
		camera.add_child(hand)
		var palm := SphereMesh.new()
		palm.radius = 0.055
		palm.height = 0.1
		_arm_meshes.append(Items.mesh(hand, palm, Vector3(0, -0.045, 0.01), skin))
		var thumb := SphereMesh.new()
		thumb.radius = 0.022
		thumb.height = 0.06
		var t := Items.mesh(hand, thumb, Vector3(0.05 if i == 0 else -0.05, -0.02, -0.01), skin)
		t.rotation.z = 0.6 if i == 0 else -0.6
		_arm_meshes.append(t)
		var sleeve := CapsuleMesh.new()
		sleeve.radius = 0.05
		sleeve.height = 0.42
		var s := Items.mesh(hand, sleeve, Vector3(0.03 if i == 1 else -0.03, -0.12, 0.2), Color(0.96, 0.95, 0.92))
		s.rotation.x = 1.15
		hands.append(hand)


func set_skin(color: Color) -> void:
	for m in _arm_meshes:
		m.material_override = Items.mat(color)


## Die rechte Hand greift kurz zu einem Punkt in der Welt.
func reach(point: Vector3, seconds := 0.45) -> void:
	hand_goal = point
	hand_time = seconds


func _process(delta: float) -> void:
	if touch != null and touch.enabled:
		var look: Vector2 = touch.take_look()
		if look != Vector2.ZERO:
			rotate_y(-look.x)
			pitch = clampf(pitch - look.y, -1.2, 1.2)
			camera.rotation.x = pitch
	hand_time -= delta
	for i in 2:
		var target: Vector3 = REST[i]
		if i == 1 and hand_time > 0.0:
			var local := camera.to_local(hand_goal)
			# Armlänge begrenzen, damit die Hand am Arm bleibt
			target = REST[i] + (local - REST[i]).limit_length(0.75)
		hands[i].position = hands[i].position.lerp(target, 1.0 - exp(-14.0 * delta))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = (event as InputEventMouseMotion).relative
		rotate_y(-rel.x * MOUSE_SENS)
		pitch = clampf(pitch - rel.y * MOUSE_SENS, -1.2, 1.2)
		camera.rotation.x = pitch
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	var axis := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if touch != null and touch.enabled:
		axis = touch.move
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or axis.length() == 0.0:
		axis = Vector2.ZERO
	else:
		axis = axis.normalized()
	var dir := transform.basis * Vector3(axis.x, 0.0, axis.y)
	velocity.x = dir.x * SPEED
	velocity.z = dir.z * SPEED
	move_and_slide()


## Was schaut der Spieler gerade an?
func look_hit(distance: float = 3.0) -> Dictionary:
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * distance
	var q := PhysicsRayQueryParameters3D.create(from, to, 6) # interaction targets only: layer 2 (ingredients) and 3 (fixtures/handles)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)
