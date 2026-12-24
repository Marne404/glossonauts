extends Node3D
## Gießen (Öl, Essig, Soße) in Schüssel, Pfanne oder Blech. Jedes Gerät spielt es selbst ab, ausgelöst vom Ereignis
## „giessen“ (kitchen.gd _pour/_event); so sitzt der Strahl überall genau an der Öffnung. Nur beim Host ist `arrive` gesetzt
## (Zutat ist angekommen), und nur er räumt die Flasche am Ende weg.
##
## Ablauf: hinüberheben, aus dem Handgelenk kippen, fließen (Öl läuft in der Pfanne auseinander, Soße legt sich als Spirale,
## auf dem Salat bleiben Öltropfen), zurückkippen mit letzten Tropfen, zurück in die Hand, wegstellen.
## Wer schon das Nächste genommen hat oder weggegangen ist, dessen Flasche stellt sich gleich allein weg.

const Items := preload("res://scripts/items.gd")
const Shapes := preload("res://scripts/shapes.gd")
const World := preload("res://scripts/world.gd")
const Dish := preload("res://scripts/dish.gd")

## Zeiten in Sekunden ab dem Klick
const LIFT := 0.5
const FLOW := 0.56
const STOP := 1.5
## Die Soße braucht am Ende noch einen Moment, bis die Spirale zusammenläuft
const STOP_SAUCE := 1.38
const ARRIVE := 1.65
const BACK := 1.52
const IN_HAND := 1.98
const HOME := 2.5
## So hoch steht die Öffnung über dem, worauf es fließt
const HEIGHT := 0.19
## Eine Figur hat kurze Arme: tiefer gießen, etwas langsamer hinüberheben (sie muss erst herantreten)
const HEIGHT_PEER := 0.15
const LIFT_PEER := 0.6
## … und nie weiter weg halten, als ihr Arm (mit Vorbeugen) reicht; der Strahl fließt dann im Bogen hinüber
const ARM_PEER := 0.47
## So lange fällt es etwa: ab dann kreist der Strahl
const FALL := 0.17
## Windungen der Soßenspirale
const TURNS := 1.3
const SPEED := 0.3
const G := 9.8
## Weiter weg lässt die Hand los
const REACH := 2.1

const LOOK := {
	"ladi": {"color": Color(0.98, 0.76, 0.1), "film": Dish.OIL, "r": 0.0098, "lip": 0.6},
	"ksidi": {"color": Color(0.5, 0.07, 0.13), "film": Color(0.5, 0.07, 0.13, 0.65), "r": 0.0085, "lip": 0.6},
	"saltsa": {"color": Color("d02a11"), "film": Color("d02a11"), "r": 0.0125, "lip": 0.85},
}

static var _tube: ArrayMesh
static var _disc: ArrayMesh
static var _blob: ArrayMesh
static var _ball: SphereMesh
static var _mats := []      # gerade unbenutzte Materialien [Strahl, Fläche]
static var _plain := {}     # Zutat -> Material der Tropfen und Kleckse
static var _tops := {}      # Zutat -> Halbmesser der Öffnung

var k: Node3D
var arrive := Callable()

var _who := 0
var _uid := 0
var _id := ""
var _it: Dictionary
var _node: Node3D
var _look: Dictionary
var _t := 0.0
var _kind := "dish"         # dish, tigani, tapsi
var _vessel: Node3D         # Pfanne oder Blech (null: Schüssel auf dem Tisch)
var _spot := Vector3.ZERO   # Ort des Gefäßes beim Beginn
var _lean := Vector3.ZERO   # dorthin neigt sich die Flasche
var _q0 := Quaternion()
var _upright := Quaternion()
var _g0 := Vector3.ZERO     # Griffpunkt beim Beginn
var _grip := Vector3.ZERO   # Griffpunkt und Öffnung in der Flasche
var _mouth := Vector3.ZERO
var _kept := Vector3.INF    # Griffpunkt, solange die Figur da war
var _hold := {}             # Griff der Hand (bei einer Figur rutscht sie beim Gießen ans untere Ende der Flasche)
var _fall := 0.2            # so lange fällt ein Tropfen
var _until := STOP          # so lange soll es fließen
var _stop := STOP           # … und so lange fließt es (kürzer, wenn etwas dazwischenkommt)
var _from := Transform3D()  # Lage beim Zurückgehen und beim Wegstellen
var _leg := 0               # 0 gießen, 1 zurück in die Hand, 2 wegstellen, 3 fertig (nur noch die Flüssigkeit)
var _leg_t := 0.0
var _landing := Vector3.ZERO
var _last := Vector3.ZERO   # Öffnung, als der Strahl abriss
var _cut_v := Vector3.ZERO
var _arrived := false
var _recipe := 0
var _fade := 0.0            # > 0: das Gericht gibt es nicht mehr (anderes Rezept, von vorn), das Verschüttete vergeht
var _sounded := false

var _pair: Array
var _stream: MeshInstance3D
var _film: MeshInstance3D
var _lid: MeshInstance3D
var _blobs: Array[MeshInstance3D] = []
var _drips: Array[MeshInstance3D] = []
var _drip_from: Array[Vector3] = [Vector3.INF, Vector3.INF, Vector3.INF]


static func start(kitchen: Node3D, who: int, uid: int, at: Vector3) -> Node3D:
	if not kitchen.items.has(uid) or not LOOK.has(kitchen.items[uid]["id"]):
		return null
	var fx: Node3D = new()
	fx.k = kitchen
	fx._begin(who, uid, at)
	kitchen.add_child(fx)
	return fx


## Beim Laden einmal unter dem Tisch zeichnen: dann sind die Shader fertig, und beim ersten Gießen stockt nichts.
static func warm(kitchen: Node3D) -> void:
	_build()
	var pair := _materials()
	var root := Node3D.new()
	root.position = World.TABLE_POS + Vector3(0, 0.3, 0)
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = _tube if i == 0 else _disc
		mi.material_override = pair[i]
		mi.scale = Vector3.ONE * 0.001
		mi.custom_aabb = AABB(Vector3.ONE * -900.0, Vector3.ONE * 1800.0)
		root.add_child(mi)
	kitchen.add_child(root)
	kitchen.get_tree().create_timer(1.0).timeout.connect(func():
		_mats.append(pair)
		if is_instance_valid(root):
			root.queue_free())


# ---------------------------------------------------------------- Aufbau

func _begin(who: int, uid: int, at: Vector3) -> void:
	_build()
	_who = who
	_uid = uid
	_it = k.items[uid]
	_id = _it["id"]
	_node = _it["node"]
	_look = LOOK[_id]
	_it["led"] = true
	_recipe = k.recipe_i
	# auch bei Mitspielenden gleich losgelassen: der Zustand vom Host kommt erst einen Moment später
	_it["holder"] = 0
	_it["busy"] = true
	_node.collision_layer = 0
	_spot = at
	var best := 0.12
	for v in k.items:
		var it: Dictionary = k.items[v]
		if it["id"] in ["tigani", "tapsi"] and (it["node"] as Node3D).global_position.distance_to(at) < best:
			best = (it["node"] as Node3D).global_position.distance_to(at)
			_vessel = it["node"]
			_kind = it["id"]
	if _vessel:
		_spot = _vessel.global_position
	if _kind == "tapsi":
		_until = STOP_SAUCE
	_stop = _until
	# Aus dem Handgelenk nach innen und ein Stück nach vorn. Eine Figur hat kurze Arme: sie kippt von sich weg,
	# dann bleibt der Griff nah bei ihr.
	var fwd: Vector3 = (_spot - k._player_pos(who)) * Vector3(1, 0, 1)
	fwd = fwd.normalized() if fwd.length() > 0.05 else Vector3.FORWARD
	var left := Vector3.UP.cross(fwd)
	_lean = (left * 0.9 + fwd * 0.42 if who == k.my_id else left * 0.3 + fwd * 0.95).normalized()
	_q0 = _node.global_basis.get_rotation_quaternion()
	var z := _q0 * Vector3.BACK
	_upright = Quaternion(Vector3.UP, atan2(z.x, z.z))
	var g: Dictionary = k.holding._grip(_it)
	_grip = g["at"]
	_g0 = _node.global_transform * _grip
	var top := _top()
	_mouth = Vector3(0, float(_it["h"]), 0) + _upright.inverse() * _lean * top * float(_look["lip"])
	_hold = g.duplicate()
	k.holding.guide_item(who, uid, IN_HAND + 0.12, {"grip": _hold, "step": maxf(0.33, _spot.distance_to(k._player_pos(who) + Vector3(0, _spot.y, 0)) - 0.82)})
	_pair = _materials()
	_stream = _part(self, _tube, _pair[0])
	_stream.custom_aabb = AABB(Vector3(-0.5, -0.7, -0.5), Vector3(1, 1, 1))
	_stream.visible = false
	(_pair[0] as ShaderMaterial).set_shader_parameter("color", _look["color"])
	(_pair[0] as ShaderMaterial).set_shader_parameter("radius", _look["r"])
	# Die Modelle haben Deckel und Korken: beim Kippen schaut an der Öffnung die Flüssigkeit heraus
	_lid = _part(_node, _disc, _drop_mat())
	_lid.position = Vector3(0, float(_it["h"]) + 0.0006, 0)
	_lid.scale = Vector3.ONE * 0.001
	for i in 3:
		var d := _part(self, _ball, _drop_mat())
		d.visible = false
		_drips.append(d)
	if _vessel:
		var pan := _kind == "tigani"
		_film = _part(_vessel, _disc, _pair[1])
		_film.position.y = 0.0184 if pan else 0.0215
		_film.scale = Vector3.ONE * (0.096 if pan else 0.112)
		_film.visible = false
		var m: ShaderMaterial = _pair[1]
		m.set_shader_parameter("color", Dish.PAN_OIL if pan and _id == "ladi" else _look["film"])
		m.set_shader_parameter("spiral", 0.0 if pan else 1.0)
		m.set_shader_parameter("grow", 0.0)
		m.set_shader_parameter("bump", 0.012 if pan else 0.03)
		m.set_shader_parameter("start", _angle0())
		m.set_shader_parameter("turns", TURNS)
		m.set_shader_parameter("gloss", 0.55 if pan else 0.3)
	else:
		var y := _dish_y()
		for i in 8:
			# dieselben Stellen wie in dish.gd (_drizzle), dort liegen sie nachher
			var a := i * 0.898 + 0.3
			var r := 0.0 if i == 7 else 0.082 + 0.012 * sin(i * 2.0)
			var b := _part(self, _blob, _drop_mat(true))
			b.position = World.BOWL_POS + Vector3(cos(a) * r * Dish.FILL, y.x if i == 7 else y.y, sin(a) * r * Dish.FILL)
			b.scale = Vector3.ONE * 0.001
			b.visible = false
			_blobs.append(b)


func _part(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _build() -> void:
	if _tube:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEG := 10
	const ROWS := 22
	for j in ROWS + 1:
		for i in SEG:
			var a := TAU * i / SEG
			st.set_normal(Vector3(cos(a), 0, sin(a)))
			st.add_vertex(Vector3(cos(a), float(j) / ROWS, sin(a)))
	for j in ROWS:
		for i in SEG:
			var a := j * SEG + i
			var b := j * SEG + (i + 1) % SEG
			for n in [a, b, a + SEG, b, b + SEG, a + SEG]:
				st.add_index(n)
	_tube = st.commit()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	st.add_vertex(Vector3.ZERO)
	for i in 32:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(cos(TAU * i / 32), 0, sin(TAU * i / 32)) * 1.04)
	for i in 32:
		for n in [0, i + 1, (i + 1) % 32 + 1]:
			st.add_index(n)
	_disc = st.commit()
	var b := Shapes.Build.new()
	var c := Color.WHITE
	b.lathe([[1.0, 0.0, c], [0.9, 0.0012, c], [0.6, 0.002, c], [0.0, 0.0022, c]], 24, Transform3D(), func(t): return Shapes._splash(t, 1.0, 0.16))
	_blob = b.done()
	_ball = SphereMesh.new()
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 10
	_ball.rings = 6


static func _materials() -> Array:
	if not _mats.is_empty():
		return _mats.pop_back()
	var pair := []
	for path in ["res://shaders/pour_stream.gdshader", "res://shaders/pour_film.gdshader"]:
		var m := ShaderMaterial.new()
		m.shader = load(path)
		pair.append(m)
	return pair


func _drop_mat(film := false) -> StandardMaterial3D:
	var key := _id + ("|" if film else "")
	if not _plain.has(key):
		var m := Items.mat(_look["film" if film else "color"])
		m.roughness = 0.08 if film else 0.2
		m.metallic_specular = 0.8 if film else 0.45
		_plain[key] = m
	return _plain[key]


## Halbmesser der Öffnung: die breiteste Stelle ganz oben am Modell
func _top() -> float:
	if not _tops.has(_id):
		var r := 0.0
		var y: float = float(_it["h"]) * 0.985
		for n in (_it["visual"] as Node3D).find_children("*", "MeshInstance3D", true, false) + [_it["visual"]]:
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			var xf: Transform3D = _node.global_transform.affine_inverse() * mi.global_transform
			for s in mi.mesh.get_surface_count():
				for p: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					p = xf * p / float(_it.get("vs", 1.0))
					if p.y > y:
						r = maxf(r, Vector2(p.x, p.z).length())
		_tops[_id] = clampf(r, 0.008, 0.06)
	return _tops[_id]


## Höhe des Inhalts der Schüssel über BOWL_POS: Mitte und Rand (wie in dish.gd)
func _dish_y() -> Vector2:
	if k.done.has("feta"):
		return Vector2(0.088, 0.064) * Dish.FILL + Vector2(-0.03, -0.03)
	return Vector2(0.03, 0.03)


func _angle0() -> float:
	return atan2(_lean.z, _lean.x)


# ---------------------------------------------------------------- Ablauf

func _process(delta: float) -> void:
	_t += delta
	if _leg < 3 and (not k.items.has(_uid) or k.items[_uid]["node"] != _node or not is_instance_valid(_node)):
		# von vorn, Rezept oder Raum gewechselt: die Flasche ist weg, der Strahl reißt ab
		arrive = Callable()
		_arrived = true
		_stop_flow()
		_leg = 3
		_leg_t = 0.0
		_fade = maxf(_fade, 0.001)
	if k.recipe_i != _recipe:
		_stop_flow()
		_fade = maxf(_fade, 0.001)
	if _fade > 0.0:
		_fade = minf(_fade + delta / 0.25, 1.0)
	if _leg == 2 and _leg_t > 0.1 or k._player_pos(_who).distance_to(_spot * Vector3(1, 0, 1)) > REACH:
		_let_go()
	if _vessel != null and not is_instance_valid(_vessel):
		_vessel = null
		_film = null
		_stop_flow()
	match _leg:
		0:
			_pour_pose()
			if _t >= BACK:
				_from = _node.global_transform
				_leg = 1 if _hand_free() else 2
				_leg_t = 0.0
		1:
			_leg_t += delta
			_to_hand(_leg_t / (IN_HAND - BACK))
		2:
			_leg_t += delta
			_put_away(_leg_t / (HOME - IN_HAND))
		3:
			_leg_t += delta
			if _leg_t > 0.6:
				queue_free()
	if _who != k.my_id:
		_grip = (k.holding._grip(_it)["at"] as Vector3) * lerpf(1.0, 0.15, _ease(_t / LIFT) * (1.0 - _ease(inverse_lerp(BACK, BACK + 0.25, _t)))) if _leg < 2 else _grip
		_hold["at"] = _grip
	_flow()
	if not _arrived and _t >= ARRIVE:
		_arrived = true
		if arrive.is_valid():
			arrive.call()


## Hinüberheben und kippen: Die Hand trägt die Flasche neben das Gefäß, die Öffnung kommt aus dem Handgelenk herunter.
func _pour_pose() -> void:
	# erst ein wenig zurück (Schwung holen), dann über den Punkt, an dem es fließt, und langsam weiter, weil die Flasche leerer wird
	var tilt := -0.12 * sin(clampf(_t / 0.22, 0.0, 1.0) * PI)
	tilt += 1.72 * _ease(inverse_lerp(0.14, FLOW + 0.06, _t)) + (0.3 if _who == k.my_id else 0.1) * clampf(inverse_lerp(FLOW, _until, _t), 0.0, 1.0)
	var lift := LIFT if _who == k.my_id else LIFT_PEER
	var base := _q0.slerp(_upright, _ease(_t / lift))
	var axis := Vector3.UP.cross(_lean).normalized()
	var q := Quaternion(axis, tilt) * base
	var hold := Quaternion(axis, maxf(tilt, 1.66)) * base
	var goal := _mouth_goal() - hold * (_mouth - _grip)
	var e := _ease(_t / lift)
	var g := _g0.lerp(goal, e) + Vector3(0, sin(e * PI) * 0.05, 0)
	if k.peers.has(_who):
		# herantreten für den Ort, an dem gegossen wird, nicht nur bis zur Flasche in der Hand
		var gd: Dictionary = k.holding.guides.get("%d:1" % _who, {})
		if not gd.is_empty() and gd["node"] == _node:
			gd["aim"] = goal
		var shoulder: Vector3 = k.holding._shoulder(_who)
		g = shoulder + (g - shoulder).limit_length(ARM_PEER)
		_kept = g
	elif _who != k.my_id and _kept.is_finite():
		# die Figur ist mitten im Gießen gegangen: die Flasche bleibt, wo sie war
		g = _kept
	_node.global_transform = Transform3D(Basis(q), g - q * _grip)


## Wo die Öffnung gerade stehen soll: so, dass der Strahl dort ankommt, wo _path() es will.
func _mouth_goal() -> Vector3:
	var c := _centre()
	var h := HEIGHT if _who == k.my_id else HEIGHT_PEER
	var v := _lean * SPEED * 0.95
	var down := SPEED * 0.3
	_fall = (-down + sqrt(down * down + 2.0 * G * h)) / G
	var p := _path(_t)
	return Vector3(c.x, _ground(p.length()) + h, c.z) - v * _fall * (0.25 if _kind == "dish" else 1.0) \
		+ Vector3(p.x, 0, p.y) / _swing()


## Kreist die Hand, schwingt der Strahl weiter aus als die Öffnung.
func _swing() -> float:
	return 1.0 + 0.5 * _spin() * _spin() * _fall * _fall


func _spin() -> float:
	return {"dish": 10.0, "tigani": 5.0, "tapsi": TAU * TURNS / (STOP_SAUCE - FLOW - FALL)}[_kind]


## Weg des Auftreffpunkts um die Mitte (x, z)
func _path(t: float) -> Vector2:
	var u := clampf(inverse_lerp(FLOW + FALL, _until, t), 0.0, 1.0)
	var r := 0.0
	match _kind:
		"tapsi":
			r = 0.112 * 0.76 * sqrt(u) if u > 0.02 else 0.112 * 0.76 * u * 7.07
		"tigani":
			r = 0.018 * smoothstep(0.0, 0.3, u)
		_:
			r = 0.082 * smoothstep(0.28, 0.52, u)
	return Vector2.from_angle(_angle0() + _spin() * u * (_until - FLOW - FALL)) * r


func _centre() -> Vector3:
	if _vessel == null:
		return World.BOWL_POS
	# Trägt jemand die Pfanne weg, geht die Hand nicht hinterher
	return _vessel.global_position if _vessel.global_position.distance_to(_spot) < 0.1 else _spot


func _ground(r: float) -> float:
	if _vessel == null:
		var y := _dish_y()
		return World.BOWL_POS.y + lerpf(y.x, y.y, smoothstep(0.03, 0.07, r))
	return _centre().y + (0.0182 if _kind == "tigani" else 0.0215)


func _to_hand(u: float) -> void:
	if not _hand_free():
		_from = _node.global_transform
		_leg = 2
		_leg_t = 0.0
		return
	var goal: Transform3D = k.holding.hold_xf(_who, k.holding._grip(_it))
	var e := _ease(u)
	# erst aufrichten, dann holen
	var q := _from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), _ease(u * 1.35))
	var g := (_from * _grip).lerp(goal * _grip, e) + Vector3(0, sin(e * PI) * 0.05, 0)
	_node.global_transform = Transform3D(Basis(q), g - q * _grip)
	if u >= 1.0:
		_from = _node.global_transform
		_leg = 2
		_leg_t = 0.0


func _put_away(u: float) -> void:
	var home := _from.origin
	if k.sources.has(_id):
		home = (k.sources[_id] as Node3D).global_position - Vector3(0, float(_it["h"]) * 0.5, 0)
	var e := _ease(u)
	_node.global_transform = Transform3D(Basis(_from.basis.get_rotation_quaternion().slerp(_upright, _ease(u * 1.5))),
		_from.origin.lerp(home, e) + Vector3(0, sin(e * PI) * 0.2, 0))
	if u >= 1.0:
		_leg = 3
		_leg_t = 0.0
		if k.online_role != "client":
			k._remove_item(_uid)
		elif is_instance_valid(_it["visual"]):
			(_it["visual"] as Node3D).visible = false


## Kann die Flasche noch einmal zurück in die Hand?
func _hand_free() -> bool:
	return (_who == k.my_id or k.peers.has(_who)) and k.held_by(_who) == 0 \
		and k._player_pos(_who).distance_to(_spot * Vector3(1, 0, 1)) < REACH


func _let_go() -> void:
	var gd: Dictionary = k.holding.guides.get("%d:1" % _who, {})
	if not gd.is_empty() and gd["node"] == _node:
		k.holding.guides.erase("%d:1" % _who)


# ---------------------------------------------------------------- Flüssigkeit

func _stop_flow() -> void:
	_stop = minf(_stop, maxf(_t, 0.0))


func _flow() -> void:
	var on := _t >= FLOW and _t < _stop
	if _vessel != null and _vessel.global_position.distance_to(_spot) > 0.12:
		_stop_flow()
	if _leg < 3 and is_instance_valid(_lid):
		_lid.scale = Vector3.ONE * maxf(_top() * 0.86 * _ease(inverse_lerp(0.2, 0.42, _t)) * (1.0 - _ease(inverse_lerp(1.8, 2.0, _t))), 0.0001)
	var m: ShaderMaterial = _pair[0]
	if on:
		_last = _node.global_transform * _mouth
		if not _sounded:
			_sounded = true
			k.sfx.play("pour", _last)
	var since := _t - _stop
	_stream.visible = _t > FLOW and _stop > FLOW and since < _fall
	if _stream.visible:
		_stream.global_position = _last
		var p := _path(minf(_t, _stop))
		var w := _spin()
		var acc := Vector3(0, -G, 0) + Vector3(p.x, 0, p.y) / _swing() * w * w
		# wann er unten ist: aus der echten Höhe der Öffnung
		var h := maxf(_last.y - _ground(p.length()), 0.02)
		if on:
			_cut_v.y = -SPEED * 0.3
			_fall = (_cut_v.y + sqrt(_cut_v.y * _cut_v.y + 2.0 * G * h)) / G
			# so schnell nach vorn, dass es dort landet, wo es hin soll
			var c := _centre()
			var v := Vector3(c.x + p.x - _last.x, 0, c.z + p.y - _last.z) / _fall - Vector3(acc.x, 0, acc.z) * 0.5 * _fall
			v = v.limit_length(1.3)
			_cut_v = Vector3(v.x, _cut_v.y, v.z)
		var head := minf(_t - FLOW, _fall)
		m.set_shader_parameter("v0", _cut_v)
		m.set_shader_parameter("acc", acc)
		m.set_shader_parameter("a0", clampf(since, 0.0, _fall))
		m.set_shader_parameter("a1", head)
		m.set_shader_parameter("landed", smoothstep(0.0, 0.05, _t - FLOW - _fall))
		m.set_shader_parameter("time", _t)
		_landing = _last + _cut_v * _fall + acc * 0.5 * _fall * _fall
	_spread()
	_drip()
	# das Wort steht genau dort, wo der Strahl ist
	if _vessel == null:
		_word(1.0 - _ease(inverse_lerp(0.2, FLOW, _t)) * (1.0 - _ease(inverse_lerp(ARRIVE, IN_HAND, _t))))


func _word(alpha: float) -> void:
	if is_instance_valid(k.world) and is_instance_valid(k.world.dish_label):
		var l: Label3D = k.world.dish_label
		l.modulate.a = alpha
		l.outline_modulate.a = alpha


## Was unten ankommt, breitet sich aus. Sobald die Zutat im Gericht zu sehen ist (dish.gd), verschwindet es.
func _spread() -> void:
	var u := clampf((_t - FLOW - _fall) / (ARRIVE - FLOW - _fall), 0.0, 1.0)
	if _stop < _until:
		u = minf(u, clampf((_stop - FLOW) / (ARRIVE - FLOW - _fall), 0.0, 1.0))
	var there: bool = _fade >= 1.0 or _in_dish() or _t > ARRIVE + 1.0 or (_leg == 3 and _leg_t > 0.5)
	if _film != null and is_instance_valid(_film):
		_film.visible = u > 0.0 and not there
		if _film.visible:
			var m: ShaderMaterial = _pair[1]
			var at := _film.to_local(_landing)
			m.set_shader_parameter("grow", clampf(inverse_lerp(FLOW + FALL, _until, _t if _stop == _until else minf(_t, _stop)), 0.0, 1.45) if _kind == "tapsi" else sqrt(u) * (1.0 - _fade))
			if _t < _stop + _fall:
				m.set_shader_parameter("drop", Vector2(at.x, at.z))
			m.set_shader_parameter("ripple", smoothstep(0.0, 0.1, u) * (1.0 - smoothstep(STOP, STOP + 0.4, _t)))
			m.set_shader_parameter("time", _t)
	for i in _blobs.size():
		# jeder Klecks entsteht, wenn der Strahl über ihn hinweggeht
		var b := _blobs[i]
		var born := 0.0
		if i < 7:
			var turn := _spin() * (STOP - FLOW - FALL)
			born = fposmod(i * 0.898 + 0.3 - _angle0(), TAU) / turn
			if born < 0.3:
				born += TAU / turn
		var s := _ease((u - minf(born, 0.88)) / 0.12) * (1.0 - _fade)
		b.visible = s > 0.0 and not there
		if b.visible:
			var size := 0.03 if i == 7 else 0.017 + 0.004 * sin(i * 1.7)
			b.scale = Vector3(size * 1.25, 1.0 + 1.5 * sin(s * PI), size) * Vector3(s, 1, s) * Dish.FILL


func _in_dish() -> bool:
	if _vessel == null:
		return k.done.has(_id)
	for v in k.items:
		if k.items[v]["node"] == _vessel:
			return k.items[v]["in"].has(_id)
	return true


## Die letzten Tropfen, während die Flasche sich wieder aufrichtet
func _drip() -> void:
	for i in 3:
		var d := _drips[i]
		var age := _t - _stop - 0.06 - 0.1 * i
		if age < 0.0 or _leg == 3 or _stop < _until:
			d.visible = false
			continue
		if not _drip_from[i].is_finite():
			_drip_from[i] = _node.global_transform * _mouth
		var y := _drip_from[i].y - 0.5 * G * age * age
		var floor_y := _ground(0.05)
		d.visible = y > floor_y
		if d.visible:
			var r := float(_look["r"]) * (0.62 - 0.12 * i)
			d.scale = Vector3(r, r * (1.0 + minf(age * 4.0, 0.7)), r)
			d.global_position = Vector3(_drip_from[i].x, y, _drip_from[i].z)


func _exit_tree() -> void:
	if _vessel == null and is_instance_valid(k):
		_word(1.0)
	if not _pair.is_empty():
		_mats.append(_pair)
		_pair = []
	for n in [_film, _lid]:
		if is_instance_valid(n):
			n.queue_free()


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
