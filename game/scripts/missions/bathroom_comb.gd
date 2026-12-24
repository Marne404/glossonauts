extends "res://scripts/missions/mission_fx.gd"
## «Θέλω να χτενιστώ.» Die Haare (scout_hair.gd) stehen in alle Richtungen. Vor dem Spiegel drückt die Figur sie flach, sie springen
## wieder hoch. Mit der Kamm in der Hand: drei Züge von der Stirn nach hinten, die andere Hand streicht die andere Seite glatt; der Wirbel
## stellt sich noch einmal auf und bekommt einen Klaps. Danach dreht sie den Kopf nach links und rechts und zeigt sich.
##
## Kämmen verlangt genaue Hände: _process läuft nach der Figur (process_priority) und führt Arme und Kopf selbst nach (_arm).

const ScoutHair := preload("res://scripts/scout/scout_hair.gd")

## Züge: [Beginn, Ende (s im Handgriff), Bahn des Kamms zur Seite (Grad), Bahn der anderen Hand oder INF]
const STROKES := [[0.12, 0.62, 30.0, INF], [0.74, 1.2, 52.0, 34.0], [1.32, 1.78, 76.0, 64.0]]
const POP := 1.86        # der Wirbel stellt sich auf
const PAT := 2.16        # und wird angedrückt
const DONE := 2.4
## Kamm in der Hand der Figur etwas größer, damit man ihn von weitem erkennt
const BIG := 1.3
const FLY := 0.42
const MIRROR := Vector3(0, 1.62, -2.93)

var hair: Node3D
var side := 0            # Hand mit dem Kamm (0 = links): die Seite, von der man zusieht
var _w := [0.0, 0.0]     # wie weit führt _process die Arme
var _want := [0.0, 0.0]
var _goal := [Vector3.ZERO, Vector3.ZERO]   # Weltpunkte
var _goal_from := [Vector3.ZERO, Vector3.ZERO]   # wo die Hände beim Wechsel des Abschnitts waren: von dort geht es weich weiter
var _was := [false, false]
var _carry := [false, false]    # der Arm war beim Wechsel des Abschnitts schon oben
var _rest := []          # Ruhelage von Schulter, Ellenbogen, Hand
var _fore := []          # das Mesh des Unterarms (wird mit gestreckt)
var _head := Vector3.ZERO        # zusätzliche Kopfdrehung (weich)
var _head_goal := Vector3.ZERO
var _phase := ""         # "" (Wunsch), "ready" (Kamm geholt), "fly", "comb", "back", "show"
var _pt := 0.0
var _from := Transform3D()
var _step := -1
var _popped := false
var _patted := false
var _loops := 0
var _sprung := true
var _swept := false


func begin() -> void:
	process_priority = 50
	prop_auto = false
	hair = ScoutHair.of(scout)
	for a in scout._arms:
		_rest.append([a[0].position, a[1].position, a[2].position])
		_fore.append((a[1] as Node3D).get_child(0))
	quiet()
	if hair:
		hair.muss(1.0)
		hair.lock_to(ScoutHair.COWLICK, 1.0, 6.0)
	_near_side()


## Gefeiert wird, wenn die Haare glänzen (_show_off)
func party_delay() -> float:
	return 1.3 - _pt if _phase == "show" else 1.0


func end() -> void:
	# _process käme in diesem Bild noch einmal dran und zöge die Arme wieder lang
	set_process(false)
	for i in 2:
		_relax(i)
	if is_instance_valid(hair):
		hair.muss(0.0)


func step_done(i: int, _who: int, _item: String) -> void:
	if i == 0 and _phase == "":
		_set_phase("ready")


func act(name: String, _seconds: float) -> bool:
	return name == "comb"


func finish() -> void:
	if (act_name == "" or not room.visible) and _phase not in ["comb", "back", "show"]:
		# dazugekommen, als schon alles fertig war
		if hair:
			hair.muss(0.0, true)
		_phase = "show"
		_pt = 10.0
		quiet(false)


func _set_phase(p: String) -> void:
	_phase = p
	_pt = 0.0
	_goal_from = [_mitten(0), _mitten(1)]
	_carry = _was.duplicate()


## Gekämmt wird auf der Seite, auf der man selbst steht: sonst verdeckt der Kopf den Kamm.
func _near_side() -> void:
	side = 0 if scout.to_local(k.player.global_position).x < 0.0 else 1


func _sd() -> float:
	return -1.0 if side == 0 else 1.0


func _comb_item() -> Dictionary:
	for uid in k.items:
		if k.items[uid]["id"] == "xtena":
			return k.items[uid]
	return {}


# ---------------------------------------------------------------- Ablauf

func tick(delta: float) -> void:
	if hair == null:
		return
	_pt += delta
	_want = [0.0, 0.0]
	_head_goal = Vector3.ZERO
	if act_name == "comb" and _phase != "comb":
		if prop == null:
			_catch()
		_set_phase("comb")
		_step = -1
	elif _phase in ["", "ready"] and settled():
		var it := _comb_item()
		if not it.is_empty() and it["busy"] and it["holder"] == 0 and (it["node"] as Node3D).visible and given("xtena"):
			_near_side()
			_catch()
			_set_phase("fly")
	match _phase:
		"":
			_wish()
		"ready":
			_ready_look()
		"fly":
			_fly()
			if _pt > 1.5:
				# der Kamm kam nie an (weggenommen, abgebrochen)
				drop_prop()
				_set_phase("ready")
		"comb":
			_comb()
			if act_name == "" and _pt > 0.5:
				_from = prop.global_transform if prop else Transform3D()
				_set_phase("back")
		"back":
			_give_back()
		"show":
			_show_off()


## Wunsch: in den Spiegel schauen, die Haare platt drücken – sie springen wieder hoch.
func _wish() -> void:
	if not settled() or t < 0.5:
		_pt = 0.0
		return
	look_to(room.to_global(MIRROR), 0.2, 0.8)
	var c := fmod(_pt, 4.6)
	if int(_pt / 4.6) != _loops:
		_loops = int(_pt / 4.6)
		_near_side()
	face_for({"eyes": "sclera", "mouth": "wavy", "brow_r": 0.5, "brow_a": -0.6, "lid": 0.0}, 0.2)
	if c > 0.15 and c < 1.7:
		# dreimal tätscheln, dann loslassen
		var press := smoothstep(0.45, 0.62, c) * (1.0 - smoothstep(1.5, 1.6, c))
		if c < 1.3:
			press *= 1.0 - 0.75 * absf(sin((c - 0.62) / 0.34 * PI)) * float(c > 0.62)
		_reach(side, _hair_world(48.0 * _sd(), 12.0, lerpf(0.19, 0.045, press)))
		_head_goal = Vector3(-0.1 * press, 0, -_sd() * 0.1 * press)
		if press > 0.6:
			_sprung = false
			hair.smooth_at(hair.on_hair(40.0 * _sd(), 10.0), 0.19, 0.12)
	if c >= 1.58 and not _sprung:
		_sprung = true
		hair.muss(1.0)
		for i in hair.locks.size():
			if hair.locks[i]["m"] < 0.6:
				hair.lock_to(i, 1.0, 9.0)
		if _loops < 2:
			k.sfx.play("plop", scout.global_position, 0.1, -4.0)
	if c > 1.6 and c < 2.5:
		face_for({"eyes": "wide", "mouth": "o", "brow_r": 0.8, "lid": 0.0}, 0.2)
	elif c > 2.9 and c < 4.3:
		# ratloser Blick von einer Seite zur anderen
		_head_goal = Vector3(0, sin((c - 2.9) / 1.4 * TAU) * 0.35, 0.05 * _sd())


## Der Kamm ist unterwegs: freudig hinschauen und auf die Haare zeigen.
func _ready_look() -> void:
	var it := _comb_item()
	if not _sprung:
		_sprung = true
		hair.muss(1.0)
	if not it.is_empty():
		look_to((it["node"] as Node3D).global_position, 0.2, 0.9)
	face_for({"eyes": "sclera", "mouth": "grin", "brow_r": 0.6, "brow_a": 0.0, "lid": 0.0, "blush": 0.3}, 0.2)
	var c := fmod(_pt, 4.0)
	if c < 1.5:
		_reach(side, _hair_world(52.0 * _sd(), 18.0, 0.12 + 0.045 * sin(c * 13.0)))


## Den Kamm aus der Luft übernehmen
func _catch() -> void:
	var it := _comb_item()
	var at := scout.body_point(Vector3(_sd() * 0.3, 0.95, -0.3))
	_from = Transform3D(Basis(), at)
	if not it.is_empty():
		_from = (it["node"] as Node3D).global_transform.orthonormalized()
	take_prop("xtena").global_transform = _from


func _fly() -> void:
	var p := clampf(_pt / FLY, 0.0, 1.0)
	var to := scout.body_point(Vector3(_sd() * 0.33, 1.04, -0.3))
	_reach(side, to)
	look_to(prop.global_position, 0.2, 1.0)
	face_for({"eyes": "sclera", "mouth": "open", "open": 0.6, "brow_r": 0.7, "lid": 0.0}, 0.2)
	var goal := _comb_in_hand(to, 24.0 * _sd(), 60.0)
	var e := smoothstep(0.0, 1.0, p)
	prop.global_transform = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), e)) * Basis.from_scale(Vector3.ONE * lerpf(1.0, BIG, e)),
		_from.origin.lerp(goal.origin, e) + Vector3(0, sin(p * PI) * 0.14, 0))


## Wo ist der Kamm: [Bahn, Winkel vom Scheitel nach vorn, Abstand von den Haaren, Druck 0..1]
func _comb_path(x: float) -> Array:
	var sd := _sd()
	for i in STROKES.size():
		var s: Array = STROKES[i]
		if x <= s[1]:
			var phi: float = s[2] * sd
			if x < s[0]:
				# zurück nach vorn, in der Luft
				var a: float = STROKES[i - 1][1] if i > 0 else -0.1
				var u := smoothstep(a, s[0], x)
				var last: float = STROKES[i - 1][2] * sd if i > 0 else phi
				return [lerpf(last, phi, u), lerpf(-66.0 if i > 0 else 40.0, 60.0, u), (0.1 if i > 0 else 0.0) * sin(u * PI) + (0.1 * (1.0 - u) if i == 0 else 0.0), 0.0]
			var u: float = (x - s[0]) / (s[1] - s[0])
			return [phi, lerpf(60.0, -66.0, u * u * (3.0 - 2.0 * u)), 0.0, sin(u * PI)]
	# fertig gekämmt: Kamm neben den Kopf
	var u := smoothstep(STROKES[-1][1], STROKES[-1][1] + 0.3, x)
	return [lerpf(STROKES[-1][2], 86.0, u) * sd, lerpf(-66.0, 25.0, u), 0.13 * u, 0.0]


func _comb() -> void:
	var x := _pt
	var sd := _sd()
	look_to(room.to_global(MIRROR), 0.2, 0.9)
	face_for({"eyes": "sclera", "mouth": "smile", "brow_r": 0.35, "brow_a": 0.0, "lid": 0.15, "blush": 0.35}, 0.2)
	var c := _comb_path(x)
	_reach(side, _hand_at(c[0], c[1], c[2]))
	for i in STROKES.size():
		var s: Array = STROKES[i]
		if x > s[0] and x < s[1]:
			if _step != i:
				_step = i
				k.sfx.play("shake", scout.global_position, 0.12, -9.0)
			# Kinn senken, wo der Kamm einsetzt, dann zieht er den Kopf leicht mit
			var u: float = (x - s[0]) / (s[1] - s[0])
			_head_goal = Vector3(lerpf(-0.2, 0.14, u), -sd * 0.12, -sd * 0.05)
			hair.smooth_at(hair.on_hair(c[0], c[1] - 8.0), 0.115, 0.0, ScoutHair.COWLICK)
			if i == 0:
				# die Spitze des Kamms reicht bis zur Mitte
				hair.smooth_at(hair.on_hair(4.0 * sd, c[1] - 8.0), 0.115, 0.0, ScoutHair.COWLICK)
			if s[3] != INF:
				# die andere Hand streicht auf ihrer Seite mit
				var th := lerpf(48.0, -58.0, smoothstep(0.0, 1.0, u))
				hair.smooth_at(hair.on_hair(-sd * float(s[3]), th), 0.135, 0.0, ScoutHair.COWLICK)
	if x > 0.55 and x < STROKES[-1][1] + 0.05:
		var other := _palm_path(x)
		_reach(1 - side, _hair_world(-sd * float(other[0]), other[1], 0.045 + float(other[2])))
	if x > STROKES[-1][1]:
		hair.smooth_at(ScoutHair.C, 2.0, 0.0, ScoutHair.COWLICK)
	# der Wirbel stellt sich noch einmal auf … und bekommt einen Klaps
	if x > STROKES[0][1] and not _popped:
		hair.lock_to(ScoutHair.COWLICK, 0.0)
	if x > POP and not _popped:
		_popped = true
		hair.lock_to(ScoutHair.COWLICK, 1.0, 14.0)
		k.sfx.play("plop", scout.global_position, 0.05, 0.0)
	if x > POP and x < PAT + 0.05:
		face_for({"eyes": "wide", "mouth": "o", "brow_r": 0.8, "lid": 0.0}, 0.15)
		_head_goal = Vector3(-0.06, 0, 0)
	if x > POP + 0.06:
		var down := smoothstep(PAT - 0.12, PAT, x)
		_reach(1 - side, _hair_world(sd * 3.0, -18.0, lerpf(0.3, 0.06, down)))
		if x > PAT - 0.02 and not _patted:
			_patted = true
			hair.lock_to(ScoutHair.COWLICK, 0.0, -6.0)
			hair.jolt(Vector3(0, -1.2, 0))
			k.sfx.play("pick", scout.global_position, 0.05, 0.0)
		if x > PAT:
			_head_goal = Vector3(-0.12 * (1.0 - smoothstep(PAT, PAT + 0.2, x)), 0, 0)
			face_for({"eyes": "happy", "mouth": "grin", "brow_r": 0.5, "blush": 0.6}, 0.2)


## Bahn der flachen Hand: [zur Seite, Winkel, Abstand]
func _palm_path(x: float) -> Array:
	var a: Array = STROKES[1]
	var b: Array = STROKES[2]
	if x < a[0]:
		return [a[3], 50.0, 0.12 * (1.0 - smoothstep(0.55, a[0], x))]
	if x < a[1]:
		return [a[3], lerpf(48.0, -58.0, smoothstep(a[0], a[1], x)), 0.0]
	if x < b[0]:
		var u := smoothstep(a[1], b[0], x)
		return [lerpf(a[3], b[3], u), lerpf(-58.0, 48.0, u), 0.09 * sin(u * PI)]
	return [b[3], lerpf(48.0, -58.0, smoothstep(b[0], b[1], x)), 0.0]


## Der Kamm geht nach Hause: die Hand gibt ihn frei, er fliegt im Bogen auf das Schränkchen (das echte Ding tut es unsichtbar auch).
func _give_back() -> void:
	var it := _comb_item()
	var home := k.source_looks.get("xtena") as Node3D
	var u := clampf(_pt / 0.6, 0.0, 1.0)
	if prop and home:
		var e := smoothstep(0.0, 1.0, u)
		var to := home.global_transform.orthonormalized()
		prop.global_transform = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), e)) * Basis.from_scale(Vector3.ONE * lerpf(BIG, 1.0, e)),
			_from.origin.lerp(to.origin, e) + (at_scout(Vector3(_sd() * 0.25, 0, 0)) - at_scout(Vector3.ZERO) + Vector3(0, 0.22, 0)) * sin(u * PI))
		if u < 0.3:
			# die Hand hält ihn noch am Ende und schwingt mit
			_reach(side, prop.global_transform * Vector3(0, 0, -0.1))
	if prop == null or home == null or it.is_empty() or u >= 1.0:
		drop_prop()
		hair.muss(0.0)      # was der Kamm nicht erwischt hat (man war währenddessen draußen)
		_face_player()
		_set_phase("show")


## Zu den Zuschauenden umdrehen, auch wenn sie weiter weg stehen (aus der Nähe tut es die Figur von selbst)
func _face_player() -> void:
	quiet(false)
	var node := npc["node"] as Node3D
	var to := node.to_local(k.player.global_position)
	if settled() and posture() == "stand" and Vector2(to.x, to.z).length() < 6.0:
		npc["motion"]._stand_yaw = node.rotation.y + atan2(-to.x, -to.z) * 0.85
		npc["motion"]._alone = -4.0


## Sich zeigen: über die Haare streichen, Kopf nach links und rechts, zufrieden. Klingt aus, kommt ab und zu wieder.
func _show_off() -> void:
	var sd := _sd()
	var c := _pt
	if c > 9.0:
		c = 9.0 + fmod(c - 9.0, 7.0)
		if c < 9.1:
			_swept = false
	var a := c if c < 9.0 else c - 9.0 + 0.5
	if a > 0.55 and a < 1.5:
		# mit der flachen Hand an der Seite entlang
		var u := smoothstep(0.7, 1.35, a)
		_reach(side, _hair_world(sd * 60.0, lerpf(48.0, -50.0, u), 0.045 + 0.12 * smoothstep(1.3, 1.5, a)))
		_head_goal = Vector3(lerpf(-0.05, 0.16, u), 0, -sd * 0.1)
		face_for({"eyes": "closed", "mouth": "smile", "brow_r": 0.5, "blush": 0.6}, 0.2)
	if a > 1.3 and not _swept:
		_swept = true
		hair.jolt(Vector3(0, 2.2, 1.0))
		if _pt < 9.0:
			scout.bubble("sparkle", 1.4, 0.45)
			scout.bubble("sparkle", 1.4, -0.45)
			k.sfx.play("emote", scout.global_position, 0.0, -2.0)
	if a >= 1.5 and a < 3.4:
		var u := (a - 1.5) / 1.9
		_head_goal = Vector3(0.1, sin(u * TAU) * 0.6 * sin(u * PI), 0)
		face_for({"eyes": "happy", "mouth": "grin", "brow_r": 0.6, "blush": 0.7}, 0.2)


# ---------------------------------------------------------------- Kamm und Hände

## Punkt auf den Haaren in Weltkoordinaten
func _hair_world(phi: float, theta: float, off := 0.0) -> Vector3:
	return scout.body_point(ScoutHair.on_hair(phi, theta, off), "head")


## Richtung des Kamms: quer zum Zug, zur Seite der Hand hin
func _across(phi: float, theta: float) -> Vector3:
	var s := signf(phi)
	return ((ScoutHair.dir(phi + 2.0 * s, theta) - ScoutHair.dir(phi - 2.0 * s, theta)) * Scout.HEAD_SCALE).normalized()


## Wo hält die Hand den Kamm, wenn er bei (phi, theta) in den Haaren steckt
func _hand_at(phi: float, theta: float, off: float) -> Vector3:
	return scout.body_point(ScoutHair.on_hair(phi, theta, off + 0.03) + _across(phi, theta) * 0.1 * BIG, "head")


## Lage des Kamms zur Hand: Zähne zum Kopf, leicht in Zugrichtung geneigt, die Hand hält das Ende
func _comb_in_hand(hand_at: Vector3, phi: float, theta: float) -> Transform3D:
	var hs := (scout.neck.get_child(0) as Node3D).global_basis.orthonormalized()
	var z := -_across(phi, theta)
	var x := -(ScoutHair.dir(phi, theta) - z * ScoutHair.dir(phi, theta).dot(z)).normalized()
	x = x.rotated(z, 0.3 * signf(phi))
	var b := hs * Basis(x, z.cross(x), z)
	return Transform3D(b, hand_at + b * Vector3(0, 0, 0.1 * BIG))


func _reach(i: int, world: Vector3) -> void:
	_goal[i] = world
	_want[i] = 1.0


## Nach der Figur (sie hat Haltung und Gesicht für dieses Bild gesetzt): Kopf und Arme genau nachführen, Kamm in die Hand.
func _process(delta: float) -> void:
	if hair == null or not is_visible_in_tree():
		return
	_head = _head.lerp(_head_goal, 1.0 - exp(-11.0 * delta))
	scout.neck.rotation += _head
	for i in 2:
		_w[i] = move_toward(_w[i], _want[i], delta * (6.5 if _want[i] > _w[i] else 4.0))
		var w := smoothstep(0.0, 1.0, _w[i])
		if w > 0.001:
			_relax(i)
			var turn := smoothstep(0.0, 0.24, _pt) if _carry[i] else 1.0
			var goal: Vector3 = (_goal_from[i] as Vector3).lerp(_goal[i], turn)
			# der Weg der Hand führt außen am Körper vorbei, nicht durch den Kopf
			var far := smoothstep(0.1, 0.4, (_goal_from[i] as Vector3).distance_to(_goal[i]))
			var out := scout.chest.global_basis * Vector3(-0.14 if i == 0 else 0.14, 0, -0.1) * maxf(sin(w * PI), sin(turn * PI) * far * 0.7)
			_arm(i, _mitten(i).lerp(goal, w) + out, smoothstep(0.0, 0.3, w))
			_was[i] = true
		elif _was[i]:
			_was[i] = false
			_relax(i)
	if prop and _phase == "comb":
		var c := _comb_path(_pt)
		var tr := _comb_in_hand(_mitten(side), c[0], c[1])
		tr.basis = tr.basis * Basis.from_scale(Vector3.ONE * BIG)
		prop.global_transform = tr


## Arm wieder in seiner richtigen Länge
func _relax(i: int) -> void:
	for j in 3:
		(scout._arms[i][j] as Node3D).position = _rest[i][j]
	(_fore[i] as Node3D).scale = Vector3.ONE


func _mitten(i: int) -> Vector3:
	return hand_xf(i) * Vector3(0, -0.05, 0)


## Arm i mit der Mitte der Hand genau zum Weltpunkt; w = Anteil gegenüber der Haltung der Figur. Reicht der Arm nicht, hebt sich
## die Schulter und er wird etwas länger (Trickfilm-Gummiarm, höchstens knapp die Hälfte).
func _arm(i: int, world: Vector3, w: float) -> void:
	var sd := -1.0 if i == 0 else 1.0
	var a: Array = scout._arms[i]
	var space := (a[0] as Node3D).get_parent() as Node3D
	var to := space.global_transform.affine_inverse() * world
	var s: Vector3 = _rest[i][0]
	var full := Scout.UPPER_ARM + Scout.FOREARM
	s.y += 0.06 * smoothstep(0.36, 0.5, s.distance_to(to))
	var d := to - s
	var dist := maxf(d.length(), 0.12)
	var st := clampf(dist / (full * 0.88), 1.0, 1.45)
	var l1 := Scout.UPPER_ARM * st
	var l2 := Scout.FOREARM * st
	dist = minf(dist, (l1 + l2) * 0.999)
	var r := d.normalized()
	var q := Vector3(sd, -0.3, -0.2)
	q = (q - r * q.dot(r)).normalized()
	var along := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var elbow := r * along + q * sqrt(maxf(l1 * l1 - along * along, 0.0))
	var u := elbow.normalized()
	var x := q.cross(r).normalized()
	var b := Basis(x, -u, x.cross(-u))
	var bend := u.angle_to((r * dist - elbow).normalized())
	var am := a[0] as Node3D
	am.quaternion = am.quaternion.slerp(b.get_rotation_quaternion(), w)
	am.position = (_rest[i][0] as Vector3).lerp(s, w)
	(a[1] as Node3D).rotation = (a[1] as Node3D).rotation.lerp(Vector3(bend, 0, 0), w)
	(a[1] as Node3D).position = (_rest[i][1] as Vector3).lerp(Vector3(0, -l1, 0), w)
	(a[2] as Node3D).rotation = (a[2] as Node3D).rotation.lerp(Vector3.ZERO, w)
	(a[2] as Node3D).position = (_rest[i][2] as Vector3).lerp(Vector3(0, -(l2 - 0.05), 0), w)
	(_fore[i] as Node3D).scale.y = lerpf(1.0, (l2 - 0.05) / (Scout.FOREARM - 0.05), w)
