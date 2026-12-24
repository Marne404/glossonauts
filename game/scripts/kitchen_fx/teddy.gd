extends Node3D
## Das Arkoudaki aus dem Suchspiel als Figur: sitzt im Versteck, linst hervor, wackelt mit den Ohren, kichert lautlos, winkt
## (immer öfter, je länger man sucht); gefunden springt es heraus, drückt sich vor Freude, tanzt und verschwindet mit „Puff“.
## Läuft auf jedem Gerät und nur fürs Auge: wo es steckt und wer es gefunden hat, sagt house.gd (hide_game, Ereignis „bear“).
##
## show_spot(raum, i)   sitzt dort ("" = Suchspiel aus); während des Tanzes erst danach
## found(raum, i, wo)   der Freudentanz; wo = Nummer in "out" des Verstecks (stage() sucht sie beim Host aus)
## was()                [raum, i], solange „Ήταν …“ stehen bleiben soll, sonst []
##
## Das Modell sitzt und ist aus einem Stück. Es bekommt hier ein Skelett (Gewichte aus der Lage der Eckpunkte), damit es stehen,
## winken und sich drehen kann. Eine Haltung ist eine Liste von Zahlen (Y … SPLAY); _now folgt _goal weich.

const Rooms := preload("res://scripts/rooms.gd")
const Items := preload("res://scripts/items.gd")
const World := preload("res://scripts/world.gd")
const MODEL := "res://assets/house/arkoudaki.glb"
const SIZE := 0.3

enum {BODY, CHEST, HEAD, EAR_L, EAR_R, ARM_L, ARM_R, LEG_L, LEG_R, EYE_L, EYE_R}
const PARENT := [-1, BODY, CHEST, HEAD, HEAD, CHEST, CHEST, BODY, BODY, HEAD, HEAD]
## Gelenke im sitzenden Modell (m; +z = vorn, links vom Bären = +x)
const JOINT := [Vector3(0, 0.03, -0.02), Vector3(0, 0.085, -0.035), Vector3(0, 0.174, -0.036), Vector3(0.05, 0.262, -0.01), Vector3(-0.05, 0.262, -0.01),
	Vector3(0.05, 0.158, -0.042), Vector3(-0.05, 0.158, -0.042), Vector3(0.055, 0.035, 0.0), Vector3(-0.055, 0.035, 0.0),
	Vector3(0.0275, 0.2315, 0.034), Vector3(-0.0275, 0.2315, 0.034)]
## Sohle vor dem Hüftgelenk, Beinunterseite darunter
const SOLE := 0.096
const HEEL := 0.035
## So hängen die Arme im Modell
const HANG_L := Vector3(0.47, -0.88, 0.0)
const HANG_R := Vector3(-0.47, -0.88, 0.0)

enum {Y, PITCH, ROLL, SPIN, NOD, TURN, TILT, ALX, ALY, ALZ, ARX, ARY, ARZ, LL, LR, EL, ER, EYE, SQ, SPLAY, COUNT}

## Handgriffe im Versteck: Dauer (s)
const ACTS := {"ear": 1.1, "look": 1.8, "peek": 2.6, "giggle": 1.9, "wave": 2.3, "hop": 1.3, "cover": 2.6, "rattle": 0.9}
## Pause dazwischen: am Anfang, nach LATE Sekunden
const GAP := Vector2(5.0, 1.6)
const LATE := 40.0

## Der Freudentanz (s): losspringen, landen, drücken, tanzen, winken, hochspringen, weg
const LEAP := 0.16
const LAND := 0.62
const DANCE := 1.35
const BYE := 2.7
const UP := 3.25
const GONE := 3.62
const PROUD := 1.25
## So lange steht „Ήταν …“ oben
const TOLD := 4.6

var house: Node3D
var k: Node3D
var body: StaticBody3D

var _skel: Skeleton3D
var _fur: StandardMaterial3D
var _now := PackedFloat32Array()
var _goal := PackedFloat32Array()
var _key := ""
var _i := -1
var _at := Vector3.ZERO        # Versteck (Welt)
var _yaw := 0.0
var _opt := {}
var _t := 0.0                  # so lange sitzt es schon hier
var _clock := 0.0
var _act := ""
var _act_t := 0.0
var _last := ""
var _next := 3.0
var _arm := 0                  # womit es winkt
var _blink := 2.0
var _seen := false             # hat sich vor dem Spieler schon die Augen zugehalten
var _party := -1.0
var _step := 0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _from_yaw := 0.0
var _face_yaw := 0.0
var _leave := 0.0
var _told: Array = []
var _told_t := 0.0
var _pop := 1.0                # kommt mit einem kleinen Hüpfer zum Vorschein
var _rattle := [0.0, 0.0]
var _size := 1.0
var _label := -1.0
var _stars: CPUParticles3D
var _hearts: CPUParticles3D
var _puff: CPUParticles3D
var _paper: Array[CPUParticles3D] = []


func setup(h: Node3D, kitchen: Node3D) -> void:
	house = h
	k = kitchen
	name = "Arkoudaki"
	_build()
	body = World.solid(self, Vector3(0.3, 0.32, 0.26), Vector3(0, 0.16, 0), "use", 0)
	body.set_meta("id", "bear")
	body.set_meta("room", "")
	body.set_meta("label", Rooms.HIDE["gr"])
	_goal.resize(COUNT)
	_sit()
	_now = _goal.duplicate()
	_apply()
	var star := ScoutFaceFx.flat(ScoutFaceFx.star_pts(0.046, 0.022, 5), 0.0) as ArrayMesh
	star.surface_set_material(0, _flat_mat(Color("ffd23f")))
	_stars = _particles(star, 14, 1.0, 1.7, 75.0, -2.6)
	var heart := ScoutFaceFx.flat(ScoutFaceFx.heart_pts(0.07), 0.0) as ArrayMesh
	heart.surface_set_material(0, _flat_mat(Color("ff5d6c")))
	_hearts = _particles(heart, 4, 1.3, 0.42, 40.0, 0.12)
	_hearts.explosiveness = 0.35
	var ball := SphereMesh.new()
	ball.radius = 0.05
	ball.height = 0.1
	ball.radial_segments = 12
	ball.rings = 6
	var soft := Items.mat(Color(1.0, 0.97, 0.92))
	soft.emission_enabled = true
	soft.emission = Color(1.0, 0.97, 0.92)
	soft.emission_energy_multiplier = 0.25
	ball.material = soft
	_puff = _particles(ball, 16, 0.6, 0.9, 180.0, 0.3)
	_puff.damping_min = 1.4
	_puff.damping_max = 1.8
	for c in [Color(0.9, 0.2, 0.2), Color(0.1, 0.45, 0.85), Color(0.2, 0.7, 0.3)]:
		var bit := BoxMesh.new()
		bit.size = Vector3(0.026, 0.026, 0.004)
		bit.material = Items.mat(c)
		var p := _particles(bit, 10, 1.8, 2.3, 40.0, -2.6)
		p.particle_flag_rotate_y = true
		p.angle_max = 360.0
		p.angular_velocity_max = 300.0
		_paper.append(p)
	show_spot("", 0)


## Was house.gd und die Tests nur lesen: tanzt es gerade?
func dancing() -> bool:
	return _party >= 0.0


func was() -> Array:
	return _told


func room() -> String:
	return _key


func show_spot(key: String, i: int) -> void:
	if key == "":
		_key = ""
		_i = -1
		_party = -1.0
		_told = []
		_end_act()
		_reset()
		body.collision_layer = 0
		visible = false
		return
	if key == _key and i == _i or _party >= 0.0:
		return
	_settle(key, i)


func _settle(key: String, i: int) -> void:
	_end_act()
	_key = key
	_i = i
	var spot: Array = Rooms.HIDES[key][i % Rooms.HIDES[key].size()]
	_at = Rooms.center(key) + spot[0]
	_yaw = spot[1]
	_opt = spot[3] if spot.size() > 3 else {}
	_t = 0.0
	_next = 2.6
	_last = ""
	_seen = false
	_pop = 0.0
	_reset()
	position = _at
	rotation.y = _yaw
	body.collision_layer = World.L_ITEM
	body.set_meta("room", key)
	# in der prallen Sonne wird das helle Fell sonst gelb
	_fur.albedo_color = Color.WHITE * (0.72 if key == "garden" and World.is_web_look() else 1.0)


func _reset() -> void:
	_sit()
	_now = _goal.duplicate()
	_size = 1.0
	_apply()


# ---------------------------------------------------------------- jedes Bild

func tick(delta: float) -> void:
	if not _told.is_empty():
		_told_t += delta
		if _told_t > TOLD:
			_told = []
			k.show_hide()
	if _key == "":
		return
	visible = house._visible.has(_key)
	_clock += delta
	if _party >= 0.0:
		_dance(delta)
	else:
		_t += delta
		if visible:
			_hide(delta)


## Im Versteck
func _hide(delta: float) -> void:
	_sit()
	var eye: Vector3 = k.player.global_position + Vector3(0, 1.5, 0)
	var near := Vector2(eye.x - _at.x, eye.z - _at.z).length()
	# Atmen, und wer in der Nähe ist, wird angeschaut
	_goal[PITCH] = sin(_clock * 2.0) * 0.018
	_goal[TILT] = sin(_clock * 0.7) * 0.05
	if near < 4.5:
		_look(eye, 0.75)
	var shift := 0.0
	if _act == "":
		if _t > _next:
			play(_choose(near))
	else:
		_act_t += delta
		var d: float = ACTS[_act]
		if _act_t >= d:
			_end_act()
			_next = _t + lerpf(GAP.x, GAP.y, clampf(_t / LATE, 0.0, 1.0)) * randf_range(0.75, 1.25)
		else:
			var w := smoothstep(0.0, 0.3, _act_t) * (1.0 - smoothstep(d - 0.35, d, _act_t))
			shift = _play(w, d, eye)
	_pop = minf(_pop + delta / 0.35, 1.0)
	_goal[SQ] *= lerpf(0.8, 1.0, _pop)
	var peek: Vector3 = _opt.get("peek", Vector3.ZERO)
	position = _at + peek * shift
	rotation.y = _yaw + float(_opt.get("turn", 0.0)) * shift
	_follow(delta, 13.0)
	_apply()


## Kopf zu einem Weltpunkt drehen, so weit der Hals mitmacht
func _look(p: Vector3, w: float) -> void:
	var d := p - (global_position + Vector3(0, 0.22, 0))
	var yaw := angle_difference(rotation.y, atan2(d.x, d.z))
	if absf(yaw) > 2.3:
		return
	_goal[TURN] = clampf(yaw, -0.95, 0.95) * w
	_goal[NOD] = -clampf(atan2(d.y, Vector2(d.x, d.z).length()), -0.3, 0.6) * w


## Was als Nächstes kommt: erst Kleinigkeiten, dann immer deutlicher
func _choose(near: float) -> String:
	if _opt.get("in", "") == "wardrobe" and int(house.state["bedroom"]["wardrobe"]) == 0:
		return "rattle"
	if near < 2.2 and not _seen and _t > 3.0:
		_seen = true
		return "cover"
	var list: Array = ["ear", "look", "peek"] if _t < 9.0 else (["ear", "peek", "giggle", "peek"] if _t < 22.0 else ["peek", "giggle", "wave", "wave", "hop"])
	if _opt.get("low", false):
		list.erase("hop")
	list = list.filter(func(a): return a != _last)
	return list[randi() % list.size()]


func play(what: String) -> void:
	_end_act()
	_act = what
	_act_t = 0.0
	_last = what
	_arm = randi() % 2
	if what == "rattle":
		_rattle = [0.0, 0.0]
		var a: Array = house.rooms["bedroom"]._parts["leaves"]
		if a.any(func(l): return absf((l as Node3D).rotation.y) > 0.001):
			_act = ""
			return
		k.sfx.play("door_close", _at, 0.15, -7.0)


func _end_act() -> void:
	if _act == "rattle":
		_shake_doors(0.0)
	_act = ""


## Ergebnis: wie weit es gerade hervorlinst (0…1)
func _play(w: float, d: float, eye: Vector3) -> float:
	var t := _act_t
	match _act:
		"ear":
			_goal[EL] = w * maxf(0.0, sin(t * 19.0)) * 1.1
			_goal[ER] = w * maxf(0.0, sin(t * 19.0 - 2.2)) * 1.1
			_goal[TILT] = 0.16 * w
		"look":
			_goal[TURN] = sin(t / d * TAU) * 0.7 * w
			_goal[TILT] = -sin(t / d * TAU) * 0.12
		"peek":
			# auf dem Po hervorrutschen, gucken, schnell zurück
			var s := smoothstep(0.15, 0.75, t) * (1.0 - smoothstep(d - 0.6, d - 0.15, t))
			var going := s * (1.0 - s) * 4.0
			_goal[Y] = absf(sin(t * 17.0)) * 0.014 * going
			_goal[ROLL] = sin(t * 17.0) * 0.12 * going
			_goal[EYE] = 1.0 + 0.3 * s
			var up := smoothstep(0.6, 0.85, t) * (1.0 - smoothstep(d - 0.75, d - 0.6, t))
			_goal[TILT] = 0.22 * up * (1.0 if _arm == 0 else -1.0)
			_goal[EL] = 0.35 * up
			_goal[ER] = 0.35 * up
			_look(eye, 1.0)
			return s
		"giggle":
			# Pfoten vor den Mund, Schultern hüpfen, Augen zu
			var b := sin(t * 30.0) * w
			_arm_to(ALX, Vector3(-0.34, 0.0, 0.95), w)
			_arm_to(ARX, Vector3(0.34, 0.08, 0.95), w)
			_goal[NOD] = 0.16 * w + b * 0.07
			_goal[SQ] = 1.0 + b * 0.05
			_goal[EYE] = lerpf(1.0, 0.16, w)
			_goal[TILT] = sin(t * 5.0) * 0.12 * w
		"wave":
			var a := ALX if _arm == 0 else ARX
			var side := 1.0 if _arm == 0 else -1.0
			_arm_to(a, Vector3(side * (0.55 + 0.4 * sin(t * 13.0)), 1.0, 0.25), w)
			_goal[TILT] = side * 0.2 * w
			_goal[ROLL] = -side * 0.07 * w
			_stand(w * (0.0 if _opt.get("low", false) else 1.0))
			_look(eye, 0.9)
			return w
		"hop":
			_stand(w)
			var h := sin(clampf((t - 0.25) / 0.8, 0.0, 1.0) * TAU)
			_goal[Y] = absf(h) * 0.09
			_goal[SQ] = 1.0 + 0.1 * absf(h) - 0.12 * (1.0 - absf(h)) * w
			_arm_to(ALX, Vector3(0.8, 0.75, 0.2), w)
			_arm_to(ARX, Vector3(-0.8, 0.75, 0.2), w)
			_look(eye, 0.9)
		"cover":
			# „Wenn ich dich nicht sehe, siehst du mich auch nicht“ – und dann doch durch die Pfoten gucken
			var gap := smoothstep(1.2, 1.4, t) * (1.0 - smoothstep(1.75, 1.95, t))
			_arm_to(ALX, Vector3(lerpf(-0.27, 0.5, gap), 0.68, 0.9), w)
			_arm_to(ARX, Vector3(0.27, 0.68, 0.9), w)
			_goal[NOD] = 0.12 * w
			_goal[TURN] *= 1.0 - w
			_goal[TILT] = 0.14 * gap
			_goal[EYE] = lerpf(1.0, 0.3 + gap, w)
		"rattle":
			_shake_doors(sin(t * 34.0) * 0.045 * w)
			_goal[ROLL] = sin(t * 34.0) * 0.05
	return 0.0


## Die Schranktüren wackeln – nur solange sie sonst niemand bewegt
func _shake_doors(a: float) -> void:
	if int(house.state["bedroom"]["wardrobe"]) != 0:
		return
	var leaves: Array = house.rooms["bedroom"]._parts["leaves"]
	for n in mini(leaves.size(), 2):
		var l := leaves[n] as Node3D
		if absf(l.rotation.y - float(_rattle[n])) > 0.002:
			return
	for n in mini(leaves.size(), 2):
		var l := leaves[n] as Node3D
		l.rotation.y = absf(a) * (-1.0 if str(l.name).contains("Left") else 1.0)
		_rattle[n] = l.rotation.y


# ---------------------------------------------------------------- gefunden

## Wo es tanzt (nur Host): frei von Spielenden und Figuren und so, dass der Finder es gut sieht
func stage(key: String, i: int, who: int) -> int:
	var spot: Array = Rooms.HIDES[key][i]
	var outs: Array = (spot[3] if spot.size() > 3 else {}).get("out", [])
	var people: Array = [k._player_pos(who)]
	for id in [k.my_id] + k.peers.keys():
		if id != who:
			people.append(k._player_pos(id))
	if house.npcs.has(key):
		people.append((house.npcs[key]["node"] as Node3D).global_position)
	var best := 0
	var least := INF
	for n in outs.size():
		var at: Vector3 = Rooms.center(key) + outs[n]
		# nicht zu nah: sonst tanzt es unter dem Bildrand
		var hid: Vector3 = Rooms.center(key) + spot[0]
		var ideal := maxf(1.4, Vector2(hid.x - people[0].x, hid.z - people[0].z).length() * 0.85)
		var cost := absf(Vector2(at.x - people[0].x, at.z - people[0].z).length() - ideal)
		for p in people:
			if Vector2(at.x - p.x, at.z - p.z).length() < 0.65:
				cost += 5.0
		if cost < least:
			least = cost
			best = n
	return best


func found(key: String, i: int, n: int, who: int) -> void:
	if not Rooms.HIDES.has(key) or i < 0 or i >= Rooms.HIDES[key].size():
		return
	if _party >= 0.0 or key != _key or i != _i:
		_party = -1.0
		_settle(key, i)
	_end_act()
	var outs: Array = _opt.get("out", [])
	_from = position
	_to = Rooms.center(key) + outs[n] if n >= 0 and n < outs.size() else _at
	_from_yaw = rotation.y
	var p: Vector3 = k._player_pos(who)
	_face_yaw = _from_yaw + angle_difference(_from_yaw, atan2(p.x - _to.x, p.z - _to.z))
	_party = 0.0
	_step = 0
	_told = [key, i]
	_told_t = 0.0
	# bleibt anfassbar, damit ein zweiter Klick nicht das Ding dahinter erwischt (Raum "" = zählt nicht)
	body.set_meta("room", "")
	k.sfx.play("done", Vector3.INF, 0.0)


func _dance(delta: float) -> void:
	_party += delta
	var t := _party
	if t >= GONE:
		_party = -1.0
		var g: Dictionary = house.hide_game
		if g.is_empty():
			show_spot("", 0)
		else:
			_settle(str(g["room"]), int(g["i"]))
			visible = house._visible.has(_key)
		return
	_sit()
	var at := _to
	var rate := 20.0
	rotation.y = lerp_angle(_from_yaw, _face_yaw, smoothstep(LEAP, LAND, t)) if t < LAND else _face_yaw
	if t < LEAP:
		# Huch!
		at = _from
		_goal[SQ] = 0.72
		_goal[EYE] = 1.4
		_goal[EL] = -0.3
		_goal[ER] = -0.3
		rate = 26.0
	elif t < LAND:
		var u := (t - LEAP) / (LAND - LEAP)
		var arc: float = _opt.get("arc", 0.2)
		var go := smoothstep(0.0, 1.0, u) * 0.5 + u * 0.5
		at = _from.lerp(_to, go)
		if _opt.has("via"):
			var via: Vector3 = Rooms.center(_key) + _opt["via"]
			at = _from.lerp(via, go).lerp(via.lerp(_to, go), go)
		# erst hinauf, dann hinüber (vom Tisch, aus dem Schrank); unter Möbeln flach
		at.y = lerpf(_from.y, _to.y, u * u) + sin(u * PI) * arc
		_goal[SQ] = 1.16
		_goal[EYE] = 1.3
		_stand(1.0)
		_arm_to(ALX, Vector3(0.7, 0.85, 0.3), 1.0)
		_arm_to(ARX, Vector3(-0.7, 0.85, 0.3), 1.0)
	elif t < DANCE:
		# Arme weit auf – und ganz fest drücken
		var u := t - LAND
		var hug := smoothstep(0.2, 0.36, u)
		_stand(1.0)
		_goal[SQ] = 0.74 if u < 0.09 else 1.0 - 0.05 * hug * sin(u * 16.0)
		_arm_to(ALX, Vector3(0.95, 0.35, 0.35).lerp(Vector3(-0.55, -0.12, 0.95), hug), 1.0)
		_arm_to(ARX, Vector3(-0.95, 0.35, 0.35).lerp(Vector3(0.55, -0.3, 0.95), hug), 1.0)
		_goal[ROLL] = sin(u * 9.0) * 0.17 * hug
		_goal[TILT] = 0.22 * hug
		_goal[NOD] = lerpf(-0.25, 0.05, hug)
		_goal[EYE] = lerpf(1.2, 0.14, hug)
	elif t < BYE:
		# Tanzen: von einem Bein aufs andere, Pfoten hoch, einmal rundherum
		var b := (t - DANCE) * 2.96       # Takte
		var s := sin(b * PI)
		_stand(1.0)
		_goal[Y] = absf(s) * 0.055
		_goal[SQ] = 0.92 + 0.13 * absf(s)
		_goal[ROLL] = s * 0.2
		_goal[TILT] = -s * 0.22
		_goal[LL] -= maxf(0.0, s) * 0.8
		_goal[LR] -= maxf(0.0, -s) * 0.8
		_arm_to(ALX, Vector3(0.75, 0.75 + 0.6 * s, 0.35), 1.0)
		_arm_to(ARX, Vector3(-0.75, 0.75 - 0.6 * s, 0.35), 1.0)
		_goal[EL] = 0.3 * absf(s)
		_goal[ER] = 0.3 * absf(s)
		_goal[NOD] = -0.12
		rotation.y += smoothstep(DANCE + 0.45, DANCE + 1.05, t) * TAU
	elif t < UP:
		var u := t - BYE
		var low := smoothstep(0.4, 0.5, u)
		_stand(1.0)
		_arm_to(ALX, Vector3(0.6 + 0.42 * sin(u * 19.0), 1.0, 0.3), 1.0 - low)
		_goal[TILT] = 0.22 * (1.0 - low)
		_goal[NOD] = -0.2
		_goal[SQ] = lerpf(1.0, 0.7, low)
	else:
		# hinauf, dreht sich und ist weg
		var u := (t - UP) / (GONE - UP)
		at.y += (1.0 - (1.0 - u) * (1.0 - u)) * float(_opt.get("up", 0.5))
		rotation.y += u * u * TAU
		_stand(1.0)
		_goal[SQ] = 1.18
		_goal[EYE] = 0.14
		_arm_to(ALX, Vector3(0.35, 1.0, 0.1), 1.0)
		_arm_to(ARX, Vector3(-0.35, 1.0, 0.1), 1.0)
	position = at
	# vor Freude ein Stück größer: man soll es auch von weitem gut sehen
	_size = lerpf(1.0, float(_opt.get("big", PROUD)), smoothstep(LEAP, LAND, t)) * (1.0 - smoothstep(GONE - 0.13, GONE, t) * 0.96)
	_follow(delta, rate)
	_apply()
	_cues(t)
	if visible and house.npcs.has(_key) and str(house.npcs[_key]["mood"]) != "asleep":
		house.npcs[_key]["motion"].look_to(position + Vector3(0, 0.25, 0), 0.3, 1.0)


## Teilchen und Klänge, jedes genau einmal
func _cues(t: float) -> void:
	var due: Array = [LEAP, LAND, LAND + 0.32, UP, GONE - 0.12]
	while _step < due.size() and t >= due[_step]:
		_step += 1
		if not visible:
			continue
		var at := position + Vector3(0, 0.2, 0)
		match _step:
			1:
				k.sfx.play("throw", at)
				_fire(_stars, at)
			2:
				k.sfx.play("put", at, 0.1, -3.0)
				for p in _paper:
					_fire(p, at + Vector3(0, 0.15, 0))
			3:
				_fire(_hearts, at + Vector3(0, 0.34, 0))
			4:
				k.sfx.play("throw", at, 0.1, -2.0)
			5:
				k.sfx.play("plop", at, 0.1, 2.0)
				_fire(_puff, at)


func _fire(p: CPUParticles3D, at: Vector3) -> void:
	p.global_position = at
	p.restart()


# ---------------------------------------------------------------- Haltung

func _sit() -> void:
	_goal.fill(0.0)
	_goal[EYE] = 1.0
	_goal[SQ] = 1.0
	_goal[ALX] = HANG_L.x
	_goal[ALY] = HANG_L.y
	_goal[ARX] = HANG_R.x
	_goal[ARY] = HANG_R.y


func _stand(w: float) -> void:
	_goal[LL] = lerpf(_goal[LL], 1.5, w)
	_goal[LR] = lerpf(_goal[LR], 1.5, w)
	_goal[SPLAY] = 0.1 * w


func _arm_to(a: int, dir: Vector3, w: float) -> void:
	var rest := HANG_L if a == ALX else HANG_R
	# außen herum heben, nicht durch den Bauch
	var d := rest.slerp(dir.normalized(), w) if w < 1.0 else dir.normalized()
	_goal[a] = d.x
	_goal[a + 1] = d.y
	_goal[a + 2] = d.z


func _follow(delta: float, rate: float) -> void:
	var f := 1.0 - exp(-rate * delta)
	for i in COUNT:
		_now[i] += (_goal[i] - _now[i]) * f
	# Blinzeln
	_blink -= delta
	if _blink < 0.0:
		_blink = randf_range(1.8, 4.5)


func _apply() -> void:
	# die Füße bleiben auf dem Boden, wie weit die Beine auch unten sind
	var foot := maxf(_foot(_now[LL]), _foot(_now[LR]))
	var lift := maxf(0.0, foot - HEEL) + _now[Y]
	var sq := maxf(_now[SQ], 0.3)
	_skel.scale = Vector3(1.0 / sqrt(sq), sq, 1.0 / sqrt(sq)) * _size
	# das Wort bleibt über dem Kopf, auch wenn es steht
	if absf(_label - lift) > 0.01:
		_label = lift
		body.set_meta("label_at", Vector3(0, 0.39 + lift * _size, 0))
	_skel.set_bone_pose_position(BODY, JOINT[BODY] + Vector3(-_now[ROLL] * 0.12, lift, 0))
	_turn(BODY, Vector3(_now[PITCH] * 0.5, _now[SPIN], _now[ROLL] * 0.6))
	_turn(CHEST, Vector3(_now[PITCH] * 0.5, 0, _now[ROLL] * 0.4))
	_turn(HEAD, Vector3(_now[NOD], _now[TURN], _now[TILT]))
	_turn(EAR_L, Vector3(0, 0, -_now[EL]))
	_turn(EAR_R, Vector3(0, 0, _now[ER]))
	_skel.set_bone_pose_rotation(LEG_L, Quaternion(Vector3.BACK, _now[SPLAY]) * Quaternion(Vector3.RIGHT, _now[LL]))
	_skel.set_bone_pose_rotation(LEG_R, Quaternion(Vector3.BACK, -_now[SPLAY]) * Quaternion(Vector3.RIGHT, _now[LR]))
	_skel.set_bone_pose_rotation(ARM_L, _swing(HANG_L, Vector3(_now[ALX], _now[ALY], _now[ALZ])))
	_skel.set_bone_pose_rotation(ARM_R, _swing(HANG_R, Vector3(_now[ARX], _now[ARY], _now[ARZ])))
	var open := 0.12 if _blink < 0.11 and _party < 0.0 else _now[EYE]
	var e := Vector3(maxf(1.0, open), open, 1.0)
	_skel.set_bone_pose_scale(EYE_L, e)
	_skel.set_bone_pose_scale(EYE_R, e)


static func _foot(a: float) -> float:
	return SOLE * sin(a) + HEEL * cos(a)


func _turn(bone: int, euler: Vector3) -> void:
	_skel.set_bone_pose_rotation(bone, Quaternion.from_euler(euler))


static func _swing(rest: Vector3, dir: Vector3) -> Quaternion:
	if dir.length_squared() < 0.001:
		return Quaternion.IDENTITY
	return Quaternion(rest.normalized(), dir.normalized())


# ---------------------------------------------------------------- Bauen (einmal)

func _build() -> void:
	var tmp := Node3D.new()
	Items.fit(tmp, MODEL, SIZE)
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var w := PackedFloat32Array()
	var fur := Color("e0701c")
	for m in tmp.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var xf := mi.transform
		var up := mi.get_parent()
		while up != tmp:
			if up is Node3D:
				xf = (up as Node3D).transform * xf
			up = up.get_parent()
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var c := (mi.get_active_material(s) as BaseMaterial3D).albedo_color
			if mi.name.begins_with("Object002"):
				fur = c
			var base := pos.size()
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in v.size():
				var p := xf * v[i]
				var q := (xf.basis * n[i]).normalized()
				pos.append(p)
				nor.append(q)
				col.append(c)
				w = _weigh(p, q, c)
				# die vier stärksten Knochen
				var sum := 0.0
				var four: Array = []
				for j in 4:
					var b := 0
					for o in w.size():
						if w[o] > w[b]:
							b = o
					four.append([b, w[b]])
					sum += w[b]
					w[b] = 0.0
				for f in four:
					bones.append(f[0])
					weights.append(f[1] / sum)
			for i in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
				idx.append(base + i)
	tmp.free()
	# hinter den Augen hat das Fell Löcher: Lider davor, sonst sieht man beim Blinzeln hindurch
	var lid := SphereMesh.new()
	lid.radius = 1.0
	lid.height = 2.0
	lid.radial_segments = 10
	lid.rings = 5
	var la := lid.get_mesh_arrays()
	for e in [EYE_L, EYE_R]:
		var sx := signf(JOINT[e].x)
		var z := Vector3(0.42 * sx, 0.12, 0.9).normalized()
		var x := Vector3.UP.cross(z).normalized()
		var b := Basis(x * 0.0115, z.cross(x) * 0.0115, z * 0.0035)
		var base := pos.size()
		for i in (la[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			pos.append(JOINT[e] - z * 0.0028 + b * la[Mesh.ARRAY_VERTEX][i])
			nor.append((z + (b * la[Mesh.ARRAY_NORMAL][i]) * 30.0).normalized())
			col.append(fur)
			bones.append_array([HEAD, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
		for i in la[Mesh.ARRAY_INDEX]:
			idx.append(base + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = pos
	out[Mesh.ARRAY_NORMAL] = nor
	out[Mesh.ARRAY_COLOR] = col
	out[Mesh.ARRAY_INDEX] = idx
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	_fur = StandardMaterial3D.new()
	_fur.vertex_color_use_as_albedo = true
	_fur.vertex_color_is_srgb = true
	_fur.roughness = 0.95
	_skel = Skeleton3D.new()
	add_child(_skel)
	for i in JOINT.size():
		_skel.add_bone("b%d" % i)
		if PARENT[i] >= 0:
			_skel.set_bone_parent(i, PARENT[i])
		_skel.set_bone_rest(i, Transform3D(Basis(), JOINT[i] - (JOINT[PARENT[i]] if PARENT[i] >= 0 else Vector3.ZERO)))
		_skel.reset_bone_pose(i)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _fur
	mi.skin = _skel.create_skin_from_rest_transforms()
	mi.custom_aabb = AABB(Vector3(-0.35, -0.1, -0.35), Vector3(0.7, 0.8, 0.7))
	_skel.add_child(mi)
	mi.skeleton = NodePath("..")


## Welcher Eckpunkt an welchem Knochen hängt (p im sitzenden Modell, n = Normale, c = Farbe)
static func _weigh(p: Vector3, n: Vector3, c: Color) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	w.resize(JOINT.size())
	var left := p.x > 0.0
	var ax := absf(p.x)
	var out := n.x * signf(p.x)
	var red := c.r > 0.8 and c.g < 0.3
	if c.r < 0.3 and ax > 0.012:
		w[EYE_L if left else EYE_R] = 1.0
		return w
	# Bein: vor dem Bauch und seitlich der Mitte; der Bauch liegt darüber
	if not red:
		var leg := smoothstep(-0.022, 0.03, p.z) * smoothstep(0.006, 0.026, ax)
		if p.y > 0.11:
			leg = 0.0
		elif p.z < 0.042:
			leg *= 1.0 - smoothstep(0.056, 0.066, p.y)
		# Arm: außerhalb des Rumpfs, oder innen mit der Normale zum Rumpf hin
		var arm := 0.0
		var half := lerpf(0.083, 0.054, clampf((p.y - 0.04) / 0.1, 0.0, 1.0))
		if p.y > 0.028 and p.y < 0.178 and p.z < 0.012 and p.z > -0.075:
			var along := (p - (JOINT[ARM_L] as Vector3) * Vector3(signf(p.x), 1, 1)).dot(Vector3(0.47 * signf(p.x), -0.88, 0))
			var start := smoothstep(-0.018, 0.028, along)
			if p.y > 0.14:
				arm = start * smoothstep(0.036, 0.06, ax)
			elif ax > half + 0.004 or (out < 0.2 and ax > half - 0.014):
				arm = start
		if arm > 0.0 and p.y > 0.034:
			leg = 0.0
		w[LEG_L if left else LEG_R] = leg
		w[ARM_L if left else ARM_R] = arm * (1.0 - leg)
	var rest := 1.0 - w[LEG_L] - w[LEG_R] - w[ARM_L] - w[ARM_R]
	# Kopf, Brust, Rumpf nach der Höhe; Schleife und Halsband gehen mit der Brust
	var head := smoothstep(0.17, 0.186, p.y)
	if red:
		head = 0.35 * smoothstep(0.168, 0.18, p.y)
	elif p.z > 0.012 and p.y > 0.165:
		head = 1.0
	var ear := 0.0
	if ax > 0.028 and p.y > 0.242 and p.z > -0.03 and p.z < 0.008:
		var e := Vector3(p.x / 0.068, (p.y - 0.235) / 0.06, (p.z + 0.036) / 0.066).length()
		ear = smoothstep(1.0, 1.16, e)
	w[EAR_L if left else EAR_R] = rest * head * ear
	w[HEAD] = rest * head * (1.0 - ear)
	var chest := smoothstep(0.055, 0.125, p.y)
	w[CHEST] = rest * (1.0 - head) * chest
	w[BODY] = rest * (1.0 - head) * (1.0 - chest)
	return w


static func _flat_mat(c: Color) -> StandardMaterial3D:
	var m := Items.mat(c)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _particles(mesh: Mesh, amount: int, life: float, speed: float, spread: float, gravity: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.55
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.07
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.25
	var c := Curve.new()
	c.add_point(Vector2(0, 0.3))
	c.add_point(Vector2(0.15, 1))
	c.add_point(Vector2(0.6, 0.95))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	house.add_child(p)
	return p
