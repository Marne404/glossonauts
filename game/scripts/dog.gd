extends Node3D
## Der Hund im Garten: sein eigenes kleines Leben (atmen, wedeln, schnüffeln, sich setzen, den Kopf nach jemandem drehen) und alles,
## was Aufträge mit ihm machen. Läuft auf jedem Gerät für sich und nur fürs Auge; der Spielstand bleibt unberührt.
##
## Unter allem liegt die Animation des Modells (Idle, Walk, Gallop). Darüber setzt _pose() Rücken, Hals, Ohren, Schwanz und Beine
## selbst: So bleiben die Pfoten am Boden, wenn er sich duckt oder setzt, und jede Haltung geht weich in die nächste über.
## Vorn ist +z, der Ursprung liegt zwischen den Pfoten am Boden.
##
## Benutzen (room.dog):
##   dog.mood = "calm" | "hungry" | "beg" | "cheer" | "wait" | "happy" | "play"
##        calm: von allein · hungry: leerer Napf, bittet und scharrt · beg: hüpft, will haben, was watch() zeigt (nah dran setzt er sich)
##        cheer: wie beg, hüpft aber immer weiter · wait: steht gespannt da · happy: sitzt und wedelt · play: Vorderkörper unten, Po oben, wedelt
##   dog.watch(ort, sekunden)       Kopf dorthin (Weltpunkt; für Bewegtes jedes Bild aufrufen). In Ruhe schaut er zu Spielenden in der Nähe.
##   dog.hop(höhe)                  ein Freudensprung (Meter, z. B. 0.12)
##   dog.sit(true/false)            unabhängig von der Stimmung sitzen; dog.sit_auto() gibt es wieder frei
##   dog.lick()                     sich das Maul lecken
##   dog.pet(hand)                  wird gestreichelt: schmiegt sich an diesen Weltpunkt, Augen zu (jedes Bild aufrufen)
##   dog.eat(sekunden)              frisst den Napf leer; Signale bite (jeder Happen) und ate (fertig, Maul geleckt)
##   dog.set_food(0..1)             so voll ist der Napf; dog.by_hand = true: ein Auftrag füllt ihn selbst (sonst füllt und frisst er
##                                  von allein, sobald der Zustand „dogbowl“ auf 1 geht)
##   dog.go_to(ort, rennen)         läuft hin (Weltpunkt), Signal arrived; dog.go_home() zurück an seinen Platz
##   dog.mouth()                    Lage der Schnauze (Welt), um etwas ins Maul zu legen; dog.head_top() = Scheitel zum Streicheln
##   dog.release()                  alles vergessen, was ein Auftrag wollte (in end() aufrufen)

signal bite
signal ate
signal arrived

const Items := preload("res://scripts/items.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")
const MODEL := "res://assets/house/skylos.glb"
const SIZE := 1.15
const FOOD := Color(0.62, 0.38, 0.19)
const FOOD_DARK := Color(0.42, 0.25, 0.13)
const PELLETS := 46
const COAT := {"Main": Color(0.93, 0.56, 0.24), "Main_Light": Color(1.0, 0.92, 0.8)}
## Gehen und Rennen (m/s), Drehen (rad/s)
const WALK := 0.9
const RUN := 3.2
const TURN := 6.0

## Knochen: hinten [Hüfte, Knie, Ferse], vorn [Schulter, Ellbogen], jeweils mit Pfote (eigener Knochen)
const HIND := [["BackLeg.L", "BackUpperLeg.L", "BackLowerLeg.L", "IKBackLeg.L"], ["BackLeg.R", "BackUpperLeg.R", "BackLowerLeg.R", "IKBackLeg.R"]]
const FRONT := [["FrontUpperLeg.L", "FrontLowerLeg.L", "IKFrontLeg.L"], ["FrontUpperLeg.R", "FrontLowerLeg.R", "IKFrontLeg.R"]]
const NECK := ["Neck1", "Neck2", "Neck3", "Head"]
const NECK_W := [0.2, 0.2, 0.25, 0.35]
const TAIL := ["Tail1", "Tail2", "Tail3"]
const LOW_BONES := ["Torso", "Torso2", "Torso3", "Neck1", "Neck2", "Neck3", "Head"]

var mood := "calm":
	set(v):
		if v != mood:
			mood = v
			_mt = 0.0
			_did = -1
## Klänge (sfx.gd) und wer in der Nähe ist: func() -> Array[Vector3] (Weltpunkte der Augen); setzt room.gd
var sfx: Node
var people := Callable()
var away := false              # hinter dem Rücken des Spielers im Nebenraum (house.gd _spare)
var by_hand := false
## Napf: das Modell (wackelt beim Scharren), daran das Futter
var bowl: Node3D

var _skel: Skeleton3D
var _anim: AnimationPlayer
var _mod: SkeletonModifier3D
var _model: Node3D
var _b := {}
var _low := {}                  # Kopf unten: Knochen -> Drehung aus der Animation „Eating“
var _low_back := Vector3.ZERO  # so weit schiebt sich der Rücken dabei vor
var _x := Vector3.RIGHT         # Achsen des Modells im Raum des Skeletts; Länge = eine Einheit des Modells
var _u := Vector3.UP
var _f := Vector3.BACK
var _raw := Transform3D()
var _unit := 0.29               # Meter je Einheit des Modells
var _face: Node3D
var _tongue: Node3D
var _lids: Array[Node3D] = []

var _s := {}                    # Federn: Name -> [Wert, Geschwindigkeit]
var _w := {}                    # Zielwerte für dieses Bild
var _t := 0.0
var _mt := 0.0                  # Zeit in dieser Stimmung
var _did := -1
var _wag := 0.0
var _pant := 0.0
var _rng := RandomNumberGenerator.new()
var _on := false
var _watch := Vector3.INF
var _watch_for := 0.0
var _pet := Vector3.INF
var _pet_for := 0.0
var _sit_want := -1
var _hop_t := -1.0
var _hop_h := 0.0
var _lick_t := -1.0
var _eat_t := -1.0
var _eat_for := 0.0
var _bites := 0
var _food := 0.0
var _food_from := 0.0
var _food_node: Node3D
var _mound: MeshInstance3D
var _pellets: MultiMesh
var _blink := 2.0
var _twitch := 3.0
var _twitch_side := 0
var _habit := ""                # was er gerade von allein tut
var _habit_t := 0.0
var _habit_for := 3.0
var _bowl_at := Vector3.ZERO
var _home := Transform3D()
var _goal := Vector3.INF
var _goal_yaw := INF
var _run := false
var _speed := 0.0
var _gait := "Idle"


class Pose extends SkeletonModifier3D:
	var dog
	func _process_modification_with_delta(delta: float) -> void:
		if dog != null:
			dog._pose(delta)


# ---------------------------------------------------------------- Aufbau

func setup(bowl_in: Node3D) -> void:
	_rng.seed = 11
	_home = transform
	bowl = bowl_in
	_bowl_at = bowl.position
	_model = Items.fit(self, MODEL, SIZE)
	_skel = _model.find_children("*", "Skeleton3D", true, false)[0]
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	for i in _skel.get_bone_count():
		_b[_skel.get_bone_name(i)] = i
	# Einheit und Achsen des Modells (sein oberster Knoten) im Raum des Skeletts
	var top := _anim.get_parent() as Node3D
	var xf := Transform3D()
	var n: Node = _skel
	while n != top:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	_raw = xf.affine_inverse()
	_raw.origin = Vector3.ZERO
	_x = _raw.basis.x
	_u = _raw.basis.y
	_f = _raw.basis.z
	_unit = _model.scale.x
	for a in ["Idle", "Walk", "Gallop"]:
		_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_anim.play("Idle")
	_read_low(_anim.get_animation("Eating"), 1.1)
	# matt statt metallisch und in warmen Farben: sonst ist er im Schatten graubraun
	for m in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i).duplicate() as BaseMaterial3D
			mat.metallic = 0.0
			if not str(mat.resource_name).begins_with("Eyes"):
				mat.roughness = 0.8
			mat.albedo_color = COAT.get(mat.resource_name, mat.albedo_color)
			mi.set_surface_override_material(i, mat)
	_build_face()
	_build_food()
	_mod = Pose.new()
	_mod.dog = self
	_skel.add_child(_mod)


## Haltung „Kopf im Napf“ aus der Animation des Modells
func _read_low(a: Animation, at: float) -> void:
	for i in a.get_track_count():
		var bone := str(a.track_get_path(i)).get_slice(":", 1)
		if a.track_get_type(i) == Animation.TYPE_ROTATION_3D and bone in LOW_BONES:
			_low[bone] = a.rotation_track_interpolate(i, at)
	_low_back = _f * 0.27 - _u * 0.27


## Zunge und Augenlider hängen am Kopf. Maße in Einheiten des Modells, Kopf in Ruhe.
func _build_face() -> void:
	_face = Node3D.new()
	_skel.add_child(_face)
	_tongue = Node3D.new()
	_face.add_child(_tongue)
	var tm := Items.mesh(_tongue, Mesh3.blob(Vector3(0.085, 0.022, 0.17), 2.4, 8, 14), Vector3(0, 0, 0.12), Color(0.93, 0.42, 0.46))
	tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [-1.0, 1.0]:
		var lid := Node3D.new()
		lid.position = Vector3(side * 0.232, 2.735, 2.06)
		lid.rotation = Vector3(-0.1, side * 0.62, 0)
		_face.add_child(lid)
		var lm := Items.mesh(lid, Mesh3.blob(Vector3(0.075, 0.068, 0.045), 2.0, 8, 14), Vector3.ZERO, COAT["Main"].darkened(0.12))
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lids.append(lid)


## Futter im Napf: ein flacher Haufen, darauf runde Brocken; je leerer, desto weniger.
func _build_food() -> void:
	_food_node = Node3D.new()
	bowl.add_child(_food_node)
	_mound = Items.mesh(_food_node, Mesh3.blob(Vector3(0.15, 0.04, 0.15), 2.2, 8, 20), Vector3.ZERO, FOOD_DARK)
	_mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pellets = MultiMesh.new()
	_pellets.transform_format = MultiMesh.TRANSFORM_3D
	_pellets.use_colors = true
	_pellets.mesh = pellet_mesh()
	_pellets.instance_count = PELLETS
	for i in PELLETS:
		_pellets.set_instance_color(i, Color.WHITE.lerp(Color(0.72, 0.66, 0.6), _rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _pellets
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_food_node.add_child(mi)
	set_food(0.0)


## Ein Brocken Futter (runder kleiner Taler)
static func pellet_mesh() -> Mesh:
	var m := Mesh3.blob(Vector3(0.017, 0.011, 0.017), 2.6, 5, 8)
	var mat := Items.mat(FOOD)
	mat.vertex_color_use_as_albedo = true
	m.surface_set_material(0, mat)
	return m


# ---------------------------------------------------------------- von außen

func watch(at: Vector3, seconds := 0.3) -> void:
	_watch = at
	_watch_for = seconds


func hop(height := 0.12) -> void:
	if _hop_t < 0.0:
		_hop_t = 0.0
		_hop_h = height


func sit(on := true) -> void:
	_sit_want = 1 if on else 0


func sit_auto() -> void:
	_sit_want = -1


func lick() -> void:
	_lick_t = 0.0


func pet(hand: Vector3) -> void:
	_pet = hand
	_pet_for = 0.2


func eat(seconds := 5.5) -> void:
	_eat_t = 0.0
	_eat_for = seconds
	_bites = 0
	_food_from = _food


func eating() -> bool:
	return _eat_t >= 0.0


## 0 = leer geleckt, 1 = voll
func set_food(level: float) -> void:
	_food = clampf(level, 0.0, 1.0)
	_food_node.visible = _food > 0.01
	if not _food_node.visible:
		return
	var y := lerpf(0.035, 0.085, _food)
	var r := lerpf(0.09, 0.155, sqrt(_food))
	_mound.position.y = y - 0.012
	_mound.scale = Vector3(r / 0.155, lerpf(0.3, 1.0, _food), r / 0.155)
	var count := int(ceil(PELLETS * sqrt(_food)))
	_pellets.visible_instance_count = count
	for i in count:
		var a := i * 2.39996
		var q := sqrt((i + 0.5) / PELLETS)
		var rr := r * 0.95 * q
		_pellets.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(sin(i * 3.1) * 0.5, i * 1.7, cos(i * 2.3) * 0.5)),
			Vector3(cos(a) * rr, y + 0.036 * _food * (1.0 - q * q) + 0.004 * sin(i * 5.0), sin(a) * rr)))


func mouth() -> Transform3D:
	var g := _skel.global_transform * _face.transform
	return Transform3D(global_basis.orthonormalized() if _s.is_empty() else g.basis.orthonormalized(), g * Vector3(0, 2.4, 2.4))


func head_top() -> Vector3:
	return _skel.global_transform * _face.transform * Vector3(0, 2.98, 1.86)


func go_to(at: Vector3, run := false, yaw := INF) -> void:
	_goal = (get_parent() as Node3D).to_local(at)
	_goal.y = position.y
	_goal_yaw = yaw
	_run = run


func go_home(run := false) -> void:
	go_to((get_parent() as Node3D).to_global(_home.origin), run, _home.basis.get_euler().y)


func food() -> float:
	return _food


func release() -> void:
	mood = "calm"
	by_hand = false
	_watch_for = 0.0
	_pet_for = 0.0
	_sit_want = -1
	_eat_t = -1.0
	_lick_t = -1.0
	_habit = ""
	_habit_for = 2.0
	bowl.position = _bowl_at
	bowl.rotation.x = 0.0
	bowl.rotation.z = 0.0
	if not transform.is_equal_approx(_home):
		go_home()


# ---------------------------------------------------------------- Leben

func _process(delta: float) -> void:
	var see := is_visible_in_tree()
	if see != _on:
		_on = see
	var move := see and not (away and _goal == Vector3.INF and _eat_t < 0.0)
	if move != _anim.active:
		_anim.active = move
		_mod.active = move
	if see and not move:
		return
	if not see:
		if _eat_t >= 0.0:
			# niemand sieht zu: gleich fertig
			_eat_t = -1.0
			set_food(0.0)
			ate.emit()
		if _goal != Vector3.INF:
			_arrive()
		return
	delta = minf(delta, 0.05)
	_t += delta
	_mt += delta
	_watch_for -= delta
	_pet_for -= delta
	_w = {"sit": 0.0, "low": 0.0, "yaw": 0.0, "pitch": 0.0, "roll": 0.0, "ears": 0.25, "tail": 0.0, "wag": 0.12, "wag_hz": 1.6, "duck": 0.0,
		"bow": 0.0, "paw": 0.0, "paw_z": 0.0, "tongue": 0.0, "lid": 0.0, "pant": 0.0, "chew": 0.0, "rump": 0.0, "lean": 0.0}
	if _goal != Vector3.INF:
		_travel(delta)
	else:
		_speed = 0.0
		_play("Idle", 1.0)
		if _eat_t >= 0.0:
			_do_eat(delta)
		else:
			match mood:
				"hungry": _do_hungry()
				"beg", "cheer": _do_beg()
				"wait": _do_wait()
				"happy": _do_happy()
				"play": _do_play()
				_: _do_calm(delta)
	if _lick_t >= 0.0:
		_do_lick(delta)
	if _sit_want >= 0 and _eat_t < 0.0 and _goal == Vector3.INF:
		_w["sit"] = float(_sit_want)
	if _watch_for > 0.0:
		_look(_watch, 1.0)
	if _pet_for > 0.0:
		var p := to_local(_pet)
		_w["lid"] = 1.0
		_w["ears"] = -0.7
		_w["roll"] = clampf(-p.x * 1.6, -0.3, 0.3) + sin(_t * 2.6) * 0.06
		_w["pitch"] = 0.22 + sin(_t * 5.2) * 0.05
		_w["yaw"] = clampf(p.x * 1.2, -0.5, 0.5)
		_w["lean"] = clampf(p.x * 2.0, -1.0, 1.0)
	_hop(delta)
	_ears(delta)


## Blick auf einen Weltpunkt. w = wie sehr
func _look(at: Vector3, w: float) -> void:
	var p := to_local(at) - Vector3(0, 0.78, 0.42)
	var yaw := atan2(p.x, p.z)
	if absf(yaw) > 2.3:
		return
	_w["yaw"] = lerpf(_w["yaw"], clampf(yaw, -1.15, 1.15), w)
	_w["pitch"] = lerpf(_w["pitch"], clampf(atan2(p.y, Vector2(p.x, p.z).length()) * 0.7 - 0.03, -0.85, 0.36), w)


## Augen der nächsten Person im Umkreis r, sonst INF
func _someone(r: float) -> Vector3:
	var best := Vector3.INF
	if not people.is_valid():
		return best
	for p: Vector3 in people.call():
		var d := p.distance_to(global_position)
		if d < r:
			r = d
			best = p
	return best


func _do_calm(delta: float) -> void:
	_habit_t += delta
	if _habit_t > _habit_for:
		_habit_t = 0.0
		var list := ["", "sit", "sniff", "round", "sit", "stretch", ""]
		var next: String = list[_rng.randi() % list.size()]
		_habit = "" if next == _habit else next
		_habit_for = {"": _rng.randf_range(3.0, 6.0), "sit": _rng.randf_range(8.0, 14.0), "sniff": 3.4, "round": 4.0, "stretch": 2.8}[_habit]
	var h := _habit_t
	var on := smoothstep(0.0, 0.4, h) * (1.0 - smoothstep(_habit_for - 0.5, _habit_for, h))
	var who := _someone(3.6)
	match _habit:
		"sit":
			_w["sit"] = 1.0 if h < _habit_for - 0.3 else 0.0
			_w["tongue"] = 0.75 if h > 3.0 and h < _habit_for - 2.0 else 0.0
			_w["pant"] = _w["tongue"]
		"sniff":
			_w["low"] = on * 0.9
			_w["yaw"] = sin(h * 1.7) * 0.45 * on
			_w["pitch"] = absf(sin(h * 9.0)) * 0.06 * on
			who = Vector3.INF
		"round":
			_w["yaw"] = sin(h * 1.5) * 0.9 * on
			_w["pitch"] = 0.12 * on
			_w["ears"] = 0.8
			who = Vector3.INF
		"stretch":
			_w["bow"] = on
			_w["pitch"] = 0.25 * on
			_w["lid"] = on
			who = Vector3.INF
	if who != Vector3.INF:
		_look(who, 0.85)
		_w["wag"] = 0.45
		_w["wag_hz"] = 2.6
		_w["ears"] = 0.6


## Hunger: in den leeren Napf schauen, jemanden ansehen, am Napf scharren, sich hinsetzen und bitten.
func _do_hungry() -> void:
	var t := fmod(_mt, 9.4)
	var who := _someone(8.0)
	_w["ears"] = -0.75
	_w["tail"] = -0.55
	_w["wag"] = 0.12
	_w["wag_hz"] = 1.1
	if t < 2.3:
		_w["low"] = 0.95
		_w["yaw"] = sin(t * 2.4) * 0.16
		_w["pitch"] = absf(sin(t * 8.0)) * 0.05
	elif t < 4.1:
		_w["roll"] = 0.34 * (1.0 if fmod(_mt, 18.8) < 9.4 else -1.0)
		_w["ears"] = -0.2
		_w["wag"] = 0.3
		_w["wag_hz"] = 2.0
		if who != Vector3.INF:
			_look(who, 1.0)
	elif t < 6.3:
		# drei Mal scharren: Pfote heben, auf den Rand, heranziehen
		var c := fmod(t - 4.1, 0.72) / 0.72
		var n := int((t - 4.1) / 0.72)
		_w["low"] = 0.42
		_w["paw"] = 1.0 if t < 6.15 else 0.0
		_w["paw_z"] = 1.0 - smoothstep(0.45, 0.8, c) if c > 0.1 else 0.0
		_w["rump"] = sin(t * 9.0) * 0.3
		var pull := smoothstep(0.42, 0.6, c) * (1.0 - smoothstep(0.75, 1.0, c)) if n < 3 else 0.0
		bowl.rotation.z = 0.0
		_tip_bowl(pull)
		if c > 0.45 and _did != n and n < 3:
			_did = n
			_sound("put", bowl.global_position, -7.0)
	else:
		_w["sit"] = 1.0 if t < 9.1 else 0.0
		_w["ears"] = -0.35
		_w["roll"] = -0.22 * smoothstep(7.4, 7.8, t)
		_w["wag"] = 0.35
		_w["wag_hz"] = 2.2
		if who != Vector3.INF:
			_look(who, 1.0)
		if t > 7.0 and _did != 9:
			_did = 9
			lick()
	if t < 4.0 or t > 6.4:
		_tip_bowl(0.0)


## Napf kippt zum Hund hin und rutscht ein Stückchen heran.
func _tip_bowl(w: float) -> void:
	var to := (get_parent() as Node3D).to_local(global_position) - _bowl_at
	to = Vector3(to.x, 0, to.z).normalized()
	bowl.position = _bowl_at + to * 0.03 * w + Vector3(0, 0.012 * w, 0)
	bowl.basis = Basis(Vector3.UP.cross(to).normalized(), 0.13 * w)


## Er sieht, was er haben will: hüpft und tänzelt; ist es nah, setzt er sich brav hin (nur bei „beg“).
func _do_beg() -> void:
	var near := mood == "beg" and _watch_for > 0.0 and _watch.distance_to(global_position) < 1.9
	_w["ears"] = 1.0
	_w["tail"] = 0.7
	_w["wag"] = 1.0
	_w["wag_hz"] = 3.6
	_w["tongue"] = 1.0
	_w["pant"] = 1.0
	_w["rump"] = sin(_wag * TAU) * 0.7
	if near and _mt > 0.9:
		_w["sit"] = 1.0
		_w["rump"] = 0.0
		return
	var beat := 1.5 if mood == "beg" else 1.0
	var c := fmod(_mt, beat)
	var n := int(_mt / beat)
	# kurz ducken, dann hoch
	_w["duck"] = smoothstep(0.02, 0.14, c) * (1.0 - smoothstep(0.14, 0.24, c)) * 0.6
	if c > 0.15 and _did != n:
		_did = n
		hop((0.15 if n % 3 == 0 else 0.09) * (1.0 if mood == "beg" else 1.5))


func _do_wait() -> void:
	_w["ears"] = 1.0
	_w["tail"] = 0.8
	_w["wag"] = 0.9
	_w["wag_hz"] = 3.9
	_w["rump"] = sin(_wag * TAU) * 0.6
	_w["tongue"] = 0.5
	_w["duck"] = 0.12 + 0.12 * sin(_mt * 7.0)


func _do_happy() -> void:
	var who := _someone(5.0)
	_w["sit"] = 1.0
	_w["ears"] = 0.35
	_w["tail"] = 0.5
	_w["wag"] = 0.8
	_w["wag_hz"] = 2.7
	_w["tongue"] = 1.0
	_w["pant"] = 0.8
	_w["roll"] = sin(_mt * 0.7) * 0.12
	if who != Vector3.INF:
		_look(who, 0.8)


func _do_play() -> void:
	_w["bow"] = 1.0
	_w["ears"] = 0.9
	_w["tail"] = 1.0
	_w["wag"] = 1.0
	_w["wag_hz"] = 3.4
	_w["rump"] = sin(_wag * TAU) * 0.8
	_w["tongue"] = 0.7


## Fressen: Kopf in den Napf, kauen, zwischendurch zufrieden aufschauen, den Rest auslecken, Maul lecken.
func _do_eat(delta: float) -> void:
	_eat_t += delta
	var t := _eat_t
	var d := _eat_for
	var up := smoothstep(d * 0.47, d * 0.47 + 0.25, t) * (1.0 - smoothstep(d * 0.47 + 0.85, d * 0.47 + 1.1, t))
	_w["ears"] = -0.15 + 0.6 * up
	_w["tail"] = 0.75
	_w["wag"] = 0.75
	_w["wag_hz"] = 3.0
	_w["rump"] = sin(_wag * TAU) * 0.35
	_w["duck"] = 0.1
	if t < d:
		_w["low"] = 1.0 - 0.72 * up
		_w["chew"] = smoothstep(0.35, 0.5, t)
		_w["yaw"] = sin(t * 2.1) * 0.16 * (1.0 - up)
		if up > 0.4:
			var who := _someone(6.0)
			if who != Vector3.INF:
				_look(who, 0.8)
		set_food(_food_from * (1.0 - smoothstep(0.4, d - 0.3, t)))
		var n := int(floor((t - 0.42) / 0.38))
		if n >= _bites and t > 0.42 and t < d - 0.2:
			_bites = n + 1
			if up < 0.2:
				bite.emit()
				_sound("shake" if n % 3 else "chop", mouth().origin, -9.0)
	else:
		if _food > 0.0:
			set_food(0.0)
		if _lick_t < 0.0 and _bites >= 0:
			_bites = -1
			lick()
		if t > d + 1.35:
			_eat_t = -1.0
			ate.emit()


func _do_lick(delta: float) -> void:
	_lick_t += delta
	if _lick_t > 1.15:
		_lick_t = -1.0
		return
	_w["pitch"] = float(_w["pitch"]) + 0.12
	_w["lid"] = maxf(_w["lid"], 0.55)


func _hop(delta: float) -> void:
	var y := 0.0
	if _hop_t >= 0.0:
		_hop_t += delta
		var air := sqrt(8.0 * _hop_h / 7.5)
		var c := _hop_t / air
		if c >= 1.0:
			_hop_t = -1.0
			# federnd landen
			_kick("duck", 3.2)
			_sound("step", global_position, 2.0)
		else:
			y = 4.0 * _hop_h * c * (1.0 - c)
	_model.position.y = _model.get_meta("y", _model.position.y)
	_model.set_meta("y", _model.position.y)
	_model.position.y += y


## Ohren zucken und Augen blinzeln ab und zu.
func _ears(delta: float) -> void:
	_twitch -= delta
	if _twitch < 0.0:
		_twitch = _rng.randf_range(1.8, 5.5)
		_twitch_side = _rng.randi() % 2
		_kick("ear%d" % _twitch_side, 9.0 if _rng.randf() < 0.5 else -9.0)
	_blink -= delta
	if _blink < 0.0:
		_blink = _rng.randf_range(2.0, 5.0)
	if _blink < 0.13:
		_w["lid"] = 1.0


func _sound(what: String, at: Vector3, gain := 0.0) -> void:
	if sfx != null:
		sfx.play(what, at, 0.12, gain)


# ---------------------------------------------------------------- Laufen

func _play(what: String, speed: float) -> void:
	if _gait != what:
		_gait = what
		_anim.play(what, 0.22)
	_anim.speed_scale = speed


func _travel(delta: float) -> void:
	var to := _goal - position
	to.y = 0.0
	var d := to.length()
	var want := atan2(to.x, to.z) if d > 0.06 else (_goal_yaw if _goal_yaw != INF else rotation.y)
	var off := angle_difference(rotation.y, want)
	rotation.y += clampf(off, -TURN * delta, TURN * delta)
	var top := RUN if _run and d > 0.7 else WALK
	var goal_v := minf(top, sqrt(2.0 * 4.0 * maxf(d - 0.02, 0.0))) * smoothstep(1.3, 0.3, absf(off))
	_speed = move_toward(_speed, goal_v, 9.0 * delta)
	position += basis.z * minf(_speed * delta, d)
	var turning := absf(off) > 0.05
	if _speed > 1.5:
		_play("Gallop", clampf(_speed / 2.6, 0.7, 1.4))
	elif _speed > 0.05 or turning:
		_play("Walk", clampf(maxf(_speed, 0.55) / 0.75, 0.6, 1.8))
	_w["ears"] = 0.5
	_w["wag"] = 0.6
	_w["wag_hz"] = 3.0
	_w["tail"] = 0.5
	if d < 0.05 and not turning:
		_arrive()


func _arrive() -> void:
	position = _goal
	if _goal_yaw != INF:
		rotation.y = _goal_yaw
	_goal = Vector3.INF
	_speed = 0.0
	arrived.emit()


# ---------------------------------------------------------------- Haltung (nach der Animation des Modells, über SkeletonModifier3D)

## Feder: folgt dem Zielwert mit etwas Schwung. f = Tempo, z = Dämpfung (1 = ohne Nachschwingen)
func _spring(name: String, target: float, delta: float, f: float, z := 0.8) -> float:
	if not _s.has(name):
		_s[name] = [target, 0.0]
	var s: Array = _s[name]
	var n := 2 if delta > 0.02 else 1
	var h := delta / n
	for i in n:
		s[1] += ((target - s[0]) * f * f - 2.0 * z * f * s[1]) * h
		s[0] += s[1] * h
	return s[0]


func _kick(name: String, v: float) -> void:
	if _s.has(name):
		_s[name][1] += v


func _g(bone: String) -> Transform3D:
	return _skel.get_bone_global_pose(_b[bone])


func _put(bone: String, g: Transform3D) -> void:
	_skel.set_bone_global_pose(_b[bone], g)


## Knochen um eine Achse (Raum des Skeletts) an seinem Gelenk drehen; alles, was daran hängt, geht mit.
func _rot(bone: String, axis: Vector3, angle: float) -> void:
	if absf(angle) < 0.0005:
		return
	var g := _g(bone)
	g.basis = Basis(axis.normalized(), angle) * g.basis
	_put(bone, g)


## Knochen (zeigt entlang +y) an einen Ort setzen und auf den nächsten Punkt richten
func _aim(bone: String, from: Vector3, to: Vector3) -> void:
	var g := _g(bone)
	var a := g.basis.y.normalized()
	var b := (to - from).normalized()
	g.basis = Basis(Quaternion(a, b)) * g.basis
	g.origin = from
	_put(bone, g)


## Mittleres Gelenk zwischen a und c (Längen l1, l2), gebeugt in Richtung hint
static func _joint(a: Vector3, c: Vector3, l1: float, l2: float, hint: Vector3) -> Vector3:
	var d := c - a
	var n := d.normalized()
	var l := clampf(d.length(), absf(l1 - l2) * 1.02, (l1 + l2) * 0.998)
	var x := (l1 * l1 - l2 * l2 + l * l) / (2.0 * l)
	var y := sqrt(maxf(l1 * l1 - x * x, 0.0))
	return a + n * x + (hint - n * hint.dot(n)).normalized() * y


func _pose(delta: float) -> void:
	if _w.is_empty():
		return
	delta = minf(delta, 0.05)
	var sit := clampf(_spring("sit", _w["sit"], delta, 6.5, 0.85), 0.0, 1.06)
	var low := clampf(_spring("low", _w["low"], delta, 9.0, 0.8), 0.0, 1.08)
	var bow := _spring("bow", _w["bow"], delta, 7.0, 0.75)
	var duck := clampf(_spring("duck", _w["duck"], delta, 14.0, 0.5), -0.3, 1.0)
	var paw := clampf(_spring("paw", _w["paw"], delta, 13.0, 0.9), 0.0, 1.0)
	var paw_z := _spring("paw_z", _w["paw_z"], delta, 20.0, 0.8)
	var rump := _spring("rump", _w["rump"], delta, 18.0, 0.8)
	var lean := _spring("lean", _w["lean"], delta, 5.0, 0.8)
	var yaw := _spring("yaw", _w["yaw"], delta, 8.0, 0.75)
	var pitch := _spring("pitch", _w["pitch"], delta, 9.0, 0.75)
	var roll := _spring("roll", _w["roll"], delta, 7.0, 0.65)
	var pant := _spring("pant", _w["pant"], delta, 5.0, 1.0)
	var chew := _spring("chew", _w["chew"], delta, 10.0, 1.0)
	var moving := _speed > 0.02 or _gait != "Idle"

	# die Pfoten, wie die Animation sie hinstellt (bevor der Rücken sich bewegt)
	var paws := []
	for leg in FRONT:
		paws.append(_g(leg[2]))
	var heels := []
	for leg in HIND:
		paws.append(_g(leg[3]))
		heels.append(_g(leg[2]).origin - (paws[-1] as Transform3D).origin)

	# Rücken: setzen (Po runter, Brust bleibt oben), Kopf runter, ducken, Vorderkörper runter
	var back := _g("Back")
	var up_pitch := 0.72 * sit + low * 0.03 - bow * 0.46
	back.origin += _low_back * low - _u * (1.22 * sit + 0.3 * duck - 0.1 * bow) + _f * (0.04 * sit - 0.52 * bow) + _x * rump * 0.07
	back.basis = Basis(_x.normalized(), -up_pitch) * Basis(_u.normalized(), -rump * 0.1) * Basis(_f.normalized(), rump * 0.05 - lean * 0.07) * back.basis
	_put("Back", back)
	# Atmen: der Brustkorb hebt sich, beim Hecheln schnell und flach
	_pant += delta * lerpf(1.9, 15.0, clampf(pant, 0.0, 1.0))
	var breath := sin(_pant) * lerpf(0.016, 0.011, clampf(pant, 0.0, 1.0))
	_skel.set_bone_pose_scale(_b["Torso"], Vector3(1.0 + breath, 1.0, 1.0 + breath * 1.4))

	# Hals und Kopf
	if low > 0.001:
		for bone in _low:
			var i: int = _b[bone]
			_skel.set_bone_pose_rotation(i, _skel.get_bone_pose_rotation(i).slerp(_low[bone], minf(low, 1.0)))
	var level := -0.72 * sit + 0.42 * bow
	_rot("Torso3", _x, -level * 0.15)
	var see := 1.0 - 0.8 * clampf(low, 0.0, 1.0)
	var munch := sin(_t * 16.5) * chew
	var side := yaw * lerpf(1.0, 0.7, clampf(low, 0.0, 1.0))
	var right := _x.rotated(_u.normalized(), side * 0.5)
	for i in 4:
		var w: float = NECK_W[i]
		_rot(NECK[i], _u, side * w)
		_rot(NECK[i], right, -(pitch * see * w + level * w * 0.85 + munch * 0.05 * (1.0 if i == 0 else 0.3)))
	var head := _g("Head")
	var ahead := (_f * cos(yaw) + _x * sin(yaw)).normalized()
	head.basis = Basis(ahead, roll) * head.basis
	# kauen: der Kopf staucht sich im Takt, beim Hecheln wippt er
	var squash := 1.0 - 0.035 * (0.5 + 0.5 * sin(_t * 16.5 + 1.2)) * chew + breath * 0.5
	head.basis = head.basis * Basis.from_scale(Vector3(1.0 + (1.0 - squash) * 0.8, 1.0, squash))
	_put("Head", head)

	# Beine: Pfoten bleiben stehen
	if not moving:
		_legs(paws, heels, sit, bow, paw, paw_z)

	# Schwanz: wedelt, die Spitze kommt nach
	_wag += delta * _spring("wag_hz", _w["wag_hz"], delta, 6.0, 1.0)
	var amp := _spring("wag", _w["wag"], delta, 6.0, 1.0)
	var tail := _spring("tail", _w["tail"], delta, 7.0, 0.7)
	var ta := [0.5, 0.35, 0.3]
	for i in 3:
		_rot(TAIL[i], _u, sin(_wag * TAU - i * 0.7) * amp * ta[i])
	_rot("Tail1", _x, tail * 0.45 + 0.45 * sit)

	# Ohren: aufgestellt oder angelegt
	var ears := _spring("ears", _w["ears"], delta, 11.0, 0.55)
	for i in 2:
		var tw := _spring("ear%d" % i, 0.0, delta, 20.0, 0.35)
		var sd := 1.0 if i == 0 else -1.0
		var bone: String = ["Ear1.L", "Ear1.R"][i]
		var e := minf(ears, 0.0)
		_rot(bone, right, e * 0.75 + maxf(ears, 0.0) * 0.12 + tw * 0.4)
		_rot(bone, _f, e * 0.55 * sd - tw * 0.25 * sd)

	_face.transform = _g("Head") * _skel.get_bone_global_rest(_b["Head"]).affine_inverse() * _raw
	_mimic(delta, pant)


func _legs(paws: Array, heels: Array, sit: float, bow: float, paw: float, paw_z: float) -> void:
	var f := _f.normalized()
	var one := _u.length()
	var hopping := clampf(_model.position.y - float(_model.get_meta("y", _model.position.y)), 0.0, 0.2) / 0.2
	for i in 2:
		var foot: Transform3D = paws[i]
		var bones: Array = FRONT[i]
		foot.origin += _f * 0.08 * bow - _f * 0.1 * sit + _u * hopping * 0.25
		if i == 0 and paw > 0.001:
			# Pfote hoch und nach vorn auf den Rand des Napfs
			foot.origin += (_u * (0.42 + 0.12 * paw_z) + _f * (0.12 + 0.55 * paw_z) - _x * 0.12) * paw
			foot.basis = Basis(_x.normalized(), 0.5 * paw * (1.0 - paw_z)) * foot.basis
		var a := _g(bones[0]).origin
		var knee := _joint(a, foot.origin, 0.36 * one, 0.868 * one, -f)
		_aim(bones[0], a, knee)
		_aim(bones[1], knee, foot.origin)
		_put(bones[2], foot)
	for i in 2:
		var foot: Transform3D = paws[i + 2]
		var bones: Array = HIND[i]
		var out := _x * (0.1 if i == 0 else -0.1)
		foot.origin += (_f * 0.47 + out) * sit + _u * (sin(clampf(sit, 0.0, 1.0) * PI) * 0.14 + hopping * 0.2)
		var heel: Vector3 = heels[i]
		var l3 := heel.length()
		heel = heel.normalized().slerp((_u * 0.06 - _f * 0.43).normalized(), clampf(sit, 0.0, 1.0)) * l3
		var a := _g(bones[0]).origin
		var hock := foot.origin + heel
		var knee := _joint(a, hock, 0.541 * one, 1.11 * one, _f + _u * 0.4 * sit)
		_aim(bones[0], a, knee)
		_aim(bones[1], knee, hock)
		_aim(bones[2], hock, foot.origin)
		_put(bones[3], foot)


## Zunge und Lider
func _mimic(delta: float, pant: float) -> void:
	var lid := clampf(_spring("lid", _w["lid"], delta, 26.0, 1.0), 0.0, 1.0)
	for l in _lids:
		l.visible = lid > 0.05
		l.scale = Vector3(1, maxf(lid, 0.05), 1)
	var out := clampf(_spring("tongue", _w["tongue"], delta, 9.0, 0.7), 0.0, 1.1)
	if _lick_t >= 0.0:
		# von einer Seite über die Nase zur anderen
		var c := _lick_t / 1.15
		var a := lerpf(-1.25, 1.25, smoothstep(0.05, 0.45, c)) if c < 0.5 else lerpf(1.25, -1.25, smoothstep(0.52, 0.92, c))
		var w := smoothstep(0.0, 0.1, c) * (1.0 - smoothstep(0.9, 1.0, c))
		_tongue.visible = w > 0.02
		_tongue.position = Vector3(sin(a) * 0.1, 2.44 + cos(a) * 0.03, 2.3)
		_tongue.rotation = Vector3(-0.75 * cos(a), a * 0.75, a * 0.5)
		_tongue.scale = Vector3(1.0, 1.0, 1.25 * w)
		return
	_tongue.visible = out > 0.03
	_tongue.position = Vector3(0, 2.42, 2.24)
	_tongue.rotation = Vector3(1.15 + sin(_pant) * 0.12 * pant, 0, 0)
	_tongue.scale = Vector3(1.0, 1.0, maxf(out, 0.03) * (1.0 + sin(_pant) * 0.1 * pant))
