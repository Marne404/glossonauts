extends "res://scripts/missions/mission_fx.gd"
## Ο σκύλος πεινάει: Der Hund steht vor dem leeren Napf, bittet und scharrt; Sofia geht zu ihm und zeigt darauf. Sieht er die Dose,
## hüpft er und lässt sie nicht aus den Augen. Dann kippt die Dose über dem Napf, die Brocken rieseln hinein, er frisst ihn leer
## und lässt sich streicheln. Was der Hund selbst tut, steht in dog.gd.

const Dog := preload("res://scripts/dog.gd")

const CAN := "trofi"
## Höhe der Dose (Unterseite) über dem Boden, solange sie kippt; so lange fliegt sie aus der Hand dorthin (s)
const HOVER := 0.4
## so weit steht sie neben der Mitte des Napfs, so weit kippt sie (rad)
const ASIDE := 0.25
const TIP := 1.95
const FLY := 0.42
## Gießen: Brocken, von wann bis wann sie fallen, wie lange einer fällt, wann die Dose wieder geht (s)
const FALLING := 34
const POUR_FROM := 0.2
const POUR_FOR := 0.85
const DROP := 0.24
const LEAVE := 1.2
const HOME_FOR := 0.75
## So viele hüpfen über den Rand ins Gras
const STRAY := 4
const EAT := 5.6
## Wer so nah steht (Schulter bis Dose), kippt die Dose mit der Hand; sonst fliegt sie allein
const REACH := 2.4
const REACH_SCOUT := 0.95

var dog: Dog
var _phase := "hungry"      # hungry, seen, fly, pour, after
var _pt := 0.0
var _who := 0                # wer die Dose hat oder hatte
var _probe := Vector3.INF
var _from := Transform3D()
var _out := Vector3.ZERO      # vom Napf zur Dose
var _rain: MultiMeshInstance3D
var _land: Array[Vector3] = []
var _crumbs: CPUParticles3D
var _looks: Node3D
var _looks_scale := Vector3.ONE
var _heard := 0
var _happy := -1.0           # Zeit, seit er satt ist
var _love := 0
var _here := 0.0             # so lange steht Sofia schon beim Hund
var _cheered := false


func begin() -> void:
	dog = room.dog
	dog.mood = "hungry"
	dog.by_hand = true
	dog.bite.connect(_on_bite)
	dog.ate.connect(_on_ate)
	quiet()
	prop_auto = false
	_looks = k.source_looks[CAN]
	_looks_scale = _looks.scale
	# zur Seite des Gartens hin, damit man vom Haus her sieht, wie sie kippt, und die Brocken fallen
	_out = (dog.global_basis.z * 0.9 + dog.global_basis.x * 0.4).normalized()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Dog.pellet_mesh()
	mm.instance_count = FALLING
	mm.custom_aabb = AABB(Vector3(-1, -0.2, -1), Vector3(2, 1.5, 2))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in FALLING:
		mm.set_instance_color(i, Color.WHITE.lerp(Color(0.72, 0.66, 0.6), rng.randf()))
		var a := rng.randf() * TAU
		var r := 0.12 * sqrt(rng.randf())
		if i % (FALLING / STRAY) == 5:
			# daneben: nach vorn und zur Seite, nicht unter den Hund
			a = atan2(_out.z, _out.x) + rng.randf_range(-1.1, 1.1)
			r = rng.randf_range(0.27, 0.36)
		_land.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	_rain = MultiMeshInstance3D.new()
	_rain.multimesh = mm
	_rain.visible = false
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)
	_rain.global_position = dog.bowl.global_position
	_crumbs = CPUParticles3D.new()
	_crumbs.mesh = Dog.pellet_mesh()
	_crumbs.emitting = false
	_crumbs.one_shot = true
	_crumbs.amount = 6
	_crumbs.lifetime = 0.55
	_crumbs.explosiveness = 0.95
	_crumbs.direction = Vector3.UP
	_crumbs.spread = 60.0
	_crumbs.initial_velocity_min = 0.6
	_crumbs.initial_velocity_max = 1.15
	_crumbs.gravity = Vector3(0, -6.0, 0)
	_crumbs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_crumbs.emission_sphere_radius = 0.06
	_crumbs.scale_amount_min = 0.25
	_crumbs.scale_amount_max = 0.55
	add_child(_crumbs)
	_crumbs.global_position = dog.bowl.global_position + Vector3(0, 0.1, 0)


func end() -> void:
	dog.bite.disconnect(_on_bite)
	dog.ate.disconnect(_on_ate)
	_looks.scale = _looks_scale
	var left := dog.food()
	dog.release()
	if left > 0.05 and int(house.state[key]["dogbowl"]) == 1:
		# mittendrin gewechselt: Was im Napf ist, frisst er noch auf
		dog.eat(3.0)


func step_done(i: int, who: int, _item: String) -> void:
	if i != 1:
		return
	_who = who
	if _phase != "fly":
		# den Flug nicht gesehen (gerade erst dazugekommen): gleich über dem Napf
		_grab(Transform3D(Basis(), _hover() + Vector3(0, 0.25, 0)))
		_pt = FLY * 0.5
	_phase = "pour"
	# der Rest des Flugs gehört schon zum Kippen
	_pt = minf(_pt - FLY, 0.0)


func tick(delta: float) -> void:
	_pt += delta
	if npc["motion"].settled and npc["at"] == "dog":
		_here += delta
	var can := _find()
	match _phase:
		"hungry", "seen":
			if can.is_empty():
				_phase = "hungry"
				dog.mood = "hungry"
			elif can["busy"] and int(can["holder"]) == 0 and not _to_bowl(can):
				pass
			elif can["busy"] and int(can["holder"]) == 0:
				_grab((can["node"] as Node3D).global_transform)
				_phase = "fly"
				_pt = 0.0
				dog.mood = "wait"
				dog.sit(true)
			else:
				_phase = "seen"
				_probe = Vector3.INF
				_who = int(can["holder"])
				dog.mood = "beg"
				dog.watch((can["node"] as Node3D).global_position + Vector3(0, 0.08, 0))
		"fly":
			_fly(minf(_pt / FLY, 1.0))
			if _pt > FLY + 0.6 and not house.finished[key]:
				# doch nicht gefüttert
				_put_away()
				_phase = "hungry"
				dog.sit_auto()
		"pour":
			_pour(delta, can)
		"after":
			if _happy >= 0.0:
				_happy += delta
	_sofia(delta)


## Fliegt die losgelassene Dose zum Napf (oder zum Hund)? Sie könnte auch gerade ins Gras gestellt oder geworfen werden.
func _to_bowl(can: Dictionary) -> bool:
	if house._current_step(key) != 1 or int(can.get("wind", 0)) != 0:
		return false
	var at := (can["node"] as Node3D).global_position
	if _probe == Vector3.INF:
		_probe = at
	var gone := (at - _probe) * Vector3(1, 0, 1)
	if gone.length() < 0.12:
		return false
	for to in [dog.bowl.global_position, dog.global_position]:
		if gone.normalized().dot(((to as Vector3) - _probe).slide(Vector3.UP).normalized()) > 0.995:
			return true
	return false


## Die Dose als Ding des Spiels, falls gerade jemand sie hat
func _find() -> Dictionary:
	for uid in k.items:
		if k.items[uid]["id"] == CAN:
			return k.items[uid]
	return {}


# ---------------------------------------------------------------- Dose und Brocken

func _hover() -> Vector3:
	return dog.bowl.global_position + _out * ASIDE + Vector3(0, HOVER, 0)


## Wer gießt, hält die Dose rechts vom Napf: So verdeckt der Arm ihn nicht. Käme sie dabei dem Hund zu nah, bleibt es bei der freien Seite.
func _side() -> void:
	if _who != k.my_id and not k.peers.has(_who):
		return
	var to: Vector3 = (dog.bowl.global_position - k._player_pos(_who)) * Vector3(1, 0, 1)
	var right := to.normalized().cross(Vector3.UP)
	if right.dot(dog.global_basis.z.normalized()) > -0.25:
		_out = (right - to.normalized() * 0.2).normalized()


func _grab(from: Transform3D) -> void:
	_side()
	take_prop(CAN)
	_from = from
	prop.global_transform = from
	# solange die Dose hier ist, steht sie nicht auch auf dem Tisch
	_looks.scale = Vector3.ONE * 0.001


## Die Hand bleibt an der Dose, solange der Arm reicht
func _held() -> void:
	if _who == 0 or _who != k.my_id and not k.peers.has(_who):
		return
	if k.holding._shoulder(_who).distance_to(prop.global_position) < (REACH if _who == k.my_id else REACH_SCOUT):
		k.holding.guide(_who, prop, 0.1, {"grip": CAN, "pose": "grip"})


func _put_away() -> void:
	drop_prop()
	_looks.scale = _looks_scale


## Neigung der Dose über dem Napf (rad): die Öffnung zeigt zum Napf
func _tipped(at: Vector3, angle: float, turn := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP.cross(-_out).normalized(), angle) * Basis(Vector3.UP, turn), at)


func _fly(x: float) -> void:
	if prop == null:
		return
	var w := smoothstep(0.0, 1.0, x)
	var goal := _tipped(_hover(), 0.5 * smoothstep(0.55, 1.0, x))
	var at := _from.origin.lerp(goal.origin, w) + Vector3(0, sin(w * PI) * 0.16, 0)
	prop.global_transform = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), w)), at)
	dog.watch(at)
	_held()


func _pour(_delta: float, can: Dictionary) -> void:
	var p := _pt
	if p < 0.0:
		_fly(1.0 + p / FLY)
		return
	if prop != null:
		if not can.is_empty() and int(can["holder"]) != 0:
			# jemand hat sie sich schon wieder vom Tisch genommen
			_put_away()
		elif p < LEAVE:
			# kippen, am Ende zweimal klopfen, wieder aufrichten
			var angle := lerpf(0.5, TIP, smoothstep(0.0, 0.26, p)) - 1.6 * smoothstep(LEAVE - 0.22, LEAVE, p)
			var tap := smoothstep(0.62, 0.68, p) * (1.0 - smoothstep(0.98, 1.02, p)) * absf(sin((p - 0.62) * 16.0))
			var shake := sin(p * 46.0) * 0.035 * bell(p, 0.9, 0.2)
			prop.global_transform = _tipped(_hover() + Vector3(0, tap * 0.05, 0), angle + shake + tap * 0.12)
			dog.watch(_mouth_of_can())
			_held()
		else:
			var x := (p - LEAVE) / HOME_FOR
			if x >= 1.0:
				_put_away()
			else:
				var w := smoothstep(0.0, 1.0, x)
				var home := _looks.global_transform.orthonormalized()
				var a := _tipped(_hover(), 0.35)
				prop.global_transform = Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(home.basis.get_rotation_quaternion(), w)),
					a.origin.lerp(home.origin, w) + Vector3(0, sin(w * PI) * 0.7, 0))
	_rain_down(p)
	if p > POUR_FROM + _heard * 0.3 and _heard < 3:
		_heard += 1
		k.sfx.play("shake", dog.bowl.global_position, 0.1, 1.0)
	if p > LEAVE - 0.08 and not dog.eating() and _phase == "pour" and _love == 0 and dog.food() > 0.9:
		dog.sit_auto()
		dog.mood = "happy"
		dog.eat(EAT)
		_love = 1
	if prop == null and p > LEAVE + 0.6:
		_phase = "after"


func _mouth_of_can() -> Vector3:
	return prop.global_transform * Vector3(0, 0.15, 0)


## Die Brocken fallen einer nach dem anderen aus der Öffnung; im Napf wächst dafür der Haufen, ein paar springen ins Gras.
func _rain_down(p: float) -> void:
	if p > POUR_FROM + POUR_FOR + 1.2:
		return
	_rain.visible = p > POUR_FROM
	if not _rain.visible:
		return
	var mm := _rain.multimesh
	var top := _rain.to_local(_tipped(_hover(), TIP) * Vector3(0, 0.15, 0))
	var landed := 0
	for i in FALLING:
		var s := p - POUR_FROM - POUR_FOR * i / FALLING
		var to := _land[i]
		var stray := to.length() > 0.2
		var xf := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		var spin := Basis.from_euler(Vector3(s * 9.0 + i, i * 1.3, s * 7.0))
		var from := top + Vector3(sin(i * 2.7), 0, cos(i * 4.1)) * 0.02
		if stray:
			# auf den Rand, dann im Bogen ins Gras
			var rim := to.normalized() * 0.2 + Vector3(0, 0.14, 0)
			if s > 0.0 and s < DROP * 0.8:
				var q := s / (DROP * 0.8)
				xf = Transform3D(spin, Vector3(lerpf(from.x, rim.x, q), lerpf(from.y, rim.y, q * q), lerpf(from.z, rim.z, q)))
			elif s >= DROP * 0.8:
				var q := minf((s - DROP * 0.8) / 0.34, 1.0)
				var at := rim.lerp(Vector3(to.x, 0.011, to.z), q)
				at.y = lerpf(rim.y, 0.011, q * q) + 0.1 * q * (1.0 - q) * 4.0 * 0.6
				xf = Transform3D(spin if q < 1.0 else Basis(Vector3.UP, i * 1.3), at)
				landed += 1
		elif s >= DROP:
			landed += 1
		elif s > 0.0:
			var q := s / DROP
			xf = Transform3D(spin, Vector3(lerpf(from.x, to.x, q), lerpf(from.y, 0.06 + 0.05 * dog.food(), q * q), lerpf(from.z, to.z, q)))
		mm.set_instance_transform(i, xf)
	if _love == 0:
		dog.set_food(float(landed) / FALLING)


func _on_bite() -> void:
	_crumbs.restart()


func _on_ate() -> void:
	_happy = 0.0
	dog.mood = "happy"


# ---------------------------------------------------------------- Sofia

func _petting() -> bool:
	return _happy > 0.5 and fmod(_happy - 0.5, 10.5) < 4.4


func _sofia(_delta: float) -> void:
	if _here <= 0.0:
		if moving() == "walk":
			face_for({"brow_a": -0.5}, 0.2)
		return
	var head := dog.head_top()
	match _phase:
		"hungry":
			var c := fmod(_here, 9.0)
			face_for({"eyes": "dot", "brow_a": -0.8, "brow_r": 0.4, "mouth": "wavy"}, 0.2)
			if c < 2.6:
				look_to(dog.bowl.global_position if c < 1.5 else head, 0.3, 0.55)
		"seen":
			face_for({"mouth": "grin", "brow_r": 0.6}, 0.2)
			if not _cheered and scout.emote_playing() == "":
				_cheered = true
				scout.play_emote("beckon")
		"fly", "pour":
			face_for({"mouth": "open", "open": 0.45, "brow_r": 0.8}, 0.2)
			look_to(dog.bowl.global_position + Vector3(0, 0.2, 0))
		"after":
			look_to(head)
			face_for({"eyes": "happy", "mouth": "grin", "blush": 0.5}, 0.2)
			if _love == 1:
				_love = 2
				scout.play_emote("clap")
			if _petting():
				var n := 3 + int(_happy / 10.5) * 2 + (1 if fmod(_happy - 0.5, 10.5) > 2.6 else 0)
				if fmod(_happy - 0.5, 10.5) > 1.2 and _love < n:
					_love = n
					scout.bubble("heart", 1.5, -0.4 if n % 2 else 0.4, 0.9)


func hands(_delta: float) -> bool:
	if _here <= 0.0:
		return false
	if _phase == "hungry":
		# zeigt auf den leeren Napf
		var c := fmod(_here, 9.0)
		var w := bell(c, 2.6, 0.35)
		if w > 0.01:
			# nicht tiefer: sonst bückt sie sich, und der Hut verdeckt das Gesicht
			hand(1, at_scout(Vector3(0.08, 0.79 + 0.035 * sin(c * 9.0), -0.42)), w, true)
		return true
	if _phase == "after" and _petting():
		# über den Kopf streichen, immer wieder von vorn nach hinten
		var c := fmod(_happy - 0.5, 10.5)
		var w := bell(c, 4.4, 0.5)
		var s := 0.5 - 0.5 * cos(c * 4.6)
		var back := (dog.global_basis.z * -1.0).normalized()
		var at := dog.head_top() + back * lerpf(0.0, 0.13, s) + Vector3(0, 0.05 - 0.05 * w + 0.02 * absf(cos(c * 2.3)), 0)
		hand(1, at, w, true)
		if w > 0.6:
			dog.pet(hand_pos(1))
		return true
	return false
