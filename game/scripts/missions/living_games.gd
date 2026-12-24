extends "res://scripts/missions/mission_fx.gd"
## «Θέλω να παίξω βιντεοπαιχνίδια.» – Die Konsole geht an, Nikos schaut hin und klatscht, er fängt den Controller, setzt sich und
## fährt ein Autorennen: Startampel, Kurven, Sterne einsammeln, Zielbogen, Jubel, nächste Runde. Das Bild (tv_game.gdshader) und
## seine Bewegungen kommen aus denselben Zahlen (_bend, _car, _party …). Ist das Bild weg (Konsole aus, Film), wartet er.

const ID := "xeiristirio"
## Tempo (Strecke/s), Abstand der Sterne, Strecke einer Runde (fünf Sterne, dann der Zielbogen)
const SPEED := 3.6
const STAR_GAP := 7.5
const STARS := 5
const LAP := STAR_GAP * (STARS + 1)
const LANES := [0.8, -0.7, 0.9, -0.9, 0.1, -0.8, 0.7, 0.0, -0.9, 0.8]
## Strecke je Entfernung im Bild und Entfernung des Autos (wie im Shader)
const STEP := 1.2
const CAR_Z := 1.39
const LIGHTS_FOR := 1.35
const PARTY_FOR := 2.6
const FLIGHT := 0.42

var _rig: Node3D                  # der Controller in seinen Händen, mit Daumen
var _thumbs: Array[MeshInstance3D] = []
var _fly_t := -1.0                # Flug vom Spieler in seine Hände (<0: keiner)
var _fly_from := Transform3D()
var _loose := false               # er ist unterwegs, niemand hält ihn
var _not_mine := false            # … aber geworfen oder abgelegt
var _weight := 0.0                # Nachfedern beim Fangen
var _weight_v := 0.0
var _on_t := INF                  # Zeit seit dem Einschalten, seit der Controller genommen ist, seit er ihn hat
var _took_t := INF
var _got_t := INF
var _want := 0.0
# Spiel
var _stage := 0                   # 0 Startbild, 1 Blende, 2 Ampel, 3 Rennen
var _stage_t := 0.0
var _pos := 0.0
var _v := 0.0
var _bend := 0.0
var _turn := 0.0
var _car := 0.0
var _car_v := 0.0
var _hop := 0.0
var _star := 0                    # Nummer des nächsten Sterns (alle Runden durchgezählt)
var _lap := 0
var _party := 0.0
var _ping := 1.0
var _pop := 0.0
var _lit := 0
var _asked := false
var _dark_t := 0.0
var _title_for := 0.45            # so lange bleibt das Startbild stehen, bevor er auf Start drückt
# Körper
var _play := 0.0                  # 0 sitzt nur … 1 spielt
var _lean := 0.0
var _cheer := 0.0
var _press := [0.0, 0.0]
var _next_press := [0.0, 0.0]
var _one := 0.0                   # Controller nur in der linken Hand
var _mood := ""
var _mood_t := 0.0


func begin() -> void:
	process_priority = 20
	_rig = Node3D.new()
	_rig.add_child(Items.visual(ID, false))
	var mesh := Mesh3.blob(Vector3(0.034, 0.015, 0.017), 2.0, 8, 12)
	for i in 2:
		var thumb := MeshInstance3D.new()
		thumb.mesh = mesh
		thumb.material_override = scout._mat("hand")
		thumb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rig.add_child(thumb)
		_thumbs.append(thumb)
	_rig.visible = false
	add_child(_rig)
	_title()


func end() -> void:
	house.fx_hides.erase(ID)
	if npc["visual"] != null and is_instance_valid(npc["visual"]):
		(npc["visual"] as Node3D).visible = true
	_title()


func step_done(i: int, _who: int, _item: String) -> void:
	match i:
		0:
			_on_t = 0.0
		1:
			_took_t = 0.0


# ---------------------------------------------------------------- Ablauf

func _tv() -> Vector3:
	return room.to_global(room.spots["tv"])


## Augen der nächsten Person (auch hinter ihm)
func _eyes() -> Vector3:
	var best := _tv()
	var d := INF
	for who in [k.my_id] + k.peers.keys():
		var p: Vector3 = k._player_pos(who)
		if p.distance_to(scout.global_position) < minf(d, 6.0):
			d = p.distance_to(scout.global_position)
			best = p + Vector3(0, 1.45, 0)
	return best


func _has() -> bool:
	return npc["held"] == ID


func _on_screen() -> bool:
	return int(house.state[key]["console"]) == 1 and int(house.state[key]["tv"]) == 0


func tick(delta: float) -> void:
	_on_t += delta
	_took_t += delta
	_got_t = _got_t + delta if _has() else INF
	_catch(delta)
	# mit vollen (oder offenen) Händen nicht auch noch winken
	quiet(_has() or _fly_t >= 0.0 or _want > 0.1)
	if _has():
		_sit_and_play(delta)
	else:
		_wait_for_it(delta)


## Vor dem Hinsetzen: Freude über die Konsole, dann haben die Augen nur noch den Controller im Blick.
func _wait_for_it(delta: float) -> void:
	_want = 0.0
	if posture() != "stand" or moving() != "":
		return
	if _fly_t >= 0.0:
		look_to(_rig.global_position)
		_face("please", {"eyes": "wide", "mouth": "open", "open": 0.6, "brow_r": 0.7, "blush": 0.4})
		return
	if _on_t < 3.3:
		# erst staunen, dann den Spielenden zuklatschen; dabei niemandem ganz den Rücken zukehren
		var you := _eyes()
		var here := scout.global_position
		if _on_t < 1.15:
			look_to(_tv())
			_turn_to(here + (_tv() - here).normalized() + (you - here).normalized() * 1.1, delta)
			_face("wow", {"eyes": "wide", "mouth": "o", "brow_r": 0.8})
		else:
			look_to(you)
			_turn_to(you, delta)
		if _on_t >= 1.15 and _on_t - delta < 1.15:
			face_for({}, 0.0)
			scout.play_emote("clap")
		return
	var it := _controller()
	if it.is_empty() or int(it["holder"]) == 0:
		return
	# jemand hat ihn: Hände aufhalten, zwischendurch zum Sofa schauen
	var at: Vector3 = (it["node"] as Node3D).global_position
	var near := 1.0 - smoothstep(2.6, 3.2, scout.global_position.distance_to(at))
	_want = near
	_turn_to(at, delta)
	if fmod(_took_t, 4.0) > 2.9:
		look_to(room.to_global(room.spots["sofa"]))
	else:
		look_to(at)
	_face("please", {"eyes": "sclera", "mouth": "open", "open": 0.45, "brow_r": 0.6, "blush": 0.4})


## Im Stehen den ganzen Körper hindrehen. Solange look_to() läuft, dreht npc_motion.gd nicht von selbst.
func _turn_to(p: Vector3, delta: float) -> void:
	var to := p - scout.global_position
	var motion = npc["motion"]
	motion._stand_yaw = atan2(-to.x, -to.z)
	motion._alone = 0.0
	# quiet würde ihn auf seinen Platz zurückdrehen
	var still: bool = motion.quiet
	motion.quiet = false
	motion._turn_to([INF, Vector3.INF], false, delta)
	motion.quiet = still


func _controller() -> Dictionary:
	for uid in k.items:
		if k.items[uid]["id"] == ID:
			return k.items[uid]
	return {}


## Der Controller fliegt nicht aufs Sofa, sondern in seine Hände. Werfen und Ablegen sehen im Stand genauso aus (busy, niemand
## hält ihn); übergeben wird er nur, wenn keiner ausholt und er sich geradewegs zum Sofa bewegt.
func _catch(delta: float) -> void:
	# (bei langen Bildern schaukelt sich eine steife Feder sonst auf)
	var d := minf(delta, 0.05)
	_weight_v += (-_weight * 260.0 - _weight_v * 16.0) * d
	_weight += _weight_v * d
	if _fly_t >= 0.0:
		_fly_t += delta
		if _has() and _fly_t >= FLIGHT:
			_fly_t = -1.0
			_weight_v = -1.1
			k.sfx.play("pick", _rig.global_position)
		elif _fly_t > 1.2 or not _has() and int(_controller().get("holder", 0)) == 0 and not _controller().get("busy", true):
			# doch nicht übergeben
			_fly_t = -1.0
			house.fx_hides.erase(ID)
		return
	if _has() or not house.steps[key].has("1"):
		house.fx_hides.erase(ID)
		_loose = false
		return
	var it := _controller()
	if it.is_empty() or int(it["holder"]) != 0 or not it["busy"]:
		_loose = false
		return
	var node := it["node"] as Node3D
	if not _loose:
		_loose = true
		_fly_from = node.global_transform
		_not_mine = not (k.holding.swings as Dictionary).is_empty()
	var to: Vector3 = house._place_of(key, "sofa") - _fly_from.origin
	var way := node.global_position - _fly_from.origin
	to.y = 0.0
	way.y = 0.0
	if _not_mine or way.length() < 0.07:
		return
	if to.length() > 0.4 and way.angle_to(to) > 0.15:
		_not_mine = true
		return
	_fly_from = node.global_transform
	_fly_t = 0.0
	house.fx_hides[ID] = true


func _sit_and_play(delta: float) -> void:
	var sits := posture() == "sit" and moving() == ""
	var ready := sits and _on_screen()
	if not ready:
		if _stage != 0:
			_title()
		if not sits:
			if _got_t < 0.9:
				look_to(_rig.global_position)
				_face("got", {"eyes": "happy", "mouth": "grin", "brow_r": 0.6, "blush": 0.4})
			return
		# kein Spiel zu sehen: ratlos bei schwarzem Bild, sonst schaut er eben zu
		look_to(_tv())
		_title_for = 1.7
		_dark_t += delta
		if int(house.state[key]["tv"]) == 0:
			_face("huh", {"eyes": "sclera", "mouth": "flat", "brow_r": 0.7, "brow_a": -0.5})
			if _dark_t > 0.5 and not _asked:
				_asked = true
				scout.bubble("question", 1.8, 0.4)
		else:
			_face("watch", {"eyes": "sclera", "mouth": "smile"})
		return
	_asked = false
	_dark_t = 0.0
	_run(delta)
	_act_like_it(delta)


# ---------------------------------------------------------------- das Rennen

func _title() -> void:
	_stage = 0
	_stage_t = 0.0
	_party = 0.0
	_cheer = 0.0
	_put("go", 0.0)
	_put("iris", 1.0)
	_put("lights", 0.0)
	_put("party", 0.0)
	_put("hop", 0.0)
	_put("lean", 0.0)
	_put("ping", 1.0)
	_put("star", Vector2(-9, 0))
	_put("arch", -9.0)


func _put(name: String, v: Variant) -> void:
	(room.game as ShaderMaterial).set_shader_parameter(name, v)


func _run(delta: float) -> void:
	_stage_t += delta
	match _stage:
		0:
			# kurz ankommen, dann auf Start drücken
			if _stage_t > _title_for:
				_next(1)
				_press = [1.0, 1.0]
				k.sfx.play("ui", _tv(), 0.0, -3.0)
			return
		1:
			if _stage_t < 0.24:
				_put("iris", 1.0 - smoothstep(0.0, 0.22, _stage_t))
				return
			_put("iris", smoothstep(0.26, 0.56, _stage_t))
			_put("go", 1.0)
			_pos = 0.0
			_v = 0.0
			_star = 0
			_lap = 0
			_lit = 0
			_car = 0.0
			_car_v = 0.0
			_turn = 0.0
			_bend = 0.0
			_party = 0.0
			_ping = 1.0
			if _stage_t > 0.56:
				_next(2)
		2:
			var n := 1.0 + _stage_t / LIGHTS_FOR * 3.0
			if int(n) != _lit:
				_lit = int(n)
				k.sfx.play("ui" if _lit < 4 else "emote", _tv(), 0.0, -4.0)
			_put("lights", n)
			if n >= 4.0:
				_next(3)
		3:
			_put("lights", 4.0 + _stage_t if _stage_t < 1.0 else 0.0)
			_go(delta)
	_put("pos", _pos)
	_put("bend", _bend)
	_put("turn", _turn)
	_put("car", _car)
	_put("lean", _lean)
	_put("hop", _hop)
	_put("star", Vector2((_star_at(_star) - _pos) / STEP + CAR_Z, _lane(_star)))
	_put("arch", ((_lap + 1) * LAP - _pos) / STEP + CAR_Z)
	_put("pips", float(_star - _lap * STARS if _party <= 0.0 else STARS))
	_put("ping", _ping)
	_put("pip_pop", _pop)
	_put("party", _party)


func _next(stage: int) -> void:
	_stage = stage
	_stage_t = 0.0


func _star_at(n: int) -> float:
	return (n / STARS) * LAP + (n % STARS + 1) * STAR_GAP


func _lane(n: int) -> float:
	return LANES[n % LANES.size()]


func _go(delta: float) -> void:
	# nach dem Ziel kurz austrudeln, dann wieder Gas
	var goal := SPEED * (0.45 if _party > 0.0 and _party < 1.8 else 1.0)
	_v = move_toward(_v, goal, delta * 2.6)
	_pos += _v * delta
	var way := minf(_pos / 5.0, 1.0)
	_bend = clampf(sin(_pos * 0.27) * 0.85 + sin(_pos * 0.121 + 0.6) * 0.45, -1.0, 1.0) * way
	_turn += _bend * _v * delta * 0.09
	# rechtzeitig zur Spur des nächsten Sterns, dazwischen trägt es das Auto aus der Kurve
	var left := _star_at(_star) - _pos
	var lane := _lane(_star) if left < 5.0 else -_bend * 0.35
	_car_v += ((lane - _car) * 16.0 - _car_v * 6.5) * delta
	_car += _car_v * delta
	_ping = minf(_ping + delta * 2.2, 1.0)
	_pop = maxf(_pop - delta * 3.0, 0.0)
	_hop = maxf(sin(minf(_ping, 1.0) * PI), 0.0) * 0.035 if _ping < 1.0 else 0.0
	if left <= 0.0:
		_star += 1
		_ping = 0.0
		_pop = 1.0
		_mood_t = 0.0
		if _lap < 3:
			k.sfx.play("plop", _tv(), 0.0, -3.0 - 4.0 * _lap)
	if _party > 0.0:
		_party += delta
		if _party > PARTY_FOR:
			_party = 0.0
	if _pos > (_lap + 1) * LAP:
		_lap += 1
		_party = 0.001
		if _lap < 4:
			k.sfx.play("good", _tv(), 0.0, -4.0 * (_lap - 1))


# ---------------------------------------------------------------- wie er spielt

func _act_like_it(delta: float) -> void:
	_mood_t += delta
	var steer := clampf(_bend * 0.8 + _car_v * 0.45, -1.0, 1.0) if _stage == 3 else 0.0
	# in langen Kurven nachlenken, nicht erstarren
	steer += (sin(t * 5.3) * 0.09 + sin(t * 8.7) * 0.05) * _v / SPEED * float(_stage == 3)
	_lean = lerpf(_lean, steer, 1.0 - exp(-7.0 * delta))
	_cheer = _party if _party < 2.5 else 0.0
	if _cheer > 1.45:
		# „Hast du das gesehen?“
		look_to(_eyes())
	else:
		look_to(_tv() + Vector3(_car * 0.25, -0.1, 0))
	if _cheer > 0.0:
		_face("yes", {"eyes": "star" if _cheer < 1.3 else "happy", "mouth": "open" if _cheer < 1.3 else "grin", "open": 0.9, "brow_r": 0.8, "blush": 0.5})
	elif _stage == 2:
		_face("steady", {"eyes": "sclera", "mouth": "flat", "brow_a": 0.6, "brow_r": -0.2})
	elif _stage < 2:
		_face("start", {"eyes": "sclera", "mouth": "grin", "brow_r": 0.4})
	elif _ping < 1.0 or _mood_t < 0.75 and _star > 0:
		_face("star", {"eyes": "happy", "mouth": "grin", "brow_r": 0.6})
	elif absf(_lean) > 0.62:
		_face("curve", {"eyes": "sclera", "mouth": "teeth", "brow_a": 0.7, "brow_r": -0.1})
	else:
		_face("busy", {"eyes": "sclera", "mouth": "tongue", "brow_a": 0.5, "brow_r": 0.0})
	# Daumen: rechts Gas (schnell), links lenken (beim Richtungswechsel)
	for i in 2:
		_next_press[i] -= delta
		if _next_press[i] <= 0.0 and _stage == 3 and _cheer <= 0.0:
			_press[i] = 1.0
			_next_press[i] = randf_range(0.16, 0.42) if i == 1 else randf_range(0.3, 0.8)
		_press[i] = maxf(_press[i] - delta * 7.0, 0.0)


func _face(what: String, face: Dictionary) -> void:
	if what != _mood or npc["motion"]._face_t < 0.4:
		_mood = what
		face_for(face, 1.5)


## Hände, Rumpf und Beine. Im Sitzen gehen die Arme direkt über die Haltung (dort lässt sich auch das Handgelenk drehen).
func hands(delta: float) -> bool:
	if npc["visual"] != null:
		(npc["visual"] as Node3D).visible = false
	var sits := _has() and posture() == "sit" and moving() == ""
	_play = move_toward(_play, 1.0 if sits and _on_screen() else 0.0, delta * 2.2)
	if not _has():
		if _fly_t >= 0.0:
			for i in 2:
				hand(i, body_point(Vector3(-0.12 + 0.24 * i, 0.88, -0.31)), 1.0, true)
		elif _want > 0.01:
			for i in 2:
				hand(i, body_point(Vector3(-0.13 + 0.26 * i, 0.87 + 0.02 * sin(t * 7.0), -0.31)), _want, true)
		return true
	if not sits or scout.body.is_empty():
		for i in 2:
			hand(i, body_point(Vector3(-0.105 + 0.21 * i, 0.86 + _weight, -0.31)))
		return true
	var w := smoothstep(0.0, 1.0, _play)
	var l := _lean * w
	var c := _cheer
	var up := bell(c, 1.5, 0.22) if c > 0.0 else 0.0
	var pump := absf(sin(c * PI / 0.42)) * up
	var ready := 1.0 if _stage == 2 else 0.0
	var b: Dictionary = scout.body
	# vorgebeugt, in die Kurve gelegt; vor dem Start noch weiter vorn, beim Jubeln zurück und hoch
	b["hip"] += Vector3(-0.10 - 0.05 * ready + 0.12 * up, -0.05 * l, -0.15 * l) * w
	b["chest"] += Vector3(-0.12 - 0.08 * ready + 0.2 * up, -0.2 * l, -0.2 * l) * w
	b["head"] += Vector3(0.14 + 0.06 * ready, 0.0, -0.16 * l + 0.1 * sin(c * 9.0) * up) * w
	b["pelvis"] += Vector3(0.012 * l, 0.045 * pump, 0.0) * w
	var legs: Array = b["leg"]
	for i in 2:
		var m := -1.0 if i == 0 else 1.0
		var kick := up * sin(c * 15.0 + PI * i)
		legs[i] = [lerpf(legs[i][0], 1.52 + 0.1 * maxf(-l * m, 0.0) + 0.14 * kick, w), lerpf(legs[i][1], -1.42 + 0.25 * maxf(-l * m, 0.0) + 0.5 * kick, w)]
	# der Controller lenkt mit
	var at := Vector3(0, 0.86, -0.34).lerp(Vector3(0.045 * l, 0.95 + 0.02 * ready, -0.36), w) + Vector3(0, _weight, 0)
	var tilt := Basis.from_euler(Vector3(0, -0.15 * l, -0.55 * l))
	for i in 2:
		var m := -1.0 if i == 0 else 1.0
		var p := at + tilt * Vector3(0.105 * m, -0.007 * _press[i], 0.01)
		var wrist := Vector2(0.2 + 0.16 * _press[i], 0.0)
		# beide Arme hoch: rechts die Faust, links der Controller
		var high := [2.3 + 0.35 * pump, 0.55 * m, 0.75 * (1.0 - pump) + 0.1, 0.0, 0.0, 0.0]
		(b["arm"] as Array)[i] = Scout._blend_arm(_short_way(scout.reach(i, p, wrist)), high, up)
		scout.hand_goal[i] = {}
	return true


## Dieselbe Drehung gibt es auch als (π−x, y+π, z+π): die mit den kleineren Winkeln nehmen, sonst schleudert der Arm beim Heben herum.
static func _short_way(a: Array) -> Array:
	var b := Vector3(angle_difference(0.0, PI - a[0]), angle_difference(0.0, a[3] + PI), angle_difference(0.0, a[1] + PI))
	if b.length_squared() < Vector3(a[0], a[3], a[1]).length_squared():
		return [b.x, b.z, a[2], b.y, a[4], a[5]]
	return a


## Nach der Figur (process_priority): der Controller liegt genau zwischen den Händen dieses Bildes.
func _process(_delta: float) -> void:
	_rig.visible = _fly_t >= 0.0 or _has()
	if not _rig.visible:
		return
	var goal := _grip()
	if _fly_t >= 0.0:
		var x := smoothstep(0.0, 1.0, minf(_fly_t / FLIGHT, 1.0))
		var q := _fly_from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), x)
		goal = Transform3D(Basis(q), _fly_from.origin.lerp(goal.origin, x) + Vector3(0, sin(x * PI) * 0.22, 0))
	_rig.global_transform = goal
	for i in 2:
		var m := -1.0 if i == 0 else 1.0
		var free := (1.0 - _one) if i == 1 else 1.0
		var thumb := _thumbs[i]
		thumb.visible = _fly_t < 0.0 and free > 0.6
		thumb.position = Vector3(m * (0.058 - 0.006 * _press[i]), 0.066 - 0.008 * _press[i], (0.012 * _lean if i == 0 else -0.012 + 0.016 * sin(t * 5.0)) * _play)
		thumb.rotation = Vector3(0, m * 0.35, m * (-0.18 - 0.2 * _press[i]))


## Lage des Controllers aus den Händen; hält nur die linke, denkt man sich die rechte dazu.
func _grip() -> Transform3D:
	var body := scout.chest.global_basis.orthonormalized()
	var l := hand_xf(0) * Vector3(0, -0.05, 0)
	var r := hand_xf(1) * Vector3(0, -0.05, 0)
	# erst wenn die rechte wirklich am Griff ist, hält sie mit
	_one = smoothstep(0.24, 0.38, l.distance_to(r)) if _fly_t < 0.0 else 0.0
	r = r.lerp(l + body * Vector3(0.10, 0.185, -0.03), _one)
	var x := (r - l).normalized()
	var y := (body * Vector3(0, 0.9, 0.42)).normalized()
	var z := x.cross(y).normalized()
	y = z.cross(x)
	return Transform3D(Basis(x, y, z), (l + r) * 0.5 - y * 0.035 - z * 0.012)
