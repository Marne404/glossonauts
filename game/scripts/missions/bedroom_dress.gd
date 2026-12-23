extends "res://scripts/missions/mission_fx.gd"
## «Θέλω να ντυθώ.» – Ελένη steht im Schlafanzug da und zeigt zum Schrank. Die Türen schwingen schwer auf, darin hängen drei bunte
## Kleider an der Stange und schaukeln der Reihe nach (nimm mich!). Übergeben: Das Kleid fliegt ihr entgegen, ein weicher Wirbel aus
## Stoffwölkchen deckt den Wechsel zu, sie dreht sich heraus, schaut an sich herunter, macht eine Pirouette und den Daumen hoch.
## Der Schlafanzug fliegt gefaltet in den Schrank zurück.
##
## Was sie trägt, hängt nicht zugleich im Schrank (_worn). house.gd zieht sie an, sobald der Schritt gilt; npc["worn"] steht dann schon
## auf dem neuen Wert, deshalb bleibt sie bis zum Wechsel in der Wolke im Schlafanzug. end() stellt den echten Stand her.

const Rooms := preload("res://scripts/rooms.gd")
const WARD := Vector3(-1.05, 0, -3.62)
const IDS := ["roucha_kokkina", "roucha_prasina", "roucha_kitrina"]
## Stange im mittleren Fach, Abstand der Bügel, Größe der Kleider darin, Brett für den Schlafanzug
const RAIL := Vector3(-1.05, 1.585, -3.58)
const PITCH := 0.262
const SMALL := 0.655
const HOOK := 1.21
const SHELF := Vector3(-1.05, 0.353, -3.56)
const DOOR := 1.9

## Zeiten des Umziehens (s ab dem Losfliegen)
const HOLD := 0.42          # so weit, bis der Host sagt: angezogen
const CLOUD := [0.36, 0.62, 1.12, 1.5]
const SWAP := 0.8
const OUT := 1.0            # der Schlafanzug fliegt heraus
const TADA := 1.4
const DOWN := [1.75, 3.15]
const TWIRL := 3.3
const THUMBS := 4.35
const FREE := 6.3
const PUFFS := 32

static var _made := {}

var _hung := {}             # id -> {"arm" (Bügel mit Kleid), "cloth", "a", "v", "size"}
var _case: Node3D
var _keep := {}             # id -> Platz von Ding und Klickfläche vorher
var _worn := 0
var _door := [0.0, 0.0]
var _door_v := [0.0, 0.0]
var _door_is := -1
var _door_t := 9.0
var _draft := false
var _hint := 0.6
var _hint_i := 0
var _pick := 0

var _yaw := 0.0
var _yaw_v := 0.0
var _hp := [Vector3(-0.2, 0.7, -0.1), Vector3(0.2, 0.7, -0.1)]
var _hw := [0.0, 0.0]
var _open := [false, false]
var _wish_t := 0.0
var _glad := -1.0

var _s := -1.0              # Zeit des Umziehens (-1 = noch nicht)
var _v := 0
var _id := ""
var _swapped := false
var _said := {}
var _from := Vector3.ZERO
var _dress: Node3D          # das große fliegende Kleid
var _dresses := {}
var _cloud: MultiMeshInstance3D
var _puff := []
var _ribbon: Node3D
var _ribbon_mat: StandardMaterial3D
var _pyjama: Node3D
var _aside := Vector3.ZERO
var _star: Mesh


func begin() -> void:
	quiet()
	_yaw = npc["node"].rotation.y
	_worn = int(house.state[key]["wear"])
	_door_is = int(house.state[key]["wardrobe"])
	for i in 2:
		_door[i] = absf(_leaf(i).rotation.y)
	_build_case()
	_build_show()
	_places()


# ---------------------------------------------------------------- Bauen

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
		var cloth := _cloth(id)
		cloth.position.y = -0.16
		turn.add_child(cloth)
		for m in arm.find_children("*", "GeometryInstance3D", true, false):
			(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hung[id] = {"arm": arm, "cloth": cloth, "a": 0.0, "v": 0.0, "size": 1.0, "pop": 0.0}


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
static func _cloth(id: String) -> Node3D:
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


func _build_show() -> void:
	_cloud = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 16
	ball.rings = 9
	var bm := Items.mat(Color.WHITE)
	bm.vertex_color_use_as_albedo = true
	bm.vertex_color_is_srgb = true
	bm.roughness = 0.95
	bm.emission_enabled = true
	bm.emission = Color(1, 1, 1)
	bm.emission_energy_multiplier = 0.2
	ball.material = bm
	mm.mesh = ball
	mm.instance_count = PUFFS
	_cloud.multimesh = mm
	_cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud.visible = false
	_cloud.custom_aabb = AABB(Vector3(-1, -0.2, -1), Vector3(2, 2, 2))
	add_child(_cloud)
	for i in PUFFS:
		# vier Kränze übereinander, von unten nach oben
		var ring := i / 8
		_puff.append({"a": TAU * (i % 8) / 8.0 + ring * 0.4, "y": [0.14, 0.42, 0.7, 0.94][ring], "r": [0.31, 0.33, 0.29, 0.2][ring],
			"size": [0.17, 0.185, 0.175, 0.145][ring] * (1.0 + 0.22 * sin(i * 2.4)), "late": ring * 0.05})
	_ribbon = Node3D.new()
	_ribbon.visible = false
	add_child(_ribbon)
	_ribbon_mat = Items.mat(Color.WHITE)
	for i in 3:
		var pts := []
		var ups := []
		var fat := []
		for j in 25:
			var u := j / 24.0
			var a := TAU * (u * 0.8 + i / 3.0)
			var out := Vector3(sin(a), 0, -cos(a))
			pts.append(out * lerpf(0.56, 0.44, u) + Vector3(0, lerpf(0.12, 1.0, u) + 0.04 * sin(u * 9.0), 0))
			ups.append(out)
			fat.append(0.085 * sin(PI * clampf(u, 0.04, 0.96)) + 0.004)
		var band := Items.mesh(_ribbon, Mesh3.tube(pts, fat, 8, ups, 0.2), Vector3.ZERO, Color.WHITE)
		band.material_override = _ribbon_mat
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for id in IDS:
		_dresses[id] = _cloth(id)
		_dresses[id].visible = false
		add_child(_dresses[id])
	_pyjama = Items.visual("pitzames", false)
	_pyjama.visible = false
	add_child(_pyjama)
	_star = _star_mesh(0.04)


## Kleiner Stern, der immer zur Kamera zeigt
static func _star_mesh(r: float) -> Mesh:
	var m := ScoutFaceFx.flat(ScoutFaceFx.star_pts(r, r * 0.45, 5), 0.0) as ArrayMesh
	var sm := Items.mat(Color("ffd96b"))
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.billboard_keep_scale = true
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, sm)
	return m


# ---------------------------------------------------------------- Schrank

func _leaf(i: int) -> Node3D:
	return room._parts["leaves"][i]


func _leaf_dir(i: int) -> float:
	return -1.0 if str(_leaf(i).name).contains("Left") else 1.0


## Kleider hängen, der Schlafanzug liegt unten; was sie anhat, ist nicht da. Gemerkt wird, wie es vorher war.
func _places() -> void:
	for id in IDS + ["pitzames"]:
		var look: Node3D = k.source_looks[id]
		var body: StaticBody3D = k.sources[id]
		var shape := body.get_children().filter(func(c): return c is CollisionShape3D)[0] as CollisionShape3D
		if not _keep.has(id):
			_keep[id] = [look.position, body.position, (shape.shape as BoxShape3D).size]
		var gone: bool = id == Rooms.WEAR[_worn]
		if id == "pitzames":
			look.position = SHELF
			body.position = SHELF + Vector3(0, 0.06, 0)
			(shape.shape as BoxShape3D).size = Vector3(0.4, 0.16, 0.36)
			_show_kids(look, not gone)
		else:
			_show_kids(look, false)
			body.position = RAIL + Vector3((IDS.find(id) - 1) * PITCH, -0.3, 0.06)
			(shape.shape as BoxShape3D).size = Vector3(PITCH - 0.01, 0.5, 0.26)
		if gone:
			# nicht nur unsichtbar: auch nicht anzuklicken
			body.position.y = -30.0


func _show_kids(n: Node3D, on: bool) -> void:
	for c in n.get_children():
		if c is Node3D:
			(c as Node3D).visible = on


func _wardrobe_tick(delta: float) -> void:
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
				_hung[IDS[i]]["v"] += [2.6, -1.9, 2.3][i]
			burst(room.to_global(RAIL + Vector3(0, -0.2, 0.25)), Color.WHITE, {"mesh": _star, "amount": 7, "life": 0.9, "speed": 0.7, "spread": 80.0, "gravity": -0.6, "radius": 0.28})
	if v == 0:
		_draft = false
	# sanfter Hinweis: eins nach dem anderen schaukelt und wird kurz größer
	if v == 1 and _s < 0.0 and house._current_step(key) == 1 and _door_t > 1.3:
		_hint -= delta
		if _hint <= 0.0:
			_hint = 0.85
			_hint_i = (_hint_i + 1) % IDS.size()
			_hung[IDS[_hint_i]]["v"] += 1.5 if _hint_i % 2 else -1.5
			_hung[IDS[_hint_i]]["pop"] = 1.0
	for i in IDS.size():
		var id: String = IDS[i]
		var h: Dictionary = _hung[id]
		var there: bool = (k.source_looks[id] as Node3D).visible and id != Rooms.WEAR[_worn] and not (_s >= 0.0 and id == _id)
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


func _once(what: String, when: bool) -> bool:
	if when and not _said.has(what):
		_said[what] = true
		return true
	return false


# ---------------------------------------------------------------- Ablauf

func step_done(i: int, _who: int, _item: String) -> void:
	if t < 0.3:
		return
	match i:
		0:
			_glad = 0.0
		2:
			# Übergabe, ohne dass der Flug zu sehen war (Aussetzer): trotzdem zeigen
			if _s < 0.0 and (room as Node3D).visible:
				_start(Rooms.WEAR[int(house.state[key]["wear"])], at_scout(Vector3(0, 0.95, -0.9)))


func tick(delta: float) -> void:
	for i in 2:
		_hw[i] = 0.0
		_open[i] = false
	_wardrobe_tick(delta)
	if _s < 0.0:
		_watch()
	if _s >= 0.0:
		_change(delta)
	elif house.finished[key]:
		_s = FREE
		_worn = int(house.state[key]["wear"])
		_places()
	elif settled() and posture() == "stand":
		_wait(delta)
	else:
		_turn(INF, delta)


## Fliegt gerade ein Kleid zu ihr?
func _watch() -> void:
	if house._current_step(key) != 2:
		return
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		if it["busy"] and it["holder"] == 0 and it["id"] in IDS:
			_start(it["id"], (it["node"] as Node3D).global_position)
			return


func _start(id: String, from: Vector3) -> void:
	_s = 0.0
	_id = id
	_v = Rooms.WEAR.find(id)
	_from = from
	_swapped = false
	_said = {}
	npc["worn"] = _v
	house.fx_hides[id] = true
	_dress = _dresses[id]
	_dress.visible = true
	var c: Color = Ing.ITEMS[id]["color"]
	_ribbon_mat.albedo_color = c
	for i in PUFFS:
		_cloud.multimesh.set_instance_color(i, c.lightened([0.86, 0.93, 0.78][i % 3]))
	k.sfx.play("throw", from)


## Doch nicht (die Übergabe kam nie an): alles wie vorher
func _cancel() -> void:
	house.fx_hides.erase(_id)
	_dress.visible = false
	_cloud.visible = false
	_ribbon.visible = false
	_s = -1.0
	_wear(int(house.state[key]["wear"]))


func _wear(v: int) -> void:
	npc["worn"] = -1
	house._dress(v)
	_worn = v


# ---------------------------------------------------------------- Ελένη wartet

## Ort der nächsten Person im Raum (Augen, Weltpunkt) oder INF
func _you() -> Vector3:
	var best := INF
	var out := Vector3.INF
	var me: Vector3 = (npc["node"] as Node3D).position
	for p: Vector3 in npc["motion"]._people():
		var d := Vector2(p.x - me.x, p.z - me.z).length()
		if d < best:
			best = d
			out = room.to_global(p + Vector3(0, 1.45, 0))
	return out


func _yaw_to(p: Vector3) -> float:
	var d: Vector3 = p - (npc["node"] as Node3D).global_position
	return atan2(-d.x, -d.z)


func _wait(delta: float) -> void:
	_wish_t += delta
	var you := _you()
	var yours: float = _yaw_to(you) if you != Vector3.INF else (npc["node"] as Node3D).rotation.y
	var ward := room.to_global(WARD + Vector3(0, 1.25, 0.3))
	var step: int = house._current_step(key)
	# zum Schrank: nur so weit gedreht, dass man ihr Gesicht noch sieht
	var off := angle_difference(yours, _yaw_to(ward))
	var half := yours + signf(off) * clampf(absf(off) - 1.0, 0.0, 0.6)
	var side := 0 if off > 0.0 else 1
	var bob := absf(sin(_wish_t * 5.2))
	if _glad >= 0.0:
		# der Schrank ist offen: kleiner Hüpfer und in die Hände klatschen
		_glad += delta
		_turn(half, delta)
		look_to(ward, 0.2)
		_hop((_glad - 0.12) / 0.36, 0.13)
		var c := 0.5 + 0.5 * sin(_glad * 17.0)
		for i in 2:
			_reach(i, Vector3(0.035 + c * 0.09, 0.98, -0.33), smoothstep(0.05, 0.2, _glad) * (1.0 - smoothstep(1.15, 1.4, _glad)))
		face_for({"eyes": "star" if _glad > 0.25 else "wide", "mouth": "grin" if _glad > 0.25 else "o", "brow_r": 0.8, "blush": 0.5}, 0.1)
		if _glad > 1.4:
			_glad = -1.0
			_wish_t = 0.0
		return
	var held := _held_dress()
	if step == 2 and held != Vector3.INF:
		# gleich gehört es mir: beide Arme danach ausstrecken, auf den Zehen wippen
		_turn(_yaw_to(held), delta)
		look_to(held, 0.2)
		var near := 1.0 - smoothstep(1.6, 3.4, held.distance_to(at_scout(Vector3(0, 0.9, 0))))
		for i in 2:
			_reach(i, Vector3(0.2, 0.97 + 0.03 * sin(_wish_t * 10.0 + i * 1.6), lerpf(-0.24, -0.38, near)), 1.0, true)
		face_for({"eyes": "sclera", "mouth": "grin", "brow_r": 0.7, "blush": 0.4, "lid": 0.0}, 0.1)
		return
	if step >= 1 and _door_is == 1:
		# welches nur? Finger am Kinn, der Blick wandert von Kleid zu Kleid, dann zu dir
		_turn(half, delta)
		var c := fmod(_wish_t, 5.4)
		_pick = int(c / 1.1)
		if _pick < 3:
			look_to((_hung[IDS[_pick]]["arm"] as Node3D).global_position - Vector3(0, 0.25, 0), 0.2)
			face_for({"eyes": "sclera", "mouth": "o" if fmod(c, 1.1) < 0.35 else "smile", "brow_r": 0.5, "lid": 0.0}, 0.1)
		else:
			if you != Vector3.INF:
				look_to(you, 0.2)
			face_for({"eyes": "happy" if c > 4.4 else "sclera", "mouth": "smile", "brow_r": 0.4, "blush": 0.35}, 0.1)
		_reach(1, Vector3(0.06, 1.06, -0.33), 1.0 - smoothstep(3.5, 3.9, c) + smoothstep(5.1, 5.4, c))
		_reach(0, Vector3(0.0, 0.83, -0.27), 1.0 - smoothstep(3.5, 3.9, c) + smoothstep(5.1, 5.4, c))
		return
	# der Wunsch: dich ansehen, dann zum Schrank drehen und hinzeigen, erwartungsvoll zurückschauen
	var c := fmod(_wish_t, 6.4)
	if c > 1.5 and c < 3.9:
		_turn(half, delta)
		# erst hinschauen, dann mit dem Kopf zurück zu dir, der Arm bleibt draußen
		var w := smoothstep(1.75, 2.0, c) * (1.0 - smoothstep(3.55, 3.85, c))
		if c < 2.9 or you == Vector3.INF:
			look_to(_beside(ward, 0.55), 0.2)
		else:
			look_to(you, 0.2)
		_point(side, _beside(ward, 1.25) + Vector3(0, 0.05 + 0.14 * sin((c - 1.9) * 9.0), 0), w)
		face_for({"eyes": "sclera", "mouth": "o" if c < 2.4 else "smile", "brow_r": 0.6, "lid": 0.0}, 0.1)
	else:
		_turn(yours, delta)
		if you != Vector3.INF:
			look_to(you, 0.2)
		# Hände vor der Brust gefaltet: bitte!
		var w := smoothstep(4.2, 4.5, c) * (1.0 - smoothstep(6.0, 6.3, c)) if c > 3.0 else 0.0
		for i in 2:
			_reach(i, Vector3(0.035, 0.93 + 0.02 * bob, -0.31), w)
		face_for({"eyes": "sclera", "mouth": "smile", "brow_r": 0.5, "brow_a": -0.35 * w, "blush": 0.35 * w, "lid": 0.0}, 0.1)


## Wo ist das Kleid, das gerade jemand für sie trägt?
func _held_dress() -> Vector3:
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		if it["holder"] != 0 and it["id"] in IDS:
			return (it["node"] as Node3D).global_position
	return Vector3.INF


# ---------------------------------------------------------------- Umziehen

func _change(delta: float) -> void:
	var before := _s
	_s += delta
	if _s > HOLD and not _swapped and int(house.state[key]["wear"]) != _v:
		_said["wait"] = float(_said.get("wait", 0.0)) + delta
		_s = HOLD
		if _said["wait"] > 1.5:
			_cancel()
			return
	var feet: Vector3 = (npc["node"] as Node3D).global_position
	var you := _you()
	var yours: float = _yaw_to(you) if you != Vector3.INF else (npc["node"] as Node3D).rotation.y
	_flying(feet, yours)
	# die Schlafmütze rutscht weg, bevor sie sich umzieht
	scout._hat_pivot.scale = Vector3.ONE * maxf(1.0 - smoothstep(0.6, SWAP - 0.03, _s), 0.01) if _s < SWAP else Vector3.ONE
	_cloud_tick(feet)
	if not _swapped and _s >= SWAP:
		_swapped = true
		_dress.visible = false
		house.fx_hides.erase(_id)
		_wear(_v)
		_places()
		# der Schlafanzug wartet noch, bis er im Fach gelandet ist
		if _door_is == 1:
			_show_kids(k.source_looks["pitzames"], false)
			_said["pyjama"] = true
			# nicht dicht am Gesicht dessen vorbei, der davorsteht
			var way := (SHELF - (npc["node"] as Node3D).position) * Vector3(1, 0, 1)
			_aside = way.normalized().cross(Vector3.UP) * 0.8
			if you != Vector3.INF and (you - feet).dot(_aside) > 0.0:
				_aside = -_aside
	_pyjama_tick()
	if _s < TADA + 0.1:
		_spin(yours, delta)
	elif _s < FREE:
		_admire(yours, you, before, delta)
	else:
		_enjoy(yours, you, delta)


## Das Kleid fliegt aus der Hand vor ihre Brust, faltet sich dabei auf und schlüpft auf sie zu.
func _flying(feet: Vector3, yours: float) -> void:
	if not _dress.visible:
		return
	var u := smoothstep(0.0, 1.0, clampf(_s / HOLD, 0.0, 1.0))
	var on := smoothstep(HOLD - 0.02, 0.62, _s)
	var front := feet + Vector3(0, 1.08, -0.5 * (1.0 - on)).rotated(Vector3.UP, yours)
	_dress.global_position = _from.lerp(front, u) + Vector3(0, sin(u * PI) * 0.35, 0)
	_dress.rotation = Vector3(0.9 * sin(u * PI), yours - (TAU + PI) * (1.0 - u), 0.3 * sin(u * TAU))
	var big := lerpf(0.42, 0.95, u) * (1.0 - 0.25 * smoothstep(0.58, 0.7, _s))
	_dress.scale = Vector3(big, big * lerpf(0.45, 1.0, smoothstep(0.15, 0.8, u)), big)


func _cloud_tick(feet: Vector3) -> void:
	var on := _s > CLOUD[0] and _s < CLOUD[3] + 0.05
	_cloud.visible = on
	_ribbon.visible = on
	if not on:
		return
	_cloud.global_position = feet
	var gone := smoothstep(CLOUD[2], CLOUD[3], _s)
	for i in PUFFS:
		var p: Dictionary = _puff[i]
		var up := smoothstep(CLOUD[0] + p["late"], CLOUD[1] + p["late"], _s)
		var g: float = up * (1.0 - smoothstep(CLOUD[2] + 0.12 - p["late"] * 0.8, CLOUD[3], _s))
		var a: float = p["a"] + _s * 6.5
		var r: float = p["r"] * lerpf(0.75, 1.0, up) + 0.34 * gone
		var size: float = maxf(p["size"] * g * (1.0 + 0.07 * sin(_s * 13.0 + i)), 0.001)
		_cloud.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, size * 0.92, size)),
			Vector3(sin(a) * r, p["y"] + 0.05 * sin(_s * 9.0 + i * 1.7) + 0.1 * gone, -cos(a) * r)))
	_ribbon.global_position = feet + Vector3(0, 0.12 * gone, 0)
	_ribbon.rotation.y = -_s * 9.0
	var w := smoothstep(CLOUD[0], CLOUD[1] + 0.1, _s) * (1.0 - smoothstep(CLOUD[2] + 0.05, CLOUD[3], _s))
	_ribbon.scale = Vector3(lerpf(0.6, 1.0, w), maxf(w, 0.01), lerpf(0.6, 1.0, w))


## Der alte Schlafanzug fliegt gefaltet aus der Wolke in sein Fach.
func _pyjama_tick() -> void:
	if not _said.has("pyjama"):
		return
	var u := clampf((_s - OUT) / 0.95, 0.0, 1.0)
	_pyjama.visible = u > 0.0 and u < 1.0
	if u >= 1.0:
		_said.erase("pyjama")
		_show_kids(k.source_looks["pitzames"], true)
		k.sfx.play("put", room.to_global(SHELF))
		return
	if _pyjama.visible:
		var a := (npc["node"] as Node3D).position + Vector3(0, 1.0, 0)
		var w := u * u * (3.0 - 2.0 * u)
		# von vorn in das Fach hinein, nicht durch das Brett
		var mid := SHELF + Vector3(0, 0.28, 0.75)
		var p := a.lerp(mid, minf(w / 0.8, 1.0)) if w < 0.8 else mid.lerp(SHELF, smoothstep(0.8, 1.0, w))
		_pyjama.position = p + (Vector3(0, 0.7, 0) + _aside) * sin(minf(w / 0.8, 1.0) * PI)
		_pyjama.rotation = Vector3(0.5 * sin(u * PI), TAU * (1.0 - w), 0)
		_pyjama.scale = Vector3.ONE * lerpf(0.5, 1.0, smoothstep(0.0, 0.7, u))


## Ausholen, eineinhalb Drehungen in der Wolke, mit einem Hüpfer heraus: ta-da!
func _spin(yours: float, delta: float) -> void:
	var back := smoothstep(0.08, 0.36, _s)
	var go := smoothstep(0.38, TADA, _s)
	if _s < 0.34:
		_turn(yours, delta)
		_said["yaw"] = _yaw
	else:
		_set_yaw(float(_said["yaw"]) + angle_difference(float(_said["yaw"]), yours) * go - 0.35 * back * (1.0 - go) + TAU * go)
	_hop((_s - 1.1) / 0.34, 0.15)
	if _s < 0.4:
		look_to(_dress.global_position, 0.2)
		face_for({"eyes": "wide", "mouth": "o", "brow_r": 0.8, "lid": 0.0}, 0.1)
		for i in 2:
			_reach(i, Vector3(0.2, 1.0, -0.38), smoothstep(0.0, 0.1, _s), true)
	else:
		face_for({"eyes": "squeeze", "mouth": "grin", "blush": 0.5}, 0.1)
		for i in 2:
			_reach(i, Vector3(0.07, 0.84, -0.27).lerp(Vector3(0.36, 1.12, -0.12), smoothstep(1.1, 1.35, _s)), 1.0, _s > 1.15)
	if _once("tada", _s > TADA - 0.1):
		k.sfx.play("emote", scout.global_position)
		burst(at_scout(Vector3(0, 0.8, 0)), Color.WHITE, {"mesh": _star, "amount": 14, "life": 1.0, "speed": 1.9, "spread": 180.0, "gravity": -1.8, "radius": 0.2})


## An sich hinunterschauen, Pirouette, Daumen hoch
func _admire(yours: float, you: Vector3, before: float, delta: float) -> void:
	if _s < DOWN[0]:
		_turn(yours, delta)
		for i in 2:
			_reach(i, Vector3(0.38, 1.12, -0.12), 1.0 - smoothstep(DOWN[0] - 0.12, DOWN[0], _s), true)
		face_for({"eyes": "star", "mouth": "grin", "brow_r": 0.8, "blush": 0.6}, 0.1)
		return
	if _s < DOWN[1]:
		# erst links, dann rechts; die Hand auf der Seite hebt den Stoff ein wenig
		var x := smoothstep(2.35, 2.55, _s)
		var w := bell(_s - DOWN[0], DOWN[1] - DOWN[0], 0.2)
		_turn(yours + lerpf(0.22, -0.22, x), delta)
		look_to(at_scout(Vector3(lerpf(-0.26, 0.26, x), 0.35, -0.42)), 0.2)
		for i in 2:
			var mine := 1.0 - x if i == 0 else x
			_reach(i, Vector3(0.27 + 0.05 * mine, 0.67 + 0.09 * mine + 0.015 * sin(_s * 11.0) * mine, -0.12), w)
		face_for({"eyes": "sclera", "mouth": "o" if _s < 2.2 else "grin", "brow_r": 0.8, "blush": 0.5, "lid": 0.0}, 0.1)
		_said["yaw"] = _yaw
		return
	if _s < THUMBS:
		_pirouette(_s - TWIRL, yours, delta)
		return
	_turn(yours, delta)
	if before < THUMBS:
		scout.play_emote("thumbs")
	if you != Vector3.INF:
		look_to(you, 0.2)


## Gesprungene Drehung, bei der man das Kleid von allen Seiten sieht (0.85 s)
func _pirouette(u: float, yours: float, delta: float) -> void:
	if u < 0.0:
		_turn(yours, delta)
		_said["yaw"] = _yaw
		for i in 2:
			_reach(i, Vector3(0.24, 0.8, -0.18), 1.0)
		return
	if u < 0.85:
		var y0 := float(_said.get("yaw", _yaw))
		var go := smoothstep(0.1, 0.72, u)
		_set_yaw(y0 + angle_difference(y0, yours) * go - 0.4 * smoothstep(0.0, 0.16, u) * (1.0 - go) + TAU * go)
		_hop((u - 0.16) / 0.44, 0.17)
	else:
		_turn(yours, delta)
	for i in 2:
		_reach(i, Vector3(0.24, 0.8, -0.18).lerp(Vector3(0.4, 1.0, -0.06), bell(u, 1.0, 0.2)), 1.0 - smoothstep(0.85, 1.05, u), true)
	face_for({"eyes": "happy", "mouth": "grin", "brow_r": 0.6, "blush": 0.7}, 0.1)


## Danach: das neue Kleid gefällt ihr. Wiegen mit dem Stoff in den Händen, ab und zu ein Blick hinunter und noch eine Drehung.
func _enjoy(yours: float, you: Vector3, delta: float) -> void:
	if not settled() or posture() != "stand":
		_turn(INF, delta)
		return
	var c := fmod(_s - FREE, 9.0)
	if c > 7.6:
		_pirouette(c - 7.75, yours, delta)
		return
	var w := bell(c, 7.6, 0.4)
	var sway := sin(c * 2.6)
	_turn(yours + 0.3 * sway * w, delta)
	var down := bell(c - 3.0, 1.6, 0.3) if c > 3.0 and c < 4.6 else 0.0
	if down > 0.05:
		look_to(at_scout(Vector3(0.2 * sway, 0.35, -0.42)), 0.2)
	elif you != Vector3.INF:
		look_to(you, 0.2)
	for i in 2:
		_reach(i, Vector3(0.29, 0.7 + 0.03 * sway * (1.0 if i == 0 else -1.0), -0.1), w)
	face_for({"eyes": "sclera" if down > 0.3 else "happy", "mouth": "grin" if down > 0.3 else "smile", "brow_r": 0.4, "blush": 0.5, "lid": 0.0}, 0.1)


# ---------------------------------------------------------------- Körper

## Die Figur dreht sich weich zu einer Richtung (Weltwinkel); INF = wieder so, wie npc_motion.gd sie hält.
func _turn(want: float, delta: float) -> void:
	var node := npc["node"] as Node3D
	if want == INF:
		want = node.rotation.y
	var diff := angle_difference(_yaw, want)
	_yaw_v = move_toward(_yaw_v, clampf(diff * 6.0, -4.2, 4.2), delta * 22.0)
	_yaw += _yaw_v * delta
	scout.rotation.y = angle_difference(node.rotation.y, _yaw)
	if settled():
		scout.turn_rate = _yaw_v


func _set_yaw(y: float) -> void:
	_yaw_v = 0.0
	_yaw = y
	scout.rotation.y = angle_difference((npc["node"] as Node3D).rotation.y, y)


## Sprung: u 0 → 1 in der Luft
func _hop(u: float, height: float) -> void:
	var air := u > 0.0 and u < 1.0
	scout.on_floor = not air
	scout.position.y = 4.0 * height * u * (1.0 - u) if air else 0.0
	scout.vy = (1.0 - 2.0 * u) * 2.2 if air else 0.0


## Hand i zu einem Punkt am Körper (Ruhekoordinaten, x = nach außen); wird weich nachgeführt
func _reach(i: int, p: Vector3, w: float, open := false) -> void:
	_hw[i] = w
	_open[i] = open
	var goal := Vector3(p.x * (-1.0 if i == 0 else 1.0), p.y, p.z)
	_hp[i] = (_hp[i] as Vector3).lerp(goal, 1.0 - exp(-16.0 * get_process_delta_time()))


## Ein Punkt in Richtung von `world`, aber höchstens `most` rad zur Seite (nicht über die Schulter nach hinten)
func _beside(world: Vector3, most: float) -> Vector3:
	var a := clampf(angle_difference(_yaw, _yaw_to(world)), -most, most) + _yaw
	return (npc["node"] as Node3D).global_position + Vector3(-sin(a) * 1.5, world.y, -cos(a) * 1.5)


## Mit ausgestrecktem Arm auf einen Weltpunkt zeigen
func _point(i: int, world: Vector3, w: float) -> void:
	var local: Vector3 = (scout.chest.get_child(0) as Node3D).global_transform.affine_inverse() * world
	var m := -1.0 if i == 0 else 1.0
	var from := Vector3(0.205 * m, 0.965, 0)
	var p := from + (local - from).normalized() * 0.4
	_reach(i, Vector3(p.x * m, p.y, p.z), w)


func hands(_delta: float) -> bool:
	for i in 2:
		scout.hand_goal[i] = {"pos": body_point(_hp[i]), "w": _hw[i], "open": _open[i]} if _hw[i] > 0.01 else {}
	return true


# ---------------------------------------------------------------- Aufräumen

## Gefeiert wird, wenn das neue Kleid zu sehen ist
func party_delay() -> float:
	return TADA + 0.1 - _s if _s >= 0.0 else 1.0


func end() -> void:
	if _id != "":
		house.fx_hides.erase(_id)
	for id in _keep:
		var body: StaticBody3D = k.sources[id]
		(k.source_looks[id] as Node3D).position = _keep[id][0]
		body.position = _keep[id][1]
		for c in body.get_children():
			if c is CollisionShape3D:
				((c as CollisionShape3D).shape as BoxShape3D).size = _keep[id][2]
		_show_kids(k.source_looks[id], true)
	if _case.visible and (room as Node3D).visible:
		# der Schrank steht offen: die Kleider schrumpfen vom Bügel, die gefalteten wachsen auf den Brettern
		remove_child(_case)
		room.add_child(_case)
		var tw := _case.create_tween().set_parallel()
		for id in IDS:
			tw.tween_property(_hung[id]["arm"], "scale", Vector3.ONE * 0.01, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(_case.queue_free)
		for id in _keep:
			var look := k.source_looks[id] as Node3D
			look.scale = Vector3.ONE * 0.01
			look.create_tween().tween_property(look, "scale", Vector3.ONE, 0.3).set_delay(0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_wear(int(house.state[key]["wear"]))
	for i in 2:
		room._ease("leaf%d" % i, _leaf(i), "rotation:y", DOOR * _leaf_dir(i) * int(house.state[key]["wardrobe"]), 0.4)
		scout.hand_goal[i] = {}
	scout._hat_pivot.scale = Vector3.ONE
	scout.on_floor = true
	scout.position.y = 0.0
	scout.vy = 0.0
	# die Drehung übernimmt npc_motion.gd: sie bleibt dir zugewandt, statt zu springen oder dir den Rücken zu zeigen
	(npc["node"] as Node3D).rotation.y += scout.rotation.y
	if settled() and posture() == "stand":
		npc["motion"]._stand_yaw = (npc["node"] as Node3D).rotation.y
	scout.rotation.y = 0.0
