extends "res://scripts/missions/mission_fx.gd"
## «Θέλω να πλύνω το πρόσωπό μου.» Γιάννης hat Schokolade im Gesicht. Beim Wunsch dreht er sich zu einem um und zeigt sie;
## er steht neben dem Hahn, schöpft Wasser und dreht sich zum Reiben so weit her, dass man sein Gesicht sieht.
## Danach nass und mit zugekniffenen Augen nach dem Handtuch tasten, abtrocknen, Kuckuck – sauber und blank.
##
## Die Figur (scout) dreht und verschiebt sich dafür gegenüber ihrem Platz (npc["node"]); end() gibt das an den Platz weiter, von dort
## geht sie dann selbst zum nächsten. Alles am Kopf hängt an _head, der nach der Figur nachgeführt wird (_process, spät im Bild).

const FaceFx := preload("res://scripts/scout/scout_face_fx.gd")

enum {WISH, READY, WASH, WET, BLIND, DRY, CLEAN}

## Wasserstrahl (im Raum) und wo er steht (x zur Seite, weg vom Zuschauer: so bleibt der Hahn frei)
const JET := Vector3(0.0, 0.875, -2.73)
const PLACE := Vector2(0.34, -2.22)
const CHOC := Color(0.33, 0.16, 0.07)
const WATER := Color(0.78, 0.94, 1.0, 0.9)
## Flecken auf dem Kopf: Höhe, Seite (rad), Größe, Breite zu Höhe, wann sie beim Waschen kleiner werden und wann sie weg sind (s)
const SPOTS := [
	[-0.34, -0.27, 0.036, 1.25, 1.0, 2.4], [-0.45, 0.16, 0.036, 1.5, 1.0, 2.52], [-0.05, 0.86, 0.046, 0.9, 1.15, 2.68],
	[0.37, -0.2, 0.046, 1.3, 1.2, 2.98], [-0.02, -0.88, 0.043, 0.85, 1.15, 2.84], [-0.17, 0.02, 0.021, 1.1, 1.0, 2.4],
]
## Tropfen, die übers Gesicht laufen: Seite, Start, Tempo
const RUNS := [[-0.62, 0.0, 0.62], [0.5, 0.35, 0.75], [-0.15, 0.6, 0.55], [0.85, 0.8, 0.7], [-0.95, 0.5, 0.66], [0.2, 0.15, 0.6]]
## Waschen: zweimal schöpfen; [Hände ins Wasser, heben, im Gesicht, fertig gerieben]
const SCOOPS := [[0.0, 0.6, 0.88, 1.45], [1.45, 2.0, 2.26, 3.2]]
const WASH_END := 3.4

var stage := WISH
var _s := 0.0                 # Zeit in diesem Abschnitt
var _head: Node3D
var _spots: Array = []        # [Knoten, Größe jetzt, Ziel]
var _beads: Array = []
var _wet := 0.0
var _wet_goal := 0.0
var _pool: MeshInstance3D     # Wasser in den Händen
var _spray: CPUParticles3D
var _drip: CPUParticles3D
var _cloth: MeshInstance3D
var _glints: Array = []
var _shine: Array = []
var _shine_w := 0.0
var _splashes := 0
var _side := 1.0              # auf welcher Seite des Beckens er steht (gegenüber dem Zuschauer)
var _yaw := 0.0
var _yaw_v := 0.0
var _turned := 0.0            # Drehung, die er gerade haben will (rad, im Raum)
var _pos := Vector3.ZERO
var _pos_v := Vector3.ZERO
var _bend := 0.0
var _bend_v := 0.0
var _bend_goal := 0.0
var _nod := 0.0
var _nod_goal := 0.0
var _face_now := ""
var _late := false
var _goal := [Vector3.INF, Vector3.INF]
var _open := false
var _cheered := false
var _at_jet := false


func begin() -> void:
	quiet()
	_head = Node3D.new()
	add_child(_head)
	var choc := Items.mat(CHOC)
	choc.roughness = 0.6
	for i in SPOTS.size():
		var d: Array = SPOTS[i]
		var n := Node3D.new()
		_head.add_child(n)
		_part(n, _splat(d[0], d[1], d[2], d[3], i), choc)
		var drop := _part(n, _splat(d[0] + 0.05 * (i % 3), d[1] + (0.19 if i % 2 else -0.17), 0.009, 1.0, i + 9), choc)
		drop.position = Scout.head_point(d[0] + 0.05 * (i % 3), d[1] + (0.19 if i % 2 else -0.17))[0] - Scout.head_point(d[0], d[1])[0]
		_spots.append([n, 1.0, 1.0])
		_place_spot(i)
	var water := Items.mat(WATER)
	water.roughness = 0.08
	var bead := Mesh3.blob(Vector3(0.0095, 0.014, 0.008), 2.0, 6, 10)
	for i in RUNS.size():
		var b := _part(_head, bead, water)
		b.visible = false
		_beads.append(b)
	_pool = _part(self, Mesh3.blob(Vector3(0.075, 0.027, 0.062), 2.0, 8, 14), water)
	_pool.visible = false
	var ball := SphereMesh.new()
	ball.radius = 0.014
	ball.height = 0.028
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = water
	_spray = _emitter(ball, 22, 0.45, true)
	_spray.spread = 75.0
	_spray.initial_velocity_min = 0.5
	_spray.initial_velocity_max = 1.35
	_drip = _emitter(ball, 5, 0.5, false)
	_drip.direction = Vector3.DOWN
	_drip.spread = 8.0
	_drip.initial_velocity_min = 0.05
	_drip.initial_velocity_max = 0.2
	_drip.emission_sphere_radius = 0.07
	_cloth = _part(self, _cloth_mesh(), _cloth_mat())
	_cloth.visible = false
	var star := FaceFx.flat(FaceFx.star_pts(0.05, 0.012, 4))
	var gold := Items.mat(Color(1.0, 0.97, 0.78))
	gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 3:
		var g := _part(self, star, gold)
		g.visible = false
		_glints.append(g)
	# Glanz wie auf einem blank geriebenen Apfel
	var white := Items.mat(Color(0.86, 0.96, 1.0))
	for d in [[0.62, -0.5, 0.032, 1.5], [0.4, -0.72, 0.013, 1.1], [0.62, 0.5, 0.032, 1.5], [0.4, 0.72, 0.013, 1.1]]:
		var h := _part(_head, _splat(d[0], d[1], d[2], d[3], 40, 0.0), white)
		h.position = Scout.head_point(d[0], d[1])[0]
		h.visible = false
		_shine.append(h)


func step_done(i: int, _who: int, _item: String) -> void:
	match i:
		0:
			if stage == WISH:
				_go(READY)
		1:
			if stage < WASH:
				# ohne den Handgriff gesehen zu haben (gerade dazugekommen): gleich nass und sauber
				_wash_off()
				_go(WET)
		2:
			if stage == WET:
				_go(BLIND)
		3:
			if stage != DRY:
				_wash_off()
				_go(CLEAN)


func act(name: String, _seconds: float) -> bool:
	match name:
		"face":
			_splashes = 0
			_go(WASH)
			return true
		"dry":
			_wash_off()
			_go(DRY)
			take_prop("petseta")
			k.sfx.play("throw", at_scout(Vector3(0, 1, -0.3)))
			return true
	return false


func finish() -> void:
	if stage != CLEAN:
		_wash_off()
		_go(CLEAN)


## Gefeiert wird, wenn das Handtuch weg und das Gesicht blank ist
func party_delay() -> float:
	return 0.0 if stage == CLEAN else 1.0


func end() -> void:
	# da stehen bleiben, wo er gerade ist: der Weg zum nächsten Platz beginnt hier
	var node := npc["node"] as Node3D
	if node.visible and (scout.position != Vector3.ZERO or scout.rotation.y != 0.0):
		node.position += scout.position.rotated(Vector3.UP, node.rotation.y)
		node.rotation.y += scout.rotation.y
	scout.position = Vector3.ZERO
	scout.rotation.y = 0.0
	scout.turn_rate = 0.0
	(npc["body"] as Node3D).position = Vector3(0, 0.8, 0)


func _go(to: int) -> void:
	stage = to
	_s = 0.0
	_pool.visible = false
	_cheered = false
	_at_jet = false


func _wash_off() -> void:
	for s in _spots:
		s[2] = 0.0
	_wet_goal = 1.0


# ---------------------------------------------------------------- jedes Bild

func tick(delta: float) -> void:
	_s += delta
	_late = true
	_goal[0] = Vector3.INF
	_goal[1] = Vector3.INF
	_open = false
	_bend_goal = 0.0
	_nod_goal = 0.0
	# Kratzen, Strecken und Ähnliches passt hier nicht dazwischen
	scout._fidget = ""
	match stage:
		WISH: _wish()
		READY: _ready_to_wash()
		WASH: _wash()
		WET: _wait_wet(false)
		BLIND: _wait_wet(true)
		DRY: _dry()
		CLEAN: _clean()
	_stand(delta)
	_bend_v += ((_bend_goal - _bend) * 150.0 - _bend_v * 20.0) * minf(delta, 0.03)
	_bend += _bend_v * minf(delta, 0.03)
	_nod = lerpf(_nod, _nod_goal, 1.0 - exp(-12.0 * delta))
	for i in _spots.size():
		if _spots[i][1] != _spots[i][2]:
			_spots[i][1] = move_toward(_spots[i][1], _spots[i][2], delta * 2.6)
			_place_spot(i)
	_wet = move_toward(_wet, _wet_goal, delta * 2.5)
	_run_drops()
	_glitter(delta)


func hands(_delta: float) -> bool:
	for i in 2:
		scout.hand_goal[i] = {} if _goal[i] == Vector3.INF else {"pos": _near(i, _goal[i]), "w": 1.0, "open": _open}
	return true


## Handziel höchstens knapp außer Reichweite: sonst wirft scout.gd den Oberkörper hinterher, solange er sich noch zum Becken dreht
## (gebeugt wird hier selbst, siehe _process)
func _near(i: int, world: Vector3) -> Vector3:
	var space := (scout.chest.get_child(0) as Node3D).global_transform
	var p := space.affine_inverse() * world
	var flat := Vector2(p.x - Scout.SHOULDER.x * (i * 2 - 1), p.z).limit_length(0.43)
	return space * Vector3(flat.x + Scout.SHOULDER.x * (i * 2 - 1), p.y, flat.y)


## Der Wunsch: am Fleck reiben, auf die Hand schauen, auf das Gesicht zeigen, mit der Zunge probieren.
func _wish() -> void:
	if not settled():
		_mien("ohje", {"mouth": "wavy", "brow_a": -0.6})
		return
	var u := fmod(maxf(_s - 0.7, 0.0), 6.4)
	if u < 1.7:
		var a := u * 11.0
		_goal[1] = body_point(Vector3(0.2 + 0.012 * cos(a), 1.23 + 0.03 * sin(a), -0.27), "head")
		_mien("reiben", {"eyes": "sclera", "lid": 0.0, "mouth": "wavy", "brow_a": -0.7, "brow_r": 0.2})
	elif u < 2.8:
		_goal[1] = body_point(Vector3(0.12, 0.93, -0.36))
		_open = true
		look_to(hand_pos(1), 0.3, 0.6)
		_mien("hand", {"eyes": "wide", "lid": 0.0, "mouth": "o", "brow_r": 0.6, "brow_a": -0.4})
	elif u < 4.4:
		var tap := 0.02 * sin(u * 9.0)
		for i in 2:
			_goal[i] = body_point(Vector3((i * 2 - 1) * (0.24 + tap), 1.13, -0.25), "head")
		_open = true
		_mien("schau", {"eyes": "sclera", "lid": 0.0, "mouth": "teeth", "brow_a": -0.7, "brow_r": 0.5, "blush": 0.6})
	elif u < 5.6:
		_mien("lecker", {"eyes": "happy", "mouth": "tongue", "brow_r": 0.4})
	else:
		_mien("ohje", {"eyes": "sclera", "lid": 0.0, "mouth": "wavy", "brow_a": -0.6})
	if not (u > 1.7 and u < 2.8):
		look_to(_eyes())


## Das Wasser läuft: er freut sich, schaut hin und wieder her.
func _ready_to_wash() -> void:
	look_to(room.to_global(JET) if fmod(_s, 2.8) < 0.9 else _eyes())
	_bend_goal = 0.25
	var r := sin(_s * 12.0) * 0.03
	_goal[0] = body_point(Vector3(-0.045 + r, 0.9, -0.33))
	_goal[1] = body_point(Vector3(0.045 - r, 0.92, -0.33))
	_mien("gleich", {"eyes": "sclera", "lid": 0.0, "mouth": "grin", "brow_r": 0.4, "brow_a": 0.0})


func _wash() -> void:
	var u := _s
	var n := 0 if u < SCOOPS[1][0] else 1
	var c: Array = SCOOPS[n]
	var flows: bool = int(house.state[key]["tap"]) == 1
	if n == 1 and _splashes < 2 and not flows and u < c[1]:
		# der Hahn ist schon zu: nur noch zu Ende reiben
		_splashes = 2
	var dry_run: bool = n == 1 and _splashes == 2 and u < c[2]
	_at_jet = u < c[1] and not dry_run
	if _at_jet:
		# Hände unter den Strahl
		var jet := room.to_global(JET)
		var across := scout.global_basis.x.normalized() * 0.05
		# solange er sich noch hindreht, bleiben die Hände vor dem Bauch (sonst schlägt ein Arm nach hinten aus)
		var local := scout.to_local(jet)
		var turned := 1.0 - smoothstep(0.3, 0.85, absf(atan2(local.x, -local.z)))
		_goal[0] = body_point(Vector3(-0.07, 0.86, -0.34)).lerp(jet - across, turned)
		_goal[1] = body_point(Vector3(0.07, 0.86, -0.34)).lerp(jet + across, turned)
		_open = true
		_bend_goal = 0.9
		look_to(jet, 0.3, 0.5)
		if n == 0:
			_mien("schoepfen", {"eyes": "sclera", "lid": 0.2, "mouth": "o", "brow_r": 0.3})
	elif u < c[2] and not dry_run:
		for i in 2:
			_goal[i] = body_point(Vector3((i * 2 - 1) * 0.07, 1.17, -0.33), "head")
		_open = true
		_bend_goal = 0.65
		_nod_goal = -0.1
		look_to(_eyes(), 0.3, 0.6)
		_mien("zu", {"eyes": "squeeze", "mouth": "pout", "brow_a": 0.3, "brow_r": -0.3})
	elif u < WASH_END - 0.2:
		# aus der Mitte heraus beginnen, wo die Hände das Wasser gebracht haben
		var v: float = (u - c[2]) * 13.0 + PI
		for i in 2:
			var m := i * 2 - 1
			var p: Array = Scout.head_point(-0.24 + 0.2 * sin(v + i * 1.2), m * (0.42 + 0.15 * cos(v)), 0.045)
			_goal[i] = body_point(p[0], "head")
		_bend_goal = 0.5
		_nod_goal = 0.05 * sin(v)
		# das Gesicht dabei zum Zuschauer
		look_to(_eyes(), 0.3, 0.4)
		_mien("zu", {"eyes": "squeeze", "mouth": "pout", "brow_a": 0.3, "brow_r": -0.3})
	# Wasser in den hohlen Händen
	var full := smoothstep(c[0] + 0.3, c[1], u) * (1.0 - smoothstep(c[2] - 0.05, c[2] + 0.05, u)) if not dry_run else 0.0
	_pool.visible = full > 0.02
	_pool.scale = Vector3.ONE * maxf(full, 0.02)
	if _splashes <= n and u >= c[2]:
		_splashes = n + 1
		_wet_goal = 1.0
		_splash(1.0)
	for i in SPOTS.size():
		if u > SPOTS[i][5]:
			_spots[i][2] = 0.0
		elif u > SPOTS[i][4]:
			_spots[i][2] = 0.62
	if n == 0 and u < 0.5 and u > 0.3 and not _cheered:
		_cheered = true
		k.sfx.play("pour", room.to_global(JET), 0.1, -5.0)
	if u >= WASH_END:
		_wash_off()
		_go(WET if flows else BLIND)


## Nass: Augen zu, Tropfen laufen. Ist der Hahn zu: Kopf schütteln, umdrehen, nach dem Handtuch tasten.
func _wait_wet(blind: bool) -> void:
	var u := _s
	if not blind:
		_bend_goal = 0.3
		for i in 2:
			_goal[i] = body_point(Vector3((i * 2 - 1) * 0.2, 0.86, -0.3))
		look_to(_eyes())
		_mien("nass", {"eyes": "squeeze", "mouth": "smile", "brow_a": 0.0, "brow_r": 0.2})
		return
	_mien("tasten", {"eyes": "squeeze", "mouth": "wavy", "brow_a": -0.3, "brow_r": 0.5})
	if u > 0.18 and not _cheered:
		_cheered = true
		_splash(1.25)
	if u > 0.75:
		var a := (u - 0.75) * 4.2
		for i in 2:
			var w := sin(a + i * PI)
			_goal[i] = body_point(Vector3((i * 2 - 1) * (0.17 + 0.05 * sin(a * 0.5)), 0.95 + 0.05 * w, -0.33 - 0.05 * w))
		_open = true
	look_to(_eyes() + scout.global_basis.x * sin(u * 1.6) * 0.5)


## Handtuch: aufschlagen, abrubbeln, Kuckuck, strahlen, zusammenlegen.
func _dry() -> void:
	var u := _s
	# Seite, Höhe und Abstand des Tuchs vor dem Gesicht
	var o := Vector3(0, -0.24, -0.07)
	if u < 0.16:
		pass
	elif u < 0.92:
		var v := (u - 0.4) * 19.0
		var on := smoothstep(0.35, 0.45, u)
		o = Vector3(sin(v) * 0.035, cos(v * 0.7) * 0.02, 0.0) * on
		_nod_goal = -0.12 * on
	elif u < 1.2:
		o = Vector3(0, -0.2, -0.02)
	elif u < 1.43:
		o = Vector3.ZERO
	else:
		o = Vector3(0, -0.36, -0.06)
	var tilt := sin(u * 19.0) * 0.03 if u > 0.4 and u < 0.92 else 0.0
	for i in 2:
		var m := i * 2 - 1
		_goal[i] = body_point(Vector3(m * 0.225, 1.23 + m * tilt, -0.255) + o, "head")
	look_to(_eyes())
	if u < 0.9:
		_mien("zu", {"eyes": "squeeze", "mouth": "pout", "brow_a": 0.0, "brow_r": 0.0})
	elif u < 1.45:
		_mien("kuckuck", {"eyes": "wide", "lid": 0.0, "mouth": "smile", "brow_r": 1.0, "brow_a": -0.3})
	else:
		_mien("da", {"eyes": "happy", "mouth": "open", "open": 1.0, "brow_r": 0.6, "blush": 0.5})
	if u > 0.45:
		_wet_goal = 0.0
	if u > 1.48 and not _cheered:
		_cheered = true
		k.sfx.play("emote", at_scout(Vector3(0, 1.3, -0.3)))
	if act_name != "dry" and u > 1.0:
		_go(CLEAN)


func _clean() -> void:
	_wet_goal = 0.0
	look_to(_eyes())
	var u := _s
	# frische Wangen: einmal fühlen, später immer wieder
	if u > 5.0:
		u = fmod(u - 5.0, 7.0) + 5.0
	if u < 1.3 or u > 10.6:
		var p := 0.018 * absf(sin(u * 9.0))
		for i in 2:
			_goal[i] = body_point(Vector3((i * 2 - 1) * (0.255 + p), 1.17, -0.215), "head")
		_open = true
		_mien("blank" if u < 1.3 else "ah", {"eyes": "star" if u < 1.3 else "happy", "mouth": "open", "open": 1.0, "brow_r": 0.6, "blush": 0.6})
	else:
		if not _cheered:
			_cheered = true
			scout.play_emote("cheer")
		if u > 3.4:
			_mien("froh", {"eyes": "happy", "mouth": "grin", "brow_r": 0.4, "blush": 0.5})
		else:
			_mien("hurra", {"eyes": "happy", "mouth": "open", "open": 0.9, "brow_r": 0.6, "blush": 0.5})


# ---------------------------------------------------------------- Stand und Blick

## Augen des Zuschauers auf diesem Gerät (sonst geradeaus zum Spiegel)
func _eyes() -> Vector3:
	if house.here == key:
		return k.player.global_position + Vector3(0, 1.45, 0)
	return npc["node"].to_global(Vector3(0, 1.3, -2.0))


## Wohin er sich dreht und wo er steht: neben dem Hahn, auf der Seite, von der aus man ihn am besten sieht.
func _stand(delta: float) -> void:
	var node := npc["node"] as Node3D
	var to := Vector3.ZERO
	var yaw := 0.0
	if settled():
		var here: bool = house.here == key
		var eye: Vector3 = room.to_local(k.player.global_position)
		if here and stage == WISH and absf(eye.x) > 0.3:
			_side = -signf(eye.x)
		var place := Vector3(PLACE.x * _side, 0, PLACE.y)
		var basin := atan2(PLACE.x * _side, PLACE.y - JET.z)
		var d := eye - place
		var a := atan2(-d.x, -d.z) if here and Vector2(d.x, d.z).length() > 0.45 else basin
		to = place - node.position
		to.y = 0.0
		if stage == WASH and _at_jet:
			yaw = basin
			_turned = basin
		elif stage in [READY, WASH]:
			# nur so weit weg vom Becken, dass man das Gesicht sieht (den Rest dreht der Kopf)
			var off := angle_difference(basin, a)
			yaw = basin + signf(off) * maxf(absf(off) - 0.45, 0.0)
			_turned = yaw
		else:
			# kleine Schritte des Zuschauers bringen ihn nicht zum Trippeln
			if absf(angle_difference(_turned, a)) > 0.45:
				_turned = a - clampf(angle_difference(_turned, a), -0.2, 0.2)
			yaw = _turned
		yaw = angle_difference(node.rotation.y, yaw)
		to = to.rotated(Vector3.UP, -node.rotation.y)
	elif moving() == "walk":
		_turned = 0.0
	var h := minf(delta, 0.03)
	_yaw_v += (clampf(angle_difference(_yaw, yaw) * 11.0, -6.5, 6.5) - _yaw_v) * (1.0 - exp(-14.0 * h))
	_yaw = wrapf(_yaw + _yaw_v * h, -PI, PI)
	_pos_v += ((to - _pos) * 60.0 - _pos_v * 15.5) * h
	_pos += _pos_v * h
	scout.rotation.y = _yaw
	scout.position = _pos
	# man trifft ihn (und am Hahn vorbei) da, wo man ihn sieht
	(npc["body"] as Node3D).position = Vector3(_pos.x, 0.8, _pos.z)
	if settled():
		scout.turn_rate = _yaw_v if absf(_yaw_v) > 0.05 else 0.0


## Gesicht nur beim Wechsel setzen
func _mien(name: String, face: Dictionary) -> void:
	if _face_now != name:
		_face_now = name
		face_for(face, 9999.0)


# ---------------------------------------------------------------- nach der Figur: Beugen, was am Kopf hängt, Tuch

func _process(_delta: float) -> void:
	if not _late:
		return
	_late = false
	for label in [npc["tag"], npc["wish"]]:
		(label as Node3D).position += _pos
	# aus der Hüfte beugen, der große Kopf bleibt über dem Beckenrand
	scout.hips.rotation.x -= 0.36 * _bend
	scout.chest.rotation.x -= 0.46 * _bend
	scout.neck.rotation.x += 0.42 * _bend + _nod
	if stage == BLIND and _s < 0.8:
		scout.neck.rotation.y += sin(_s * 30.0) * 0.42 * bell(_s, 0.75, 0.2)
	_head.global_transform = scout.neck.global_transform.translated_local(Vector3(0, -Scout.NECK_Y, 0))
	var a := _palm(0)
	var b := _palm(1)
	if _pool.visible:
		_pool.global_position = (a + b) * 0.5 + Vector3(0, 0.045, 0)
		_pool.global_basis = Basis(Vector3.UP, scout.global_rotation.y).scaled(_pool.scale)
	_drip.global_position = _head.global_transform * Vector3(0, 1.05, -0.26)
	_drip.emitting = _wet > 0.4 and stage in [WASH, WET, BLIND]
	_hold_cloth(a, b)


## Mitte des Fäustlings
func _palm(i: int) -> Vector3:
	return hand_xf(i) * Vector3(0, -0.05, 0)


## Das Tuch hängt an den wirklichen Händen, bleibt aber immer vor dem Gesicht.
func _hold_cloth(a: Vector3, b: Vector3) -> void:
	_cloth.visible = stage == DRY and prop != null
	if not _cloth.visible:
		return
	var inv := _head.global_transform.affine_inverse()
	var p := inv * a
	var q := inv * b
	var mid := (p + q) * 0.5 - Vector3(0, 1.23, -0.255)
	mid.z = minf(mid.z, 0.0)
	# aufschlagen und am Ende wieder zusammenlegen
	var fold := smoothstep(0.04, 0.22, _s) * (1.0 - smoothstep(1.66, 1.8, _s))
	var roll := clampf(atan2(q.y - p.y, maxf(q.x - p.x, 0.1)), -0.3, 0.3)
	var pivot := Vector3(0, 1.23, 0)
	var basis := Basis(Vector3(0, 0, 1), roll).scaled(Vector3(lerpf(0.72, 1.0, fold), lerpf(0.22, 1.0, fold), 1.0))
	_cloth.global_transform = _head.global_transform * Transform3D(basis, pivot + mid - basis * pivot)
	prop.visible = fold < 0.35
	# zusammengelegt kommt es aus der rechten Hand und geht dorthin zurück (dort fliegt das Original an und ab)
	var both := smoothstep(0.0, 0.12, _s) * (1.0 - smoothstep(1.7, 1.79, _s))
	prop.global_transform = Transform3D(scout.global_basis.orthonormalized(), (hand_pos(1) - Vector3(0, 0.03, 0)).lerp((a + b) * 0.5 - Vector3(0, 0.03, 0), both))
	prop.scale = Vector3.ONE * lerpf(1.0, 0.8, fold)


# ---------------------------------------------------------------- Wasser, Flecken, Glanz

func _splash(strength: float) -> void:
	_spray.global_position = _head.global_transform * Vector3(0, 1.22, -0.32)
	_spray.direction = _spray.global_basis.inverse() * (_head.global_basis * Vector3(0, 0.6, -0.6)).normalized()
	_spray.speed_scale = strength
	_spray.restart()
	k.sfx.play("plop", _spray.global_position, 0.12, 4.0)
	k.sfx.play("pour", _spray.global_position, 0.12, -7.0)


func _run_drops() -> void:
	for i in _beads.size():
		var b := _beads[i] as Node3D
		b.visible = _wet > 0.05
		if not b.visible:
			continue
		var d: Array = RUNS[i]
		var u := fposmod(t * float(d[2]) + float(d[1]), 1.0)
		# erst hängen bleiben, dann loslaufen
		var el := lerpf(0.42, -0.85, u * u)
		var p: Array = Scout.head_point(el, float(d[0]) * lerpf(1.0, 0.75, u), 0.004)
		b.transform = Scout._frame(p[0], p[1])
		b.scale = Vector3(1.0, 1.0 + 0.9 * u, 1.0) * (_wet * smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.93, 1.0, u)) + 0.01)


func _place_spot(i: int) -> void:
	var d: Array = SPOTS[i]
	var n := _spots[i][0] as Node3D
	var s: float = _spots[i][1]
	n.visible = s > 0.02
	var from: Array = Scout.head_point(d[0], d[1])
	# er rutscht mit dem Wasser etwas nach unten
	var to: Array = Scout.head_point(float(d[0]) - (1.0 - s) * 0.16, d[1])
	var turn := Scout._frame(to[0], to[1]).basis * Scout._frame(from[0], from[1]).basis.inverse()
	n.transform = Transform3D(turn.scaled(Vector3.ONE * maxf(s, 0.02)), to[0])


## Funkeln und Glanz auf dem sauberen Gesicht
func _glitter(delta: float) -> void:
	var on := stage == CLEAN or stage == DRY and _s > 1.55
	_shine_w = move_toward(_shine_w, 1.0 if on else 0.0, delta * 3.0)
	for h in _shine:
		(h as Node3D).visible = _shine_w > 0.02
		(h as Node3D).scale = Vector3.ONE * maxf(smoothstep(0.0, 1.0, _shine_w), 0.02)
	var cam := get_viewport().get_camera_3d()
	for i in _glints.size():
		var g := _glints[i] as Node3D
		g.visible = on and cam != null
		if not g.visible:
			continue
		var c := t * 0.75 + i * 0.37
		var n := int(floor(c)) * 5 + i * 3
		var w := sin(clampf((c - floor(c)) * 1.7, 0.0, 1.0) * PI)
		var p: Array = Scout.head_point(-0.35 + 0.11 * (n % 9), (-0.8 if (n + i) % 2 else 0.8) + 0.08 * (n % 5 - 2), 0.05)
		g.global_transform = Transform3D(cam.global_basis.orthonormalized() * Basis(Vector3(0, 0, 1), c * 1.2), _head.global_transform * (p[0] as Vector3))
		g.scale = Vector3.ONE * maxf(w, 0.01)


# ---------------------------------------------------------------- Bauen

func _part(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n


func _emitter(mesh: Mesh, amount: int, life: float, once: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = once
	p.explosiveness = 0.95 if once else 0.0
	p.local_coords = false
	p.gravity = Vector3(0, -5.5, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.1
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## Fleck, der auf dem runden Kopf aufliegt (Ursprung = seine Mitte): unregelmäßiger Rand, zur Mitte etwas dicker.
static func _splat(el: float, az: float, r: float, wide: float, rseed: int, rough := 1.0) -> ArrayMesh:
	var mid: Vector3 = Scout.head_point(el, az)[0]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for i in 6:
		var q := i / 5.0
		for j in 25:
			var a := TAU * j / 24.0
			var rho := r * q * (1.0 + rough * (0.16 * sin(3.0 * a + rseed * 1.7) + 0.12 * sin(5.0 * a + rseed * 2.9)))
			var p: Array = Scout.head_point(el + rho * sin(a) / Scout.HEAD_R, az + rho * wide * cos(a) / (Scout.HEAD_R * maxf(cos(el), 0.3)), 0.0055 * (1.0 - q * q * q) - 0.0008)
			verts.append(p[0] - mid)
			norms.append(p[1])
	return Mesh3.grid(verts, norms, 6, 25)


## Offenes Handtuch, um das Gesicht gewölbt (in den Ruhekoordinaten des Kopfs), unten frei hängend.
static func _cloth_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	const ROWS := 15
	const COLS := 21
	for i in ROWS:
		var v := i / float(ROWS - 1)
		var el := maxf(lerpf(0.42, -0.95, v), -0.3)
		var down := maxf(v - 0.526, 0.0) * 0.42
		for j in COLS:
			var u := j / float(COLS - 1)
			var az := lerpf(-0.98, 0.98, u)
			var p: Array = Scout.head_point(el, az, 0.036 + 0.006 * sin(u * 23.0) * (0.3 + v))
			verts.append((p[0] as Vector3) - Vector3(0, down, 0))
			norms.append(((p[1] as Vector3) + Vector3(cos(u * 23.0) * 0.25, 0, 0)).normalized())
			uvs.append(Vector2(u, v))
	for i in ROWS - 1:
		for j in COLS - 1:
			var a := i * COLS + j
			idx.append_array([a, a + 1, a + COLS, a + 1, a + COLS + 1, a + COLS])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _cloth_mat() -> StandardMaterial3D:
	var img := Image.create(4, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 4:
			img.set_pixel(x, y, Color("2f8fbd") if (y % 16) >= 8 else Color("f3f6f7"))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	return m
