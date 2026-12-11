extends CharacterBody3D
## Ego-Perspektive: WASD gehen, Maus umschauen, Esc gibt die Maus frei. Sichtbare Arme und Hände.

const Items := preload("res://scripts/items.gd")
const SCOUT_SHADER := preload("res://shaders/scout.gdshader")
## Drehung der Hand (Neigen, Gieren, Rollen um den Unterarm): in Ruhe Handrücken oben, Daumen innen;
## beim Halten zur Seite gedreht, das Ding liegt an der Handinnenseite
var pose_idle := Vector3(0.38, 0.25, 0.12)
var pose_hold := Vector3(0.3, 0.2, -1.3)
var pose_reach := Vector3(0.1, 0.05, -0.3)
const SPEED := 2.4
const MOUSE_SENS := 0.002
const GRAVITY := 9.8
## Ruhelage der Hände relativ zur Kamera (links, rechts)
const REST := [Vector3(-0.26, -0.24, -0.46), Vector3(0.24, -0.22, -0.47)]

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
## Haut- und Ärmelfarbe wie bei der eigenen Spielfigur (Scout, siehe kitchen.gd)
var _skin_mat := ShaderMaterial.new()
var _sleeve_mat := ShaderMaterial.new()
var _hand_parts: Array[Dictionary] = []


func _ready() -> void:
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.6, 0)
	add_child(camera)
	camera.current = true
	camera.near = 0.03
	for m in [_skin_mat, _sleeve_mat]:
		m.shader = SCOUT_SHADER
	_sleeve_mat.set_shader_parameter("cloth", 1.0)
	set_look(Scout.SKIN_COLORS[10], Scout.OUTFIT_COLORS[2])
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


## Hände im Stil der Spielfiguren: Fäustling mit Daumen am Unterarm (wie Scout._build_arm).
## Aufbau: hand (Position vor der Kamera) -> mirror (links gespiegelt) -> pivot (Drehung am Handgelenk)
## Achsen im Pivot: Finger nach vorn (-Z), Handrücken nach oben (+Y), Daumen nach innen (-X bei der rechten Hand)
func _build_hand(i: int) -> void:
	var hand := Node3D.new()
	hand.position = REST[i]
	camera.add_child(hand)
	var mirror := Node3D.new()
	mirror.scale = Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)
	hand.add_child(mirror)
	var pivot := Node3D.new()
	mirror.add_child(pivot)
	# Unterarm (Haut, die Figuren tragen kurze Ärmel) vom Handgelenk zur Kamera hin
	var arm := _part(pivot, Mesh3.capsule(0.045, 0.05, 0.3), _skin_mat)
	arm.rotation.x = -PI / 2.0
	arm.position = Vector3(0, 0, 0.02)
	# Ärmelsaum ganz unten im Bild
	var sleeve := _part(pivot, Mesh3.capsule(0.068, 0.07, 0.12), _sleeve_mat)
	sleeve.rotation.x = -PI / 2.0
	sleeve.position = Vector3(0, 0, 0.3)
	# Fäustling: breit, flach, nach vorn gerundet
	var mitten := _part(pivot, Mesh3.blob(Vector3(0.066, 0.042, 0.074), 2.1, 10, 14), _skin_mat)
	mitten.position = Vector3(0, 0, -0.058)
	# Daumen innen, etwas unter dem Handrücken
	var thumb_root := Node3D.new()
	thumb_root.position = Vector3(-0.052, -0.01, -0.03)
	pivot.add_child(thumb_root)
	var thumb := _part(thumb_root, Mesh3.blob(Vector3(0.024, 0.022, 0.038), 2.0, 6, 10), _skin_mat)
	thumb.position = Vector3(-0.006, 0, -0.022)
	# Griffpunkt: an der Handinnenseite
	var grip := Node3D.new()
	grip.name = "Grip"
	grip.position = Vector3(0.0, -0.068, -0.062)
	pivot.add_child(grip)
	hands.append(hand)
	_hand_parts.append({"pivot": pivot, "mitten": mitten, "thumb": thumb_root, "grip": grip, "curl": 0.3})


func _part(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Greifen: 0 = offen (Daumen abgespreizt, Hand flach), 1 = zu (Daumen anliegend, Hand gewölbt).
func _apply_curl(part: Dictionary, curl: float) -> void:
	var thumb: Node3D = part["thumb"]
	thumb.rotation = Vector3(lerpf(0.0, -0.5, curl), lerpf(0.55, -0.15, curl), 0.0)
	var mitten: Node3D = part["mitten"]
	mitten.scale = Vector3(1.0, lerpf(0.85, 1.2, curl), lerpf(1.08, 0.88, curl))


func set_look(skin: Color, outfit: Color) -> void:
	_skin_mat.set_shader_parameter("color", skin)
	_sleeve_mat.set_shader_parameter("color", outfit)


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
		var pose: Vector3 = pose_reach if reaching else (pose_hold if hold else pose_idle)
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
