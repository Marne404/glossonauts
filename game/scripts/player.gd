extends CharacterBody3D
## Ego-Perspektive: WASD gehen, Maus umschauen, Esc gibt die Maus frei. Sichtbare Arme und Hände.

const Items := preload("res://scripts/items.gd")
const HAND_MODEL := preload("res://assets/extra/hand.glb")
const HAND_SCALE := 0.14
## Drehung der Hand (Neigung, Gieren, Rollen um den Unterarm): ruhig mit dem Handrücken nach oben,
## beim Halten mit der Handfläche nach oben, damit das Ding in der Hand liegt
var pose_idle := Vector3(0.2, 0.2, 1.6)
var pose_hold := Vector3(0.3, 0.0, 3.0)
const SLEEVE_COLOR := Color(0.96, 0.95, 0.92)
const SPEED := 2.4
const MOUSE_SENS := 0.002
const GRAVITY := 9.8
## Ruhelage der Hände relativ zur Kamera (links, rechts)
const REST := [Vector3(-0.3, -0.25, -0.5), Vector3(0.27, -0.23, -0.52)]

var camera: Camera3D
var pitch := 0.0
var touch: Node = null   # touch_controls.gd (optional, nur auf Touch-Geräten)
## false, solange das Menü offen ist (setzt kitchen.gd)
var controls_enabled := true
const PAD_LOOK_SPEED := 2.6
const PAD_DEADZONE := 0.2
var hands: Array[Node3D] = []
var hand_goal := Vector3.INF   # Weltpunkt, nach dem die rechte Hand greift
var hand_time := 0.0
## Hält die rechte Hand gerade etwas? (setzt kitchen.gd)
var holding := false
var _skin_mat := StandardMaterial3D.new()
var _hand_parts: Array[Dictionary] = []


func _ready() -> void:
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.6, 0)
	add_child(camera)
	camera.current = true
	camera.near = 0.03
	_skin_mat.albedo_color = Color("f1c9a0")
	_skin_mat.roughness = 0.55
	_skin_mat.rim_enabled = true
	_skin_mat.rim = 0.25
	# 1 = Wände und Möbel, 8 = offene Türen und Schubladen
	collision_mask = 1 | 8
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	for i in 2:
		_build_hand(i)


## Hand aus dem Modell (Rigged Hand, J-Toastie, CC BY): Fingerknochen lassen sich beugen.
## Aufbau: hand (Position vor der Kamera) -> mirror (links gespiegelt) -> pivot (Drehung) -> Modell
func _build_hand(i: int) -> void:
	var hand := Node3D.new()
	hand.position = REST[i]
	camera.add_child(hand)
	var mirror := Node3D.new()
	mirror.scale = Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)
	hand.add_child(mirror)
	var pivot := Node3D.new()
	mirror.add_child(pivot)
	# Im Modell zeigen die Finger nach -X und die Handfläche nach unten: so drehen, dass die Finger nach vorn (-Z) zeigen
	var align := Node3D.new()
	align.rotation.y = -PI / 2.0
	pivot.add_child(align)
	var model: Node3D = HAND_MODEL.instantiate()
	model.scale = Vector3.ONE * HAND_SCALE
	align.add_child(model)
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		ap.queue_free()
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.material_override = _skin_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Skinned Mesh: Sichtbarkeit nicht nach der Ruhe-AABB abschneiden
		mi.extra_cull_margin = 1.0
	# Handfläche in den Ursprung des Pivots schieben
	var palm := _bone_pos(align, skel, "MiddleF_lower").lerp(_bone_pos(align, skel, "HandMain"), 0.45)
	model.position -= palm
	# Ärmel der Kochjacke über dem Unterarm (Kollegen tragen dieselbe)
	var wrist := Vector3(0, 0.0, 0.075)   # hinter der Handfläche
	var sleeve := CylinderMesh.new()
	sleeve.top_radius = 0.036
	sleeve.bottom_radius = 0.046
	sleeve.height = 0.34
	sleeve.radial_segments = 16
	var cuff := Items.mesh(pivot, sleeve, wrist + Vector3(0, 0.004, 0.17), SLEEVE_COLOR)
	cuff.rotation.x = -PI / 2.0
	cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hem := TorusMesh.new()
	hem.inner_radius = 0.033
	hem.outer_radius = 0.043
	var ring := Items.mesh(pivot, hem, wrist + Vector3(0, 0.004, 0.003), SLEEVE_COLOR.darkened(0.08))
	ring.rotation.x = PI / 2.0
	# Griffpunkt: unter der Handfläche, etwas Richtung Finger
	var grip := Node3D.new()
	grip.name = "Grip"
	grip.position = Vector3(0.0, -0.06, -0.03)
	pivot.add_child(grip)
	var rest := {}
	for b in skel.get_bone_count():
		rest[b] = skel.get_bone_pose_rotation(b)
	hands.append(hand)
	_hand_parts.append({"pivot": pivot, "skel": skel, "rest": rest, "grip": grip, "curl": 0.3})


func _bone_pos(space: Node3D, skel: Skeleton3D, bone: String) -> Vector3:
	var b := skel.find_bone(bone)
	return space.to_local(skel.global_transform * skel.get_bone_global_pose(b).origin) if b >= 0 else Vector3.ZERO


## Finger beugen: 0 = gestreckt, 1 = Faust.
func _apply_curl(part: Dictionary, curl: float) -> void:
	var skel: Skeleton3D = part["skel"]
	var rest: Dictionary = part["rest"]
	for b in skel.get_bone_count():
		var bone := skel.get_bone_name(b)
		var k := 0.0
		if bone.begins_with("Thumb"):
			k = 0.0 if bone == "ThumbRoot" else 0.55
		elif bone.contains("_lower"):
			k = 1.25
		elif bone.contains("_middle") or (bone.contains("_tip") and not bone.ends_with("_end")):
			k = 1.0
		if k > 0.0:
			skel.set_bone_pose_rotation(b, rest[b] * Quaternion(Vector3.BACK, curl * k))


func set_skin(color: Color) -> void:
	_skin_mat.albedo_color = color


## Punkt, an dem ein gehaltenes Ding sitzt (zwischen den Fingern der rechten Hand).
func grip_point() -> Vector3:
	return (_hand_parts[1]["grip"] as Node3D).global_position


## Die rechte Hand greift kurz zu einem Punkt in der Welt.
func reach(point: Vector3, seconds := 0.45) -> void:
	hand_goal = point
	hand_time = seconds


func _process(delta: float) -> void:
	var look := Vector2.ZERO
	if touch != null and touch.active():
		look += touch.take_look()
	if controls_enabled:
		# Gamepad: rechter Stick schaut umher
		look += _pad_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y) * PAD_LOOK_SPEED * delta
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
		var part: Dictionary = _hand_parts[i]
		var reaching := i == 1 and hand_time > 0.0
		var hold := i == 1 and holding and not reaching
		var curl_goal := 0.05 if reaching else (0.62 if hold else 0.28)
		part["curl"] = lerpf(part["curl"], curl_goal, 1.0 - exp(-12.0 * delta))
		_apply_curl(part, part["curl"])
		var pivot: Node3D = part["pivot"]
		var pose: Vector3 = pose_hold if hold else pose_idle
		pivot.quaternion = pivot.quaternion.slerp(Quaternion.from_euler(pose), 1.0 - exp(-12.0 * delta))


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
	# Tastatur, Gamepad und Touch-Joystick gelten gleichzeitig
	var axis := Vector2.ZERO
	if controls_enabled and get_viewport().gui_get_focus_owner() == null:
		axis = Vector2(
			float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))
				- float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
				- float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	if controls_enabled:
		axis += _pad_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	if touch != null and touch.active():
		axis += touch.move
	axis = axis.limit_length(1.0)
	var dir := transform.basis * Vector3(axis.x, 0.0, axis.y)
	velocity.x = dir.x * SPEED
	velocity.z = dir.z * SPEED
	move_and_slide()


## Gamepad-Stick (erstes verbundenes Gamepad), mit Totzone.
func _pad_stick(ax: JoyAxis, ay: JoyAxis) -> Vector2:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return Vector2.ZERO
	var v := Vector2(Input.get_joy_axis(pads[0], ax), Input.get_joy_axis(pads[0], ay))
	if v.length() < PAD_DEADZONE:
		return Vector2.ZERO
	return v * ((v.length() - PAD_DEADZONE) / (1.0 - PAD_DEADZONE)) / v.length()


## Was schaut der Spieler gerade an?
func look_hit(distance: float = 3.0) -> Dictionary:
	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * distance
	var q := PhysicsRayQueryParameters3D.create(from, to, 7)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)
