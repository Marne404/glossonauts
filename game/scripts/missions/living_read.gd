extends "res://scripts/missions/mission_fx.gd"
## «Θέλω να διαβάσω ένα βιβλίο.» Νίκος nimmt das Buch mit beiden Händen, drückt es an den Bauch, geht damit zum Sofa,
## setzt sich, klappt es auf dem Schoß auf und liest: Augen über die Zeilen, umblättern, staunen (Wal), lachen (Katze im
## Boot) und das Bild herzeigen, nicken. Danach von vorn, solange er sitzt.
##
## Buchkoordinaten (zu, Vorderdeckel oben): x = weg vom Rücken, y = aus der Seite heraus, z = zum unteren Rand; Ursprung = Falz.
## Offen liegt die rechte Hälfte bei +x, die linke bei −x, die Seiten oben auf y ≈ 0.

const TEX := "res://assets/house/vivlio_selides.png"   # 4 × 2 Seiten: Doppelseite s = Bilder 2s und 2s + 1
const SPREADS := 4
const COVER := Color("35609f")
const PAPER := Color("fbf3e0")
const EDGE := Color("e9dbbd")

## Maße des Buchs (wie das geschlossene in items.gd): Breite, Höhe, Dicke, Deckel, so weit steht der Deckel über
const W := 0.217
const H := 0.3
const T := 0.056
const CT := 0.008
const IN := 0.006
## Wölbung des Rückens
const ROUND := 0.013
const PW := W - IN
const PH := H - IN * 2.0
const BONES := 6

## Zeiten (s)
const FLY := 0.45
const LAP := 0.55
const OPEN := 0.85
const FLIP := 0.95
## Lesezeit je Doppelseite; bei 2 (Katze im Boot) zeigt er das Bild nach dem Lachen her
const READ := [3.4, 2.9, 1.7, 3.6]
const SHOW := 3.6

## Schoß (Figurkoordinaten): Falz des offenen Buchs, Neigung zu ihm hin
const LAP_AT := Vector3(0, 0.785, -0.3)
const TILT := 1.0

static var _made := {}

var book: Node3D
var _left: Node3D
var _spine: Node3D
var _leaf: Skeleton3D
var _leaf_mesh: MeshInstance3D
var _mats := {}            # "l", "r", "front", "back" -> Material
var _slopes := PackedFloat32Array()
var _lens := PackedFloat32Array()

## "" → fly → hug → lap → open → read (darin _flip und _show)
var _state := ""
var _st := 0.0
var _open := 0.0
var _from := Transform3D()
var _spread := 0
var _page_t := 0.0
var _flip := -1.0
var _show := -1.0
var _yaw := 0.0            # beim Herzeigen zum Zuschauer gedreht
var _held := Transform3D()   # zuletzt in der Hand des Spielers: Lage und Größe (eigene Hände zeigen Dinge kleiner)
var _held_s := 1.0
var _hidden := false       # das Original ist unsichtbar, solange das Buch hier fliegt
var _said := {}            # was auf dieser Doppelseite schon war
var _wanted := 0.0         # so lange freut er sich schon auf das Buch in der Hand des Spielers


func begin() -> void:
	_build()


## Gefeiert wird, wenn das Buch offen auf dem Schoß liegt
func party_delay() -> float:
	return 0.0 if _state == "read" else 1.0


func end() -> void:
	house.fx_hides.erase("vivlio")
	if book != null and book.visible and room.visible and _state != "":
		_fly_home()


func step_done(i: int, _who: int, _item: String) -> void:
	if i == 0:
		_wanted = 0.001
	elif i == 1 and _state == "":
		# dazugekommen, oder der Flug war hier nicht zu sehen
		_go("hug")
		book.global_transform = _hug_xf()


func act(what: String, _seconds: float) -> bool:
	if what != "give_vivlio":
		return false
	var from := _hand_item()
	if from == null:
		return true
	house.fx_hides["vivlio"] = true
	_hidden = true
	scout.stop_emote()
	_go("fly")
	# von dort, wo es eben noch in der Hand lag
	var held := from.global_transform.orthonormalized() if _held == Transform3D() else _held
	book.global_transform = held * Transform3D(Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0)), Vector3(0, H * 0.5, W * 0.5))
	_from = book.global_transform
	k.sfx.play("throw", from.global_position, 0.06, -3.0)
	return true


func _hand_item() -> Node3D:
	for uid in k.items:
		if k.items[uid]["id"] == "vivlio":
			return k.items[uid]["node"]
	return null


func _size_of(item: Node3D) -> float:
	for uid in k.items:
		if k.items[uid]["node"] == item:
			return (k.items[uid]["visual"] as Node3D).scale.x
	return 1.0


func _go(state: String) -> void:
	_state = state
	_st = 0.0
	_from = book.global_transform
	book.visible = true


# ---------------------------------------------------------------- Ablauf (nach der Bewegung der Figur, jedes Bild)

func hands(delta: float) -> bool:
	if npc["visual"] != null:
		(npc["visual"] as Node3D).visible = false
	_st += delta
	if _hidden and _state != "fly" and _hand_item() == null:
		_hidden = false
		house.fx_hides.erase("vivlio")
	match _state:
		"":
			_wait_for_it(delta)
			return false
		"fly":
			_flying()
		"hug":
			_carry()
		"lap":
			_to_lap()
		"open":
			_opening()
		"read":
			_reading(delta)
	return true


## Der Spieler hat das Buch: Νίκος schaut hin und freut sich.
func _wait_for_it(delta: float) -> void:
	var it := _hand_item()
	if it != null:
		_held = it.global_transform.orthonormalized()
		_held_s = _size_of(it)
	if _wanted <= 0.0 or _wanted > 3.0:
		return
	if _wanted == 0.001:
		scout.play_emote("clap")
		_face("glad", 1.8)
	_wanted += delta
	if it != null:
		look_to(it.global_position + Vector3(0, 0.15, 0), 0.3)


func _flying() -> void:
	var w := smoothstep(0.0, FLY, _st)
	var goal := _hug_xf()
	var xf := _from.interpolate_with(goal, w)
	xf.origin += Vector3.UP * sin(w * PI) * 0.16
	book.global_transform = xf.scaled_local(Vector3.ONE * lerpf(_held_s, 1.0, w))
	# beide Hände entgegenstrecken, dann zugreifen
	var close := smoothstep(0.6, 1.0, w)
	for i in 2:
		var out := body_point(Vector3(-0.15 if i == 0 else 0.15, 0.93, -0.37))
		hand(i, out.lerp(_hug_grip(i), close), 1.0, close < 0.5)
	look_to(xf.origin, 0.3)
	if _st > 1.5:
		# doch nicht angekommen
		_state = ""
		book.visible = false
		_hidden = false
		house.fx_hides.erase("vivlio")
	elif house.finished[key] and w >= 1.0:
		_go("hug")
		_face("glad", 1.6)
		k.sfx.play("put", xf.origin)
		burst(goal * Vector3(W * 0.5, 0.03, 0), Color("ffd76a"), {"amount": 7, "life": 0.6, "speed": 0.7, "size": 0.011, "radius": 0.1, "gravity": -1.2, "spread": 80.0})


## An den Bauch gedrückt; beim Hinsetzen stützt sich die rechte Hand ab.
func _carry() -> void:
	book.global_transform = _from.interpolate_with(_hug_xf(), smoothstep(0.0, 0.2, _st))
	hand(0, _hug_grip(0))
	hand(1, _hug_grip(1), 0.0 if moving() == "sit_down" else 1.0)
	if settled() and posture() == "sit":
		_go("lap")


func _to_lap() -> void:
	var w := smoothstep(0.0, LAP, _st)
	var xf := _turn(_from, _lap_xf(0.0), w)
	xf.origin += node_dir(Vector3(0, 0.6, -0.4)) * sin(w * PI) * 0.07
	book.global_transform = xf
	for i in 2:
		# während es sich dreht, wechseln die Hände unter dem Deckel entlang die Seite
		var over := smoothstep(0.35, 0.9, w)
		hand(i, _hug_grip(i).lerp(_read_grip(i), over) - book.global_basis.y * 0.085 * sin(over * PI))
	look_to(book.global_transform * Vector3(W * 0.5, 0, 0), 0.3)
	if _st >= LAP + 0.12:
		_go("open")
		_face("curious", 9.0)
		k.sfx.play("drawer_open", book.global_position, 0.05, -9.0)


func _opening() -> void:
	var w := smoothstep(0.0, OPEN, _st)
	_set_open(w)
	book.global_transform = _lap_xf(w, bell(_st, OPEN, 0.35))
	# rechts fasst er den Deckel und führt ihn hinüber, links nimmt er ihn an
	var rim := book.global_transform * (_left.transform * Vector3(-W * 0.97, -T * 0.4, H * 0.12))
	var give := smoothstep(0.55, 0.8, w)
	hand(1, rim.lerp(_read_grip(1), give) + _around(give))
	hand(0, (book.global_transform * Vector3(-0.01, -T * 0.6, H * 0.2)).lerp(_read_grip(0), give))
	look_to(book.global_transform * Vector3(0, 0, 0), 0.3)
	_head(Vector3(-0.1, 0, 0))
	if _st >= OPEN:
		_state = "read"
		_page_t = 0.0
		_said = {}
		_face("calm", 99.0)


func _reading(delta: float) -> void:
	_page_t += delta
	var xf := _lap_xf(1.0)
	if _show >= 0.0:
		_show_picture(delta, xf)
		return
	# das Buch atmet ein wenig mit
	xf.origin += Vector3.UP * sin(_page_t * 1.7) * 0.0025
	book.global_transform = xf
	if _flip >= 0.0:
		_turn_page(delta)
		return
	for i in 2:
		hand(i, _read_grip(i))
	var d: float = READ[_spread]
	match _spread:
		1: _surprise()
		2: _laugh()
		_: _follow_lines(_page_t / d)
	if _spread == 3:
		# „aha“
		var nod := smoothstep(d - 1.5, d - 1.3, _page_t)
		if nod > 0.0:
			_once("nod", func():
				_face("happy", 99.0)
				scout.bubble("heart", 1.5, 0.9, 0.8))
			_head(Vector3((0.14 - 0.2 * absf(sin((_page_t - d + 1.5) * 5.0))) * nod, 0, 0))
	if _page_t >= d:
		if _spread == 2 and _viewer() != Vector3.INF:
			_show = 0.0
			_from = book.global_transform
		else:
			_flip = 0.0


## Augen (und ein wenig der Kopf) die Zeilen entlang: drei links, drei rechts, am Zeilenende zurück.
func _follow_lines(q: float) -> void:
	var line := clampf(q, 0.0, 0.999) * 6.0
	var n := int(line)
	var u := line - n
	var x := lerpf(-0.42, 0.42, smoothstep(0.0, 0.82, u) - smoothstep(0.86, 1.0, u))
	var p := Vector3((-0.5 if n < 3 else 0.5) * W + x * W, 0.0, lerpf(-0.3, 0.25, (n % 3) / 2.0) * H)
	_look_in_book(p)


## Blick auf einen Punkt im Buch: die Augen wandern weit, der Kopf nur wenig.
func _look_in_book(p: Vector3) -> void:
	look_to(book.global_transform * Vector3(p.x * 2.2, p.y, p.z), 0.3)
	_head(Vector3(p.z * 0.5, p.x * 2.8, 0))


func _surprise() -> void:
	_look_in_book(Vector3(W * 0.5, 0, 0))
	var up := bell(_page_t, 1.5, 0.18)
	_once("oh", func():
		_face("wow", 1.5)
		scout.bubble("exclaim", 1.2, 0.9, 0.9)
		k.sfx.play("plop", book.global_position, 0.04)
		burst(book.global_transform * Vector3(W * 0.5, 0.03, 0), Color("6cc3ea"), {"amount": 9, "life": 0.8, "speed": 1.2, "size": 0.012, "radius": 0.05, "gravity": -3.0, "spread": 28.0,
			"dir": book.global_basis.y}))
	# erst zurückzucken, dann ganz nah heran
	_chest(Vector3(0.12 * bell(_page_t, 0.6, 0.12) - 0.06 * smoothstep(0.55, 0.95, _page_t), 0, 0))
	_head(Vector3(0.1 + 0.06 * up, 0, 0))
	if _page_t > 1.5:
		_once("grin", func(): _face("happy", 99.0))


func _laugh() -> void:
	_look_in_book(Vector3(0.0, 0, 0))
	if _page_t > 0.35:
		_once("ha", func(): _face("laugh", 99.0))
	var w := smoothstep(0.35, 0.55, _page_t)
	_chest(Vector3(0.05 + 0.05 * sin(_page_t * 17.0), 0, 0.02 * sin(_page_t * 8.5)) * w)
	_head(Vector3(0.14 + 0.05 * sin(_page_t * 17.0 - 0.8), 0, 0.09 * sin(_page_t * 5.0)) * w)


## Das Bild herzeigen: das Buch vom Schoß heben, umdrehen, stolz schauen, zurück.
func _show_picture(delta: float, rest: Transform3D) -> void:
	_show += delta
	var w := smoothstep(0.0, 0.6, _show) * (1.0 - smoothstep(SHOW - 0.6, SHOW, _show))
	var eyes := _viewer()
	if eyes != Vector3.INF:
		look_to(eyes, 0.3)
		var to := (npc["node"] as Node3D).global_transform.affine_inverse() * eyes
		_yaw = lerpf(_yaw, clampf(atan2(-to.x, -to.z), -0.5, 0.5), 1.0 - exp(-6.0 * delta))
	var goal := _show_xf()
	var xf := _turn(rest, goal, w)
	xf.origin += node_dir(Vector3(0, 0.5, -0.5)) * sin(w * PI) * 0.07
	if w >= 1.0:
		xf.origin += Vector3.UP * 0.012 * absf(sin((_show - 0.6) * 5.0)) * (1.0 - smoothstep(1.2, 1.8, _show))
	book.global_transform = xf
	# umgedreht liegt die linke Buchseite in der rechten Hand
	for i in 2:
		var flipped := xf * Vector3((W if i == 0 else -W) * 0.94, -T * 0.4, H * 0.27)
		var mid := body_point(Vector3(-0.12 if i == 0 else 0.12, 0.78, -0.33))
		var g := _read_grip(i).lerp(mid, smoothstep(0.1, 0.4, w)).lerp(flipped, smoothstep(0.6, 0.9, w))
		hand(i, g)
	if _show > 0.5:
		_once("proud", func():
			_face("proud", 99.0)
			k.sfx.play("emote", book.global_position, 0.05, -4.0))
	_head(Vector3(0, 0, 0.12 * sin(_show * 3.2)) * w)
	if _show >= SHOW:
		_show = -1.0
		_flip = 0.0


## Umblättern: rechts am Seitenrand anfassen, hinüberführen, loslassen – das Blatt fällt von selbst.
func _turn_page(delta: float) -> void:
	if _flip == 0.0:
		_uv("front", _spread * 2 + 1)
		_uv("back", (_spread + 1) % SPREADS * 2)
		_uv("r", (_spread + 1) % SPREADS * 2 + 1)
		_leaf.visible = true
		_face("calm", 99.0)
	var before := _flip
	_flip += delta / FLIP
	# zuerst greift die Hand hin, dann hebt sich das Blatt
	var f := clampf((_flip - 0.16) / 0.84, 0.0, 1.0)
	f = lerpf(f, smoothstep(0.0, 1.0, f), 0.8)
	if before < 0.3 and _flip >= 0.3:
		k.sfx.play("throw", book.global_position, 0.12, -9.0)
	book.global_transform = _lap_xf(1.0, bell(_flip, 1.0, 0.35))
	var tip := _pose_leaf(f)
	var g := smoothstep(0.0, 0.14, _flip) * (1.0 - smoothstep(0.5, 0.78, _flip))
	hand(1, _read_grip(1).lerp(book.global_transform * (tip + Vector3(0, 0.012, H * 0.2)), g) + (_around(g) if _flip > 0.4 else Vector3.ZERO))
	hand(0, _read_grip(0))
	_look_in_book(Vector3(lerpf(0.6, -0.5, smoothstep(0.1, 0.9, _flip)) * W, 0, 0))
	if _flip >= 1.0:
		_flip = -1.0
		_spread = (_spread + 1) % SPREADS
		_uv("l", _spread * 2)
		_leaf.visible = false
		_page_t = 0.0
		_said = {}


# ---------------------------------------------------------------- Haltungen des Buchs und Griffe

func node_dir(v: Vector3) -> Vector3:
	return (npc["node"] as Node3D).global_basis * v


## Zu, aufrecht an den Bauch gedrückt, der Vorderdeckel nach vorn (Rücken an seiner rechten Hand)
func _hug_xf() -> Transform3D:
	var cs := (scout.chest.get_child(0) as Node3D).global_transform
	var b := cs.basis.orthonormalized() * Basis(Vector3.RIGHT, 0.1)
	var y := 0.81
	var front := Scout.torso_r(y) * Scout.TORSO_DZ + T * 0.5 + 0.02
	return Transform3D(b * Basis(Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0)), cs * Vector3(W * 0.5, y, -front))


func _hug_grip(i: int) -> Vector3:
	return book.global_transform * Vector3(W + 0.012 if i == 0 else -0.012, 0.0, H * 0.2)


## Auf dem Schoß; zu liegt der Buchblock in der Mitte, offen der Falz. low = flacher gelegt (die untere Kante bleibt, wo sie ist),
## damit das Blatt beim Umblättern nicht an den Bauch stößt
func _lap_xf(w: float, low := 0.0) -> Transform3D:
	var n := (npc["node"] as Node3D).global_transform
	var tilt := TILT - 0.32 * low
	var edge := Vector3(0, sin(tilt) - sin(TILT), cos(TILT) - cos(tilt)) * H * 0.5
	return n * Transform3D(Basis(Vector3.RIGHT, tilt), LAP_AT + edge + Vector3(-W * 0.5 * (1.0 - w), 0, 0))


func _read_grip(i: int) -> Vector3:
	if _open < 0.5 and i == 0:
		return book.global_transform * Vector3(-0.01, -T * 0.4, H * 0.2)
	return book.global_transform * Vector3(-W * 0.98 if i == 0 else W * 0.98, -T * 0.55, H * 0.2)


## Umweg der rechten Hand zurück an den Rand: außen herum, nicht durch das Buch
func _around(w: float) -> Vector3:
	return book.global_basis * Vector3(0.09, 0.03, 0) * sin(clampf(w, 0.0, 1.0) * PI)


## Vor der Brust, die Seiten zu dem, der zuschaut
func _show_xf() -> Transform3D:
	var n := (npc["node"] as Node3D).global_transform
	return n * Transform3D(Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, 0.28) * Basis(Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0)),
		Vector3(0, 0.84, 0) + Vector3(0, 0, -0.36).rotated(Vector3.UP, _yaw))


## Dreht von a nach b (auch um 180°, wo interpolate_with keinen eindeutigen Weg hat)
static func _turn(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	var q := Quaternion((b.basis * a.basis.inverse()).orthonormalized())
	var angle := q.get_angle()
	var axis := q.get_axis() if angle > 0.001 else Vector3.UP
	return Transform3D(Basis(axis, angle * w) * a.basis, a.origin.lerp(b.origin, w))


## Augen der nächsten Person vor dem Sofa (INF = niemand da)
func _viewer() -> Vector3:
	var best := 4.5
	var eyes := Vector3.INF
	for who in [k.my_id] + k.peers.keys():
		var p: Vector3 = k._player_pos(who)
		var to := (npc["node"] as Node3D).global_transform.affine_inverse() * p
		var d := Vector2(to.x, to.z).length()
		if to.z < 0.1 and d < best and house.Rooms.room_at(p) == key:
			best = d
			eyes = p + Vector3(0, 1.45, 0)
	return eyes


# ---------------------------------------------------------------- Körper und Gesicht

const FACES := {
	"glad": {"eyes": "happy", "mouth": "open", "open": 0.6, "brow_r": 0.6, "blush": 0.5},
	"curious": {"eyes": "sclera", "mouth": "smile", "brow_r": 0.5},
	"calm": {"eyes": "sclera", "mouth": "smile", "lid": 0.12, "brow_r": 0.1},
	"wow": {"eyes": "wide", "mouth": "o", "brow_r": 1.0},
	"happy": {"eyes": "happy", "mouth": "grin", "brow_r": 0.4, "blush": 0.4},
	"laugh": {"eyes": "happy", "mouth": "open", "open": 0.9, "brow_r": 0.6, "blush": 0.6},
	"proud": {"eyes": "dot", "mouth": "grin", "brow_r": 0.6, "blush": 0.5},
}


func _face(what: String, seconds: float) -> void:
	face_for(FACES[what], seconds)


func _once(what: String, f: Callable) -> void:
	if not _said.has(what):
		_said[what] = true
		f.call()


## Zuschlag zur Haltung im Sitzen (npc_motion.gd legt sie jedes Bild neu an)
func _head(v: Vector3) -> void:
	if scout.body.has("head"):
		scout.body["head"] += v


func _chest(v: Vector3) -> void:
	if scout.body.has("chest"):
		scout.body["chest"] += v


# ---------------------------------------------------------------- Das Buch

## 0 = zu, 1 = aufgeschlagen
func _set_open(w: float) -> void:
	_open = w
	var a := PI * w
	_left.rotation.z = a - PI
	# der Rücken liegt immer außen über dem Knick
	var mid := a * 0.5
	var out := Vector3(-cos(mid), -sin(mid), 0)
	_spine.position = out * (T * 0.5 * sin(mid) + 0.001)
	_spine.rotation.z = mid


func _uv(what: String, i: int) -> void:
	(_mats[what] as StandardMaterial3D).uv1_offset = Vector3((i % 4) * 0.25, (i / 4) * 0.5, 0)


## Höhe der Seite über dem Falz (s = 0 innen … 1 Rand): innen in den Falz hinein, dann eine flache Wölbung
static func _page_y(s: float) -> float:
	return T * 0.5 * (0.13 * sin(PI * pow(s, 0.65)) - 0.42 * exp(-s * 15.0) - 0.03 * s)


## Blatt beim Umblättern: f = 0 liegt rechts, 1 links. Zuerst eilt der Rand voraus (die Hand zieht), dann bleibt er zurück.
## Ergebnis: Mitte des Blattrands (Buchkoordinaten)
func _pose_leaf(f: float) -> Vector3:
	var before := 0.0
	var at := Vector3(0, _page_y(0.0) + 0.002, 0)
	for i in BONES:
		var u := (i + 0.5) / BONES
		var a := lerpf(_slopes[i], PI - _slopes[i], f) + sin(TAU * f) * (u - 0.5) * 0.85
		_leaf.set_bone_pose_rotation(i, Quaternion(Vector3(0, 0, 1), a - before))
		before = a
		at += Vector3(cos(a), sin(a), 0) * _lens[i]
	return at


func _build() -> void:
	for i in BONES:
		var a := Vector2(PW * i / BONES, _page_y(float(i) / BONES))
		var b := Vector2(PW * (i + 1) / BONES, _page_y(float(i + 1) / BONES))
		_slopes.append((b - a).angle())
		_lens.append(a.distance_to(b))
	if _made.is_empty():
		_made = {"r": _half(1.0), "l": _half(-1.0), "page_r": _page(1.0), "page_l": _page(-1.0), "spine": _spine_mesh(), "leaf": _leaf_sheet()}
	var tex: Texture2D = load(TEX)
	for what in ["l", "r", "front", "back"]:
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex
		m.roughness = 0.85
		m.metallic_specular = 0.2
		m.uv1_scale = Vector3(0.25, 0.5, 1)
		_mats[what] = m
	book = Node3D.new()
	add_child(book)
	_part(book, _made["r"])
	_part(book, _made["page_r"], _mats["r"])
	_left = Node3D.new()
	book.add_child(_left)
	_part(_left, _made["l"])
	_part(_left, _made["page_l"], _mats["l"])
	_spine = _part(book, _made["spine"])
	_leaf = Skeleton3D.new()
	book.add_child(_leaf)
	for i in BONES:
		_leaf.add_bone("b%d" % i)
		if i > 0:
			_leaf.set_bone_parent(i, i - 1)
		_leaf.set_bone_rest(i, Transform3D(Basis(), Vector3(_lens[i - 1] if i > 0 else 0.0, 0.0 if i > 0 else _page_y(0.0) + 0.002, 0)))
		_leaf.reset_bone_pose(i)
	_leaf_mesh = MeshInstance3D.new()
	_leaf_mesh.mesh = _made["leaf"]
	_leaf_mesh.skin = _leaf.create_skin_from_rest_transforms()
	_leaf_mesh.custom_aabb = AABB(Vector3(-W, -W, -H), Vector3(W, W, H) * 2.0)
	_leaf_mesh.set_surface_override_material(0, _mats["front"])
	_leaf_mesh.set_surface_override_material(1, _mats["back"])
	_leaf.add_child(_leaf_mesh)
	_leaf_mesh.skeleton = NodePath("..")
	_leaf.visible = false
	_uv("l", 0)
	_uv("r", 1)
	_pose_leaf(0.0)
	_set_open(0.0)
	book.visible = false


static func _part(parent: Node3D, mesh: Mesh, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material if material != null else Items.Shapes.material(0.6)
	parent.add_child(mi)
	return mi


## Viereck mit Farbe, nach außen gedreht (n)
static func _quad(st: SurfaceTool, p: Array, n: Vector3, c: Color) -> void:
	var turned: bool = ((p[1] - p[0]).cross(p[2] - p[0]) + (p[2] - p[0]).cross(p[3] - p[0])).dot(n) > 0.0
	for i in ([0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]):
		st.set_color(c)
		st.set_normal(n)
		st.add_vertex(p[i])


static func _box(st: SurfaceTool, a: Vector3, b: Vector3, c: Color) -> void:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	for axis in 3:
		for side in 2:
			var n := Vector3.ZERO
			n[axis] = 1.0 if side == 1 else -1.0
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var p := []
			for q in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var x := Vector3.ZERO
				x[axis] = hi[axis] if side == 1 else lo[axis]
				x[u] = hi[u] if q[0] == 1 else lo[u]
				x[v] = hi[v] if q[1] == 1 else lo[v]
				p.append(x)
			_quad(st, p, n, c)


## Deckel und halber Buchblock (ohne die oberste Seite), aufgeschlagen; sx = 1 rechts, −1 links
static func _half(sx: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := -T * 0.5
	_box(st, Vector3(0, low, -H * 0.5), Vector3(W * sx, low + CT, H * 0.5), COVER)
	low += CT
	var steps := 12
	for i in steps:
		var a := float(i) / steps
		var b := float(i + 1) / steps
		for z in [-1.0, 1.0]:
			_quad(st, [Vector3(a * PW * sx, low, z * PH * 0.5), Vector3(b * PW * sx, low, z * PH * 0.5), Vector3(b * PW * sx, _page_y(b), z * PH * 0.5),
				Vector3(a * PW * sx, _page_y(a), z * PH * 0.5)], Vector3(0, 0, z), EDGE)
	# Schnittkante: feine Lagen
	var layers := 6
	for i in layers:
		var y0 := lerpf(low, _page_y(1.0), float(i) / layers)
		var y1 := lerpf(low, _page_y(1.0), float(i + 1) / layers)
		_quad(st, [Vector3(PW * sx, y0, -PH * 0.5), Vector3(PW * sx, y0, PH * 0.5), Vector3(PW * sx, y1, PH * 0.5), Vector3(PW * sx, y1, -PH * 0.5)],
			Vector3(sx, 0, 0), EDGE if i % 2 == 0 else EDGE.darkened(0.08))
	return st.commit()


## Runder Rücken über beide Deckel
static func _spine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 8
	var at := func(i: int) -> Vector3:
		var a := PI * (float(i) / steps - 0.5)
		return Vector3(-ROUND * cos(a), T * 0.5 * sin(a), 0)
	var far := Vector3(0, 0, H * 0.5)
	for i in steps:
		var a: Vector3 = at.call(i)
		var b: Vector3 = at.call(i + 1)
		var p := [a - far, b - far, b + far, a + far]
		var na := Vector3(a.x / (ROUND * ROUND), a.y / (T * T * 0.25), 0).normalized()
		var nb := Vector3(b.x / (ROUND * ROUND), b.y / (T * T * 0.25), 0).normalized()
		var n := [na, nb, nb, na]
		var turned: bool = (p[1] - p[0]).cross(p[2] - p[0]).dot(na + nb) > 0.0
		for j in ([0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]):
			st.set_color(COVER)
			st.set_normal(n[j])
			st.add_vertex(p[j])
		for z in [-1.0, 1.0]:
			_quad(st, [a + far * z, b + far * z, Vector3(0, b.y, 0) + far * z, Vector3(0, a.y, 0) + far * z], Vector3(0, 0, z), COVER)
	return st.commit()


## Oberste Seite mit Bild
static func _page(sx: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 16
	var row := []
	for i in steps + 1:
		var s := float(i) / steps
		var d := (_page_y(minf(s + 0.01, 1.0)) - _page_y(maxf(s - 0.01, 0.0))) / ((minf(s + 0.01, 1.0) - maxf(s - 0.01, 0.0)) * PW)
		row.append([Vector3(s * PW * sx, _page_y(s), 0), Vector3(-d * sx, 1, 0).normalized(), s if sx > 0.0 else 1.0 - s])
	for i in steps:
		var a: Array = row[i]
		var b: Array = row[i + 1]
		if sx < 0.0:
			a = row[i + 1]
			b = row[i]
		_strip(st, a, b, true)
	return st.commit()


## Streifen zwischen zwei Spalten [Ort, Normale, u]; a liegt links von b, up = von oben zu sehen
static func _strip(st: SurfaceTool, a: Array, b: Array, up: bool, extra := Callable()) -> void:
	var c := [[a, -1.0], [b, -1.0], [b, 1.0], [a, 1.0]]
	for i in ([0, 1, 2, 0, 2, 3] if up else [0, 2, 1, 0, 3, 2]):
		var q: Array = c[i][0]
		var z: float = c[i][1]
		var u: float = q[2]
		if extra.is_valid():
			extra.call(st, q)
		st.set_normal(q[1])
		st.set_uv(Vector2(lerpf(0.004, 0.996, u), lerpf(0.004, 0.996, z * 0.5 + 0.5)))
		st.add_vertex(q[0] + Vector3(0, 0, z * PH * 0.5))


## Das bewegliche Blatt: flach, an BONES Knochen; Fläche 0 = Vorderseite, 1 = Rückseite
func _leaf_sheet() -> ArrayMesh:
	var cols := []
	var x := 0.0
	for i in BONES:
		cols.append([x, [maxi(i - 1, 0), i]])
		cols.append([x + _lens[i] * 0.5, [i, i]])
		x += _lens[i]
	cols.append([x, [BONES - 1, BONES - 1]])
	var bones := func(st: SurfaceTool, q: Array) -> void:
		st.set_bones(PackedInt32Array([q[3][0], q[3][1], 0, 0]))
		st.set_weights(PackedFloat32Array([0.5, 0.5, 0, 0]))
	var mesh: ArrayMesh = null
	for side in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in cols.size() - 1:
			var two := []
			for c in [cols[i], cols[i + 1]]:
				var s: float = c[0] / x
				two.append([Vector3(c[0], _page_y(0.0) + 0.002, 0), Vector3(0, 1 if side == 0 else -1, 0), s if side == 0 else 1.0 - s, c[1]])
			_strip(st, two[0], two[1], side == 0, bones)
		mesh = st.commit(mesh)
	return mesh


# ---------------------------------------------------------------- Aufräumen

## Der Auftrag ist vorbei: das Buch klappt zu und fliegt ins Regal zurück (für sich, der nächste Auftrag läuft schon).
func _fly_home() -> void:
	var shelf := k.source_looks.get("vivlio") as Node3D
	if shelf == null:
		return
	_leaf.visible = false
	var b := book
	var left := _left
	var spine := _spine
	var from := b.global_transform
	remove_child(b)
	room.add_child(b)
	b.global_transform = from
	var open := _open
	var to := shelf.global_transform.orthonormalized() * Transform3D(Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0)), Vector3(0, H * 0.5, W * 0.5))
	var tw := b.create_tween()
	tw.tween_method(func(w: float):
		var a := PI * open * (1.0 - smoothstep(0.0, 0.45, w))
		left.rotation.z = a - PI
		var mid := a * 0.5
		spine.position = Vector3(-cos(mid), -sin(mid), 0) * (T * 0.5 * sin(mid) + 0.001)
		spine.rotation.z = mid
		var e := smoothstep(0.1, 1.0, w)
		b.global_transform = from.interpolate_with(to, e)
		b.global_position += Vector3.UP * sin(e * PI) * 0.35, 0.0, 1.0, 0.75)
	tw.tween_callback(b.queue_free)
