extends Node3D
## Der offene Kleiderschrank in den Aufträgen, in denen sich Ελένη umzieht (bedroom_dress, bedroom_change): drei bunte Kleider an einer
## Stange, der Schlafanzug gefaltet auf dem Brett, schwere Türen. Der Auftrag hängt ihn an sich (add_child, dann setup), ruft
## jedes Bild tick() und zum Schluss put_back(). Was sie anhat, hängt nicht zugleich im Schrank: wearing(). Nur fürs Auge und die
## Klickflächen; Türzustand und Dinge gehören wie immer house.gd.

const Rooms := preload("res://scripts/rooms.gd")
const Items := preload("res://scripts/items.gd")
const Ing := preload("res://scripts/ingredients.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")
const MissionFx := preload("res://scripts/missions/mission_fx.gd")

const WARD := Vector3(-1.05, 0, -3.62)
const IDS := ["roucha_kokkina", "roucha_prasina", "roucha_kitrina"]
## Stange im mittleren Fach, Abstand der Bügel, Größe der Kleider darin, Brett für den Schlafanzug
const RAIL := Vector3(-1.05, 1.585, -3.58)
const PITCH := 0.262
const SMALL := 0.655
const SHELF := Vector3(-1.05, 0.353, -3.56)
const DOOR := 1.9

static var _made := {}

var house: Node3D
var k: Node3D
var room: Node3D
var key := ""
var worn := 0               # Rooms.WEAR: was sie anhat
var hung := {}              # id -> {"arm" (Bügel mit Kleid), "cloth", "a", "v", "size"}
var _case: Node3D
var _keep := {}             # id -> Platz von Ding und Klickfläche vorher
var _door := [0.0, 0.0]
var _door_v := [0.0, 0.0]
var _door_is := -1
var _door_t := 9.0
var _draft := false
var _hint := 0.6
var _hint_i := 0
var _star: Mesh


func setup(house_in: Node3D, k_in: Node3D, room_in: Node3D, key_in: String, worn_in: int) -> void:
	house = house_in
	k = k_in
	room = room_in
	key = key_in
	worn = worn_in
	_star = star_mesh(0.04)
	_door_is = int(house.state[key]["wardrobe"])
	for i in 2:
		_door[i] = absf(_leaf(i).rotation.y)
	_build_case()
	places()


## Wo ein Kleid (cloth) auf seinem Bügel hängt (Weltkoordinaten)
func place_of(id: String) -> Transform3D:
	var turn := (hung[id]["arm"] as Node3D).get_child(0) as Node3D
	return turn.global_transform * Transform3D(Basis(), Vector3(0, -0.16, 0))


func is_open() -> bool:
	return _door_is == 1


func wearing(v: int) -> void:
	worn = v
	places()


func _build_case() -> void:
	_case = Node3D.new()
	add_child(_case)
	# helle Rückwand: davor leuchten die Farben
	Items.box(_case, Vector3(0.8, 0.6, 0.012), Vector3(RAIL.x, 1.335, -3.845), Color(0.95, 0.96, 1.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rail := Items.mesh(_case, Mesh3.tube([Vector3(-0.41, 0, 0), Vector3(0, 0, 0), Vector3(0.41, 0, 0)], 0.013, 10), RAIL, Color(0.8, 0.84, 0.88))
	rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in IDS.size():
		var id: String = IDS[i]
		var arm := Node3D.new()
		_case.add_child(arm)
		arm.position = RAIL + Vector3((i - 1) * PITCH, 0, 0)
		var turn := Node3D.new()
		turn.rotation.y = PI - 0.42
		turn.scale = Vector3.ONE * SMALL
		arm.add_child(turn)
		_hanger(turn)
		var dress := cloth(id)
		dress.position.y = -0.16
		turn.add_child(dress)
		for m in arm.find_children("*", "GeometryInstance3D", true, false):
			(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hung[id] = {"arm": arm, "cloth": dress, "a": 0.0, "v": 0.0, "size": 1.0, "pop": 0.0}


## Bügel: Haken und ein Bogen über die Schultern. Ursprung = Stange.
func _hanger(parent: Node3D) -> void:
	var c := Color(0.99, 0.97, 0.92)
	var hook := []
	for j in 9:
		var a := lerpf(-0.6, PI, j / 8.0)
		hook.append(Vector3(cos(a) * 0.03, sin(a) * 0.03 + 0.0, 0))
	hook.append(Vector3(-0.03, -0.03, 0))
	hook.append(Vector3(0, -0.07, 0))
	hook.append(Vector3(0, -0.15, 0))
	Items.mesh(parent, Mesh3.tube(hook, 0.009, 6), Vector3.ZERO, Color(0.8, 0.84, 0.88))
	Items.mesh(parent, Mesh3.tube([Vector3(-0.2, -0.235, 0), Vector3(-0.1, -0.175, 0), Vector3(0, -0.145, 0), Vector3(0.1, -0.175, 0), Vector3(0.2, -0.235, 0)], 0.02, 8), Vector3.ZERO, c)


## Ein Kleid; die Formen entstehen nur beim ersten Mal (danach fängt der Auftrag ohne Ruckeln an)
static func cloth(id: String) -> Node3D:
	if not _made.has(id):
		var first := _outfit(Ing.ITEMS[id]["color"])
		var list := []
		for m in first.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.mesh == null:
				continue
			var xf := mi.transform
			var up := mi.get_parent()
			while up != first:
				xf = (up as Node3D).transform * xf
				up = up.get_parent()
			list.append([mi.mesh, mi.material_override, xf])
		_made[id] = list
		first.free()
	var n := Node3D.new()
	for part in _made[id]:
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.material_override = part[1]
		mi.transform = part[2]
		n.add_child(mi)
	return n


## Das Kleid, wie sie es nachher trägt (dieselben Formen wie an der Figur, flacher). Ursprung = Halsausschnitt, vorn = −z, volle Größe.
static func _outfit(c: Color) -> Node3D:
	var n := Node3D.new()
	var flat := Node3D.new()
	flat.scale = Vector3(1, 1, 0.62)
	flat.position.y = -1.05
	n.add_child(flat)
	var prof := [Vector2(0.0, 0.64), Vector2(0.17, 0.642)]
	for i in 19:
		var y := lerpf(0.645, 1.047, i / 18.0)
		prof.append(Vector2(Scout.torso_r(y), y))
	prof.append(Vector2(0.0, 1.048))
	Items.mesh(flat, Mesh3.lathe(prof, 28, Scout.TORSO_DZ), Vector3.ZERO, c)
	var collar := []
	for i in 21:
		collar.append(Scout.torso_point(1.03, TAU * i / 20.0, 0.004)[0])
	var trim := c.darkened(0.12) if c.get_luminance() > 0.5 else c.lightened(0.18)
	Items.mesh(flat, Mesh3.tube(collar, 0.022, 8, [], 1.0, false), Vector3.ZERO, trim)
	for side: int in [-1, 1]:
		var cp: Array = Scout.torso_point(1.0, 0.2 * side, 0.014)
		var f := Scout._frame(cp[0], cp[1]).rotated_local(Vector3(0, 0, 1), -0.55 * side)
		Items.mesh(flat, Mesh3.blob(Vector3(0.05, 0.075, 0.01), 2.6, 6, 12, f.translated_local(Vector3(0, -0.035, 0))), Vector3.ZERO, trim)
		# Ärmel und Hosenbeine
		var sleeve := Items.mesh(flat, Mesh3.lathe([Vector2(0.0, -0.13), Vector2(0.072, -0.136), Vector2(0.09, -0.128), Vector2(0.088, -0.09), Vector2(0.086, -0.04), Vector2(0.078, 0.03), Vector2(0.05, 0.078),
			Vector2(0.0, 0.085)], 16), Vector3(0.2 * side, 0.955, 0), c)
		sleeve.rotation.z = 0.16 * side
		Items.mesh(flat, Mesh3.lathe([Vector2(0.0, 0.335), Vector2(0.088, 0.336), Vector2(0.1, 0.35), Vector2(0.104, 0.5), Vector2(0.1, 0.68)], 16), Vector3(0.1 * side, 0, 0), c.darkened(0.12))
		var strap := []
		for q in [Vector2(0.42, 0.97), Vector2(0.55, 1.02), Vector2(1.2, 1.045)]:
			strap.append(Scout.torso_point(q.y, q.x * side, 0.03)[0])
		Items.mesh(flat, Mesh3.tube(strap, 0.014, 6), Vector3.ZERO, c.lightened(0.16))
	# Latz und Rock liegen vorn darauf
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var rows := [[0.97, 0.45], [0.9, 0.55], [0.82, 0.62], [0.74, 1.15], [0.665, 1.2], [0.6, 1.15], [0.52, 1.05]]
	for row in rows:
		for j in 9:
			var th: float = lerpf(-row[1], row[1], j / 8.0)
			var p: Vector3 = Scout.torso_point(row[0], th, 0.026)[0] if row[0] >= 0.7 else Vector3(0.24 * sin(th), row[0], -0.24 * cos(th) * (Scout.TORSO_DZ + 0.04))
			verts.append(p)
			norms.append(Vector3(p.x, 0, p.z).normalized())
	var bib := Items.mesh(flat, Mesh3.grid(verts, norms, rows.size(), 9), Vector3.ZERO, c.lightened(0.16))
	(bib.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	Items.bake(n)
	return n


## Kleiner Stern, der immer zur Kamera zeigt
static func star_mesh(r: float) -> Mesh:
	var m := ScoutFaceFx.flat(ScoutFaceFx.star_pts(r, r * 0.45, 5), 0.0) as ArrayMesh
	var sm := Items.mat(Color("ffd96b"))
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.billboard_keep_scale = true
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, sm)
	return m


func _leaf(i: int) -> Node3D:
	return room._parts["leaves"][i]


func _leaf_dir(i: int) -> float:
	return -1.0 if str(_leaf(i).name).contains("Left") else 1.0


## Kleider hängen, der Schlafanzug liegt unten; was sie anhat, ist nicht da. Gemerkt wird, wie es vorher war.
func places() -> void:
	for id in IDS + ["pitzames"]:
		var look: Node3D = k.source_looks[id]
		var body: StaticBody3D = k.sources[id]
		var shape := body.get_children().filter(func(c): return c is CollisionShape3D)[0] as CollisionShape3D
		if not _keep.has(id):
			_keep[id] = [look.position, body.position, (shape.shape as BoxShape3D).size]
		var gone: bool = id == Rooms.WEAR[worn]
		if id == "pitzames":
			look.position = SHELF
			body.position = SHELF + Vector3(0, 0.06, 0)
			(shape.shape as BoxShape3D).size = Vector3(0.4, 0.16, 0.36)
			show_kids(look, not gone)
		else:
			show_kids(look, false)
			body.position = RAIL + Vector3((IDS.find(id) - 1) * PITCH, -0.3, 0.06)
			(shape.shape as BoxShape3D).size = Vector3(PITCH - 0.01, 0.5, 0.26)
		if gone:
			# nicht nur unsichtbar: auch nicht anzuklicken
			body.position.y = -30.0


static func show_kids(n: Node3D, on: bool) -> void:
	for c in n.get_children():
		if c is Node3D:
			(c as Node3D).visible = on


## Jedes Bild: Türen, schaukelnde Kleider. flying = was gerade durch die Luft fliegt, hint = der Reihe nach „nimm mich!“
func tick(delta: float, flying := "", hint := false) -> void:
	var v := int(house.state[key]["wardrobe"])
	if v != _door_is:
		_door_is = v
		_door_t = 0.0
		for i in 2:
			var tw = room._tw.get("leaf%d" % i)
			if tw != null and (tw as Tween).is_valid():
				(tw as Tween).kill()
			_door[i] = absf(_leaf(i).rotation.y)
			_door_v[i] = 0.0
	_door_t += delta
	if _door_t < 2.5:
		# schwere Türen: kommen langsam in Fahrt, schwingen etwas über und pendeln aus; zu: schlagen leicht an
		for i in 2:
			if _door_t < i * 0.07:
				continue
			for n in 3:
				var h := delta / 3.0
				_door_v[i] += ((DOOR * v - _door[i]) * (46.0 if v == 1 else 60.0) - _door_v[i] * (6.6 if v == 1 else 9.0)) * h
				_door[i] += _door_v[i] * h
				if _door[i] < 0.0:
					_door[i] = 0.0
					_door_v[i] *= -0.22
			_leaf(i).rotation.y = _door[i] * _leaf_dir(i)
		if v == 1 and _door_t > 0.24 and not _draft:
			_draft = true
			# der Luftzug lässt die Kleider schaukeln
			for i in IDS.size():
				hung[IDS[i]]["v"] += [2.6, -1.9, 2.3][i]
			(get_parent() as MissionFx).burst(room.to_global(RAIL + Vector3(0, -0.2, 0.25)), Color.WHITE, {"mesh": _star, "amount": 7, "life": 0.9, "speed": 0.7, "spread": 80.0, "gravity": -0.6, "radius": 0.28})
	if v == 0:
		_draft = false
	# sanfter Hinweis: eins nach dem anderen schaukelt und wird kurz größer
	if v == 1 and hint and _door_t > 1.3:
		_hint -= delta
		if _hint <= 0.0:
			_hint = 0.85
			_hint_i = (_hint_i + 1) % IDS.size()
			if IDS[_hint_i] == Rooms.WEAR[worn]:
				_hint_i = (_hint_i + 1) % IDS.size()
			hung[IDS[_hint_i]]["v"] += 1.5 if _hint_i % 2 else -1.5
			hung[IDS[_hint_i]]["pop"] = 1.0
	for i in IDS.size():
		var id: String = IDS[i]
		var h: Dictionary = hung[id]
		var there: bool = (k.source_looks[id] as Node3D).visible and id != Rooms.WEAR[worn] and id != flying
		var goal := 1.0 if there else 0.0
		if h["size"] != goal:
			if h["size"] == 1.0 and not there:
				h["v"] += 3.4
			h["size"] = move_toward(h["size"], goal, delta * 8.0)
			(h["cloth"] as Node3D).visible = h["size"] > 0.02
			(h["cloth"] as Node3D).scale = Vector3(lerpf(0.6, 1.0, h["size"]), maxf(h["size"], 0.02), lerpf(0.6, 1.0, h["size"]))
		# Pendel am Haken
		h["v"] += (-h["a"] * 46.0 - h["v"] * 2.3) * delta
		h["a"] = clampf(h["a"] + h["v"] * delta, -0.5, 0.5)
		h["pop"] = maxf(h["pop"] - delta * 1.8, 0.0)
		var arm := h["arm"] as Node3D
		arm.rotation = Vector3(0, h["a"] * 0.5, h["a"] * 0.55)
		arm.position.z = RAIL.z + 0.05 * sin(h["pop"] * PI)
		arm.scale = Vector3.ONE * (1.0 + 0.09 * sin(h["pop"] * PI))
	_case.visible = _door[0] > 0.01 or _door[1] > 0.01


## Zum Schluss: Dinge, Klickflächen und Türen wieder, wie sie ohne den Auftrag wären.
func put_back() -> void:
	for id in _keep:
		var body: StaticBody3D = k.sources[id]
		(k.source_looks[id] as Node3D).position = _keep[id][0]
		body.position = _keep[id][1]
		for c in body.get_children():
			if c is CollisionShape3D:
				((c as CollisionShape3D).shape as BoxShape3D).size = _keep[id][2]
		show_kids(k.source_looks[id], true)
	if _case.visible and (room as Node3D).visible:
		# der Schrank steht offen: die Kleider schrumpfen vom Bügel, die gefalteten wachsen auf den Brettern
		remove_child(_case)
		room.add_child(_case)
		var tw := _case.create_tween().set_parallel()
		for id in IDS:
			tw.tween_property(hung[id]["arm"], "scale", Vector3.ONE * 0.01, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(_case.queue_free)
		for id in _keep:
			var look := k.source_looks[id] as Node3D
			look.scale = Vector3.ONE * 0.01
			look.create_tween().tween_property(look, "scale", Vector3.ONE, 0.3).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in 2:
		room._ease("leaf%d" % i, _leaf(i), "rotation:y", DOOR * _leaf_dir(i) * int(house.state[key]["wardrobe"]), 0.4)
