extends CharacterBody3D
## Ego-Perspektive: WASD gehen, Maus umschauen, Esc gibt die Maus frei. Sichtbare Arme und Hände.

const Items := preload("res://scripts/items.gd")
const World := preload("res://scripts/world.gd")
const SCOUT_SHADER := preload("res://shaders/scout.gdshader")
## Drehung der Hand (Neigen, Gieren, Rollen um den Unterarm): in Ruhe Handrücken oben, Daumen innen;
## beim Halten zur Seite gedreht, das Ding liegt an der Handinnenseite
var pose_idle := Vector3(0.42, 0.42, -0.35)
var pose_hold := Vector3(0.35, 0.3, -1.25)
var pose_reach := Vector3(0.15, 0.1, -0.5)
const SPEED := 2.4
## Anlaufen und Abbremsen (m/s²): weich, aber ohne Rutschen
const ACCEL := 16.0
const BRAKE := 22.0
const EYE := 1.6
## Ein Schritt (für das leise Tappen)
signal stepped
const MOUSE_SENS := 0.002
const GRAVITY := 9.8
const PRESS := 0.42
## Ruhelage der Hände relativ zur Kamera (links, rechts)
const REST := [Vector3(-0.25, -0.25, -0.44), Vector3(0.24, -0.24, -0.45)]

var camera: Camera3D
var pitch := 0.0
var touch: Node = null   # touch_controls.gd (optional, nur auf Touch-Geräten)
## Ohne Maus: Pfeiltasten drehen und gehen, das nächste Ding wird von selbst ausgewählt (key_aim.gd).
## Geht an, sobald man eine Pfeiltaste oder die Leertaste drückt, und wieder aus, wenn die Maus sich bewegt.
var key_mode := false
## Worauf der Blick sich ohne Maus richtet (INF = geradeaus)
var aim_point := Vector3.INF
var _turn := 0.0
const TURN_SPEED := 2.1
## false, solange das Menü offen ist (setzt kitchen.gd)
var controls_enabled := true
const PAD_LOOK_SPEED := 2.6
const PAD_DEADZONE := 0.2
var hands: Array[Node3D] = []
var hand_goal := Vector3.INF   # Weltpunkt, nach dem die rechte Hand greift
var hand_time := 0.0
var press_time := 0.0          # drückt gerade einen Knopf auf dem, was sie hält (press)
## Hält die rechte Hand gerade etwas? (setzt kitchen.gd)
var holding := false
## Haut- und Ärmelfarbe wie bei der eigenen Spielfigur (Scout, siehe kitchen.gd)
var _skin_mat := ShaderMaterial.new()
var _sleeve_mat := ShaderMaterial.new()
var _bob := 0.0      # Schrittphase
var _steps := 0      # schon gemeldete Schritte
var _bob_w := 0.0    # wie stark gerade gegangen wird
var _t := 0.0
var _hand_parts: Array[Dictionary] = []
## Wie in „Fern“: leere Hände sind nicht im Bild. Die rechte Hand kommt von unten herein, wenn sie
## nach etwas greift oder etwas hält, und gleitet danach wieder hinaus (0 = weg, 1 = ganz da).
var _show: Array[float] = [0.0, 0.0]


func _ready() -> void:
	camera = Camera3D.new()
	camera.position = Vector3(0, EYE, 0)
	add_child(camera)
	camera.current = true
	camera.near = 0.03
	for m in [_skin_mat, _sleeve_mat]:
		m.shader = SCOUT_SHADER
	_sleeve_mat.set_shader_parameter("cloth", 1.0)
	# Die Hände sind dicht vor der Kamera und oft im eigenen Schatten: etwas Eigenleuchten,
	# damit die Hautfarbe überall wie bei der Figur aussieht (im Browser sonst grau)
	var glow := 0.5 if OS.has_feature("web") or OS.has_environment("GLOSSO_WEB_LOOK") else 0.18
	for m in [_skin_mat, _sleeve_mat]:
		m.set_shader_parameter("emission", glow)
	set_look(Scout.SKIN_COLORS[10], Scout.OUTFIT_COLORS[2])
	# 1 = Wände und Möbel, 8 = offene Türen und Schubladen
	collision_mask = 1 | 8
	# Die Figur selbst auf eine eigene Ebene (16), die kein Strahl der Küche sucht:
	# sonst landet, was man dicht an einer Wand ablegt, auf dem eigenen Kopf und schwebt dort.
	collision_layer = 16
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
	# Unterarm wie bei den Figuren (kurze Ärmel): vom Ellbogen (hinten unten) zum Handgelenk schmaler
	var arm := _part(pivot, Mesh3.capsule(0.052, 0.038, 0.34, 20), _skin_mat)
	arm.rotation.x = PI / 2.0
	arm.position = Vector3(0, -0.004, 0.34)
	# Ärmel der Kochjacke am Ellbogen (meist schon außerhalb des Bildes)
	var sleeve := _part(pivot, Mesh3.capsule(0.075, 0.072, 0.08, 20), _sleeve_mat)
	sleeve.rotation.x = PI / 2.0
	sleeve.position = Vector3(0, 0, 0.42)
	# Fäustling wie bei den Figuren: rund, etwas flach, die Finger leicht nach unten gekrümmt
	var mitten := _part(pivot, Mesh3.blob(Vector3(0.058, 0.044, 0.064), 2.2, 12, 18), _skin_mat)
	mitten.position = Vector3(0, -0.002, -0.052)
	mitten.rotation.x = -0.12
	# Daumen: eigener runder Finger an der Innenseite, schräg nach vorn
	var thumb_root := Node3D.new()
	thumb_root.position = Vector3(-0.047, -0.012, -0.022)
	pivot.add_child(thumb_root)
	var thumb := _part(thumb_root, Mesh3.blob(Vector3(0.021, 0.02, 0.034), 2.0, 8, 12), _skin_mat)
	thumb.position = Vector3(0, 0, -0.026)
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
	thumb.rotation = Vector3(lerpf(0.05, -0.35, curl), lerpf(0.75, 0.15, curl), 0.0)
	var mitten: Node3D = part["mitten"]
	mitten.rotation.x = lerpf(0.0, -0.4, curl)
	mitten.scale = Vector3(1.0, 1.0, lerpf(1.06, 0.92, curl))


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


## Die rechte Hand hält etwas nach vorn und drückt darauf einen Knopf (Fernbedienung).
func press() -> void:
	press_time = PRESS


func _process(delta: float) -> void:
	var look := Vector2.ZERO
	if touch != null and touch.active():
		look += touch.take_look()
	if controls_enabled:
		# Gamepad: rechter Stick schaut umher
		look += _pad_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y) * PAD_LOOK_SPEED * delta
	_key_look(delta)
	if look != Vector2.ZERO:
		rotate_y(-look.x)
		pitch = clampf(pitch - look.y, -1.2, 1.2)
		camera.rotation.x = pitch
	hand_time -= delta
	press_time = maxf(press_time - delta, 0.0)
	# leichtes Atmen und Mitschwingen beim Gehen
	_t += delta
	var walk := clampf(Vector2(velocity.x, velocity.z).length() / SPEED, 0.0, 1.0)
	_bob_w = lerpf(_bob_w, walk, 1.0 - exp(-6.0 * delta))
	_bob += delta * 9.0 * _bob_w
	# Der Blick wippt beim Gehen ganz leicht mit (kaum sichtbar, aber die Bewegung fühlt sich echter an)
	camera.position = Vector3(cos(_bob) * 0.006 * _bob_w, EYE - absf(sin(_bob)) * 0.014 * _bob_w, 0)
	if int(_bob / PI) != _steps:
		_steps = int(_bob / PI)
		if _bob_w > 0.4 and is_on_floor():
			stepped.emit()
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var sway := Vector3(sin(_t * 1.1 + i) * 0.003, sin(_t * 2.2 + i * 0.7) * 0.004, 0.0)
		sway += Vector3(cos(_bob + i * PI) * 0.008 * side, -absf(sin(_bob + i * PI)) * 0.016, sin(_bob + i * PI) * 0.01) * _bob_w
		var want := 1.0 if i == 1 and (holding or hand_time > 0.0) else 0.0
		_show[i] = move_toward(_show[i], want, delta * (6.0 if want > 0.0 else 3.0))
		var hide := 1.0 - _show[i]
		hide = hide * hide * (3.0 - 2.0 * hide)
		var target: Vector3 = REST[i] + sway + Vector3(0.04 * side, -0.32, 0.06) * hide
		hands[i].visible = _show[i] > 0.0
		if i == 1 and hand_time > 0.0:
			var local := camera.to_local(hand_goal)
			# Armlänge begrenzen, damit die Hand am Arm bleibt
			target = REST[i] + (local - REST[i]).limit_length(0.75)
		if i == 1 and press_time > 0.0 and hand_time <= 0.0:
			target += Vector3(-0.045, 0.045, -0.055) * smoothstep(0.0, 0.16, press_time)
		hands[i].position = hands[i].position.lerp(target, 1.0 - exp(-14.0 * delta))
		var part: Dictionary = _hand_parts[i]
		var reaching := i == 1 and hand_time > 0.0
		var hold := i == 1 and holding and not reaching
		var curl_goal := 0.05 if reaching else (0.62 if hold else 0.28)
		if hold and press_time > 0.12 and press_time < 0.3:
			curl_goal = 1.0
		part["curl"] = lerpf(part["curl"], curl_goal, 1.0 - exp(-12.0 * delta))
		_apply_curl(part, part["curl"])
		var pivot: Node3D = part["pivot"]
		var pose: Vector3 = pose_reach if reaching else (pose_hold if hold else pose_idle)
		pivot.quaternion = pivot.quaternion.slerp(Quaternion.from_euler(pose), 1.0 - exp(-12.0 * delta))


## Darf die Tastatur gerade gehen und drehen?
func _keys_free() -> bool:
	return controls_enabled and get_viewport().gui_get_focus_owner() == null


## Ohne Maus: ←/→ drehen, und der Blick neigt sich sanft zu dem Ding, das gerade ausgewählt ist.
func _key_look(delta: float) -> void:
	var want := 0.0
	if _keys_free():
		want = float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT))
	if want != 0.0:
		key_mode = true
	_turn = move_toward(_turn, want, delta * (7.0 if want != 0.0 else 12.0))
	if _turn != 0.0:
		rotate_y(_turn * TURN_SPEED * delta)
	if not key_mode:
		return
	var goal := -0.28
	if aim_point.is_finite():
		var d := aim_point - camera.global_position
		goal = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.1, 0.7)
	pitch = lerpf(pitch, goal, 1.0 - exp(-7.0 * delta))
	camera.rotation.x = pitch


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = (event as InputEventMouseMotion).relative
		if rel.length() > 3.0:
			key_mode = false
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
	if _keys_free():
		if Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_DOWN):
			key_mode = true
		axis = Vector2(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))
				- float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	if controls_enabled:
		axis += _pad_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	if touch != null and touch.active():
		axis += touch.move
	axis = axis.limit_length(1.0)
	var dir := transform.basis * Vector3(axis.x, 0.0, axis.y)
	# weich anlaufen und abbremsen statt sofort loszuspringen und hart zu stoppen
	var want := Vector2(dir.x, dir.z) * SPEED
	var have := Vector2(velocity.x, velocity.z)
	have = have.move_toward(want, (ACCEL if want.length() > have.length() * 0.9 else BRAKE) * delta)
	velocity.x = have.x
	velocity.z = have.y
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
	# Wände/Möbel, Dinge, Türen, andere Figuren und die genauen Flächen der Modelle (die eigene Figur liegt auf 16)
	var q := PhysicsRayQueryParameters3D.create(from, to, World.RAY_LOOK)
	var exclude: Array[RID] = [get_rid()]
	q.exclude = exclude
	var space := get_world_3d().direct_space_state
	var first := space.intersect_ray(q)
	# Durch Glas (Glasboden und Gemüsefach im Kühlschrank) greift man hindurch, wenn dahinter etwas zum Anfassen liegt
	var hit := first
	for i in 4:
		if hit.is_empty() or not hit.collider.has_meta("glass"):
			break
		exclude.append(hit.rid)
		q.exclude = exclude
		hit = space.intersect_ray(q)
	if not hit.is_empty() and str(hit.collider.get_meta("kind", "")) != "":
		return hit
	return first
