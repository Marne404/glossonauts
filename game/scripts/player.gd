extends CharacterBody3D
## Ego-Perspektive: WASD gehen, Maus umschauen, Esc gibt die Maus frei. Sichtbare Arme und Hände.

const Items := preload("res://scripts/items.gd")
const World := preload("res://scripts/world.gd")
const SCOUT_SHADER := preload("res://shaders/scout.gdshader")
const HAND_SHADER := preload("res://shaders/hand.gdshader")
const SPEED := 2.4
## Anlaufen und Abbremsen (m/s²): weich, aber ohne Rutschen
const ACCEL := 16.0
const BRAKE := 22.0
const EYE := 1.6
## Ein Schritt (für das leise Tappen)
signal stepped
const MOUSE_SENS := 0.002
const GRAVITY := 9.8
## Dicke der Hand bis zur Handfläche
const PALM := 0.036
## Leere Hände warten unten außerhalb des Bildes
const AWAY := Vector3(0.3, -0.62, -0.34)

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
## Die beiden Hände (links, rechts): node, mitten, thumb, arm, sleeve, Materialien und ihr Zustand
var hands: Array[Dictionary] = []
var hand_goal := Vector3.INF   # Weltpunkt, nach dem die rechte Hand greift
var hand_time := 0.0
## Nicken und Verbeugen (Emotes, geben.gd): kommt zum Blick dazu, ändert ihn aber nicht
var nod := 0.0:
	set(v):
		nod = v
		camera.rotation.x = pitch + nod
## Hält die rechte Hand gerade etwas? (setzt kitchen.gd)
var holding := false
## Folgt eine Hand gerade einem Ding in der Welt? (dann zieht holding.gd sie nach den Tweens noch einmal nach)
var touching := false
## Haut- und Ärmelfarbe wie bei der eigenen Spielfigur (Scout, siehe kitchen.gd)
var _skin_mat := ShaderMaterial.new()
var _sleeve_mat := ShaderMaterial.new()
var _bob := 0.0      # Schrittphase
var _steps := 0      # schon gemeldete Schritte
var _bob_w := 0.0    # wie stark gerade gegangen wird
var _t := 0.0
## Trägheit: Gehaltenes bleibt beim Drehen etwas zurück, gibt beim Ankommen und Landen nach (Federn)
var _lag := Vector3.ZERO
var _lag_v := Vector3.ZERO
var _turned := 0.0
var _tilted := 0.0
var _fall := 0.0
var _dip := 0.0      # Blick gibt beim Landen nach
var _dip_v := 0.0
var _lunge := Vector3.ZERO
## Vorbeugen (im Raum des Spielers): zum Umrühren ein Stück über den Tisch (kitchen_fx/umruehren.gd)
var lean := Vector3.ZERO
## Führt gerade jemand das Vorbeugen (jedes Bild neu setzen)? Sonst richtet sich der Blick von selbst weich auf.
var leaning := false
## Richtung zur Sonne (world.gd _build_light: Drehung -34°, 62°)
const TO_SUN := Vector3(0.732, 0.559, 0.389)
var _glow := 0.18
var _outside := false
var _dark := 0.0
## Im Garten: 1 = im Schatten (dort leuchten die Hände etwas mehr, sonst wären sie graubraun)
var _shade := 0.0
var _shade_goal := 0.0
var _shade_in := 0.0
var _skin := Color.WHITE
var _outfit := Color.WHITE


func _ready() -> void:
	camera = Camera3D.new()
	camera.position = Vector3(0, EYE, 0)
	add_child(camera)
	camera.current = true
	camera.near = 0.03
	_skin_mat.shader = SCOUT_SHADER
	_sleeve_mat.shader = SCOUT_SHADER
	_sleeve_mat.set_shader_parameter("cloth", 1.0)
	# Die Hände sind dicht vor der Kamera und oft im eigenen Schatten: etwas Eigenleuchten,
	# damit die Hautfarbe überall wie bei der Figur aussieht (im Browser sonst grau)
	_glow = 0.5 if OS.has_feature("web") or OS.has_environment("GLOSSO_WEB_LOOK") else 0.18
	for m in [_skin_mat, _sleeve_mat]:
		m.set_shader_parameter("emission", _glow)
	for i in 2:
		_build_hand(i, _glow)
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
	# vor kitchen.gd: erst der Blick, dann die Dinge in der Hand, dann die Hände
	process_priority = -1


## Hände im Stil der Spielfiguren: Fäustling mit Daumen am Unterarm (wie Scout._build_arm), die Finger biegen sich
## (hand.gdshader). Achsen: Finger nach vorn (-Z), Handrücken nach oben (+Y), Daumen nach innen (-X bei der rechten Hand);
## die linke Hand ist gespiegelt. Der Unterarm hängt nicht starr daran, sondern läuft vom Handgelenk zur Schulter.
func _build_hand(i: int, glow: float) -> void:
	var node := Node3D.new()
	node.visible = false
	camera.add_child(node)
	var mirror := Node3D.new()
	mirror.scale = Vector3(-1.0 if i == 0 else 1.0, 1.0, 1.0)
	node.add_child(mirror)
	var mats: Array[ShaderMaterial] = []
	for j in 2:
		var m := ShaderMaterial.new()
		m.shader = HAND_SHADER
		m.set_shader_parameter("emission", glow)
		mats.append(m)
	mats[1].set_shader_parameter("start", -0.012)
	mats[1].set_shader_parameter("len", 0.06)
	# Fäustling: rund, etwas flach; die Pole der Kugel liegen an Fingerspitzen und Handgelenk, damit er sich glatt biegt
	var along := Transform3D(Basis(Vector3.RIGHT, PI / 2.0))
	var mitten := _part(mirror, Mesh3.blob(Vector3(0.054, 0.079, PALM + 0.002), 2.25, 20, 18, along), mats[0])
	mitten.position = Vector3(0, 0, -0.064)
	mats[0].set_shader_parameter("start", 0.018)
	mats[0].set_shader_parameter("len", 0.1)
	var thumb := Node3D.new()
	thumb.position = Vector3(-0.04, -0.008, -0.022)
	mirror.add_child(thumb)
	var tip := _part(thumb, Mesh3.blob(Vector3(0.02, 0.041, 0.019), 2.1, 12, 12, along), mats[1])
	tip.position = Vector3(0, 0, -0.03)
	# Unterarm: Länge 1 in -Y, wird auf den Abstand zur Schulter gestreckt; Ärmel der Kochjacke am Ellbogen
	var arm := _part(camera, Mesh3.lathe([Vector2(0.058, -1.0), Vector2(0.054, -0.6), Vector2(0.046, -0.3), Vector2(0.038, -0.08),
		Vector2(0.036, 0.0), Vector2(0.03, 0.02), Vector2(0.0, 0.03)], 20), _skin_mat)
	var sleeve := _part(camera, Mesh3.lathe([Vector2(0.07, -1.0), Vector2(0.074, -0.75), Vector2(0.073, -0.7), Vector2(0.066, -0.68),
		Vector2(0.045, -0.685)], 20), _sleeve_mat)
	arm.visible = false
	sleeve.visible = false
	hands.append({"node": node, "arm": arm, "sleeve": sleeve, "thumb": thumb, "mats": mats, "curl": 0.3, "bend": -1.0,
		"meshes": [mitten, tip, arm, sleeve],
		"key": "", "from": _away(i), "cur": _away(i), "goal": _away(i), "k": 1.0, "for": 0.3})


func _part(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func set_look(skin: Color, outfit: Color) -> void:
	_skin = skin
	_outfit = outfit
	if _outside:
		skin = skin.darkened(0.3)
		outfit = outfit.darkened(0.3)
	_skin_mat.set_shader_parameter("color", skin)
	for h in hands:
		for m in h["mats"]:
			(m as ShaderMaterial).set_shader_parameter("color", skin)
	_sleeve_mat.set_shader_parameter("color", outfit)


## Im Garten scheint die Sonne auf die Hände: dort kein Eigenleuchten und etwas dunkler (sonst werden sie weiß).
func set_outside(on: bool) -> void:
	if on == _outside:
		return
	_outside = on
	set_look(_skin, _outfit)
	_shine()


## Licht aus (house.gd): 1 = Nacht. Sonst leuchten die eigenen Hände im Dunkeln.
func set_dark(w: float) -> void:
	_dark = w
	_shine()


func _shine() -> void:
	var mats: Array = [_skin_mat, _sleeve_mat]
	for h in hands:
		mats.append_array(h["mats"])
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("emission", lerpf(lerpf(0.05, 0.75, _shade) if _outside else _glow, 0.03, _dark))


## Steht man im Garten gerade unter dem Baum oder im Schatten des Hauses? Fünfmal je Sekunde ein Strahl zur Sonne.
func _find_shade(delta: float) -> void:
	_shade_in -= delta
	if _shade_in <= 0.0:
		_shade_in = 0.2
		var from := camera.global_position - Vector3(0, 0.3, 0)
		var ray := PhysicsRayQueryParameters3D.create(from, from + TO_SUN * 9.0, 1 | 4, [get_rid()])
		_shade_goal = 0.0 if get_world_3d().direct_space_state.intersect_ray(ray).is_empty() else 1.0
	if _shade != _shade_goal:
		_shade = move_toward(_shade, _shade_goal, delta * 4.0)
		_shine()


## Mitte der rechten Handfläche in der Welt
func grip_point() -> Vector3:
	return camera.global_transform * ((hands[1]["cur"] as Transform3D) * Vector3(0, -PALM, -0.066))


## Kurz zu einem Punkt in der Welt greifen: leer mit den Fingerspitzen, sonst rückt das Gehaltene dorthin.
func reach(point: Vector3, seconds := 0.45) -> void:
	hand_goal = point
	hand_time = seconds


## Kleiner Stoß für das Gehaltene (Ankommen, Abbremsen), in Blickrichtung (x rechts, y hoch, z zurück)
func kick(v: Vector3) -> void:
	_lag_v += v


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
		camera.rotation.x = pitch + nod
	hand_time -= delta
	if not leaning:
		lean = lean.move_toward(Vector3.ZERO, delta * 0.9)
	leaning = false
	# leichtes Atmen und Mitschwingen beim Gehen
	_t += delta
	var walk := clampf(Vector2(velocity.x, velocity.z).length() / SPEED, 0.0, 1.0)
	_bob_w = lerpf(_bob_w, walk, 1.0 - exp(-6.0 * delta))
	_bob += delta * 9.0 * _bob_w
	_springs(delta)
	if _outside:
		_find_shade(delta)
	# Der Blick wippt beim Gehen ganz leicht mit (kaum sichtbar, aber die Bewegung fühlt sich echter an)
	camera.position = Vector3(cos(_bob) * 0.006 * _bob_w, EYE - absf(sin(_bob)) * 0.014 * _bob_w + _dip, 0) + lean
	if int(_bob / PI) != _steps:
		_steps = int(_bob / PI)
		if _bob_w > 0.4 and is_on_floor():
			stepped.emit()


## Trägheit der Hände und des Blicks (in kleinen Schritten, damit es auch bei wenigen Bildern je Sekunde ruhig bleibt).
func _springs(delta: float) -> void:
	if delta <= 0.0:
		return
	var turn := clampf(angle_difference(_turned, rotation.y) / delta, -7.0, 7.0)
	var nod := clampf((pitch - _tilted) / delta, -5.0, 5.0)
	_turned = rotation.y
	_tilted = pitch
	var v := global_basis.inverse() * velocity
	var goal := Vector3(clampf(turn * 0.0085 - v.x * 0.007, -0.05, 0.05), clampf(-nod * 0.007, -0.03, 0.03), clampf(v.z * 0.006, -0.02, 0.02))
	if is_on_floor():
		if _fall < -1.2:
			_dip_v += maxf(_fall, -5.0) * 0.12
			_lag_v.y += maxf(_fall, -5.0) * 0.12
		_fall = 0.0
	else:
		_fall = velocity.y
	var reachto := Vector3.ZERO
	if holding and hand_time > 0.0:
		reachto = (camera.to_local(hand_goal) - Vector3(0.2, -0.22, -0.45)).limit_length(0.2)
	var left := minf(delta, 0.1)
	while left > 0.0:
		var d := minf(left, 1.0 / 120.0)
		left -= d
		_lag_v += ((goal - _lag) * 130.0 - _lag_v * 15.0) * d
		_lag += _lag_v * d
		_dip_v += (-_dip * 150.0 - _dip_v * 18.0) * d
		_dip += _dip_v * d
		_lunge = _lunge.lerp(reachto, 1.0 - exp(-13.0 * d))


# ---------------------------------------------------------------- Hände (gerechnet in holding.gd)

## Schulter (Weltpunkt): von hier kommt der Arm ins Bild, von hier aus zählt seine Reichweite.
func shoulder(h: int) -> Vector3:
	return camera.to_global(_shoulder(h))


func _shoulder(h: int) -> Vector3:
	return Vector3((0.27 if h == 1 else -0.27) * lerpf(_narrow(), 1.0, 0.5), -0.52, 0.1)


## Schmales Bild (Tablet hochkant, 4:3): alles rückt etwas zur Mitte, damit die Hand nicht aus dem Bild fällt.
func _narrow() -> float:
	var size := get_viewport().get_visible_rect().size
	return clampf(size.x / maxf(size.y, 1.0) / 1.6, 0.5, 1.12)


## Drehung für Gehaltenes: aufrecht, dem Körper nach; vom Nicken des Kopfs geht nur wenig mit.
func hold_frame() -> Basis:
	return Basis(Vector3.UP, rotation.y + _lag.x * 1.6) * Basis(Vector3.RIGHT, pitch * 0.2 - _lag.y * 1.5) * Basis(Vector3.BACK, -_lag.x * 1.2)


## Wo der Griffpunkt eines Dings vor der Kamera hängt (Welt), mit Atmen, Schritten und Trägheit.
func hold_point(g: Dictionary, shift := Vector3.ZERO) -> Vector3:
	var at: Vector3 = g["pos"]
	at.x *= _narrow()
	var heavy: float = 1.0 + 0.5 * float(g["heavy"])
	at += Vector3(sin(_t * 1.1) * 0.002, sin(_t * 1.9) * 0.0035, 0.0)
	at += Vector3(cos(_bob) * 0.007, -absf(sin(_bob)) * 0.013 * heavy, sin(_bob) * 0.005) * _bob_w
	return camera.to_global(at + _lag * heavy + _lunge + shift)


## Hand h greift von vorn oben an einen Punkt der Welt (r = so dick ist es dort).
func over(h: int, point: Vector3, r := 0.0) -> Transform3D:
	var sd := 1.0 if h == 1 else -1.0
	var dir := (point - shoulder(h)).normalized()
	if absf(dir.y) > 0.96:
		dir = (dir - global_basis.z * 0.3).normalized()
	var b := Basis.looking_at(dir, Vector3.UP) * Basis.from_euler(Vector3(0.1, 0.12 * sd, -0.35 * sd))
	return Transform3D(b, point - b * Vector3(0, -PALM - r, -0.085))


func _away(h: int) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(0.6, 0.3 if h == 1 else -0.3, -0.5 if h == 1 else 0.5)),
		AWAY * Vector3(1.0 if h == 1 else -1.0, 1, 1))


## Ziele der beiden Hände für dieses Bild. goals[h] = {} (nichts zu tun) oder {xf (Welt), bend, key, fast}.
## Wechselt der Schlüssel, gleitet die Hand von dort, wo sie gerade ist, zum neuen Ziel; danach sitzt sie fest daran.
func pose(goals: Array, delta: float) -> void:
	touching = false
	var inv := camera.global_transform.affine_inverse()
	for h in 2:
		var hand: Dictionary = hands[h]
		var g: Dictionary = goals[h]
		var key = "away"
		var goal := _away(h)
		var bend := 0.35
		var secs := 0.34
		if not g.is_empty():
			key = g["key"]
			goal = inv * (g["xf"] as Transform3D)
			bend = g["bend"]
			secs = g.get("secs", 0.13 if g.get("fast", false) else 0.17)
			touching = true
		elif h == 1 and hand_time > 0.0 and not holding:
			key = "reach"
			var to := camera.to_local(hand_goal)
			to = _shoulder(h) + (to - _shoulder(h)).limit_length(1.15)
			goal = inv * over(h, camera.to_global(to))
			goal.origin += goal.basis * Vector3(0, -0.01, 0.045)
			bend = 0.3
			secs = 0.14
		if typeof(key) != typeof(hand["key"]) or key != hand["key"]:
			hand["key"] = key
			hand["from"] = hand["cur"]
			hand["k"] = 0.0
			hand["for"] = secs
		hand["goal"] = goal
		hand["k"] = minf(float(hand["k"]) + delta / float(hand["for"]), 1.0)
		var e: float = hand["k"]
		# hinaus: weich anfahren; hin: sofort los und sanft ankommen
		e = e * e * (3.0 - 2.0 * e) if key is String and key == "away" else 1.0 - pow(1.0 - e, 2.4)
		var cur := goal
		if hand["k"] < 1.0:
			var a: Transform3D = hand["from"]
			cur = Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), e)), a.origin.lerp(goal.origin, e))
		hand["cur"] = cur
		var on: bool = not (key is String and key == "away" and hand["k"] >= 1.0)
		var node: Node3D = hand["node"]
		if node.visible != on:
			node.visible = on
			(hand["arm"] as Node3D).visible = on
			(hand["sleeve"] as Node3D).visible = on
		if on:
			_draw_hand(h, cur, bend, delta, g.get("thumb", false))


func _draw_hand(h: int, cur: Transform3D, bend: float, delta: float, thumb_up := false) -> void:
	var hand: Dictionary = hands[h]
	(hand["node"] as Node3D).transform = cur
	var wrist := cur * Vector3(0, 0, -0.004)
	var to := _shoulder(h) - wrist
	var y := -to.normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.UP).normalized()
	var arm := Transform3D(Basis(x, y * to.length(), x.cross(y)), wrist)
	(hand["arm"] as Node3D).transform = arm
	(hand["sleeve"] as Node3D).transform = arm
	# Finger schließen sich beim Zugreifen und öffnen sich beim Loslassen schnell
	hand["curl"] = lerpf(float(hand["curl"]), bend, 1.0 - exp(-20.0 * delta))
	var c: float = hand["curl"]
	if absf(c - float(hand["bend"])) > 0.004:
		hand["bend"] = c
		(hand["mats"][0] as ShaderMaterial).set_shader_parameter("bend", c)
		(hand["mats"][1] as ShaderMaterial).set_shader_parameter("bend", clampf(c * 0.6, 0.0, 1.0))
		# Daumen: offen abgespreizt, zu = den Fingern gegenüber
		var shut := clampf((c - 0.2) / 1.6, 0.0, 1.0)
		(hand["thumb"] as Node3D).rotation = Vector3(lerpf(-0.25, -1.05, shut) + 0.4 * clampf(1.0 - c * 5.0, 0.0, 1.0), lerpf(0.65, -0.25, shut), 0.0)
	if thumb_up:
		(hand["thumb"] as Node3D).rotation = Vector3(0.0, 1.5, 0.0)


## Nach dem Nachziehen (holding.refresh): die neuen Lagen noch in diesem Bild zeigen.
func flush() -> void:
	for hand in hands:
		if (hand["node"] as Node3D).visible:
			for n: Node3D in hand["meshes"]:
				n.force_update_transform()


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
	camera.rotation.x = pitch + nod


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var rel: Vector2 = (event as InputEventMouseMotion).relative
		if rel.length() > 3.0:
			key_mode = false
		rotate_y(-rel.x * MOUSE_SENS)
		pitch = clampf(pitch - rel.y * MOUSE_SENS, -1.2, 1.2)
		camera.rotation.x = pitch + nod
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
	if hit.is_empty() or str(hit.collider.get_meta("kind", "")) == "":
		return first
	# Liegt im großen Klickbereich (Sofa, Bett, Beet …) etwas, das jemand dort hingelegt hat? Mit leeren Händen meint man das.
	if not holding and lets_through(hit.collider):
		exclude.append(hit.rid)
		q.exclude = exclude
		var inside := space.intersect_ray(q)
		if not inside.is_empty() and str(inside.collider.get_meta("kind", "")) == "loose":
			return inside
	return hit


## Durch die Klickbereiche von Möbeln und Beeten sieht man, was darin liegt; Figuren und Teddy verdecken es wirklich.
static func lets_through(body: Object) -> bool:
	return str(body.get_meta("kind", "")) == "use" and not str(body.get_meta("id", "")) in ["npc", "bear", "dog"]
