extends RefCounted
## Der Flug eines Balls: Bogen, mehrere weiche Hüpfer, Ausrollen. Der Host rechnet die ganze Bahn beim Wurf voraus (plan) und
## schickt sie allen (pack/unpack); jedes Gerät spielt sie für sich ab (step, look). Der Ball bleibt immer dort liegen, wo man ihn
## wieder nehmen kann: Er rollt von Büschen, Hund, Beet und Schuppen herunter, und was über den Zaun fliegt, kommt zurück.
## Alle Orte sind der Mittelpunkt des Balls (Welt).

const World := preload("res://scripts/world.gd")
const Rooms := preload("res://scripts/rooms.gd")

## Leicht wie ein Strandball: fällt langsamer, verliert bei jedem Hüpfer viel Schwung
const G := 7.4
const SPEED := 3.1
const LIFT := 2.0
const UP := 0.6           # so viel Tempo bleibt beim Aufprall nach oben …
const ON := 0.52          # … und nach vorn
const WALL := 0.55
const ROLL := 0.8         # Bremsen beim Rollen (m/s²)
const QUIET := 0.55       # langsamer hüpft er nicht mehr, sondern rollt
const STEP := 1.0 / 40.0
const MAX_SEGS := 26
## Zum Tasten etwas kleiner als der Ball, sonst hängt er an dem, was er gerade berührt hat
const THIN := 0.94
const MASK := World.L_SOLID | World.L_PLAYER | World.L_SURFACE | World.L_ITEM

## Abschnitte [Ort, Tempo, Dauer, Art]
enum {AIR, GROUND, STILL, LINE}
var segs: Array = []
var r := 0.13
var dur := 0.0
var t := 0.0
## Am Ende dieses Abschnitts fängt ihn eine Figur (-1: niemand). Danach liegt er vor ihr, das Zurückwerfen zeigt der Auftrag.
var grab := -1
## Wo er gerade ist (step), in welchem Abschnitt, und wie stark er gerade aufgeprallt ist (nur im Bild des Aufpralls)
var pos := Vector3.ZERO
var seg := 0
var bump := 0.0
## So lange holt die werfende Person noch aus (s, zählt kitchen.gd herunter)
var wait := 0.0
## Drehung und Ort zu Beginn (aus der Hand), blenden kurz über
var turn_from := Quaternion.IDENTITY
var hand := Vector3.INF

var _from: PackedFloat32Array = []
var _axis: Array[Vector3] = []
var _rate: PackedFloat32Array = []
var _turn: Array[Quaternion] = []     # Drehung am Ende des Abschnitts
var _home := ""       # über dessen Zaun ist er geflogen
var _q: PhysicsShapeQueryParameters3D
var _space: PhysicsDirectSpaceState3D


# ---------------------------------------------------------------- Vorausrechnen (nur Host)

## eye = Brust der werfenden Person (dort ist sicher Platz), from = ihre Hand, who_at = wo sie steht.
## catchers: Fußpunkte der Figuren, die fangen wollen.
func plan(space: PhysicsDirectSpaceState3D, eye: Vector3, from: Vector3, aim: Vector3, radius: float, exclude: Array[RID], catchers: Array) -> void:
	r = radius
	hand = from
	_space = space
	_q = PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = r * THIN
	_q.shape = ball
	_q.collision_mask = MASK
	_q.exclude = exclude
	var p := _slide(eye, from - eye)
	var v := aim.normalized() * SPEED + Vector3(0, LIFT, 0)
	var rolling := false
	var over := false
	var total := 0.0
	var tries := 0
	while segs.size() < MAX_SEGS and tries < 90 and total < 9.0:
		tries += 1
		var hit := _roll(p, v) if rolling else _fly(p, v, over, catchers, total)
		if float(hit["t"]) > 0.0005:
			if not segs.is_empty() and _end().distance_to(p) > 0.03:
				_add(_end(), (p - _end()) / 0.06, 0.06, LINE)
			_add(p, hit.get("start", v), hit["t"], hit.get("kind", GROUND) if rolling else AIR)
			total += float(hit["t"])
		p = hit["p"]
		if float(hit["t"]) < 0.002 and hit.has("n"):
			# klemmt an einer Kante: ein kleines Stück weg davon
			p += (hit["n"] as Vector3) * 0.012
		over = hit.get("over", over)
		if hit.get("caught", false):
			grab = segs.size() - 1
			_drop_before(p, eye)
			break
		if hit.get("stop", false):
			break
		if hit.get("falls", false):
			rolling = false
			v = hit["v"]
			continue
		var vel: Vector3 = hit["v"]
		var n: Vector3 = hit["n"]
		var into := vel.dot(n)
		var floor_like := n.y > 0.6
		v = (vel - n * into) * (ON if floor_like else 0.85) - n * minf(into, 0.0) * (UP if floor_like else WALL)
		if rolling:
			v.y = 0.0
			continue
		if over and floor_like and not _well_inside(p):
			# über den Zaun: hüpft draußen noch einmal, und jemand wirft ihn zurück
			var up := maxf(v.y, 1.2)
			var side := Vector3(v.x, 0, v.z).limit_length(0.8)
			_add(p, side + Vector3(0, up, 0), 2.0 * up / G, AIR)
			p += side * (2.0 * up / G)
			_add(p, Vector3.ZERO, 0.55, STILL)
			total += 2.0 * up / G + 0.55
			v = _lob(p)
			continue
		if over and _well_inside(p):
			over = false
			_q.exclude = exclude
		if floor_like and v.dot(n) < QUIET:
			if n.y > 0.9:
				rolling = true
				v.y = 0.0
			else:
				# auf einer Kante: herunterkippen
				v += Vector3(n.x, 0, n.z).normalized() * 0.6
	if segs.is_empty():
		_add(p, Vector3.ZERO, 0.01, STILL)
	# kommt fast nie vor: klemmt irgendwo oder hängt auf einer Kante – trotzdem nie verlieren
	_q.exclude = exclude
	var e := _end()
	if not _good(e):
		var to := _near_spot(e)
		_add(e, (to - e) / maxf(e.distance_to(to) / 1.5, 0.05), maxf(e.distance_to(to) / 1.5, 0.05), LINE)
	_ready_to_play()


func _add(p: Vector3, v: Vector3, time: float, kind: int) -> void:
	segs.append([p, v, time, kind])


func _end() -> Vector3:
	return _at(segs[-1], segs[-1][2])


static func _at(s: Array, time: float) -> Vector3:
	match int(s[3]):
		AIR:
			return s[0] + s[1] * time + Vector3(0, -0.5 * G * time * time, 0)
		GROUND:
			return s[0] + s[1] * time - (s[1] as Vector3).normalized() * 0.5 * ROLL * time * time
	return s[0] + s[1] * time


## Von p aus so weit wie möglich in diese Richtung
func _slide(p: Vector3, way: Vector3) -> Vector3:
	_q.transform = Transform3D(Basis(), p)
	_q.motion = way
	return p + way * _space.cast_motion(_q)[0]


## Woran liegt der Ball hier an? {n, point, body}
func _contact(p: Vector3, vel: Vector3) -> Dictionary:
	_q.transform = Transform3D(Basis(), p)
	_q.motion = Vector3.ZERO
	_q.margin = 0.02
	var info := _space.get_rest_info(_q)
	_q.margin = 0.0
	var n := -vel.normalized()
	if not info.is_empty() and (info["normal"] as Vector3).length() > 0.5:
		n = info["normal"]
		if n.dot(vel) > 0.0:
			n = -n
	return {"n": n, "body": instance_from_id(info["collider_id"]) if not info.is_empty() else null, "rid": info.get("rid", RID())}


func _fly(p: Vector3, v: Vector3, over: bool, catchers: Array, before: float) -> Dictionary:
	var g := Vector3(0, -G, 0)
	var time := 0.0
	var at := p
	var tries := 0
	while time < 4.0 and tries < 200:
		tries += 1
		var next := time + STEP
		var to := p + v * next + 0.5 * g * next * next
		var vel := v + g * next
		for c: Vector3 in catchers:
			var off := Vector2(to.x - c.x, to.z - c.z)
			var d := off.length()
			if to.y - c.y < 0.45 or to.y - c.y > 1.7 or before + next < 0.2:
				continue
			# kommt genau auf sie zu, oder ist gerade am nächsten und mit einem Schritt zu erreichen
			if d < 0.5 or d < 0.9 and before + next > 0.3 + 0.45 * d and off.dot(Vector2(vel.x, vel.z)) > 0.0:
				return {"p": to, "t": next, "v": vel, "caught": true}
		_q.transform = Transform3D(Basis(), at)
		_q.motion = to - at
		var free := _space.cast_motion(_q)
		if free[1] < 1.0:
			var c := _contact(at + (to - at) * free[1], vel)
			var body: Object = c["body"]
			if body != null and body.has_meta("low") and at.y - r > float(body.get_meta("low")) - 0.04:
				# über den Zaun hinweg
				var ex := _q.exclude
				ex.append(c["rid"])
				_q.exclude = ex
				if not over:
					_home = Rooms.room_at(at)
				over = true
				continue
			var k := time + STEP * free[0]
			var q: Vector3 = at + (to - at) * free[0]
			if c["n"].y > 0.9:
				q.y += r * (1.0 - THIN)
			return {"p": q, "t": k, "v": v + g * k, "n": c["n"], "over": over}
		if to.y < r and vel.y < 0.0:
			var k := time + STEP * clampf((at.y - r) / maxf(at.y - to.y, 0.0001), 0.0, 1.0)
			var q := p + v * k + 0.5 * g * k * k
			return {"p": Vector3(q.x, r, q.z), "t": k, "v": v + g * k, "n": Vector3.UP, "over": over}
		if not over and not Rooms.inside(to):
			# sonst geht es nirgends aus dem Haus: am Rand ist Schluss
			var n := Rooms.clamp_to_room(to, Rooms.room_at(at)) - to
			n.y = 0.0
			return {"p": at, "t": maxf(time, 0.001), "v": vel, "n": n.normalized(), "over": over}
		at = to
		time = next
	return {"p": at, "t": time, "v": v + g * time, "stop": true}


## Rollen, bis er steht, an etwas stößt oder von einer Kante fällt. Auf Dingen, auf denen nichts liegen bleiben kann
## (Klickflächen, Büsche, Tiere: nur L_PLAYER), rollt er weiter, bis er herunterfällt.
func _roll(p: Vector3, v: Vector3) -> Dictionary:
	var on := _support(p)
	if on.is_empty():
		return {"p": p, "t": 0.0, "v": v.limit_length(1.2) if v.length() > 0.3 else Vector3(v.x, 0, v.z).normalized() * 0.4, "falls": true}
	var firm: bool = on["firm"]
	if not firm and v.length() < 0.8:
		var mid: Vector3 = (on["body"] as Node3D).global_position
		var out := Vector3(p.x - mid.x, 0, p.z - mid.z)
		v = (v.normalized() if v.length() > 0.25 else (out.normalized() if out.length() > 0.02 else Vector3.RIGHT)) * 0.8
		return _roll_on(p, v, false).merged({"start": v})
	if firm and v.length() < 0.05:
		return {"p": p, "t": 0.0, "v": v, "stop": true}
	return _roll_on(p, v, firm)


func _roll_on(p: Vector3, v: Vector3, firm: bool) -> Dictionary:
	var kind := GROUND if firm else LINE
	var s := [p, v, 0.0, kind]
	var stop := v.length() / ROLL if firm else 4.0
	var at := p
	var time := 0.0
	while time < stop:
		var next := minf(time + 1.0 / 30.0, stop)
		var to := _at(s, next)
		var vel := v - v.normalized() * ROLL * next if firm else v
		_q.transform = Transform3D(Basis(), at + Vector3(0, 0.012, 0))
		_q.motion = to - at
		var free := _space.cast_motion(_q)
		if free[1] < 1.0:
			var n: Vector3 = _contact(at + Vector3(0, 0.012, 0) + (to - at) * free[1], vel)["n"]
			n.y = 0.0
			n = n.normalized() if n.length() > 0.1 else -vel.normalized()
			return {"p": at, "t": maxf(time, 0.001), "v": vel, "n": n, "kind": kind}
		var under := _support(to)
		if under.is_empty():
			return {"p": to, "t": next, "v": vel if vel.length() > 0.4 else vel.normalized() * 0.4, "falls": true, "kind": kind}
		if bool(under["firm"]) != firm:
			return {"p": to, "t": next, "v": vel, "n": Vector3.UP, "kind": kind}
		at = to
		time = next
	return {"p": at, "t": time, "v": Vector3.ZERO, "stop": true, "kind": kind}


## Was unter dem Ball ist: {} = nichts. firm: Dort darf er liegen bleiben.
func _support(p: Vector3) -> Dictionary:
	if p.y < r + 0.03 and not _outside(p):
		return {"firm": true, "body": null}
	var ray := PhysicsRayQueryParameters3D.create(p, p - Vector3(0, r + 0.05, 0), World.RAY_REST, _q.exclude)
	var hit := _space.intersect_ray(ray)
	if not hit.is_empty():
		return {"firm": true, "body": hit["collider"]}
	ray.collision_mask = MASK
	hit = _space.intersect_ray(ray)
	return {} if hit.is_empty() else {"firm": false, "body": hit["collider"]}


## Weit genug vom Zaun weg, dass der Ball nicht in ihm steckt
func _well_inside(p: Vector3) -> bool:
	return (Rooms.ROOMS[Rooms.room_at(p)]["rect"] as Rect2).grow(-0.05).has_point(Vector2(p.x, p.z)) and (_home == "" or Rooms.room_at(p) == _home)


## Kann er hier liegen bleiben: im Haus, steckt nirgends, darunter ist etwas Festes?
func _good(p: Vector3) -> bool:
	if _outside(p):
		return false
	_q.transform = Transform3D(Basis(), p)
	_q.motion = Vector3.ZERO
	if not _space.intersect_shape(_q, 1).is_empty():
		return false
	if p.y < r + 0.02:
		return p.y > r - 0.03
	return not _space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p - Vector3(0, r + 0.025, 0), World.RAY_REST, _q.exclude)).is_empty()


## Der nächste freie Platz am Boden
func _near_spot(p: Vector3) -> Vector3:
	if _outside(p):
		return _inside_spot(p)
	for far: float in [0.0, 0.2, 0.4, 0.6, 0.9, 1.3, 1.8]:
		for i in 12:
			var to := Rooms.clamp_to_room(Vector3(p.x, r, p.z) + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * far, Rooms.room_at(p), 0.2)
			if _good(to):
				return to
	return _inside_spot(p)


static func _outside(p: Vector3) -> bool:
	return not (Rooms.ROOMS[Rooms.room_at(p)]["rect"] as Rect2).grow(0.32).has_point(Vector2(p.x, p.z))


## Anfangstempo für den Wurf von draußen zurück: Die Bahn muss frei sein (nicht gegen Schuppen oder Baum)
func _lob(p: Vector3) -> Vector3:
	var v := Vector3.ZERO
	for time: float in [1.45, 1.9]:
		for i in 15:
			var to := _inside_spot(p, i)
			v = (to - p) / time + Vector3(0, 0.5 * G * time, 0)
			var free := true
			var at := p
			for j in range(1, 14):
				var next := _at([p, v, time, AIR], time * j / 14.0)
				free = free and _slide(at, next - at).distance_to(next) < 0.02
				at = next
			if free and _good(to):
				return v
	return v


## Freier Platz am Boden, ein Stück vom Zaun weg (first: erst ab dem wievielten Versuch)
func _inside_spot(p: Vector3, first := 0) -> Vector3:
	var key := _home if _home != "" else Rooms.room_at(p)
	var edge := Rooms.clamp_to_room(p, key, 0.3)
	var mid := Rooms.center(key)
	var inward := Vector3(edge.x - p.x, 0, edge.z - p.z).normalized()
	for far: float in [2.2, 1.6, 2.9]:
		for side: float in [0.0, 0.8, -0.8, 1.7, -1.7]:
			first -= 1
			var to := Rooms.clamp_to_room(edge + inward * far + inward.cross(Vector3.UP) * side, key, 0.6)
			to.y = r + 0.005
			if first < 0 and _good(to):
				return to
	return Vector3(lerpf(edge.x, mid.x, 0.4), r, lerpf(edge.z, mid.z, 0.4))


## Gefangen: So weit vor die Figur, in Richtung der werfenden Person, kommt er am Ende zurück.
func _drop_before(p: Vector3, thrower: Vector3) -> void:
	var way := Vector3(thrower.x - p.x, 0, thrower.z - p.z)
	var want := clampf(way.length() - 0.75, 0.7, 2.4)
	way = way.normalized() if way.length() > 0.1 else Vector3.BACK
	var low := _slide(p, Vector3(0, r + 0.02 - p.y, 0))
	var best := low
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
		var to := _slide(low, way.rotated(Vector3.UP, turn) * want)
		if to.distance_to(low) > best.distance_to(low) + 0.1 and low.y < r + 0.05:
			best = to
	_add(p, (best - Vector3(0, 0.02, 0) - p) / 0.25, 0.25, LINE)


# ---------------------------------------------------------------- ein einfacher Wurf von a nach b (für Aufträge)

## Bogen bis zur Höhe top, zwei Hüpfer, ausrollen; endet genau in b.
func toss(a: Vector3, b: Vector3, top: float, radius: float) -> void:
	r = radius
	segs.clear()
	var way := Vector3(b.x - a.x, 0, b.z - a.z)
	var up := sqrt(2.0 * G * maxf(top - a.y, 0.02))
	var down := sqrt(2.0 * G * maxf(top - b.y, 0.02))
	var p := a
	var time := (up + down) / G
	for share: float in [0.58, 0.23, 0.1]:
		_add(p, way * share / time + Vector3(0, up, 0), time, AIR)
		p = Vector3(p.x, b.y, p.z) + way * share
		up = down * 0.56
		down = up
		time = 2.0 * up / G
	var rest := b - p
	if rest.length() > 0.004:
		var v := sqrt(2.0 * ROLL * rest.length())
		_add(p, rest.normalized() * v, v / ROLL, GROUND)
	_ready_to_play()


# ---------------------------------------------------------------- Verschicken

func pack(uid: int) -> String:
	var list: Array = [uid, grab, snappedf(r, 0.001), snappedf(hand.x, 0.001), snappedf(hand.y, 0.001), snappedf(hand.z, 0.001)]
	for s in segs:
		for v: Vector3 in [s[0], s[1]]:
			for i in 3:
				list.append(snappedf(v[i], 0.001))
		list.append(snappedf(s[2], 0.0001))
		list.append(s[3])
	return JSON.stringify(list)


## Ergebnis: Nummer des Dings, 0 = unbrauchbar
func unpack(text: String) -> int:
	var list = JSON.parse_string(text)
	if not list is Array or list.size() < 14 or (list.size() - 6) % 8 != 0 or list.size() > 6 + 8 * (MAX_SEGS + 4) \
			or not (list as Array).all(func(v): return v is float or v is int):
		return 0
	grab = int(list[1])
	r = float(list[2])
	hand = Vector3(list[3], list[4], list[5])
	for i in range(6, list.size(), 8):
		_add(Vector3(list[i], list[i + 1], list[i + 2]), Vector3(list[i + 3], list[i + 4], list[i + 5]), maxf(float(list[i + 6]), 0.0), int(list[i + 7]))
	_ready_to_play()
	return int(list[0])


# ---------------------------------------------------------------- Abspielen

## Zeiten und Drehung. Rückwärts gerechnet: Am Ende liegt der Ball genau so, wie er als Ding daliegt.
func _ready_to_play() -> void:
	_from.clear()
	_axis.clear()
	_rate.clear()
	_turn.clear()
	dur = 0.0
	for s in segs:
		_from.append(dur)
		dur += float(s[2])
		var flat := Vector3(s[1].x, 0, s[1].z)
		_axis.append(Vector3.UP.cross(flat).normalized() if flat.length() > 0.02 else Vector3.RIGHT)
		_rate.append(0.0 if int(s[3]) == STILL else (flat.length() / r if int(s[3]) != AIR else 2.0 + flat.length() * 1.6))
	_turn.resize(segs.size())
	var q := Quaternion.IDENTITY
	for i in range(segs.size() - 1, -1, -1):
		_turn[i] = q
		q = Quaternion(_axis[i], -_spun(i, segs[i][2])) * q
	pos = segs[0][0]
	seg = 0
	t = 0.0


func _spun(i: int, time: float) -> float:
	if int(segs[i][3]) == GROUND:
		return (float((segs[i][1] as Vector3).length()) * time - 0.5 * ROLL * time * time) / r
	return _rate[i] * time


## Einen Moment weiter. false = der Ball liegt.
func step(delta: float) -> bool:
	t += delta
	bump = 0.0
	while seg < segs.size() - 1 and t >= _from[seg] + float(segs[seg][2]):
		seg += 1
		bump = maxf(bump, _hit(seg)[1])
	pos = at_time(t)
	return t < dur


## Wo er zu dieser Zeit ist
func at_time(time: float) -> Vector3:
	var i := seg
	while i > 0 and time < _from[i]:
		i -= 1
	while i < segs.size() - 1 and time >= _from[i] + float(segs[i][2]):
		i += 1
	return _at(segs[i], clampf(time - _from[i], 0.0, segs[i][2]))


func end_of(i: int) -> float:
	return _from[i] + float(segs[i][2])


func rest() -> Vector3:
	return _end()


## Aufprall zwischen Abschnitt i−1 und i: [Richtung weg von der Fläche, Stärke]
func _hit(i: int) -> Array:
	if i <= 0 or i >= segs.size() or int(segs[i - 1][3]) != AIR or int(segs[i][3]) == STILL:
		return [Vector3.UP, 0.0]
	var before: Vector3 = segs[i - 1][1] + Vector3(0, -G * float(segs[i - 1][2]), 0)
	var d: Vector3 = segs[i][1] - before
	return [d.normalized(), d.length()]


## So sieht der Ball jetzt aus: gedreht, beim Aufprall weich zusammengedrückt. Der Ursprung des Modells ist sein tiefster Punkt.
func look(base := Quaternion.IDENTITY) -> Transform3D:
	var i := seg
	var spin := Quaternion(_axis[i], _spun(i, clampf(t - _from[i], 0.0, segs[i][2])) - _spun(i, segs[i][2])) * _turn[i] * base
	var p := pos
	if t < 0.25:
		var k := smoothstep(0.0, 0.25, t)
		spin = turn_from.slerp(spin, k)
		if hand != Vector3.INF:
			p += (hand - (segs[0][0] as Vector3)) * (1.0 - k)
	# der nächste oder der letzte Aufprall
	var n := Vector3.UP
	var press := 0.0
	for j in [i, i + 1]:
		var h := _hit(j)
		if h[1] > 0.3:
			var away := absf(t - (_from[j] if j < segs.size() else dur))
			var w := clampf(1.0 - away / 0.085, 0.0, 1.0)
			w = w * w * (3.0 - 2.0 * w) * clampf(float(h[1]) * 0.05, 0.0, 0.34)
			if w > press:
				press = w
				n = h[0]
	return shape(p, spin, r, n, press)


## Ball mit Mittelpunkt p, entlang n um den Anteil press zusammengedrückt (die Seite zur Fläche bleibt an ihr)
static func shape(p: Vector3, turn: Quaternion, radius: float, n := Vector3.UP, press := 0.0) -> Transform3D:
	var b := Basis(turn)
	if press > 0.001:
		var wide := 1.0 + press * 0.45
		var k := (1.0 - press) - wide
		b = Basis(Vector3(wide, 0, 0) + n * n.x * k, Vector3(0, wide, 0) + n * n.y * k, Vector3(0, 0, wide) + n * n.z * k) * b
		p -= n * radius * press
	return Transform3D(b, p - b * Vector3(0, radius, 0))
