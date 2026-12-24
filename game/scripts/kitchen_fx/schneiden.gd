extends Node3D
## Schneiden auf dem Brett, auf jedem Gerät gleich: Die linke Hand bringt das Ding und hält es am Ende fest, die rechte holt
## das Messer und schneidet von rechts nach links. Bei jedem Schnitt wird das Ganze kürzer (schnitt.gdshader), ein Stück
## kippt um; zuletzt rutschen alle Stücke dorthin, wo sie im geschnittenen Ding (cut_model) liegen. Deshalb sieht man den
## Wechsel nicht, wenn der Host danach `cut` setzt.
## Der Host ruft place() und seconds() (kitchen._cut) und schickt "chop"; jedes Gerät ruft dann start().
## Alles Gezeigte hängt am Aussehen des Dings (it["visual"]): verschwindet es, ist auch das hier weg; das Messer geht heim.

const Items := preload("res://scripts/items.gd")
const Ing := preload("res://scripts/ingredients.gd")
const Grip := preload("res://scripts/grip.gd")
const Shapes := preload("res://scripts/shapes.gd")
const World := preload("res://scripts/world.gd")
const SHADER := preload("res://shaders/schnitt.gdshader")

## So lange ist das Ding unterwegs aufs Brett
const LAND := 0.28
## Nach dem letzten Schnitt: Stücke zusammenschieben, Messer weglegen
const AFTER := 0.3
const TIP := 0.17
## Schräg vor der Spielerin geschnitten: der Griff zeigt nach rechts vorn, so verdeckt keine Hand, was geschieht
const TURN := 0.62
## Schneiden zwei zugleich, liegt das zweite davor, das dritte dahinter
const LANES := [Vector3.ZERO, Vector3(0.0, 0.0, 0.12), Vector3(0.0, 0.0, -0.12)]
## Weiter weg lässt die Hand los
const FAR := 1.8

## n = Stücke, first/gap = erster Schnitt und Abstand der Schnitte (s), rest = Anteil, der links als Letztes übrig bleibt,
## lay = Drehung beim Hinlegen (danach liegt es längs x), saw = sägen, flesh/core/rim/seed/kind = Schnittfläche, wet = Saft
const PLAN := {
	"angouri": {"n": 6, "gap": 0.135, "flesh": Color(0.81, 0.91, 0.56), "core": Color(0.88, 0.93, 0.68), "rim": Color("3f8a26"), "seed": Color(0.95, 0.95, 0.76), "kind": 1, "wet": true},
	"ntomata": {"n": 4, "gap": 0.22, "lay": Vector3(0, 0, PI / 2.0), "flesh": Color("e8372a"), "core": Color("f0705a"), "rim": Color("c8140e"), "seed": Color("f7c46a"), "kind": 1, "wet": true},
	"kremmydi": {"n": 5, "gap": 0.16, "rest": 0.45, "lay": Vector3(0, 0, PI / 2.0), "flesh": Color("f6efdc"), "core": Color("eef0cf"), "rim": Color("d8c79a"), "kind": 3},
	"psomi": {"n": 4, "gap": 0.27, "saw": 0.035, "flesh": Shapes.CRUMB, "core": Shapes.CRUMB},
	"tyri": {"n": 4, "gap": 0.24, "flesh": Color("ffbe45"), "core": Color("ffbe45")},
	"salami": {"n": 6, "gap": 0.135, "flesh": Shapes.MEAT, "core": Color("cf4a40"), "rim": Shapes.CASING, "seed": Color("f3d9c8"), "kind": 1},
	"milo": {"n": 2, "rest": 0.5, "flesh": Color("fbf0c8"), "core": Color("f4e2a8"), "wet": true},
	"karpouzi": {"n": 2, "rest": 0.5, "first": 0.7, "flesh": Color("ee2b3c"), "core": Color("f54a55"), "rim": Color("e9f2c4"), "seed": Color("2a1614"), "kind": 2, "wet": true},
	"banana": {"n": 7, "gap": 0.115, "lay": Vector3(0, PI / 2.0, 0), "flesh": Color("f8e7ad"), "core": Color("efd894"), "rim": Color("f2c02e"), "kind": 1, "seed": Color("d9bd74")},
	"portokali": {"n": 2, "rest": 0.5, "lay": Vector3(0, 0, PI / 2.0), "flesh": Color("ffa52e"), "core": Color("ffc15c"), "wet": true},
	"patata": {"n": 5, "gap": 0.18, "rest": 0.5, "flesh": Shapes.POTATO_RAW, "core": Shapes.POTATO_RAW, "rim": Shapes.POTATO, "kind": 1, "seed": Shapes.POTATO_RAW, "wet": true},
	"skordo": {"n": 6, "gap": 0.1, "rest": 0.45, "flesh": Color("f8f1da"), "core": Color("f8f1da")},
	"piperia": {"n": 5, "gap": 0.18, "rest": 0.2, "lay": Vector3(0, 0, PI / 2.0), "flesh": Color("f2602c"), "core": Color("f2602c"), "seed": Color("b8300c"), "kind": 4, "wet": true},
}

var k: Node3D
var jobs: Array[Dictionary] = []
## Das Messer neben dem Brett; schneiden zwei zugleich, bekommt die zweite Hand ein gleiches
var _knives: Array[Dictionary] = []
var _edge := Vector3.ZERO       # Mitte der Schneide im Messer
var _grip: Dictionary
var _pool: Array[ShaderMaterial] = []
var _bits: Array[CPUParticles3D] = []
var _bit := 0
var _warm: Node3D
static var _split := {}


func _ready() -> void:
	set_process(false)
	_grip = Grip.of("maxairi", false, Vector3(0.2, 0.02, 0.04)).duplicate()
	_grip["at"] = Vector3.ZERO
	_grip["r"] = 0.013
	var knife: Node3D = k.world.knife
	var b := Items.bounds(knife, knife.transform.affine_inverse())
	_edge = Vector3(b.position.x, b.get_center().y, b.position.z + b.size.z * 0.24)
	# Griffmitte; die Klinge zeigt nach -z, im Griff „maxairi“ nach -x
	var handle := Node3D.new()
	handle.name = "handle"
	handle.transform = Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(b.end.x - b.size.x * 0.28, b.get_center().y, b.end.z - b.size.z * 0.2))
	knife.add_child(handle)
	_knives.append({"node": knife, "rest": knife.transform, "job": null, "home": -1.0, "from": knife.transform, "secs": 0.25})
	var ball := SphereMesh.new()
	ball.radius = 0.006
	ball.height = 0.009
	ball.radial_segments = 6
	ball.rings = 3
	for i in 3:
		var p := CPUParticles3D.new()
		p.mesh = ball
		p.material_override = Items.mat(Color.WHITE)
		p.amount = 7
		p.lifetime = 0.5
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 1.0
		p.direction = Vector3(0.25, 1.0, 0.1)
		p.spread = 50.0
		p.initial_velocity_min = 0.45
		p.initial_velocity_max = 1.0
		p.gravity = Vector3(0, -6.5, 0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.25
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_bits.append(p)
	# Der Schnitt soll beim ersten Mal nicht haken: ein Krümel in der Arbeitsplatte lässt den Shader gleich übersetzen
	var crumb := MeshInstance3D.new()
	crumb.mesh = ball
	crumb.material_override = _material()
	crumb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crumb.position = World.BOARD_POS - Vector3(0, 0.05, 0)
	add_child(crumb)
	_warm = crumb


# ---------------------------------------------------------------- für kitchen.gd (Host)

## Wie lange das Schneiden dauert, vom Loslassen bis die Stücke wieder in der Hand sind
static func seconds(id: String) -> float:
	var p: Dictionary = PLAN.get(id, {})
	return float(p.get("first", 0.58 if int(p.get("n", 2)) == 2 else 0.46)) + float(p.get("gap", 0.0)) * (int(p.get("n", 2)) - 2) \
		+ (0.62 if id == "karpouzi" else AFTER)


## Freier Platz auf dem Brett für dieses Ding
func place(it: Dictionary) -> Vector3:
	var taken := {}
	for uid in k.items:
		var other: Dictionary = k.items[uid]
		if other.get("cutting", false) and other.has("lane"):
			taken[other["lane"]] = true
	var lane := 0
	while taken.has(lane) and lane < LANES.size() - 1:
		lane += 1
	it["lane"] = lane
	return World.BOARD_POS + LANES[lane]


# ---------------------------------------------------------------- ein Schnitt-Auftrag

## `who` schneidet das Ding `uid` bei `at` (auf dem Brett).
func start(who: int, uid: int, at: Vector3) -> void:
	if not k.items.has(uid):
		return
	var it: Dictionary = k.items[uid]
	if not PLAN.has(it["id"]) or it["cut"] or not is_instance_valid(it["visual"]):
		return
	if jobs.any(func(o): return o["uid"] == uid and is_instance_valid(o["visual"]) and is_same(o["visual"], it["visual"])):
		return
	if _warm:
		_warm.queue_free()
		_warm = null
	var p: Dictionary = PLAN[it["id"]]
	var n: int = p["n"]
	var j := {"who": who, "uid": uid, "id": it["id"], "p": p, "at": at, "visual": it["visual"], "t": 0.0, "next": 0, "mats": [],
		"end": seconds(it["id"]), "hits": [], "cuts": [], "pieces": [], "hit_at": -1.0}
	for i in n - 1:
		(j["hits"] as Array).append(float(p.get("first", 0.58 if n == 2 else 0.46)) + float(p.get("gap", 0.0)) * i)
	_build(j)
	var kn := _take_knife(j)
	j["knife"] = kn
	k.holding.guide(who, (kn["node"] as Node3D).get_node("handle"), j["end"], {"grip": _grip})
	jobs.append(j)
	set_process(true)


## Alles, was am Aussehen des Dings hängt. Kommt mittendrin ein neues Aussehen (vom Host: „gewaschen“), noch einmal.
func _build(j: Dictionary) -> void:
	_whole(j)
	var p: Dictionary = j["p"]
	var n: int = p["n"]
	var size: Vector3 = j["size"]
	var w := size.x * (1.0 - float(p.get("rest", 1.0 / n))) / (n - 1)
	j["cuts"] = []
	for i in n - 1:
		(j["cuts"] as Array).append(size.x * 0.5 - w * (i + 1))
	j["pieces"] = []
	_pieces(j, w)
	for i in int(j["next"]):
		_open(j, i)
	# links festhalten: am freien Ende, das bis zuletzt liegen bleibt
	var hold := Node3D.new()
	hold.position = _turned(Vector3(-size.x * 0.5 - 0.004, size.y * 0.7, 0.0))
	(j["visual"] as Node3D).add_child(hold)
	j["hold"] = hold
	j["hold_at"] = hold.position
	if not j.has("gone"):
		k.holding.guide(j["who"], hold, float(j["end"]) - float(j["t"]), {"hand": 0, "at": Vector3.ZERO})


## Vom schräg liegenden Ding (x längs) in die Maße des Brettes
static func _turned(v: Vector3) -> Vector3:
	return v.rotated(Vector3.UP, TURN)


func _take_knife(j: Dictionary) -> Dictionary:
	var kn := {}
	for other in _knives:
		if other["job"] == null or other["job"]["who"] == j["who"]:
			kn = other
			break
	if kn.is_empty():
		var node: Node3D = _knives[0]["node"].duplicate()
		_knives[0]["node"].get_parent().add_child(node)
		var rest: Transform3D = _knives[0]["rest"]
		rest.origin.x += 0.07 * _knives.size()
		node.transform = rest
		kn = {"node": node, "rest": rest, "job": null, "home": -1.0, "from": rest, "secs": 0.25}
		_knives.append(kn)
	(kn["node"] as Node3D).visible = true
	kn["job"] = j
	kn["home"] = -1.0
	kn["from"] = (kn["node"] as Node3D).transform
	return kn


## Das Ganze: liegt in `lay`, bekommt den Schnitt-Shader. Maße ab hier: x längs, Unterseite bei y = 0.
func _whole(j: Dictionary) -> void:
	var visual: Node3D = j["visual"]
	var lay := Node3D.new()
	for c in visual.get_children():
		visual.remove_child(c)
		lay.add_child(c)
	var turn := Transform3D(Basis.from_euler(j["p"].get("lay", Vector3.ZERO)))
	var b := turn * Items.bounds(lay, Transform3D())
	turn.origin = -Vector3(b.get_center().x, b.position.y, b.get_center().z)
	j["lay"] = lay
	j["turn"] = turn
	j["size"] = b.size
	visual.add_child(lay)
	_dress(j, lay, "mats")
	if j["id"] == "karpouzi":
		# zwei Hälften, die auseinanderrollen
		var twin: Node3D = lay.duplicate()
		twin.visible = false
		visual.add_child(twin)
		j["twin"] = twin
		j["mats2"] = []
		_dress(j, twin, "mats2")
		_clip(j["mats2"], 0.0, 10.0)


func _dress(j: Dictionary, root: Node3D, key: String) -> void:
	var p: Dictionary = j["p"]
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var rel := mi.transform
		var up := mi.get_parent() as Node3D
		while up != root:
			rel = up.transform * rel
			up = up.get_parent() as Node3D
		rel = (j["turn"] as Transform3D) * rel
		for i in mi.mesh.get_surface_count():
			var src := (mi.material_override if mi.material_override else mi.get_active_material(i)) as BaseMaterial3D
			var mat: ShaderMaterial = null
			if src == null:
				# schon einmal angefangen (abgebrochen und neu): dieselben Farben weiter benutzen
				mat = mi.get_active_material(i) as ShaderMaterial
				if mat == null or mat.shader != SHADER:
					continue
				mat = mat.duplicate()
			else:
				mat = _material()
				mat.set_shader_parameter("albedo", src.albedo_color)
				mat.set_shader_parameter("albedo_tex", src.albedo_texture)
				mat.set_shader_parameter("vertex_colour", 1.0 if src.vertex_color_use_as_albedo else 0.0)
				mat.set_shader_parameter("vertex_srgb", 1.0 if src.vertex_color_is_srgb else 0.0)
				mat.set_shader_parameter("rough", src.roughness)
				mat.set_shader_parameter("spec", src.metallic_specular)
			mat.set_shader_parameter("to_item", rel)
			mat.set_shader_parameter("from_item", rel.affine_inverse())
			mat.set_shader_parameter("half_size", Vector2((j["size"] as Vector3).y, (j["size"] as Vector3).z) * 0.5)
			mat.set_shader_parameter("flesh", p["flesh"])
			mat.set_shader_parameter("core", p["core"])
			mat.set_shader_parameter("rim", p.get("rim", p["flesh"]))
			mat.set_shader_parameter("seed", p.get("seed", p["flesh"]))
			mat.set_shader_parameter("kind", p.get("kind", 0))
			mi.set_surface_override_material(i, mat)
			(j[key] as Array).append(mat)
		mi.material_override = null
	_clip(j[key], -10.0, 10.0)


func _material() -> ShaderMaterial:
	if not _pool.is_empty():
		return _pool.pop_back()
	var m := ShaderMaterial.new()
	m.shader = SHADER
	return m


func _clip(mats: Array, lo: float, hi: float) -> void:
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("lo", lo)
		m.set_shader_parameter("hi", hi)


# ---------------------------------------------------------------- Stücke

## Die Stücke sind die des fertig geschnittenen Dings, noch unsichtbar. Jedes weiß, wo es herausfällt, wohin es kippt
## und wo es am Ende liegt. Fallen mehr Scheiben, als am Ende daliegen, legen sich mehrere genau aufeinander.
func _pieces(j: Dictionary, w: float) -> void:
	var visual: Node3D = j["visual"]
	var size: Vector3 = j["size"]
	var n: int = j["p"]["n"]
	var parts := _parts(j["id"])
	if j["id"] == "karpouzi":
		for part: Node3D in parts:
			var f := part.transform
			part.visible = false
			visual.add_child(part)
			(j["pieces"] as Array).append({"node": part, "goal": f})
		return
	# Welches Teil fällt bei welchem Schnitt? Mal gibt es mehr Schnitte als Teile, mal umgekehrt; das letzte bleibt links übrig.
	var many := maxi(n, parts.size())
	for i in many:
		var last := i == many - 1
		var slot := parts.size() - 1 if last else i * (parts.size() - 1) / (many - 1)
		var hit := n - 2 if last else i * (n - 1) / (many - 1)
		var node: Node3D = parts[slot]
		if node.get_parent() != null:
			node = node.duplicate()
		var goal := node.transform
		var local := Items.bounds(node, node.transform.affine_inverse())
		var scl := goal.basis.get_scale()
		var rot := goal.basis.orthonormalized()
		var full := local.size * scl
		# die dünne Seite liegt im Ganzen längs
		var thick := w if not last else size.x * float(j["p"].get("rest", 1.0 / n))
		var yaw := Basis(Vector3.UP, rot.get_euler().y)
		var stand: Basis
		var grow: Vector3
		var ends := 0.85 if i == 0 or (last and n > 2) else 1.0
		match full.min_axis_index():
			Vector3.AXIS_Y:
				stand = Basis(Vector3.BACK, -PI / 2.0 if last else PI / 2.0) * yaw
				grow = Vector3(size.y / full.x * ends, thick / full.y, size.z / full.z * ends)
			Vector3.AXIS_X:
				stand = rot
				grow = Vector3(thick / full.x, size.y / full.y * ends, size.z / full.z * ends)
			_:
				stand = rot * Basis(Vector3.UP, PI / 2.0)
				grow = Vector3(size.z / full.x * ends, size.y / full.y * ends, thick / full.z)
		var cut: float = j["cuts"][hit]
		var from := Vector3(cut + (thick * 0.5 if not last else -thick * 0.5), size.y * 0.5, 0.0 if many == n else (i % 3 - 1) * size.z * 0.2)
		var goal_c := goal * local.get_center()
		var box := goal * local
		var lean := 0.0
		var side := goal_c.rotated(Vector3.UP, -TURN)
		if not last:
			# erst einmal rechts neben den Schnitt, an die vorige Scheibe gelehnt; später rutschen alle zusammen
			side.x = maxf(side.x, cut + box.size.x * 0.5 + 0.006)
			if i > 0 and full.min_axis_index() == Vector3.AXIS_Y and full.y < full.x * 0.5:
				lean = 0.3
				side.y = full.y * 0.5 + full.x * 0.5 * sin(lean)
		node.visible = false
		visual.add_child(node)
		var y := Basis(Vector3.UP, TURN)
		(j["pieces"] as Array).append({"node": node, "scl": scl, "mid": local.get_center(), "rot": rot, "stand": y * stand.orthonormalized(), "grow": grow,
			"from": y * from, "side": y * side if not last else goal_c, "lean": y * Basis(Vector3.BACK, lean) * rot if not last else rot, "goal_c": goal_c, "hit": hit})


## Einzelteile des geschnittenen Dings, in der Reihenfolge, in der sie abgeschnitten werden
func _parts(id: String) -> Array:
	var d: Dictionary = Ing.ITEMS[id]
	var model := Items.model(d["cut_model"], d["size"])
	var out: Array = []
	if model.get_child_count() > 1:
		for c in model.get_children():
			model.remove_child(c)
			out.append(c)
	else:
		# ein Modell aus einem Guss: in seine zusammenhängenden Teile zerlegen (einmal je Zutat)
		if not _split.has(id):
			_split[id] = _loose(Items.bake(model, true))
		for mesh: Mesh in _split[id]:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			out.append(mi)
	model.free()
	if not id in ["psomi", "tyri"]:
		# Stapel: das Unterste zuerst; sonst von rechts nach links
		out.sort_custom(func(a: Node3D, b: Node3D): return Items.bounds(a, Transform3D()).get_center().x > Items.bounds(b, Transform3D()).get_center().x)
	return out


## Zerlegt das eine Mesh unter `node` in zusammenhängende Teile; was ineinandersteckt, bleibt beisammen.
static func _loose(node: Node3D) -> Array:
	var mi := node.find_children("*", "MeshInstance3D", true, false)[-1] as MeshInstance3D
	var groups: Array = []   # {box, surf: {Fläche: [Dreiecke]}}
	var arrays := []
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
		arrays.append([arr, idx])
		var first := {}
		var up := PackedInt32Array()
		up.resize(vs.size())
		for i in vs.size():
			var key := Vector3i((vs[i] * 8000.0).round())
			if not first.has(key):
				first[key] = i
			up[i] = first[key]
		for t in range(0, idx.size(), 3):
			var a := Items._root_of(up, idx[t])
			for c in [1, 2]:
				var b := Items._root_of(up, idx[t + c])
				if a != b:
					up[b] = a
		var by := {}
		for t in range(0, idx.size(), 3):
			var r := Items._root_of(up, idx[t])
			if not by.has(r):
				by[r] = {"box": AABB(vs[idx[t]], Vector3.ZERO), "surf": {s: []}}
				groups.append(by[r])
			(by[r]["surf"][s] as Array).append(t)
			for c in 3:
				by[r]["box"] = (by[r]["box"] as AABB).expand(vs[idx[t + c]])
	# Innen- und Außenseite eines Rings, Kerne, Stiele: gehören zu dem Teil, in dem sie stecken
	var i := 0
	while i < groups.size():
		var j := i + 1
		var joined := false
		while j < groups.size():
			var a: AABB = (groups[i]["box"] as AABB).grow(0.0005)
			var b: AABB = (groups[j]["box"] as AABB).grow(0.0005)
			if a.intersection(b).get_volume() > 0.5 * minf(a.get_volume(), b.get_volume()):
				groups[i]["box"] = (groups[i]["box"] as AABB).merge(groups[j]["box"])
				for s in groups[j]["surf"]:
					if not groups[i]["surf"].has(s):
						groups[i]["surf"][s] = []
					(groups[i]["surf"][s] as Array).append_array(groups[j]["surf"][s])
				groups.remove_at(j)
				joined = true
			else:
				j += 1
		if not joined:
			i += 1
	var out := []
	for g in groups:
		var am := ArrayMesh.new()
		for s in g["surf"]:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var arr: Array = arrays[s][0]
			var idx: PackedInt32Array = arrays[s][1]
			for t in g["surf"][s]:
				for c in 3:
					var v := idx[t + c]
					st.set_normal(arr[Mesh.ARRAY_NORMAL][v])
					if arr[Mesh.ARRAY_COLOR] != null:
						st.set_color(arr[Mesh.ARRAY_COLOR][v])
					if arr[Mesh.ARRAY_TEX_UV] != null:
						st.set_uv(arr[Mesh.ARRAY_TEX_UV][v])
					st.add_vertex((mi.transform * (arr[Mesh.ARRAY_VERTEX][v] as Vector3)))
			st.commit(am)
			am.surface_set_material(am.get_surface_count() - 1, mi.get_active_material(s))
		out.append(am)
	return out


# ---------------------------------------------------------------- jedes Bild

func _process(delta: float) -> void:
	for i in range(jobs.size() - 1, -1, -1):
		if not _step(jobs[i], delta):
			jobs.remove_at(i)
	var busy := not jobs.is_empty()
	for kn in _knives:
		if kn["home"] >= 0.0:
			_go_home(kn, delta)
			busy = true
	set_process(busy)


## Ein Bild weiter. false = fertig
func _step(j: Dictionary, delta: float) -> bool:
	j["t"] += delta
	var t: float = j["t"]
	var kn: Dictionary = j["knife"]
	var it: Dictionary = k.items.get(j["uid"], {})
	if not it.is_empty() and not it["cut"] and is_instance_valid(it["visual"]) \
			and (not is_instance_valid(j["visual"]) or not is_same(it["visual"], j["visual"])) and t < float(j["end"]):
		_done(j)
		j["mats"] = []
		j.erase("twin")
		j.erase("mats2")
		j["visual"] = it["visual"]
		_build(j)
	if it.is_empty() or not is_instance_valid(j["visual"]) or not is_same(it["visual"], j["visual"]) or (j["visual"] as Node).is_queued_for_deletion():
		# weg (von vorn angefangen) oder der Host war schneller: das Messer geht heim
		_home(kn, j)
		_done(j)
		return false
	var hits: Array = j["hits"]
	while j["next"] < hits.size() and t >= float(hits[j["next"]]):
		_hit(j)
	_show_whole(j, t)
	if j["id"] == "karpouzi":
		_show_melon(j, t)
	else:
		_show_pieces(j, t)
		# fertig: die linke Hand macht Platz, damit man sieht, was daraus geworden ist
		(j["hold"] as Node3D).position = (j["hold_at"] as Vector3) + _turned(Vector3(-0.085, 0.045, 0.03)) * smoothstep(0.06, 0.24, t - float(hits[-1]))
	if is_same(kn["job"], j) and kn["home"] < 0.0:
		if t > float(hits[-1]) + 0.05:
			_home(kn, j)
		else:
			(kn["node"] as Node3D).transform = _knife_at(j, kn, t)
	_let_go(j)
	if t < float(j["end"]) + 0.6:
		# danach noch kurz so liegen lassen, bis der Host „geschnitten“ meldet
		return true
	_done(j)
	return false


## Das Ganze ist jetzt unsichtbar oder weg: seine Materialien nimmt das nächste.
func _done(j: Dictionary) -> void:
	_pool.append_array(j["mats"])
	_pool.append_array(j.get("mats2", []))


func _hit(j: Dictionary) -> void:
	var i: int = j["next"]
	var p: Dictionary = j["p"]
	j["next"] = i + 1
	j["hit_at"] = j["t"]
	var x: float = j["cuts"][i]
	var melon: bool = j["id"] == "karpouzi"
	var at: Vector3 = (j["visual"] as Node3D).global_transform * _turned(Vector3(x, 0.03, 0.02))
	k.sfx.play("chop", at, 0.1, 2.0 if melon else -1.5)
	if p.get("wet", false):
		k.sfx.play("plop", at, 0.15, 1.0 if melon else -5.0)
	if i == 0:
		for root in [j["lay"], j.get("twin")]:
			if root != null:
				for m in (root as Node3D).find_children("*", "MeshInstance3D", true, false):
					# nasser Glanz vom Waschen: er wüsste nicht, was schon abgeschnitten ist
					(m as MeshInstance3D).material_overlay = null
	_burst(at, p["flesh"] if i % 2 == 0 or not p.has("rim") else p["rim"], melon)
	_open(j, i)


## Schnitt i ist getan: das Ganze ist kürzer, sein Stück ist da.
func _open(j: Dictionary, i: int) -> void:
	if j["id"] == "karpouzi":
		_clip(j["mats"], -10.0, 0.0)
		(j["twin"] as Node3D).visible = true
		return
	for q in j["pieces"]:
		if q["hit"] == i:
			(q["node"] as Node3D).visible = true
	if i + 1 == (j["hits"] as Array).size():
		(j["lay"] as Node3D).visible = false
	else:
		_clip(j["mats"], -10.0, j["cuts"][i])


func _burst(at: Vector3, color: Color, big: bool) -> void:
	var p := _bits[_bit]
	_bit = (_bit + 1) % _bits.size()
	(p.material_override as StandardMaterial3D).albedo_color = color
	p.initial_velocity_max = 1.7 if big else 1.0
	p.global_position = at
	p.restart()


## Hinlegen, ausrollen, unter dem Messer kurz nachgeben
func _show_whole(j: Dictionary, t: float) -> void:
	var lay: Node3D = j["lay"]
	if not lay.visible or (j["id"] == "karpouzi" and j["next"] > 0):
		return
	var turn: Transform3D = j["turn"]
	var size: Vector3 = j["size"]
	var e := smoothstep(0.04, LAND, t)
	var base := Transform3D(Basis().slerp(turn.basis, e), turn.origin * e) if e < 1.0 else turn
	var s := t - LAND
	var wobble := Transform3D()
	if s > 0.0:
		var a := 0.2 * exp(-8.0 * s) * sin(19.0 * s) if j["next"] == 0 else 0.0
		var mid := Vector3(0, size.y * 0.5, a * size.y * 0.5)
		var flat := 0.1 * exp(-11.0 * s) * cos(24.0 * s)
		if j["hit_at"] >= 0.0:
			flat = 0.09 * exp(-16.0 * (t - float(j["hit_at"])))
		wobble = Transform3D(Basis(Vector3.RIGHT, a), mid) * Transform3D(Basis(), Vector3(0, -size.y * 0.5, 0))
		wobble = wobble * Transform3D(Basis.from_scale(Vector3(1.0 + flat * 0.3, 1.0 - flat, 1.0 + flat * 0.5)), Vector3.ZERO)
	lay.transform = Transform3D(Basis(Vector3.UP, TURN * e)) * wobble * base


func _show_pieces(j: Dictionary, t: float) -> void:
	var hits: Array = j["hits"]
	var close := float(hits[-1]) + 0.09
	var i := -1
	for q in j["pieces"]:
		i += 1
		if q["hit"] >= j["next"]:
			continue
		var a := clampf((t - float(hits[q["hit"]])) / TIP, 0.0, 1.0)
		var tip := a * a
		var relax := 1.0 - pow(1.0 - a, 2.0)
		var g := clampf((t - close - 0.012 * i) / 0.15, 0.0, 1.0)
		g = g * g * (3.0 - 2.0 * g)
		var rot := (q["stand"] as Basis).slerp(q["lean"], tip)
		var c := (q["from"] as Vector3).lerp(q["side"], tip) + Vector3(0, sin(a * PI) * 0.012, 0)
		if g > 0.0:
			rot = rot.slerp(q["rot"], g)
			c = c.lerp(q["goal_c"], g)
		var basis := rot * Basis.from_scale((q["scl"] as Vector3) * (q["grow"] as Vector3).lerp(Vector3.ONE, relax))
		(q["node"] as Node3D).transform = Transform3D(basis, c - basis * (q["mid"] as Vector3))


## Ein kräftiger Schnitt: Die Hälften rollen auseinander, dann werden Spalten daraus.
func _show_melon(j: Dictionary, t: float) -> void:
	if j["next"] == 0:
		return
	var size: Vector3 = j["size"]
	var s := t - float(j["hits"][0])
	var a := clampf(s / 0.26, 0.0, 1.0)
	a = 1.15 * (1.0 - pow(1.0 - a, 2.6)) + 0.06 * sin(clampf((s - 0.2) / 0.16, 0.0, 1.0) * PI)
	var u := smoothstep(0.32, 0.46, s)
	var r := size.x * 0.5
	var swap := s >= 0.43
	if swap and not j.has("split"):
		j["split"] = true
		for sd in [-1.0, 1.0]:
			_burst((j["visual"] as Node3D).global_transform * _turned(Vector3(sd * 0.1, 0.05, 0)), j["p"]["flesh"], false)
		k.sfx.play("chop", j["at"], 0.1, -1.0)
	for side in 2:
		var sd := 1.0 if side == 1 else -1.0
		var node: Node3D = j["twin"] if side == 1 else j["lay"]
		node.visible = not swap
		var scl := 1.0 - 0.5 * u
		var here := _turned(Vector3(sd * r * sin(a) * 1.02, 0, 0)).lerp((j["pieces"][0 if side == 1 else 2]["goal"] as Transform3D).origin, u)
		node.transform = Transform3D(Basis(Vector3.UP, TURN) * Basis(Vector3.BACK, -a * sd).scaled(Vector3.ONE * scl), here + Vector3(0, size.y * 0.5 * scl, 0)) \
			* Transform3D(Basis(), Vector3(0, -size.y * 0.5, 0)) * (j["turn"] as Transform3D)
	(j["hold"] as Node3D).position = _turned(Vector3(-r * (1.0 + a * 0.6 * (1.0 - u)), size.y * (0.7 - 0.5 * u), 0))
	# die Spalten springen kurz auf und legen sich hin
	var b := clampf((s - 0.43) / 0.17, 0.0, 1.0)
	var i := -1
	for q in j["pieces"]:
		i += 1
		var node: Node3D = q["node"]
		node.visible = swap
		var goal: Transform3D = q["goal"]
		var pop := 1.0 + 0.18 * sin(b * PI) if i != 1 else minf(0.55 + b * 0.8, 1.0) + 0.12 * sin(b * PI)
		node.transform = Transform3D(goal.basis.scaled(Vector3.ONE * pop), goal.origin + Vector3(0, sin(b * PI) * 0.035, 0))


# ---------------------------------------------------------------- Messer

func _knife_pose(j: Dictionary, x: float, y: float, pitch: float, z: float) -> Transform3D:
	# Schneide nach unten, Spitze von der Spielerin weg; pitch < 0: Spitze tiefer
	var basis := Basis(Vector3.UP, TURN) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, PI / 2.0)
	return Transform3D(basis, (j["at"] as Vector3) + _turned(Vector3(x, y, z)) - basis * _edge)


func _knife_at(j: Dictionary, kn: Dictionary, t: float) -> Transform3D:
	var hits: Array = j["hits"]
	var cuts: Array = j["cuts"]
	var size: Vector3 = j["size"]
	var top := size.y + 0.035
	var saw: float = j["p"].get("saw", 0.0)
	var i: int = j["next"]
	if i >= hits.size():
		return _knife_pose(j, cuts[-1], 0.004, 0.0, -0.02)
	var hit: float = hits[i]
	var single := hits.size() == 1
	if i == 0:
		var wind := 0.09 if single else 0.03
		var down := 0.11 if single else 0.08
		var high := _knife_pose(j, cuts[0], top + wind, -0.3 if single else -0.22, 0.02)
		if t < hit - down:
			# erst muss die Hand am Griff sein, dann hebt sie es im Bogen herüber
			# (eine andere Figur braucht länger: sie beugt sich erst hin)
			var wait := 0.13 if k.holding._own(j["who"]) else 0.24
			var u := clampf((t - wait) / (hit - down - wait), 0.0, 1.0)
			var e := smoothstep(0.0, 1.0, u)
			var a: Transform3D = kn["from"]
			var lift := sin(minf(u * 1.3, 1.0) * PI) * 0.07
			return Transform3D(a.basis.slerp(high.basis, smoothstep(0.0, 0.8, u)), a.origin.lerp(high.origin, e) + Vector3(0, lift, 0))
		var v := clampf((t - hit + down) / down, 0.0, 1.0)
		v *= v
		return _knife_pose(j, cuts[0], lerpf(top + wind, 0.004, v), lerpf(-0.3 if single else -0.22, 0.0, v), lerpf(0.02, -0.02, v))
	# zwischen zwei Schnitten: hoch, ein Stück nach links, hinunter
	var before: float = hits[i - 1]
	var u := clampf((t - before) / (hit - before), 0.0, 1.0)
	var h: float
	if u < 0.55:
		h = smoothstep(0.08, 0.55, u)
	else:
		h = 1.0 - pow((u - 0.55) / 0.45, 1.7)
	var y := lerpf(0.004, top - 0.015, h)
	var z := lerpf(-0.02, 0.012, h)
	if saw > 0.0 and u > 0.4:
		# Brot wird gesägt: langsamer hinunter, dabei vor und zurück
		y = lerpf(0.004, top - 0.015, 1.0 - smoothstep(0.42, 1.0, u))
		z += sin((u - 0.4) / 0.6 * TAU * 1.5) * saw
	return _knife_pose(j, lerpf(cuts[i - 1], cuts[i], smoothstep(0.25, 0.6, u)), y, -0.2 * h, z)


func _home(kn: Dictionary, j: Dictionary) -> void:
	if not is_same(kn["job"], j) or kn["home"] >= 0.0:
		return
	kn["home"] = 0.0
	kn["from"] = (kn["node"] as Node3D).transform


func _go_home(kn: Dictionary, delta: float) -> void:
	var node: Node3D = kn["node"]
	kn["home"] += delta
	var u := clampf(float(kn["home"]) / 0.25, 0.0, 1.0)
	var a: Transform3D = kn["from"]
	var b: Transform3D = kn["rest"]
	var e := u * u * (3.0 - 2.0 * u)
	node.transform = Transform3D(a.basis.slerp(b.basis, smoothstep(0.15, 0.95, u)), a.origin.lerp(b.origin, e) + Vector3(0, sin(pow(u, 0.8) * PI) * 0.09, 0))
	if u >= 1.0:
		node.transform = b
		kn["home"] = -1.0
		kn["job"] = null
		if not is_same(kn, _knives[0]):
			node.visible = false


## Weggelaufen: die Hände lassen los, statt lang und länger zu werden (das Schneiden geht zu Ende).
func _let_go(j: Dictionary) -> void:
	var who: int = j["who"]
	if j.has("gone") or j["t"] >= float(j["end"]) or not k._present(who) or k._player_pos(who).distance_to((j["at"] as Vector3) * Vector3(1, 0, 1)) < FAR:
		return
	j["gone"] = true
	k.holding.release(who)
