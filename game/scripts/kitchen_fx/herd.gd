extends RefCounted
## Kochen auf dem Herd (τηγάνι auf το μάτι): Pfanne aufsetzen, Platten glühen langsam auf, Essen wird allmählich gar, Öl sprudelt,
## Dampf, Uhr mit Häkchen, Abkühlen. Alles folgt aus dem Zustand (Pfanne, Garfortschritt, Schalter), läuft also auf jedem Gerät von
## selbst; hier wird nie der Spielstand geändert (außer in put_on, das nur der Host ruft).
##
## kitchen.gd ruft: tick(delta) jedes Bild, food(it) beim Neuaufbau der Pfanne, put_on(uid, platz) beim Abstellen auf dem Kochfeld.

const Ing := preload("res://scripts/ingredients.gd")
const Items := preload("res://scripts/items.gd")
const Shapes := preload("res://scripts/shapes.gd")
const Dish := preload("res://scripts/dish.gd")
const World := preload("res://scripts/world.gd")
const UI := preload("res://scripts/ui_theme.gd")

## Aufglühen und Verlöschen der Platten, Heißwerden und Abkühlen der Pfanne (Sekunden)
const GLOW_UP := 1.7
const GLOW_DOWN := 3.0
const WARM_UP := 0.7
const COOL_DOWN := 3.5
## Halbmesser des Pfannenbodens: über diese Kante kippelt sie
const RIM := 0.09
## Käse schmilzt zuerst (bis MELTED), dann klappt die zweite Scheibe zu, die bis dahin am Rand lehnt (ab LID, in LID_FALL), und bräunt
const MELTED := 0.42
const LID := 0.44
const LID_FALL := 0.075

var k: Node3D
## Wie hart es in der Pfanne brutzelt (0 … 1) und wo; kitchen.gd gibt es an den Klang weiter
var sizzle := 0.0
var pan_at := Vector3.ZERO

var _fire := 0.0          # Glut der Platten
var _heat := 0.0          # Hitze der Pfanne
var _shown := 0.0         # gezeigter Garfortschritt (bei Mitspielenden zwischen den Meldungen des Hosts weitergezählt)
var _uid := 0
var _rested := false
var _was_cooked := false
var _rock := 0.0          # Kippeln: Stärke, Zeit, Richtung
var _rock_t := 9.0
var _rock_dir := 0.0
var _next_rock := 0.0
var _hop := 0.0
var _hop_t := 9.0
var _idle := 0.0          # wie lange der Herd schon umsonst an ist
var _time := 0.0
var _clock_size := 0.0
var _pop := 9.0
var _lid_down := false

var _food: Node3D         # Inhalt der Pfanne (gehört zum Aussehen des Dings)
var _lid: Node3D
var _lid_at := Transform3D()
var _discs: Node3D        # Salami, die auf dem Käse liegt
var _glow: MultiMeshInstance3D
var _glow_mat: StandardMaterial3D
var _steam: CPUParticles3D
var _spit: CPUParticles3D
var _clock: MeshInstance3D
var _clock_mat: ShaderMaterial
var _number: Label3D
var _word: Label3D

static var _meshes := {}
static var _mats := {}


func _init(kitchen: Node3D) -> void:
	k = kitchen


# ---------------------------------------------------------------- Abstellen (Host)

## Die Pfanne auf die Platte: im Bogen darüber, kurz zielen, dann mit Gewicht aufsetzen. Der Griff zeigt dabei nach vorn.
func put_on(uid: int, spot: Vector3) -> void:
	var it: Dictionary = k.items[uid]
	var node: RigidBody3D = it["node"]
	it["holder"] = 0
	it["busy"] = true
	it["on"] = 0
	var from := node.global_position
	var above := spot + Vector3(0, 0.055, 0)
	var q0 := node.global_basis.get_rotation_quaternion()
	var q1 := Quaternion(Vector3.UP, clampf(wrapf(node.global_rotation.y, -PI, PI), -0.45, 0.8))
	var tw := node.create_tween()
	tw.tween_method(func(t: float):
		node.global_position = from.lerp(above, t) + Vector3(0, sin(t * PI) * 0.06, 0)
		node.quaternion = q0.slerp(q1, smoothstep(0.0, 0.9, t)), 0.0, 1.0, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(node, "global_position", spot, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		it["busy"] = false
		k._set_loose(it, true))


# ---------------------------------------------------------------- jedes Bild

func tick(delta: float) -> void:
	_time += delta
	var on: bool = k.world.is_on("hob")
	_fire = move_toward(_fire, 1.0 if on else 0.0, delta / (GLOW_UP if on else GLOW_DOWN))
	_show_glow()
	var it := {}
	var uid := 0
	for u in k.items:
		if k.items[u]["id"] == "tigani":
			it = k.items[u]
			uid = u
			break
	if uid != _uid:
		_uid = uid
		_heat = 0.0
		_shown = float(it.get("cook", 0.0))
		_was_cooked = bool(it.get("cooked", false))
		_rested = false
		_rock_t = 9.0
		_hop_t = 9.0
	if uid == 0:
		sizzle = 0.0
		if _steam != null:
			_steam.emitting = false
			_spit.emitting = false
		_show_clock(delta, 0.0, false)
		_lamp(on, delta, false)
		return
	var node: Node3D = it["node"]
	pan_at = node.global_position
	var rest: bool = int(it["holder"]) == 0 and not it["busy"] and World.station_at(pan_at) == "hob"
	var cooking: bool = it["cooking"]
	var full: bool = not (it["in"] as Dictionary).is_empty()
	if rest and not _rested:
		# aufgesetzt: kippelt kurz über den Rand aus
		_start_rock(0.075)
		_start_hop(0.006 if full else 0.0)
	_rested = rest
	var warm := smoothstep(0.25, 0.9, _fire) if rest and on else 0.0
	_heat = move_toward(_heat, warm, delta / (WARM_UP if warm > _heat else COOL_DOWN))
	_progress(it, cooking, delta)
	if bool(it["cooked"]) and not _was_cooked and full:
		_ready()
	_was_cooked = it["cooked"]
	# ab und zu ruckelt es im heißen Fett
	if rest and full and _heat > 0.9 and _time > _next_rock:
		if _next_rock > 0.0 and _rock_t > 0.8:
			_start_rock(0.02 if cooking else 0.01)
			_start_hop(0.009 if cooking else 0.0)
		_next_rock = _time + (1.15 + 0.5 * sin(_time * 7.0)) * (1.0 if cooking else 2.2)
	_show_pan(it, delta)
	_show_food(it, cooking)
	var seen: bool = node.visible
	var oil: bool = (it["in"] as Dictionary).has("ladi")
	var strong := (1.0 if cooking else 0.4) if full else 0.0
	if (it["in"] as Dictionary).size() == 1:
		strong = 0.3 if oil else 0.15
	_show_steam(_heat * strong if seen else 0.0, node, cooking and oil and seen)
	sizzle = _heat * strong * (1.0 if oil else 0.75) if rest else 0.0
	_show_clock(delta, _shown, rest and full and (cooking or bool(it["cooked"])) and seen, bool(it["cooked"]))
	_lamp(on, delta, cooking)


## Der gezeigte Fortschritt. Der Host weiß ihn genau, die anderen bekommen nur Zehntel: dazwischen läuft er gleichmäßig weiter.
func _progress(it: Dictionary, cooking: bool, delta: float) -> void:
	var real: float = 1.0 if it["cooked"] else float(it["cook"])
	if k.online_role != "client" or not cooking:
		if absf(real - _shown) > 0.11 or k.online_role != "client":
			_shown = real
		return
	_shown = clampf(_shown + delta / float(k.cook_seconds["hob"]), real, minf(real + 0.1, 0.995))


func _start_rock(strength: float) -> void:
	_rock = strength
	_rock_t = 0.0
	_rock_dir = _time * 2.4


func _start_hop(height: float) -> void:
	_hop = height
	_hop_t = 0.0


## Fertig: die Pfanne macht einen Hüpfer, das Essen springt hoch, die Uhr klingelt und wird grün.
func _ready() -> void:
	_start_rock(0.055)
	_start_hop(0.034)
	_pop = 0.0
	k.sfx.play("ring", pan_at, 0.0)


# ---------------------------------------------------------------- Pfanne und Essen

func _show_pan(it: Dictionary, delta: float) -> void:
	_rock_t += delta
	_hop_t += delta
	var visual: Node3D = it["visual"]
	if not is_instance_valid(visual):
		return
	var a := _rock * exp(-7.5 * _rock_t) * cos(_rock_t * 27.0) if _rock_t < 0.8 else 0.0
	if not _rested:
		a = 0.0
	visual.rotation = Vector3(cos(_rock_dir), 0, sin(_rock_dir)) * a
	visual.position.y = absf(sin(a)) * RIM


## Beim Anrichten führt anrichten.gd den Inhalt weiter: hier nicht mehr anfassen.
func let_go() -> void:
	_food = null
	_lid = null
	_discs = null


func _show_food(it: Dictionary, cooking: bool) -> void:
	if not is_instance_valid(_food):
		return
	var hop := 0.0
	if _hop_t < 0.36:
		hop = _hop * sin(_hop_t / 0.36 * PI)
	elif _hop_t < 0.52:
		hop = _hop * 0.18 * sin((_hop_t - 0.36) / 0.16 * PI)
	var c := _shown
	var brown := smoothstep(0.04, 1.0, c)
	if it["in"].has("patata"):
		var fries := _mat("fries")
		fries.set_shader_parameter("cook", brown)
		fries.set_shader_parameter("gloss", smoothstep(0.1, 0.6, c))
		fries.set_shader_parameter("shake", 0.0016 * _heat if cooking else 0.0)
		fries.set_shader_parameter("hop", hop * 1.3)
	if it["in"].has("ladi"):
		var oil := _mat("oil")
		oil.set_shader_parameter("heat", _heat if _rested else _heat * 0.4)
		oil.set_shader_parameter("busy", (1.0 if cooking else 0.35) if it["in"].has("patata") else 0.0)
	if it["in"].has("psomi") or it["in"].has("tyri") or it["in"].has("salami"):
		_food.position.y = _food.get_meta("y") + hop * 0.6
		_mat("bread").set_shader_parameter("cook", brown)
		_mat("bread").set_shader_parameter("melt", brown)
		var cheese := _mat("cheese")
		cheese.set_shader_parameter("cook", smoothstep(0.08, MELTED, c))
		cheese.set_shader_parameter("melt", smoothstep(0.08, MELTED, c))
		cheese.set_shader_parameter("gloss", smoothstep(0.1, MELTED, c))
		_show_lid(c)


## Die zweite Scheibe: lehnt aufgeklappt am Pfannenrand (dort landet sie beim Hineingeben), klappt auf den geschmolzenen Käse,
## federt nach und bekommt ihre Grillstreifen. Salami, die auf dem Käse liegt, sinkt mit ihm.
func _show_lid(c: float) -> void:
	if is_instance_valid(_discs):
		_discs.position.y = -(Dish.TOAST_CHEESE - 0.006) * smoothstep(0.08, MELTED, c)
	if not is_instance_valid(_lid):
		return
	var t := clampf((c - LID) / LID_FALL, 0.0, 1.0)
	var toasted := smoothstep(LID + LID_FALL, 1.0, c)
	_mat("lid").set_shader_parameter("cook", toasted)
	_mat("lid").set_shader_parameter("melt", toasted)
	var e := t * t * (1.6 - 0.6 * t)
	var open := Dish.LID_OPEN
	_lid.transform = Transform3D(Basis(open.basis.get_rotation_quaternion().slerp(_lid_at.basis.get_rotation_quaternion(), e)),
		open.origin.lerp(_lid_at.origin, e) + Vector3(0, sin(t * PI) * 0.045, 0))
	var down := t >= 1.0
	if down and not _lid_down and c < 0.8:
		k.sfx.play("plop", pan_at)
		_start_rock(0.03)
		_start_hop(0.004)
	_lid_down = down


## Was in der Pfanne liegt (statt Dish.in_vessel): dieselben Dinge, aber sie können allmählich gar werden.
func food(it: Dictionary) -> Node3D:
	var inside: Dictionary = k.put_fx.shown(it["node"], it["in"])
	var root := Node3D.new()
	_food = root
	_lid = null
	_discs = null
	if inside.has("ladi"):
		var oil := MeshInstance3D.new()
		oil.mesh = _oil_mesh()
		oil.material_override = _mat("oil")
		oil.position.y = 0.0075
		oil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(oil)
	if inside.has("patata"):
		var heap := _piece(root, _fries_mesh(), "fries")
		heap.scale = Dish.PAN_HEAP
	if inside.has("psomi") or inside.has("tyri") or inside.has("salami"):
		_toast(root, inside, false)
	root.set_meta("y", 0.013)
	root.position.y = 0.013
	if it["cooked"]:
		_shown = 1.0
		_lid_down = true
	_show_food(it, it["cooking"])
	return root


## Die Stücke von `id` einzeln, wie Dish.loose: fürs Hineingeben (hineingeben.gd). Beim Brot ist das zweite der Deckel.
func loose(inside: Dictionary, id: String) -> Array:
	var root := Node3D.new()
	if id == "patata":
		var heap := Node3D.new()
		heap.scale = Dish.PAN_HEAP
		root.add_child(heap)
		Dish.fries_apart(heap)
		Dish._tag(heap, id)
	else:
		# vom letzten Toast sind die Materialien vielleicht noch gar
		for what in ["bread", "lid", "cheese"]:
			for v in ["cook", "melt", "gloss"]:
				_mat(what).set_shader_parameter(v, 0.0)
		_toast(root, inside, true)
	return Dish.pick(root, id)


## Aufbau und Maße wie Dish._toast (so liegt es danach auch auf dem Teller). apart: nur bauen, Stücke einzeln
func _toast(root: Node3D, inside: Dictionary, apart: bool) -> void:
	var p := Node3D.new()
	p.scale = Vector3.ONE * 0.92
	p.position.y = -0.004
	root.add_child(p)
	var size := 0.165 / 2.0324
	var y := 0.01
	if inside.has("psomi"):
		var bread := _piece(p, _bread_mesh(), "bread")
		bread.scale = Vector3.ONE * size
		bread.position.y = y
		_like(bread, "bread_slice", 2.0324)
		Dish._tag(p, "psomi")
		y += Dish.TOAST_BREAD
	var shut := y
	for id in inside:
		if id == "salami":
			var discs := Node3D.new()
			p.add_child(discs)
			for i in 5:
				var a := TAU * i / 5.0 + 0.3
				Items.salami_disc(discs, Vector3(cos(a) * 0.041, y + (i % 2) * 0.0035, sin(a) * 0.036), 0.031).rotation = Vector3(0.03, i * 0.7, -0.05)
			discs.set_meta("of", "")
			if apart:
				Dish._tag(discs, "salami")
			else:
				Items.bake(discs)
				if y > shut:
					_discs = discs
			y += 0.0095
			shut += 0.0095
		elif id == "tyri":
			var cheese := _piece(p, _cheese_mesh(), "cheese")
			cheese.position.y = y
			_like(cheese, "cheese_slice", 0.132)
			Dish._tag(p, "tyri")
			y += Dish.TOAST_CHEESE
			shut += 0.006
	if inside.has("psomi"):
		var lid := Node3D.new()
		p.add_child(lid)
		var slice := _piece(lid, _bread_mesh(), "lid")
		slice.scale = Vector3.ONE * size
		_like(slice, "bread_slice", 2.0324)
		lid.transform = Dish.LID_OPEN
		Dish._tag(p, "psomi")
		if not apart:
			_lid = lid
			_lid_at = Transform3D(Basis.from_euler(Vector3(0.025, -0.13, 0.02)), Vector3(-0.006, shut, -0.006))


## Dieses Stück sieht roh so aus wie die Form `what` in der Hand und ist (in seinen eigenen Maßen) `wide` breit.
func _like(m: MeshInstance3D, what: String, wide: float) -> void:
	m.set_meta("like", what)
	m.set_meta("wide", wide)


func _piece(parent: Node3D, mesh: Mesh, mat: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _mat(mat)
	parent.add_child(m)
	return m


## Es gibt nur eine Pfanne: je Teil ein Material, das bleibt.
static func _mat(what: String) -> ShaderMaterial:
	if not _mats.has(what):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/hot_oil.gdshader") if what == "oil" else preload("res://shaders/cooking.gdshader")
		if what in ["bread", "lid", "cheese"]:
			m.set_shader_parameter("uneven", 0.0)
		_mats[what] = m
	return _mats[what]


# ---------------------------------------------------------------- Formen (einmal gebaut)

## Eine fertige Form mit rohem Zustand: raw(i, farbe, ort) -> [Farbe roh, Stück 0…1, Ort roh, spät 0/1, Ort fertig]
static func _cookable(from: Mesh, raw: Callable) -> ArrayMesh:
	var src := from.surface_get_arrays(0)
	var vs: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var cs: PackedColorArray = src[Mesh.ARRAY_COLOR]
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	for i in vs.size():
		var r: Array = raw.call(i, cs[i], vs[i])
		var c: Color = r[0]
		var p: Vector3 = r[2]
		c0.append_array([c.r, c.g, c.b, r[1]])
		c1.append_array([p.x, p.y, p.z, r[3]])
		vs[i] = r[4]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = src[Mesh.ARRAY_NORMAL]
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = src[Mesh.ARRAY_INDEX]
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_CUSTOM1] = c1
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {},
		(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
	return out


static func _fries_mesh() -> Mesh:
	if not _meshes.has("fries"):
		var both := []
		for raw in [true, false]:
			var holder := Node3D.new()
			Dish._fries_heap(holder, raw)
			both.append((holder.get_child(0) as MeshInstance3D).mesh)
			holder.free()
		var pale: PackedColorArray = (both[0] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		_meshes["fries"] = _cookable(both[1], func(i: int, _c: Color, p: Vector3):
			return [pale[i] if i < pale.size() else Shapes.POTATO_RAW, float(i / 24) / 60.0, p, 0.0, p])
	return _meshes["fries"]


static func _bread_mesh() -> Mesh:
	if not _meshes.has("bread"):
		_meshes["bread"] = _cookable(Shapes.mesh("bread_toasted"), func(_i: int, c: Color, p: Vector3):
			# Streifen: roh noch nicht zu sehen; Rinde bleibt Rinde
			var stripe := c.v < 0.5
			var crust := not stripe and c.v < 0.66
			return [Shapes.CRUST if crust else (Shapes.CRUMB if stripe or c.v > 0.86 else Shapes.CRUMB.darkened(0.06)), 0.0,
				Vector3(p.x, minf(p.y, 0.199), p.z), 1.0 if stripe else 0.0, p])
	return _meshes["bread"]


## Käse: roh eine eckige Scheibe, geschmolzen eine Lache, die an den Seiten über das Brot läuft und herunterhängt.
static func _cheese_mesh() -> Mesh:
	if not _meshes.has("cheese"):
		var s := 0.165 / 2.0324
		_meshes["cheese"] = _cookable(Shapes.mesh("cheese_melted"), func(_i: int, c: Color, p: Vector3):
			var a := atan2(p.z, p.x)
			var rel := clampf(Vector2(p.x, p.z).length() / Shapes._splash(a, 0.102, 0.07), 0.0, 1.0)
			var dir := Vector3(cos(a), 0, sin(a))
			var edge := Shapes._box_shape(a, 0.066, 0.064, 9.0)
			var hole := c.g < 0.5 and c.b < 0.15
			var pale := c.b > 0.5
			var raw := dir * edge * minf(rel * 1.06, 1.0) + Vector3(0, 0.0 if p.y < 0.0005 else (0.0085 if rel < 0.985 else 0.007), 0)
			if hole or pale:
				raw.y = 0.009 if hole else 0.0075
			var out := Vector3(p.x * 0.87, p.y * 1.6, p.z * 0.83) * (1.0 + 0.1 * pow(rel, 4.0) * pow(maxf(sin(a * 5.0 + 0.8), 0.0), 2.0))
			var over := Vector2(out.x, out.z).length() - Shapes._toast_shape(a) * s * 0.985
			out.y -= maxf(over, 0.0) * 1.3
			return [Color("d98408") if hole else Color("ffb02a").darkened(0.08 if rel > 0.97 else 0.0), 0.0, raw, 0.0, out])
	return _meshes["cheese"]


static func _oil_mesh() -> Mesh:
	if not _meshes.has("oil"):
		var m := PlaneMesh.new()
		m.size = Vector2.ONE * 0.204
		_meshes["oil"] = m
	return _meshes["oil"]


# ---------------------------------------------------------------- Platten, Dampf, Uhr

func _show_glow() -> void:
	if _glow == null:
		if _fire <= 0.0:
			return
		_build_glow()
	_glow.visible = _fire > 0.0
	if not _glow.visible:
		return
	# erst dunkelrot, dann orange; ganz heiß atmet die Glut ein wenig
	var red := smoothstep(0.0, 0.6, _fire)
	var hot := smoothstep(0.35, 1.0, _fire)
	var breathe := 1.0 + 0.05 * sin(_time * 2.1) * hot
	_glow_mat.albedo_color = Color(0.55, 0.03, 0.01).lerp(Color(1.0, 0.33, 0.05), hot) * red * breathe


func _build_glow() -> void:
	var g := Gradient.new()
	# Heizspirale (helle Ringe), außen ein weicher Schein auf dem Blech
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.34, 0.38, 0.42, 0.46, 0.5, 0.54, 0.58, 0.62, 0.66, 0.7, 0.84, 1.0])
	var levels := [0.5, 0.5, 0.3, 0.95, 0.95, 0.4, 0.95, 0.95, 0.4, 0.95, 0.95, 0.3, 0.09, 0.0]
	var cols := PackedColorArray()
	for v in levels:
		cols.append(Color(v, v, v))
	g.colors = cols
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.albedo_texture = tex
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 0.4
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = plane
	mm.instance_count = 4
	var i := 0
	for x in [-0.26, 0.26]:
		for z in [-0.22, 0.22]:
			mm.set_instance_transform(i, Transform3D(Basis(), World.STOVE_POS + Vector3(x, 0.9365, z)))
			i += 1
	_glow = MultiMeshInstance3D.new()
	_glow.multimesh = mm
	_glow.material_override = _glow_mat
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.add_child(_glow)


func _show_steam(strength: float, node: Node3D, spit: bool) -> void:
	if _steam == null:
		if strength <= 0.0:
			return
		_build_steam()
	_steam.global_position = node.global_position + Vector3(0, 0.05, 0)
	_steam.emitting = strength > 0.05
	_steam.color = Color(1, 1, 1, clampf(strength, 0.0, 1.0))
	_spit.global_position = node.global_position + Vector3(0, 0.03, 0)
	_spit.emitting = spit and _heat > 0.7


func _build_steam() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.render_priority = -3
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.1
	quad.material = m
	_steam = CPUParticles3D.new()
	_steam.mesh = quad
	_steam.amount = 12
	_steam.lifetime = 1.7
	_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_steam.emission_sphere_radius = 0.05
	_steam.direction = Vector3.UP
	_steam.spread = 10.0
	_steam.initial_velocity_min = 0.13
	_steam.initial_velocity_max = 0.24
	_steam.gravity = Vector3(0.015, 0.05, 0.0)
	var grow := Curve.new()
	grow.max_value = 2.5
	grow.add_point(Vector2(0, 0.6))
	grow.add_point(Vector2(1, 2.1))
	_steam.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0)])
	_steam.color_ramp = fade
	_steam.emitting = false
	k.add_child(_steam)
	# winzige Fettspritzer
	var ball := SphereMesh.new()
	ball.radius = 0.0028
	ball.height = 0.0056
	ball.radial_segments = 6
	ball.rings = 3
	ball.material = Items.mat(Color(1.0, 0.82, 0.3))
	_spit = CPUParticles3D.new()
	_spit.mesh = ball
	_spit.amount = 5
	_spit.lifetime = 0.4
	_spit.randomness = 0.6
	_spit.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_spit.emission_sphere_radius = 0.07
	_spit.direction = Vector3.UP
	_spit.spread = 25.0
	_spit.initial_velocity_min = 0.45
	_spit.initial_velocity_max = 0.8
	_spit.gravity = Vector3(0, -4.5, 0)
	_spit.emitting = false
	k.add_child(_spit)


## Uhr über der Pfanne: Ring und Sekunden, danach das Häkchen, solange die fertige Pfanne auf dem Herd steht.
func _show_clock(delta: float, c: float, shown: bool, cooked := false) -> void:
	_clock_size = move_toward(_clock_size, 1.0 if shown else 0.0, delta * (4.5 if shown else 7.0))
	if _clock == null:
		if not shown:
			return
		_build_clock()
	_clock.visible = _clock_size > 0.0
	_number.visible = _clock_size > 0.6 and shown and not cooked
	_word.visible = _number.visible
	if not _clock.visible:
		return
	_pop += delta
	var s := _clock_size * _clock_size * (3.0 - 2.0 * _clock_size)
	if _pop < 0.7:
		s *= 1.0 + 0.45 * exp(-6.0 * _pop) * cos(_pop * 15.0)
	elif cooked:
		s *= 0.86 + 0.03 * sin(_time * 3.0)
	_clock_mat.set_shader_parameter("size", 0.15 * s)
	_clock_mat.set_shader_parameter("progress", c)
	_clock_mat.set_shader_parameter("ready", 1.0 if cooked else 0.0)
	if shown:
		_clock.global_position = pan_at + Vector3(0, 0.27, 0)
		_number.global_position = _clock.global_position
		_word.global_position = _clock.global_position
		var left := str(maxi(ceili((1.0 - c) * float(k.cook_seconds["hob"])), 1))
		if _number.text != left:
			_number.text = left


func _build_clock() -> void:
	_clock_mat = ShaderMaterial.new()
	_clock_mat.shader = preload("res://shaders/cook_clock.gdshader")
	_clock_mat.render_priority = -2
	_clock = MeshInstance3D.new()
	_clock.mesh = QuadMesh.new()
	_clock.material_override = _clock_mat
	_clock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.add_child(_clock)
	_number = World.label(k, "", Vector3.ZERO, 0.0012)
	_word = World.label(k, "Περίμενε…", Vector3.ZERO, 0.0009)
	_word.offset = Vector2(0, 122)
	for l: Label3D in [_number, _word]:
		l.no_depth_test = true
		l.fixed_size = true
		l.modulate = UI.SUN_LIGHT
	_number.modulate = UI.CREAM


## Herd an, aber es gart nichts: nach einer Weile klopft das Lämpchen am Schalter sanft („schalte mich aus“).
func _lamp(on: bool, delta: float, cooking: bool) -> void:
	_idle = _idle + delta if on and not cooking else 0.0
	var lamp: Node3D = k.world.doors[k.world.switches["hob"]]["show"][-1]
	lamp.scale = Vector3.ONE * (1.0 + (0.8 * pow(0.5 + 0.5 * sin(_idle * 4.5), 2.0) if _idle > 2.5 else 0.0))
