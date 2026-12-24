extends RefCounted
## Wie sich eine Figur im Haus bewegt: gehen (um die Möbel herum), sich hinsetzen, hinlegen, aufsetzen, aufstehen, sich umsehen.
## house.gd sagt nur, wohin (npcs[..]["at"], POSES) und wie die Stimmung ist; das gilt sofort. Die Bewegung hier läuft hinterher und
## ist nur fürs Auge: auf jedem Gerät für sich, ohne den Spielstand zu ändern. Sieht niemand zu, steht die Figur gleich am Ziel.
##
## Haltungen: stand → (sit_down) → sit → (lie_down) → lie → (sit_up) → sit → (get_up) → stand. Eine Haltung ist eine Liste von Zahlen
## (Reihenfolge siehe PEL … ARM), eine Bewegung eine Folge von Haltungen mit Zeiten (_build_tracks). scout.body bekommt das Ergebnis.
## Aufträge benutzen die Hilfen in missions/mission_fx.gd (settled, posture, look_to, face_for, body_point, quiet).

const Rooms := preload("res://scripts/rooms.gd")

# ---------------------------------------------------------------- Zeiten und Maße (hier nachstellen)

## Gehen: Tempo (m/s), bei weiten Wegen, Anfahren und Bremsen (m/s²), Drehen (rad/s)
const WALK := 1.45
const HURRY := 1.95
const HURRY_FROM := 2.6
const ACCEL := 3.4
const BRAKE := 2.6
const TURN := 5.5
const CURVE_SLOW := 0.12
## Dauer der Bewegungen (s)
const SIT_DOWN := 1.05
const GET_UP := 0.9
const LIE_DOWN := 1.75
const SIT_UP := 1.2
## Ab diesem Anteil geht eine Bewegung in die nächste über
const FLOW := {"sit_down": 0.74, "sit_up": 0.86, "get_up": 0.78}
## Abstand zu Möbeln, zu Spielenden, und wie lange die Figur höchstens wartet, wenn jemand im Weg steht (s)
const BODY_R := 0.31
const PLAYER_R := 0.62
const WAIT_MAX := 1.6
const CELL := 0.125
## Blick: ab hier schaut die Figur einen an, ab hier grüßt sie (m); so lange grüßt sie danach nicht noch einmal (s)
const LOOK_NEAR := 2.8
const GREET_NEAR := 2.0
const GREET_PAUSE := 25.0
## So nah bemerkt sie einen auch hinter sich; ab diesem Winkel (rad) dreht sie sich um; so lange nach dem Weggehen (s) wieder zurück
const HEAR_NEAR := 1.9
const TURN_FROM := 0.95
const TURN_BACK := 5.0
## Hüfte über dem Boden im Stehen und über der Sitzfläche im Sitzen
const STAND_H := 0.578
const SIT_H := 0.106
## Schilder: Abstand Scheitel – Name, Name – Wunsch
const TAG_UP := 0.29
const WISH_UP := 0.2
## So weit dürfen die Schilder von nahem herunterrutschen (m); so viele Bildpunkte oben gehören den Knöpfen
const SIGN_DOWN := 0.22
const SIGN_TOP := 54.0
## Duschwanne: Boden darin, Schwelle
const TRAY := Rect2(1.78, 1.78, 1.14, 1.14)
const TRAY_Y := 0.17
## Über die Schwelle steigen: Tempo, Anheben der Füße, und auf dieser Strecke davor und dahinter hebt sich der Körper
const STEP_PACE := 0.95
const STEP_LIFT := 0.13
const STEP_RAMP := 0.26
const STEP_SHIFT := 0.14

const PEL := 0
const YAW := 3
const REC := 4
const ROLL := 5
const HIP := 6
const CHE := 9
const HEA := 12
const LEG := 15
const FOOT := 19
const ARM := 21
const SIZE := 33

const R := PI / 180.0

var house: Node3D
var key := ""
var n := {}
var node: Node3D
var scout: Scout
var poses := {}

## Haltung ("stand", "sit", "lie") und laufende Bewegung ("", "walk", "sit_down", "lie_down", "sit_up", "get_up")
var posture := "stand"
var move := ""
var move_t := 0.0
var seat := ""                    # Sitzplatz, auf dem die Figur gerade ist ("sofa", "bed")
var settled := true
var haste := 1.0                  # Auftrag: schneller gehen (ab 1.5 rennt sie)
var quiet := false                # Auftrag: nicht von selbst grüßen oder jubeln

var _shown := false
var _spot := {}                   # Angaben zum Sitzplatz (POSES, viertes Feld)
var _tracks := {}
var _cur := PackedFloat32Array()
var _from := PackedFloat32Array()  # Abweichung am Anfang der Bewegung, klingt aus
var _hold_from := Vector3.ZERO
var _yaw_from := 0.0
var _goal := Vector3.ZERO
var _goal_yaw := 0.0
var _path := PackedVector3Array()
var _at := 0.0                    # zurückgelegter Weg auf dem Pfad
var _len := PackedFloat32Array()
var _v := 0.0
var _way := Vector3.ZERO           # Richtung des letzten Schritts
var _yaw_v := 0.0
var _wait := 0.0
var _replan := 0.0
var _target := ""
var _grid: AStarGrid2D
var _rects: Array[Rect2] = []
var _t := 0.0
var _tag := Vector3(0, 1.86, 0)
var _look_t := 0.0
var _look_on := true
var _greet_in := 0.0
var _was_far := true
var _mood := ""
var _stand_yaw := INF              # zu den Spielenden gedreht (INF = Drehung aus POSES)
var _alone := 0.0
var _down := 0.0                  # so weit sind Name und Wunsch gerade heruntergerutscht
var _seen := Vector2.ONE           # Deckkraft von Name und Wunsch
var _wish_text := ""
var _wish_h := 0.0
var turn_wish := INF               # Auftrag: im Stehen dorthin drehen (Drehung im Raum), geht vor allem anderen
var _look_at := Vector3.INF       # vom Auftrag gewünschter Blickpunkt
var _look_for := 0.0
var _look_w := 1.0
var _face_t := 0.0
var _face := {}
var _box := ""


func setup(house_in: Node3D, key_in: String, npc: Dictionary, poses_in: Dictionary) -> void:
	house = house_in
	key = key_in
	n = npc
	node = npc["node"]
	scout = npc["scout"]
	poses = poses_in
	scout.tidy_feet = true
	scout.ground_fn = ground
	_cur.resize(SIZE)
	_from.resize(SIZE)
	snap()


# ---------------------------------------------------------------- Ablauf

## Jedes Bild (von house.gd). visible = jemand kann den Raum sehen.
func step(delta: float, visible: bool) -> void:
	if not visible:
		if _shown or not settled or _target != str(n["at"]):
			snap()
		_shown = false
		return
	if not _shown:
		# gerade ins Bild gekommen: Federn und Füße stehen schon richtig
		_shown = true
		snap()
		_mood_to_scout(true)
		scout.settle()
	_t += delta
	move_t += delta
	if _target != str(n["at"]):
		_target = str(n["at"])
		_stand_yaw = INF
		if move == "walk":
			move = ""
	for i in 4:
		if move == "" and not _next():
			break
		if not _advance(delta if i == 0 else 0.0):
			break
	settled = move == ""
	n["arrived"] = settled
	_pose_out(delta)
	_mood_to_scout(false)
	_attend(delta)
	_labels(delta)
	_box_shape()


## Sofort am Ziel, in der richtigen Haltung.
func snap() -> void:
	_target = str(n["at"])
	var p := _pose_of(_target)
	move = ""
	_v = 0.0
	_yaw_v = 0.0
	posture = _kind(p)
	seat = ""
	_stand_yaw = INF
	_spot = {}
	if posture != "stand":
		_take_seat(p)
	node.position = Vector3(p[0].x, ground_local(p[0]) if posture == "stand" else 0.0, p[0].z)
	node.rotation.y = p[1]
	scout.speed = 0.0
	scout.turn_rate = 0.0
	settled = true
	n["arrived"] = true
	_from.fill(0.0)
	if posture != "stand":
		_cur = (_tracks["sit_down" if posture == "sit" else "lie_down"] as Array)[-1][1].duplicate()
	_pose_out(0.0)
	_tag = Vector3(0, _tag_height(), 0)
	_labels(0.0)
	_box_shape()


func _pose_of(at: String) -> Array:
	return poses.get(at, poses["stand"])


static func _kind(p: Array) -> String:
	return "lie" if p[2] in ["lie", "bed"] else str(p[2])


func _opts(p: Array) -> Dictionary:
	return p[3] if p.size() > 3 else {}


## Welche Bewegung kommt als nächste? false = schon am Ziel.
func _next() -> bool:
	var p := _pose_of(_target)
	var want := _kind(p)
	var there := str(_opts(p).get("seat", ""))
	if posture == "lie":
		if want == "lie" and there == seat:
			return false
		_start("sit_up")
		return true
	if posture == "sit":
		if there == seat:
			if want == "sit":
				return false
			_start("lie_down")
		else:
			_start("get_up")
		return true
	# im Stehen
	var goal: Vector3 = p[0]
	if want != "stand":
		goal = _front(p)
	var off := Vector2(goal.x - node.position.x, goal.z - node.position.z).length()
	var turn := absf(angle_difference(node.rotation.y, p[1])) if _stand_yaw == INF else 0.0
	if off > 0.05 or turn > 0.12:
		_goal = Vector3(goal.x, 0, goal.z)
		_goal_yaw = p[1]
		_plan()
		# mitten im Gehen umentschieden: nur den Schwung behalten, der in die neue Richtung geht (sonst liefe sie auf der Stelle rückwärts)
		_v *= clampf(_way.dot((_on_path(0.2) - _path[0]).normalized()), 0.0, 1.0)
		move = "walk"
		scout.stop_emote()
		move_t = 0.0
		return true
	if want == "stand":
		return false
	_take_seat(p)
	_start("sit_down")
	return true


## Fußpunkt vor dem Sitzplatz
func _front(p: Array) -> Vector3:
	var c: Vector3 = p[0] + Vector3(0, 0, -float(_opts(p).get("front", 0.42))).rotated(Vector3.UP, p[1])
	return Vector3(c.x, 0, c.z)


func _take_seat(p: Array) -> void:
	_spot = _opts(p).duplicate()
	_spot["pos"] = Vector3(p[0].x, 0, p[0].z)
	_spot["h"] = p[0].y
	_spot["yaw"] = p[1]
	seat = str(_spot["seat"])
	# die Angaben fürs Liegen stehen bei der Liege-Haltung desselben Platzes
	for other in poses:
		var o: Dictionary = _opts(poses[other])
		if o.get("seat", "") == seat and o.has("lie"):
			_spot["lie"] = o["lie"]
	if _spot.get("built", "") != seat:
		_tracks = _build_tracks(_spot)
		for name in _tracks:
			var t: Array = _tracks[name]
			for i in range(1, t.size()):
				t[i][1] = (t[i][1] as PackedFloat32Array).duplicate()
				_same_way(t[i][1], t[i - 1][1])


func _start(what: String) -> void:
	move = what
	move_t = 0.0
	scout.stop_emote()
	_hold_from = node.position - _spot["pos"]
	_yaw_from = angle_difference(_spot["yaw"], node.rotation.y)
	var first: PackedFloat32Array = (_tracks[what] as Array)[0][1]
	if what == "sit_down":
		_from.fill(0.0)
	else:
		_same_way(_cur, first)
		for i in SIZE:
			_from[i] = _cur[i] - first[i]


## Führt die laufende Bewegung fort. true = fertig, die nächste kann im selben Bild beginnen.
func _advance(delta: float) -> bool:
	if move == "walk":
		return _walk(delta)
	var track: Array = _tracks[move]
	var dur: float = track[-1][0]
	var t := minf(move_t, dur)
	_sample(track, t, _cur)
	var fade := 1.0 - smoothstep(0.0, 0.3, t)
	if fade > 0.0:
		for i in SIZE:
			_cur[i] += _from[i] * fade
	# der Fußpunkt (Schilder, Klickfläche) wandert mit, während die Füße in der Luft sind
	var front := Vector3(0, 0, -float(_spot["front"])).rotated(Vector3.UP, _spot["yaw"])
	match move:
		"sit_down":
			var w := smoothstep(0.24, 0.6, t)
			node.position = _spot["pos"] + _hold_from.lerp(Vector3.ZERO, w)
			node.rotation.y = float(_spot["yaw"]) + _yaw_from * (1.0 - smoothstep(0.0, 0.35, t))
			_cur[PEL + 2] += float(_spot["front"]) * (1.0 - w)
		"get_up":
			var w := smoothstep(0.2, 0.52, t)
			node.position = _spot["pos"] + front * w
			_cur[PEL + 2] += float(_spot["front"]) * w
	scout.speed = 0.0
	scout.turn_rate = 0.0
	# geht es gleich weiter, fließt die nächste Bewegung schon in das Ausklingen dieser hinein
	if move_t < dur * (float(FLOW.get(move, 1.0)) if _goes_on() else 1.0):
		return false
	posture = {"sit_down": "sit", "lie_down": "lie", "sit_up": "sit", "get_up": "stand"}[move]
	if move == "get_up":
		seat = ""
		node.position.y = 0.0
	move = ""
	return true


## Kommt nach der laufenden Bewegung noch eine?
func _goes_on() -> bool:
	var p := _pose_of(_target)
	match move:
		"sit_down":
			return _kind(p) != "sit" or str(_opts(p).get("seat", "")) != seat
		"sit_up":
			return _kind(p) != "sit"
		"get_up":
			return true
	return false


# ---------------------------------------------------------------- Haltungen und Bewegungen

## Haltung aus Angaben; was fehlt, kommt aus base. Winkel in Grad, Arme als Handpunkt (Ruhekoordinaten) oder als sechs Winkel.
func _p(base: PackedFloat32Array, d: Dictionary) -> PackedFloat32Array:
	var o := base.duplicate()
	for name in d:
		var v = d[name]
		match name:
			"pel":
				for i in 3:
					o[PEL + i] = v[i]
			"yaw":
				o[YAW] = v * R
			"rec":
				o[REC] = v * R
			"roll":
				o[ROLL] = v * R
			"hip", "chest", "head":
				for i in 3:
					o[{"hip": HIP, "chest": CHE, "head": HEA}[name] + i] = v[i] * R
			"leg":
				for i in 4:
					o[LEG + i] = v[i] * R
			"foot":
				o[FOOT] = v[0] * R
				o[FOOT + 1] = v[1] * R
			"armL", "armR", "arms":
				for i in 2:
					if name == "armL" and i == 1 or name == "armR" and i == 0:
						continue
					var m := -1.0 if i == 0 else 1.0
					var a: Array
					if v is Vector3:
						a = scout.reach(i, Vector3(v.x * m, v.y, v.z), Vector2(0.15, 0.0))
					else:
						a = [v[0] * R, v[1] * R * m, v[2] * R, 0.0, 0.0, 0.0]
					for j in 6:
						# Winkel ohne Sprung über ±180°
						o[ARM + i * 6 + j] = a[j]
	return o


## Alle Bewegungen für einen Sitzplatz; Ursprung = Fußpunkt unter der Hüfte im Sitzen, −z = nach vorn.
func _build_tracks(s: Dictionary) -> Dictionary:
	var h: float = s["h"]
	var d: float = s["front"]
	var zero := PackedFloat32Array()
	zero.resize(SIZE)
	var stand := _p(zero, {"pel": Vector3(0, STAND_H, -d), "arms": [2, 9, 14]})
	var y := h + SIT_H
	var on_knees := Vector3(0.115, 0.70, -0.2)
	var beside := Vector3(0.29, 0.585, 0.03)
	var sit := _p(zero, {"pel": Vector3(0, y, 0), "hip": Vector3(2, 0, 0), "chest": Vector3(-4, 0, 0), "head": Vector3(2, 0, 0),
		"leg": [88, -84, 88, -84], "foot": [-12, -12], "arms": on_knees})
	var out := {}
	# Hinsetzen: Schwung holen, rückwärts hinaufhüpfen, einsinken, zur Ruhe kommen
	var k := SIT_DOWN / 1.05
	out["sit_down"] = [
		[0.0, stand],
		[0.17 * k, _p(stand, {"pel": Vector3(0, 0.485, -d + 0.05), "hip": Vector3(-20, 0, 0), "chest": Vector3(-12, 0, 0), "head": Vector3(14, 0, 0), "arms": [-42, 12, 18],
			"leg": [45, -75, 45, -75]})],
		[0.38 * k, _p(sit, {"pel": Vector3(0, maxf(y + 0.13, 0.67), -d * 0.5), "hip": Vector3(-14, 0, 0), "chest": Vector3(-8, 0, 0), "head": Vector3(4, 0, 0), "leg": [48, -62, 40, -58],
			"foot": [-22, -22], "arms": [-28, 26, 30]})],
		[0.56 * k, _p(sit, {"pel": Vector3(0, y + 0.004, 0.0), "hip": Vector3(-8, 0, 0), "leg": [84, -66, 82, -60], "foot": [-8, -8], "arms": beside, "head": Vector3(0, 0, 0)})],
		[0.66 * k, _p(sit, {"pel": Vector3(0, y - 0.024, 0.012), "hip": Vector3(-6, 0, 0), "chest": Vector3(-14, 0, 0), "head": Vector3(-8, 0, 0), "leg": [94, -40, 92, -46], "foot": [6, 6], "arms": beside})],
		[0.82 * k, _p(sit, {"pel": Vector3(0, y + 0.007, 0.004), "chest": Vector3(0, 0, 0), "head": Vector3(6, 0, 0), "leg": [89, -96, 89, -92], "arms": beside})],
		[1.05 * k, sit],
	]
	# Aufstehen: nach vorn rutschen, abstützen, auf die Füße, federn, aufrichten
	k = GET_UP / 0.9
	out["get_up"] = [
		[0.0, sit],
		[0.18 * k, _p(sit, {"pel": Vector3(0, y - 0.006, -0.02), "hip": Vector3(-22, 0, 0), "chest": Vector3(-14, 0, 0), "head": Vector3(14, 0, 0), "leg": [84, -98, 84, -98], "arms": beside})],
		[0.36 * k, _p(sit, {"pel": Vector3(0, y - 0.0, -d * 0.62), "hip": Vector3(-20, 0, 0), "chest": Vector3(-8, 0, 0), "leg": [46, -44, 40, -40], "foot": [-2, -2], "arms": [-34, 18, 14]})],
		[0.5 * k, _p(stand, {"pel": Vector3(0, 0.5, -d + 0.02), "hip": Vector3(-20, 0, 0), "chest": Vector3(-10, 0, 0), "head": Vector3(10, 0, 0), "leg": [36, -58, 36, -58], "arms": [6, 20, 34]})],
		[0.6 * k, _p(stand, {"pel": Vector3(0, 0.485, -d + 0.02), "hip": Vector3(-16, 0, 0), "chest": Vector3(-8, 0, 0), "head": Vector3(6, 0, 0), "leg": [38, -62, 38, -62], "arms": [14, 18, 40]})],
		[0.9 * k, stand],
	]
	if not s.has("lie"):
		return out
	# Liegen: der Kopf kommt zur linken Hand der sitzenden Figur (lokal +x), das Gesicht zum Raum gedreht
	var l: Vector3 = s["lie"]
	var lie := _p(zero, {"pel": l, "yaw": 90, "rec": 78, "roll": -11, "hip": Vector3(0, 0, 0), "chest": Vector3(-3, 0, 0), "head": Vector3(-20, -30, -4),
		"leg": [124, -86, 80, -3], "foot": [-34, -14], "armL": Vector3(0.0, 0.79, -0.235), "armR": Vector3(0.0, 0.87, -0.25)})
	var mid := func(w: float, up: float) -> Vector3:
		return Vector3(l.x * w, lerpf(y, l.y, w) + up, l.z * w)
	k = LIE_DOWN / 1.75
	var lying := [
		[0.0, sit],
		# zur Seite stützen, Gewicht nach hinten
		[0.24 * k, _p(sit, {"pel": mid.call(0.06, -0.008), "yaw": 6, "rec": 6, "hip": Vector3(0, 0, -7), "chest": Vector3(-6, -16, -6), "head": Vector3(-6, -28, 6), "leg": [92, -78, 90, -80],
			"armL": beside, "armR": Vector3(0.3, 0.6, 0.12)})],
		# Beine heben und herumschwingen
		[0.62 * k, _p(sit, {"pel": mid.call(0.45, 0.012), "yaw": 50, "rec": 30, "chest": Vector3(-12, -8, 0), "head": Vector3(-10, -10, 0), "leg": [116, -34, 106, -26], "foot": [-4, -4],
			"arms": Vector3(0.27, 0.62, 0.16)})],
		[0.92 * k, _p(sit, {"pel": mid.call(0.9, 0.0), "yaw": 86, "rec": 45, "chest": Vector3(-16, 0, 0), "head": Vector3(-12, -6, 0), "leg": [112, -48, 96, -22], "foot": [-20, -10],
			"arms": Vector3(0.27, 0.63, 0.17)})],
		# langsam zurücksinken, Kopf zuletzt
		[1.28 * k, _p(lie, {"yaw": 90, "rec": 70, "roll": -4, "chest": Vector3(-10, 0, 0), "head": Vector3(-30, -8, 0), "leg": [122, -84, 86, -12], "armL": Vector3(0.12, 0.78, -0.24), "armR": Vector3(0.26, 0.68, -0.05)})],
		[1.5 * k, _p(lie, {"rec": 79, "head": Vector3(-15, -26, -3)})],
		[1.75 * k, lie],
	]
	out["lie_down"] = lying
	k = SIT_UP / 1.2
	out["sit_up"] = [
		[0.0, lie],
		[0.2 * k, _p(lie, {"rec": 72, "chest": Vector3(-14, 0, 0), "head": Vector3(-30, -6, 0), "leg": [122, -80, 88, -14], "arms": Vector3(0.25, 0.66, -0.02)})],
		[0.5 * k, _p(sit, {"pel": mid.call(0.92, 0.0), "yaw": 84, "rec": 40, "chest": Vector3(-20, 0, 0), "head": Vector3(-8, -14, 0), "leg": [114, -46, 104, -36], "foot": [-20, -14],
			"arms": Vector3(0.27, 0.62, 0.12)})],
		[0.78 * k, _p(sit, {"pel": mid.call(0.42, 0.014), "yaw": 40, "rec": 20, "chest": Vector3(-14, -8, 0), "head": Vector3(-4, -14, 0), "leg": [108, -30, 104, -26], "foot": [-4, -4], "arms": beside})],
		[1.0 * k, _p(sit, {"pel": mid.call(0.05, -0.01), "yaw": 5, "rec": 3, "chest": Vector3(-10, 0, 0), "head": Vector3(-4, 0, 0), "leg": [90, -72, 90, -66], "arms": beside})],
		[1.2 * k, sit],
	]
	return out


## Dieselbe Armhaltung lässt sich mit verschiedenen Winkeln schreiben: die nehmen, die am nächsten an ref liegen, sonst dreht der
## Arm beim Überblenden eine ganze Runde.
static func _same_way(p: PackedFloat32Array, ref: PackedFloat32Array) -> void:
	for a in [ARM, ARM + 6]:
		var best := INF
		var pick := []
		for flip in [false, true]:
			var e := [p[a], p[a + 1], p[a + 3]]
			if flip:
				e = [PI - e[0], e[1] + PI, e[2] + PI]
			var d := 0.0
			for j in 3:
				var r: float = ref[a + [0, 1, 3][j]]
				e[j] = r + angle_difference(r, e[j])
				d += absf(e[j] - r)
			if d < best:
				best = d
				pick = e
		p[a] = pick[0]
		p[a + 1] = pick[1]
		p[a + 3] = pick[2]


## Kurve durch die Haltungen (Catmull-Rom mit ungleichen Zeiten, am Anfang und Ende in Ruhe).
static func _sample(track: Array, t: float, out: PackedFloat32Array) -> void:
	var last := track.size() - 1
	var i := 0
	while i < last - 1 and t > track[i + 1][0]:
		i += 1
	var t0: float = track[i][0]
	var h: float = track[i + 1][0] - t0
	var u := clampf((t - t0) / h, 0.0, 1.0)
	var u2 := u * u
	var u3 := u2 * u
	var h00 := 2.0 * u3 - 3.0 * u2 + 1.0
	var h10 := (u3 - 2.0 * u2 + u) * h
	var h01 := 3.0 * u2 - 2.0 * u3
	var h11 := (u3 - u2) * h
	var a: PackedFloat32Array = track[i][1]
	var b: PackedFloat32Array = track[i + 1][1]
	var before: PackedFloat32Array = track[maxi(i - 1, 0)][1]
	var after: PackedFloat32Array = track[mini(i + 2, last)][1]
	var wa: float = 0.0 if i == 0 else 1.0 / (track[i + 1][0] - track[i - 1][0])
	var wb: float = 0.0 if i + 1 == last else 1.0 / (track[i + 2][0] - t0)
	for j in SIZE:
		out[j] = h00 * a[j] + h01 * b[j] + h10 * (b[j] - before[j]) * wa + h11 * (after[j] - a[j]) * wb


## Die Haltung an die Figur geben, dazu das leise Leben im Sitzen und Liegen.
func _pose_out(delta: float) -> void:
	var goal_w := 1.0
	if posture == "stand" and move != "sit_down":
		scout.body = {}
		scout.pose = Scout.Pose.STAND
		scout.mood_w = move_toward(scout.mood_w, goal_w, delta * 3.0)
		return
	if move != "":
		goal_w = 0.0
	scout.mood_w = move_toward(scout.mood_w, goal_w, delta * (3.0 if goal_w > 0.0 else 6.0))
	var o := _cur
	var feet: bool = move == "sit_down" and move_t < 0.2 * SIT_DOWN / 1.05 or move == "get_up" and move_t > 0.46 * GET_UP / 0.9
	var life := scout.mood_w
	var swing := 0.0
	var lean := Vector3.ZERO
	if posture == "sit" and move == "":
		# die Füße reichen nicht bis zum Boden: sie baumeln, mal mehr, mal weniger
		var much := 0.35 + 0.65 * smoothstep(-0.3, 0.6, sin(_t * 0.37))
		if scout.mood in [Scout.Mood.TIRED, Scout.Mood.SCARED, Scout.Mood.COLD]:
			much *= 0.25
		swing = sin(_t * 2.5) * 0.17 * much * life
		lean = Vector3(0.0, sin(_t * 0.31) * 0.05, sin(_t * 0.43) * 0.03) * life
	var lie := posture == "lie" or move == "lie_down"
	scout.pose = Scout.Pose.LIE if posture == "lie" and move == "" else Scout.Pose.SIT
	scout.body = {
		"pelvis": Vector3(o[0], o[1], o[2]), "yaw": o[YAW], "recline": o[REC], "roll": o[ROLL],
		"hip": Vector3(o[HIP], o[HIP + 1], o[HIP + 2]) + lean * 0.5,
		"chest": Vector3(o[CHE], o[CHE + 1], o[CHE + 2]) + lean,
		"head": Vector3(o[HEA], o[HEA + 1], o[HEA + 2]) - lean * 0.5,
		"leg": [[o[LEG], o[LEG + 1] + swing], [o[LEG + 2], o[LEG + 3] - swing]],
		"foot": [o[FOOT], o[FOOT + 1]],
		"arm": [_arm(o, 0), _arm(o, 1)],
		"feet": feet, "lie": lie,
	}


static func _arm(o: PackedFloat32Array, i: int) -> Array:
	var a := ARM + i * 6
	return [o[a], o[a + 1], o[a + 2], o[a + 3], o[a + 4], o[a + 5]]


# ---------------------------------------------------------------- Gehen

func ground(p: Vector3) -> float:
	return node.global_position.y - node.position.y + ground_local(house.rooms[key].to_local(p))


## Bodenhöhe im Raum: überall 0, nur die Duschwanne liegt höher.
func ground_local(p: Vector3) -> float:
	return TRAY_Y if key == "bathroom" and TRAY.has_point(Vector2(p.x, p.z)) else 0.0


func _plan() -> void:
	var a := Vector3(node.position.x, 0, node.position.z)
	var pts := PackedVector3Array([a])
	# aus der Dusche (und hinein) geht es nur durch den Vorhang
	var from := a
	var to := _goal
	var via: Vector3 = _opts(_pose_of(_target)).get("via", Vector3.INF)
	for other in poses:
		var o: Dictionary = _opts(poses[other])
		if o.has("via") and poses[other][0].distance_to(Vector3(a.x, poses[other][0].y, a.z)) < 0.5 and _goal.distance_to(Vector3(poses[other][0].x, 0, poses[other][0].z)) > 0.1:
			pts.append(o["via"])
			from = o["via"]
	if via != Vector3.INF and a.distance_to(_goal) > 0.4:
		to = via
	if from.distance_to(to) > 0.02:
		pts.append_array(_route(from, to))
	if to != _goal:
		pts.append(_goal)
	_path = _round_corners(pts)
	_len.resize(_path.size())
	_len[0] = 0.0
	for i in range(1, _path.size()):
		_len[i] = _len[i - 1] + _path[i].distance_to(_path[i - 1])
	_at = 0.0
	_replan = 0.6


## Weg um die Möbel (ohne den Anfang), möglichst gerade.
func _route(a: Vector3, b: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var people := _people_near(a, b)
	if _clear(a, b, people):
		out.append(b)
		return out
	if _grid == null:
		_make_grid()
	var blocked: Array[Vector2i] = []
	for q in people:
		for c in _cells_around(q, PLAYER_R):
			if not _grid.is_point_solid(c):
				_grid.set_point_solid(c)
				blocked.append(c)
	var ca := _free_cell(a)
	var cb := _free_cell(b)
	var way := _grid.get_point_path(ca, cb) if ca.x > -999 and cb.x > -999 else PackedVector2Array()
	for c in blocked:
		_grid.set_point_solid(c, false)
	var raw := PackedVector3Array([a])
	for w in way:
		raw.append(Vector3(w.x, 0, w.y))
	raw.append(b)
	# Schnur straff ziehen
	var i := 0
	while i < raw.size() - 1:
		var j := raw.size() - 1
		while j > i + 1 and not _clear(raw[i], raw[j], people):
			j -= 1
		out.append(raw[j])
		i = j
	return out


func _make_grid() -> void:
	var rect: Rect2 = Rooms.ROOMS[key]["rect"]
	var half := rect.size * 0.5
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, int(rect.size.x / CELL) + 1, int(rect.size.y / CELL) + 1)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = -half
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	# Rand und Möbel sperren (als ganze Flächen, das geht schnell genug für das iPad)
	var size := _grid.region.size
	var rim := int(ceil(BODY_R / CELL))
	for strip in [Rect2i(0, 0, size.x, rim), Rect2i(0, size.y - rim, size.x, rim), Rect2i(0, 0, rim, size.y), Rect2i(size.x - rim, 0, rim, size.y)]:
		_grid.fill_solid_region(strip)
	for r in _obstacles():
		var a := Vector2i(((r.position + half) / CELL).ceil())
		var b := Vector2i(((r.end + half) / CELL).floor())
		var cells := Rect2i(a, b - a + Vector2i.ONE).intersection(_grid.region)
		if cells.has_area():
			_grid.fill_solid_region(cells)


## Grundflächen der Möbel (alles, wogegen auch die Spielenden stoßen), um die halbe Breite der Figur vergrößert.
func _obstacles() -> Array[Rect2]:
	if not _rects.is_empty():
		return _rects
	var room: Node3D = house.rooms[key]
	var to_room := room.global_transform.affine_inverse()
	for b in room.find_children("*", "StaticBody3D", true, false):
		var body := b as StaticBody3D
		if node.is_ancestor_of(body) or body.collision_layer & 9 == 0:
			continue
		for c in body.get_children():
			if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
				var size: Vector3 = ((c as CollisionShape3D).shape as BoxShape3D).size
				var box := to_room * (c as CollisionShape3D).global_transform * AABB(-size * 0.5, size)
				if box.end.y > 0.1 and box.position.y < 1.5:
					_rects.append(Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(BODY_R))
	return _rects


func _people_near(a: Vector3, b: Vector3) -> Array:
	return _people().filter(func(q: Vector3) -> bool:
		var c := Geometry3D.get_closest_point_to_segment(q, a, b)
		# wer am Start oder am Ziel steht, lässt sich nicht umgehen
		return c.distance_to(q) < 3.0 and q.distance_to(b) > PLAYER_R and q.distance_to(a) > PLAYER_R * 0.8)


## Alle Spielenden in diesem Raum (Raumkoordinaten, am Boden)
func _people() -> Array:
	var out := []
	var room: Node3D = house.rooms[key]
	for who in [house.k.my_id] + house.k.peers.keys():
		var p: Vector3 = house.k._player_pos(who)
		if Rooms.room_at(p) == key:
			var q := room.to_local(p)
			out.append(Vector3(q.x, 0, q.z))
	return out


func _cells_around(q: Vector3, r: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var m: Vector2i = Vector2i(((Vector2(q.x, q.z) - _grid.offset) / CELL).round())
	var w := int(ceil(r / CELL))
	for x in range(-w, w + 1):
		for y in range(-w, w + 1):
			var c := m + Vector2i(x, y)
			if _grid.is_in_boundsv(c) and _grid.get_point_position(c).distance_to(Vector2(q.x, q.z)) < r:
				out.append(c)
	return out


func _free_cell(p: Vector3) -> Vector2i:
	var best := Vector2i(-9999, 0)
	var near := INF
	for c in _cells_around(p, 0.7):
		var d := _grid.get_point_position(c).distance_squared_to(Vector2(p.x, p.z))
		if d < near and not _grid.is_point_solid(c):
			near = d
			best = c
	return best


func _clear(a: Vector3, b: Vector3, people: Array) -> bool:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	for r in _obstacles():
		if _hits(r, a2, b2):
			return false
	for q in people:
		if Geometry3D.get_closest_point_to_segment(q, a, b).distance_to(q) < PLAYER_R:
			return false
	return true


## Schneidet die Strecke das Rechteck?
static func _hits(r: Rect2, a: Vector2, b: Vector2) -> bool:
	var t0 := 0.0
	var t1 := 1.0
	var d := b - a
	for i in 2:
		if absf(d[i]) < 1e-6:
			if a[i] <= r.position[i] or a[i] >= r.end[i]:
				return false
		else:
			var u := (r.position[i] - a[i]) / d[i]
			var v := (r.end[i] - a[i]) / d[i]
			t0 = maxf(t0, minf(u, v))
			t1 = minf(t1, maxf(u, v))
	return t1 - t0 > 1e-4


static func _round_corners(p: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array([p[0]])
	for i in range(1, p.size() - 1):
		var a := p[i - 1] - p[i]
		var b := p[i + 1] - p[i]
		var c := minf(0.4, minf(a.length(), b.length()) * 0.5)
		if c < 0.03:
			continue
		var from := p[i] + a.normalized() * c
		var to := p[i] + b.normalized() * c
		for j in 6:
			var u := j / 5.0
			out.append(from.lerp(p[i], u).lerp(p[i].lerp(to, u), u))
	if p.size() > 1:
		out.append(p[-1])
	return out


func _on_path(s: float) -> Vector3:
	for i in range(1, _path.size()):
		if s <= _len[i]:
			return _path[i - 1].lerp(_path[i], (s - _len[i - 1]) / maxf(_len[i] - _len[i - 1], 1e-4))
	return _path[-1]


func _walk(delta: float) -> bool:
	var total := _len[-1]
	var left := total - _at
	var here := Vector3(node.position.x, 0, node.position.z)
	# jemand im Weg: außen herum, sonst kurz warten
	_replan -= delta
	var blocked := false
	var ahead := _on_path(minf(_at + 0.75, total))
	for q in _people():
		if Geometry3D.get_closest_point_to_segment(q, here, ahead).distance_to(q) < PLAYER_R * 0.9 and (q - here).dot(ahead - here) > 0.0:
			blocked = true
			if _replan <= 0.0:
				_plan()
				total = _len[-1]
				left = total
				ahead = _on_path(minf(0.75, total))
				blocked = Geometry3D.get_closest_point_to_segment(q, here, ahead).distance_to(q) < PLAYER_R * 0.9
	_wait = _wait + delta if blocked else maxf(_wait - delta * 0.5, 0.0)
	var stop := blocked and _wait < WAIT_MAX
	# Richtung: ein Stück voraus schauen, am Ende in die Zielrichtung drehen
	var dir := _on_path(minf(_at + 0.22, total)) - here
	var short := total < 0.4
	var end := 1.0 if short else 1.0 - smoothstep(0.08, 0.42, left)
	var way := atan2(-dir.x, -dir.z) if dir.length() > 0.02 else _goal_yaw
	var want := lerp_angle(way, _goal_yaw, end)
	var diff := angle_difference(node.rotation.y, want)
	_yaw_v = move_toward(_yaw_v, clampf(diff * 9.0, -TURN, TURN), delta * 45.0)
	node.rotation.y += _yaw_v * delta
	# Tempo: anfahren, in der Kurve und beim Umdrehen langsam, am Ende ausrollen
	var facing := cos(angle_difference(node.rotation.y, way))
	var pace := clampf((facing - 0.15) / 0.7, 0.0, 1.0)
	if end > 0.0:
		pace = maxf(pace, 0.55 * end)
	var top := lerpf(WALK, HURRY, smoothstep(HURRY_FROM, HURRY_FROM + 1.5, total))
	top *= haste
	scout.sprint = haste >= 1.5
	if scout.mood == Scout.Mood.TIRED:
		top *= 0.85
	# enge Kurven langsamer: sonst kommen die Beine nicht mit und der Körper sackt ein
	top /= 1.0 + CURVE_SLOW * absf(_yaw_v)
	var near_step := ground_local(_on_path(minf(_at + 0.45, total))) != ground_local(_on_path(maxf(_at - 0.35, 0.0)))
	if near_step:
		top = minf(top, STEP_PACE)
	var goal_v := 0.0 if stop else minf(top * pace, sqrt(2.0 * BRAKE * haste * maxf(left - 0.01, 0.0)) + 0.08)
	_v = move_toward(_v, goal_v, delta * haste * (ACCEL if goal_v > _v else ACCEL * 2.0))
	_at = minf(_at + _v * delta, total)
	var p := _on_path(_at)
	if p.distance_to(here) > 0.001:
		_way = (p - here).normalized()
	node.position.x = p.x
	node.position.z = p.z
	# über die Schwelle der Dusche steigen
	var up := ground_local(p)
	var body_y := up
	if near_step:
		# die Höhe folgt dem Weg: so viel von der Umgebung liegt schon oben
		# hinunter geht der Körper schon, bevor der Fuß unten ist, hinauf erst, wenn er oben steht
		body_y = 0.0
		var ahead_by := STEP_SHIFT if ground_local(_on_path(minf(_at + 0.45, total))) < ground_local(_on_path(maxf(_at - 0.35, 0.0))) else -STEP_SHIFT
		for i in 12:
			body_y += ground_local(_on_path(clampf(_at + ahead_by + lerpf(-STEP_RAMP, STEP_RAMP, i / 11.0), 0.0, total))) / 12.0
	node.position.y = lerpf(node.position.y, body_y, 1.0 - exp(-18.0 * delta))
	scout.step_lift = move_toward(scout.step_lift, STEP_LIFT if near_step else 0.0, delta * 1.5)
	scout.speed = _v
	scout.turn_rate = _yaw_v
	if total - _at > 0.012 or absf(angle_difference(node.rotation.y, _goal_yaw)) > (0.07 if _kind(_pose_of(_target)) == "stand" else 0.3):
		return false
	_v = 0.0
	_yaw_v = 0.0
	scout.speed = 0.0
	scout.turn_rate = 0.0
	scout.step_lift = 0.0
	node.position.y = up
	move = ""
	if _kind(_pose_of(_target)) == "stand":
		return true
	_take_seat(_pose_of(_target))
	_start("sit_down")
	return true


# ---------------------------------------------------------------- Stimmung, Blick, Schilder

func _mood_to_scout(at_once: bool) -> void:
	var mood := str(n["mood"])
	scout.mood = {"cold": Scout.Mood.COLD, "tired": Scout.Mood.TIRED, "asleep": Scout.Mood.ASLEEP, "joy": Scout.Mood.JOY,
		"dance": Scout.Mood.DANCE, "scared": Scout.Mood.SCARED, "hot": Scout.Mood.HOT}.get(mood, Scout.Mood.NORMAL)
	# die Augen fallen erst zu, wenn die Figur liegt
	if mood == "asleep" and (posture != "lie" or move != ""):
		scout.mood = Scout.Mood.TIRED
	if mood != _mood:
		if mood == "joy" and not at_once and not quiet and posture == "stand" and move == "":
			scout.play_emote("cheer")
		_mood = mood


## Wer in der Nähe ist, wird angesehen (mit Pausen, nicht starr); wer neu dazukommt, wird gegrüßt.
func _attend(delta: float) -> void:
	_greet_in -= delta
	if _face_t > 0.0:
		_face_t -= delta
		if _face_t <= 0.0:
			for f in _face:
				scout.face_override.erase(f)
			_face = {}
	if _look_for > 0.0:
		_look_for -= delta
		scout.attention = _look_at
		scout.attention_w = _look_w if _look_for > 0.0 else 0.0
		return
	var who := _nearest()
	var busy: bool = scout.action_playing() != "" or house.fx.has(key) and house.fx[key].act_name != ""
	var d: float = who[0]
	_look_t -= delta
	if _look_t <= 0.0:
		_look_on = not _look_on
		_look_t = randf_range(3.0, 5.5) if _look_on else randf_range(1.0, 2.2)
	if d > LOOK_NEAR + 0.6:
		_was_far = true
	_turn_to(who, busy, delta)
	var sees := d < LOOK_NEAR and (move == "" or _wait > 0.2) and not busy and scout.mood != Scout.Mood.ASLEEP
	if sees and _was_far and d < GREET_NEAR:
		_was_far = false
		_look_on = true
		_look_t = 4.0
		if _greet_in <= 0.0 and not quiet:
			_greet_in = GREET_PAUSE
			_greet()
	if sees:
		scout.attention = who[1]
	scout.attention_w = 0.9 if sees and _look_on else 0.0


## Im Stehen nicht den Rücken zeigen: sich zu jemandem umdrehen, der nahe kommt, und später wieder zurück.
func _turn_to(who: Array, busy: bool, delta: float) -> void:
	if move != "" or posture != "stand":
		return
	var p := _pose_of(_target)
	if turn_wish != INF:
		_stand_yaw = turn_wish
	var near: bool = who[0] < LOOK_NEAR and not busy and not quiet and (_opts(p).get("turns", false) or _target == "sink" and house.finished[key])
	_alone = 0.0 if near else _alone + delta
	if near:
		var to := node.to_local(who[1])
		var a := atan2(-to.x, -to.z)
		if absf(a) > TURN_FROM and turn_wish == INF:
			_stand_yaw = node.rotation.y + a * 0.85
	elif _stand_yaw != INF and turn_wish == INF and (_alone > TURN_BACK or quiet or busy):
		_stand_yaw = p[1]
	if _stand_yaw == INF:
		return
	var diff := angle_difference(node.rotation.y, _stand_yaw)
	_yaw_v = move_toward(_yaw_v, clampf(diff * 6.0, -3.6, 3.6), delta * 20.0)
	node.rotation.y += _yaw_v * delta
	scout.turn_rate = _yaw_v
	if absf(diff) < 0.02 and absf(_yaw_v) < 0.1:
		_yaw_v = 0.0
		scout.turn_rate = 0.0
		if absf(angle_difference(_stand_yaw, p[1])) < 0.05 and turn_wish == INF:
			_stand_yaw = INF


func _greet() -> void:
	if n["held"] != "" or posture == "lie":
		return
	match scout.mood:
		Scout.Mood.NORMAL, Scout.Mood.JOY:
			if scout.emote_playing() == "":
				scout.wave(1.5)
		Scout.Mood.SCARED:
			scout.react("flinch", (scout.attention - scout.global_position).normalized(), true)


## [Abstand, Augen] der nächsten Person vor der Figur
func _nearest() -> Array:
	var best := INF
	var eyes := Vector3.INF
	for who in [house.k.my_id] + house.k.peers.keys():
		var p: Vector3 = house.k._player_pos(who)
		var to := node.global_transform.affine_inverse() * p
		var d := Vector2(to.x, to.z).length()
		# hinter dem Rücken bemerkt sie nur, wer ganz nah ist
		if d < best and (posture == "lie" or d < HEAR_NEAR or absf(atan2(-to.x, -to.z)) < 1.9):
			best = d
			eyes = Vector3(p.x, p.y + 1.45, p.z)
	return [best, eyes]


func _tag_height() -> float:
	return {"stand": 1.58, "sit": 1.56, "lie": 0.95}[posture] + TAG_UP


## Name und Wunsch bleiben weich über dem Kopf, ohne bei jedem Schritt zu wackeln.
func _labels(delta: float) -> void:
	if delta > 0.0:
		var top := node.to_local(scout.body_point(Vector3(0, 1.29, 0), "head")) + Vector3(0, 0.29, 0)
		var low := 1.0 - smoothstep(0.9, 1.4, top.y)
		var goal := Vector3(top.x * 0.8, top.y + TAG_UP + 0.1 * low, top.z * 0.8)
		if posture == "stand" and move != "sit_down":
			goal = Vector3(0, 1.58 + TAG_UP, 0)
		_tag = _tag.lerp(goal, 1.0 - exp(-7.0 * delta))
	(n["tag"] as Label3D).position = _tag
	var who: Dictionary = Rooms.PEOPLE[key]
	(n["tag"] as Label3D).text = who["gr"] if house.npc_aimed == key else who["name"]
	(n["wish"] as Node3D).position = _tag + Vector3(0, WISH_UP, 0)
	_keep_in_view(delta)


## Steht man nah davor, werden Name und Wunsch kleiner und rutschen bis dicht über den Scheitel herunter, damit sie weder oben aus dem
## Bild laufen noch hinter den Knöpfen stehen. Passt es auch so nicht mehr (ganz nah), blenden sie aus: nie ein halbes Wort, nie im Gesicht.
func _keep_in_view(delta: float) -> void:
	var tag: Label3D = n["tag"]
	var wish: Label3D = n["wish"]
	var cam: Camera3D = house.get_viewport().get_camera_3d()
	if house.here != key or cam == null:
		return
	var at := node.to_global(_tag)
	var way := (cam.global_position - at) * Vector3(1, 0, 1)
	# von nahem vor den Haaren und der Mütze, sonst steckte die Schrift darin
	at += way.normalized() * minf(0.3, way.length() * 0.35) * (1.0 - smoothstep(2.0, 3.0, way.length()))
	var local := cam.to_local(at)
	var deep := maxf(-local.z, 0.3)
	# auf dem Bildschirm immer gleich groß, bis quer durch den Garten
	var small := clampf(deep / 3.8, 0.3, 1.6)
	if _wish_text != wish.text:
		_wish_text = wish.text
		_wish_h = wish.font.get_multiline_string_size(wish.text, HORIZONTAL_ALIGNMENT_CENTER, wish.width, wish.font_size).y * wish.pixel_size if wish.text != "" else 0.0
	# oberster Rand, an dem noch Schrift stehen darf (unter den Knöpfen)
	var edge := deep * tan(deg_to_rad(cam.fov) * 0.5) * (1.0 - 2.0 * SIGN_TOP / house.get_viewport().get_visible_rect().size.y)
	var tag_top := local.y + 0.08 * small - edge
	var wish_top := local.y + (WISH_UP + _wish_h) * small - edge
	var ease_in := 1.0 - exp(-9.0 * delta) if delta > 0.0 else 1.0
	_down = lerpf(_down, clampf(tag_top if _wish_h == 0.0 or wish_top > SIGN_DOWN + 0.03 else wish_top, 0.0, SIGN_DOWN), ease_in)
	at -= cam.global_basis.y * _down
	_seen.x = move_toward(_seen.x, 0.0 if tag_top > SIGN_DOWN + 0.1 else 1.0, delta * 6.0)
	_seen.y = move_toward(_seen.y, 0.0 if wish_top > SIGN_DOWN + 0.03 else 1.0, delta * 6.0)
	tag.scale = Vector3.ONE * lerpf(small, 1.0, 0.25 if small < 1.0 else 0.0) * smoothstep(0.35, 0.8, deep) + Vector3.ONE * 0.001
	tag.modulate.a = _seen.x
	tag.outline_modulate.a = _seen.x
	wish.scale = Vector3.ONE * small * smoothstep(0.35, 0.8, deep) + Vector3.ONE * 0.001
	wish.modulate.a = _seen.y
	wish.outline_modulate.a = _seen.y
	tag.global_position = at
	wish.global_position = at + cam.global_basis.y * WISH_UP * small


## Klickfläche passend zur Haltung
func _box_shape() -> void:
	if _box == posture or not n.has("body"):
		return
	_box = posture
	var shape: CollisionShape3D = null
	for c in (n["body"] as Node).get_children():
		if c is CollisionShape3D:
			shape = c
	if shape == null:
		return
	var body := n["body"] as Node3D
	var h: float = _spot.get("h", 0.0)
	match posture:
		"stand":
			(shape.shape as BoxShape3D).size = Vector3(0.75, 1.6, 0.6)
			body.position = Vector3(0, 0.8, 0)
		"sit":
			(shape.shape as BoxShape3D).size = Vector3(0.75, 1.15, 0.6)
			body.position = Vector3(0, h + 0.6, -0.05)
		"lie":
			# bis zur Kante vor, sonst trifft man beim Zielen auf die Figur zuerst das Bett
			var z: float = _spot["lie"].z
			(shape.shape as BoxShape3D).size = Vector3(1.55, 0.58, z + 0.56)
			body.position = Vector3(_spot["lie"].x + 0.06, h + 0.31, (z + 0.31 - 0.25) * 0.5)


# ---------------------------------------------------------------- für die Aufträge (über mission_fx.gd)

func look_to(p: Vector3, seconds: float, w: float) -> void:
	_look_at = p
	_look_for = seconds
	_look_w = w


func face_for(face: Dictionary, seconds: float) -> void:
	for f in _face:
		scout.face_override.erase(f)
	_face = face.duplicate()
	_face_t = seconds
	scout.face_override.merge(face, true)


## Alles vergessen, was ein Auftrag gewünscht hat.
func release() -> void:
	quiet = false
	turn_wish = INF
	haste = 1.0
	scout.sprint = false
	scout.bow = Vector3.ZERO
	_look_for = 0.0
	face_for({}, 0.0)
	scout.attention_w = 0.0
	scout.pose_fn = Callable()
	scout.stop_emote()
	scout.stop_action()
