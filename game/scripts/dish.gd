extends RefCounted
## Wie das Gericht auf dem Tisch aussieht. Jede Zutat bekommt im Gericht ihre echte Form:
## Tomatenscheiben und Gurkenscheiben im Salat, ein Stück Feta obendrauf, Olivenöl als glänzende Tropfen,
## Salz und Ρίγανη als Krümel, auf der Pizza Teig → Soße → Käse → Salami → Olivenringe usw.
## Gemüse, Obst und Belag liegen in der Reihenfolge, in der sie kamen (done merkt sie sich); alles andere hat feste Plätze.
##
## Koordinaten: Ursprung = Mitte des Gefäßes, etwa auf Höhe seines Bodens.
## Im μπολ passt alles in einen Kreis mit ~0.13 Radius, auf dem πιάτο in ~0.2.

const Items := preload("res://scripts/items.gd")
const Shapes := preload("res://scripts/shapes.gd")
const OvenPizza := preload("res://scripts/kitchen_fx/ofen_pizza.gd")
const Bahn := preload("res://scripts/kitchen_fx/ruehrbahn.gd")

const HERB := Color(0.27, 0.45, 0.16)
const SALT := Color(0.98, 0.98, 0.98)
const PEPPER := Color(0.12, 0.1, 0.09)
const OIL := Color(0.96, 0.78, 0.12, 0.72)
## In der dunklen Pfanne: deckender, sonst wird es braun
const PAN_OIL := Color(1.0, 0.74, 0.05, 0.92)
const CHEESE := Shapes.CHEESE
const FILL := 1.09
## loose() baut gerade einzelne Stücke: auch die fertig belegte Pizza dann nicht als ein Mesh
static var _apart := false
const OLIVE_R := 0.027 * 0.38
## Pommes: Anzahl der Stäbchen, Größe des Haufens in der Pfanne, Farbe der Enden
const FRIES := 60
const PAN_HEAP := Vector3(0.82, 0.8, 0.82)
const FRIED_TIP := Color("d98a1c")


## finished = alle Zutaten sind drin (dann z. B. getoastet bzw. gebacken)
static func build(rec: Dictionary, done: Dictionary, finished: bool) -> Node3D:
	var root := Node3D.new()
	_fill(root, rec, done, finished)
	return Items.bake(root)


static func _fill(root: Node3D, rec: Dictionary, done: Dictionary, finished: bool) -> void:
	# in der Schüssel (0,36 m) liegt es bis an die Wand
	var full := Node3D.new()
	full.scale = Vector3.ONE * FILL
	root.add_child(full)
	match rec.get("key", ""):
		"salad":
			_salad(full, done)
		"toast":
			_toast(root, done, finished)
		"pizza":
			if finished and _pizza_full(done):
				root.add_child(OvenPizza.node(_pizza.bind(done, false), true, _cheese_last(done)))
			else:
				_pizza(root, done, finished)
		"fruit":
			_fruit(full, done)
			if finished:
				_stirred(full)
		"fries":
			_fries(full, done)
		"tzatziki":
			_tzatziki(root, done, finished)
			if finished:
				_stirred(root)


## Die Stücke von `id` einzeln, jedes schon dort, wo es im fertigen Zwischenstand liegt: fürs Hineingeben
## (kitchen_fx/hineingeben.gd). inside = was dann alles darin ist, vessel = "" für das Gericht auf dem Tisch.
## Ergebnis: [Node3D ohne Eltern …]. Für die Pfanne gibt es dasselbe in herd.gd.
static func loose(rec: Dictionary, vessel: String, inside: Dictionary, id: String) -> Array:
	var root := Node3D.new()
	_apart = true
	if vessel == "":
		_fill(root, rec, inside, false)
	else:
		_fill_vessel(root, vessel, inside, false)
	_apart = false
	return pick(root, id)


## Die zu `id` gehörenden Stücke (_tag) aus root herausnehmen, mit ihrer Lage in root; root wird aufgeräumt.
static func pick(root: Node3D, id: String) -> Array:
	var out := []
	for n in root.find_children("*", "Node3D", true, false):
		if n.get_meta("of", "") != id:
			continue
		var xf: Transform3D = n.transform
		var up: Node = n.get_parent()
		while up != root:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		n.get_parent().remove_child(n)
		n.transform = xf
		out.append(n)
	root.free()
	return out


## Alles, was seit dem letzten Mal dazugekommen ist, gehört zu dieser Zutat.
static func _tag(p: Node3D, id: String) -> void:
	for c in p.get_children():
		if not c.has_meta("of"):
			c.set_meta("of", id)


## Was in einem Kochgefäß liegt (Ursprung = Mitte seines Bodens): im ταψί die Pizza, im τηγάνι Öl,
## Kartoffeln oder das Τοστ. cooked = fertig gebraten bzw. gebacken.
static func in_vessel(vessel: String, inside: Dictionary, cooked: bool) -> Node3D:
	var root := Node3D.new()
	_fill_vessel(root, vessel, inside, cooked)
	return Items.bake(root)


static func _fill_vessel(root: Node3D, vessel: String, inside: Dictionary, cooked: bool) -> void:
	if inside.is_empty():
		return
	if vessel == "tapsi":
		var pizza := Node3D.new()
		pizza.position.y = 0.002
		root.add_child(pizza)
		if _pizza_full(inside) and not _apart:
			# fertig belegt: ein Mesh, das im Ofen stufenlos backt (kitchen_fx/ofen.gd)
			pizza.add_child(OvenPizza.node(_pizza.bind(inside, false), false, _cheese_last(inside)))
			OvenPizza.live().set_shader_parameter("bake", 1.0 if cooked else 0.0)
			return
		_pizza(pizza, inside, cooked)
		return
	if inside.has("ladi"):
		# Öl bedeckt den Pfannenboden
		var oil := Items.disc(root, 0.096, 0.004, Vector3(0, 0.003, 0), PAN_OIL)
		oil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Items.gloss(oil, 0.2)
		var m := oil.material_override as StandardMaterial3D
		m.metallic_specular = 0.5
		m.emission_enabled = true
		m.emission = Color(PAN_OIL * 0.35, 1.0)
	if inside.has("patata"):
		var heap := Node3D.new()
		heap.scale = PAN_HEAP
		root.add_child(heap)
		_fries_heap(heap, not cooked)
		_tag(heap, "patata")
	if inside.has("psomi") or inside.has("tyri") or inside.has("salami"):
		var toast := Node3D.new()
		toast.scale = Vector3.ONE * 0.92
		toast.position.y = -0.004
		root.add_child(toast)
		_toast(toast, inside, cooked)


# ---------------------------------------------------------------- Rezepte

## In der Schüssel liegt alles in Schichten: jede Zutat verteilt sich gleichmäßig über den ganzen Kreis (_layer),
## die nächste liegt darüber. So sieht jeder Zwischenstand ordentlich aus und am Ende ist die Schüssel voll.

static func _salad(p: Node3D, done: Dictionary) -> void:
	if done.has("ntomata"):
		_layer(p, 9, 0.1, _level(done, "ntomata", SALAD_Y), 0.38, 0.0, func(_i): return _wrap(func(n): Items.tomato_disc(n, Vector3.ZERO, 0.039)))
		_tag(p, "ntomata")
	if done.has("angouri"):
		_layer(p, 11, 0.108, _level(done, "angouri", SALAD_Y), 0.45, 1.1, func(_i): return _wrap(func(n): Items.cuke_disc(n, Vector3.ZERO, 0.026)))
		_tag(p, "angouri")
	if done.has("kremmydi"):
		_layer(p, 6, 0.098, _level(done, "kremmydi", SALAD_Y), 0.3, 0.6, func(i): return _shape("onion_rings", [0.075, 0.055, 0.065][i % 3]))
		_tag(p, "kremmydi")
	var top := 0.06
	if done.has("feta"):
		# ein ganzes Stück Feta obendrauf, wie in Griechenland
		Items.feta_slab(p, Vector3(0.004, 0.047, 0.004), 0.125).rotation = Vector3(0.06, 0.5, -0.05)
		_tag(p, "feta")
		top = 0.088
	if done.has("elies"):
		_put_olives(p, "olive", olive_spots("salad", done))
	if done.has("ladi"):
		_drizzle(p, top)
	for id in ["rigani", "alati"]:
		if done.has(id):
			sprinkle(p, "salad", id, done)


## Der Belag liegt so, wie er dazukam. Das Brot sind zwei Scheiben: eine unten, die andere lehnt aufgeklappt am
## Pfannenrand, bis der Käse geschmolzen ist; dann klappt sie als Deckel zu (in der Pfanne: herd.gd, dieselben Maße).
static func _toast(p: Node3D, done: Dictionary, finished: bool) -> void:
	var y := 0.01
	var bread := "bread_toasted" if finished else "bread_slice"
	if done.has("psomi"):
		_at(p, _shape(bread, 0.165), Vector3(0, y, 0))
		_tag(p, "psomi")
		y += TOAST_BREAD
	for id in done:
		if id == "salami":
			for i in 5:
				var a := TAU * i / 5.0 + 0.3
				Items.salami_disc(p, Vector3(cos(a) * 0.041, y + (i % 2) * 0.0035, sin(a) * 0.036), 0.031).rotation = Vector3(0.03, i * 0.7, -0.05)
			_tag(p, "salami")
			y += 0.0095
		elif id == "tyri":
			if finished:
				# geschmolzen: läuft mit welligem Rand über das Brot hinaus
				var melt := Shapes.node("cheese_melted")
				melt.scale = Vector3(0.87, 1.6, 0.83)
				_at(p, melt, Vector3(0, y, 0))
			else:
				_at(p, _shape("cheese_slice", 0.128), Vector3(0, y, 0), Vector3(0, 0.14, 0)).scale.y = 0.6
			_tag(p, "tyri")
			y += 0.006 if finished else TOAST_CHEESE
	if done.has("psomi") or finished:
		if finished:
			# Deckel drauf: ein wenig verdreht, damit man die Füllung sieht
			_at(p, _shape(bread, 0.165), Vector3(-0.006, y, -0.006), Vector3(0.025, -0.13, 0.02))
		else:
			_at(p, _shape(bread, 0.165), LID_OPEN.origin).basis = LID_OPEN.basis


const TOAST_BREAD := 0.0165
## So dick ist die rohe Käsescheibe (geschmolzen 0.006)
const TOAST_CHEESE := 0.0085
## Der aufgeklappte Deckel: steht hinten auf dem Pfannenboden und lehnt am Rand
static var LID_OPEN := Transform3D(Basis(Vector3.RIGHT, 1.05), Vector3(0, 0.075, -0.1))


## Kam der Käse nach der Salami, liegt er (bis zum Backen) auf ihr
static func _cheese_last(done: Dictionary) -> bool:
	return done.has("salami") and done.has("tyri") and done.keys().find("tyri") > done.keys().find("salami")


static func _pizza_full(done: Dictionary) -> bool:
	return done.has_all(["zymi", "saltsa", "tyri", "salami", "elies"])


static func _pizza(p: Node3D, done: Dictionary, finished: bool) -> void:
	var y := 0.004
	if done.has("zymi"):
		_at(p, Shapes.node("pizza_baked" if finished else "pizza_raw"), Vector3(0, y, 0))
		_tag(p, "zymi")
		y += 0.0105
	if done.has("saltsa"):
		_at(p, Shapes.node("sauce"), Vector3(0, y, 0))
		_tag(p, "saltsa")
		y += 0.0025
	var over := not finished and _cheese_last(done)
	if done.has("tyri"):
		if finished:
			_at(p, Shapes.node("cheese_melted"), Vector3(0, y, 0))
			y += 0.0035
		else:
			# geriebener Käse, durch den die Soße schaut
			y += 0.004 if over else 0.0
			Items.specks(p, 130, 0.1, y + 0.002, CHEESE.lightened(0.18), Vector3(0.018, 0.0032, 0.0042), 9, 0.004)
			Items.specks(p, 50, 0.1, y + 0.002, CHEESE, Vector3(0.018, 0.0032, 0.0042), 10, 0.004)
			_tag(p, "tyri")
			y += 0.005 if not over else -0.004   # die Salami liegt dann darunter
	if done.has("salami"):
		for i in 8:
			var a := TAU * i / 7.0
			var r := 0.0 if i == 7 else 0.069
			Items.salami_disc(p, Vector3(cos(a) * r, y, sin(a) * r), 0.0235).rotation = Vector3(0.05 * sin(i), i, 0.05 * cos(i))
		_tag(p, "salami")
		y += 0.0025 + (0.005 if over else 0.0)
	if done.has("elies"):
		_put_olives(p, "olive_ring", olive_spots("pizza", done, y))


static func _fruit(p: Node3D, done: Dictionary) -> void:
	if done.has("karpouzi"):
		_layer(p, 7, 0.1, _level(done, "karpouzi", FRUIT_Y), 0.35, 0.0, func(_i): return _shape("melon_wedge", 0.072))
		_tag(p, "karpouzi")
	if done.has("milo"):
		_layer(p, 6, 0.1, _level(done, "milo", FRUIT_Y), 0.45, 0.5, func(_i): return _shape("apple_half", 0.056))
		_tag(p, "milo")
	if done.has("portokali"):
		_layer(p, 7, 0.108, _level(done, "portokali", FRUIT_Y), 0.5, 1.9, func(_i): return _shape("orange_slice", 0.058))
		_tag(p, "portokali")
	if done.has("banana"):
		_layer(p, 11, 0.1, _level(done, "banana", FRUIT_Y), 0.4, 0.9, func(_i): return _wrap(func(n): Items.banana_disc(n, Vector3.ZERO, 0.0175)))
		_tag(p, "banana")
	if done.has("fraoula"):
		_layer(p, 7, 0.088, _level(done, "fraoula", FRUIT_Y), 0.5, 2.6, func(_i): return _wrap(func(n): _at(n, _shape("strawberry", 0.04), Vector3(0, 0.017, 0.02), Vector3(-PI / 2.0 - 0.2, 0, 0))))
		_tag(p, "fraoula")
	if done.has("kerasi"):
		_layer(p, 3, 0.05, _level(done, "kerasi", FRUIT_Y), 0.2, 0.3, func(_i): return _shape("cherries", 0.055))
		_tag(p, "kerasi")


static func _fries(p: Node3D, done: Dictionary) -> void:
	if done.has("patata"):
		# Kartoffelstäbchen als Haufen; roh hell, mit Öl gebraten golden
		_fries_heap(p, not done.has("ladi"))
		_tag(p, "patata")
	elif done.has("ladi"):
		_drizzle(p, 0.032)
	for id in ["alati", "piperi", "rigani"]:
		if done.has(id):
			sprinkle(p, "fries", id, done)


static func _tzatziki(p: Node3D, done: Dictionary, finished: bool) -> void:
	var top := 0.004
	if done.has("giaourti"):
		_at(p, Bahn.cream() if finished else Shapes.node("cream"), Vector3.ZERO)
		_tag(p, "giaourti")
		top = 0.041
	if done.has("angouri"):
		# geriebene Gurke: Schale dunkel, Fruchtfleisch hell; beim Umrühren verteilt sie sich bis an den Rand (_stirred)
		Items.specks(p, 34, 0.075, top, Items.CUKE_SKIN, Vector3(0.013, 0.003, 0.0045), 11, 0.005)
		Items.specks(p, 40, 0.075, top, Items.CUKE_FLESH, Vector3(0.014, 0.004, 0.006), 12, 0.006)
		_tag(p, "angouri")
	if done.has("skordo"):
		Items.specks(p, 22, 0.08, top + 0.003, Items.GARLIC.darkened(0.06), Vector3(0.007, 0.004, 0.005), 13, 0.004)
		_tag(p, "skordo")
	for id in ["alati", "piperi"]:
		if done.has(id):
			sprinkle(p, "tzatziki", id, done)


# ---------------------------------------------------------------- Gestreutes und Oliven
## Auch für kitchen_fx/streuen.gd: dort fällt jedes Korn und jede Olive genau auf den Platz, an dem sie hier liegt.

static func sprinkle(p: Node3D, key: String, id: String, done: Dictionary) -> void:
	var colour: Color = {"alati": SALT, "piperi": PEPPER, "rigani": HERB}[id]
	var size: Vector3 = {"alati": Vector3.ONE * 0.0042, "piperi": Vector3.ONE * 0.004, "rigani": Vector3(0.0095, 0.0018, 0.0052)}[id]
	match key:
		"salad":
			# die Hälfte oben auf der Feta, der Rest rundherum
			var top := 0.089 if done.has("feta") else 0.061
			var herb := id == "rigani"
			Items.specks(p, 34 if herb else 26, 0.05, top, colour, size, 3 if herb else 5, 0.002)
			Items.specks(p, 26 if herb else 38, 0.105, 0.058, colour, size, 4 if herb else 6, 0.008)
		"fries":
			Items.specks(p, {"alati": 44, "piperi": 34, "rigani": 40}[id], 0.092, 0.06 if done.has("patata") else 0.012, colour, size,
				{"alati": 5, "piperi": 7, "rigani": 3}[id], 0.008, 0.026)
		"tzatziki":
			Items.specks(p, 24 if id == "alati" else 36, 0.09, 0.045 if done.has("giaourti") else 0.008, colour, size, 5 if id == "alati" else 7, 0.003)


## Wo die Oliven liegen: im Salat ganze, auf der Pizza Ringe. y = Oberfläche der Pizza (ohne Angabe aus dem, was schon darauf ist).
static func olive_spots(key: String, done: Dictionary, y := -1.0) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if key == "salad":
		for i in 8:
			# rund um die Feta, nicht darunter
			var a := TAU * i / 8.0 + 0.25 + 0.2 * sin(i * 5.0)
			var r := 0.086 + 0.014 * sin(i * 2.3)
			out.append(Transform3D(Basis.from_euler(Vector3(0.3, i * 1.9, 0.25)) * Basis.from_scale(Vector3.ONE * OLIVE_R),
				Vector3(cos(a) * r, 0.05 + 0.006 * sin(i * 3.1) + OLIVE_R, sin(a) * r)))
		return out
	if y < 0.0:
		y = 0.004 + (0.0105 if done.has("zymi") else 0.0) + (0.0025 if done.has("saltsa") else 0.0) + (0.005 if done.has("tyri") else 0.0) \
			+ (0.0025 if done.has("salami") else 0.0)
	for i in 10:
		var a := TAU * i / 10.0 + 0.35
		var r := 0.036 + 0.054 * float(i % 2)
		out.append(Transform3D(Basis.from_euler(Vector3(0.1, i, 0.1)) * Basis.from_scale(Vector3.ONE * 0.0095), Vector3(cos(a) * r, y + 0.001, sin(a) * r)))
	return out


static func _put_olives(p: Node3D, what: String, spots: Array[Transform3D]) -> void:
	for xf in spots:
		var m := Items.form(what)
		m.transform = xf
		p.add_child(m)


## Umgerührt: jedes Stück liegt dort, wohin der Löffel es geschoben hat (Ende der Spur, siehe kitchen_fx/ruehrbahn.gd).
static func _stirred(p: Node3D) -> void:
	var n := 0
	for c in p.get_children():
		if c is MultiMeshInstance3D:
			var mm := (c as MultiMeshInstance3D).multimesh
			for i in mm.instance_count:
				if n < Bahn.count("yogurt"):
					mm.set_instance_transform(i, Bahn.speck_now(n, mm.get_instance_transform(i), Bahn.STILL))
				n += 1
		elif not c is MeshInstance3D:
			if n < Bahn.count("fruit"):
				(c as Node3D).transform = Bahn.fruit_at(n, Bahn.STILL)
			n += 1


# ---------------------------------------------------------------- Hilfen

const SALAD_Y := {"ntomata": 0.006, "angouri": 0.018, "kremmydi": 0.032}
const FRUIT_Y := {"karpouzi": 0.004, "milo": 0.018, "portokali": 0.028, "banana": 0.044, "fraoula": 0.05, "kerasi": 0.064}


## Höhe einer Schicht: Was später dazukommt, liegt obenauf (niemand legt etwas unter die anderen).
static func _level(done: Dictionary, id: String, levels: Dictionary) -> float:
	var n := 0
	for other in done:
		if other == id:
			break
		if levels.has(other):
			n += 1
	return levels.values()[n]


## n Stücke gleichmäßig (Sonnenblumenmuster) im Kreis, leicht schräg. Am Rand liegen sie höher und lehnen an der
## Schüsselwand. turn dreht das Muster, damit die Stücke zweier Schichten nicht genau übereinander liegen.
static func _layer(parent: Node3D, n: int, radius: float, y: float, tilt: float, turn: float, make: Callable) -> void:
	for i in n:
		var a := i * 2.39996 + turn
		var k := sqrt((i + 0.35) / n)
		var r := radius * k
		var piece: Node3D = make.call(i)
		var lean := tilt * k * k
		piece.basis = Basis(Vector3(-sin(a), 0, cos(a)), lean) * Basis(Vector3(cos(i * 2.1), 0, sin(i * 2.1)), tilt * 0.35 * sin(i * 1.7)) * Basis(Vector3.UP, i * 1.9 + turn)
		piece.position = Vector3(cos(a) * r, y + 0.03 * k * k + 0.004 * sin(i * 2.7), sin(a) * r)
		parent.add_child(piece)


static func _at(parent: Node3D, piece: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	piece.position = pos
	piece.rotation = rot
	parent.add_child(piece)
	return piece


static func _shape(what: String, size: float) -> Node3D:
	var holder := Node3D.new()
	Items.shape(holder, what, size)
	return holder


static func _wrap(build_into: Callable) -> Node3D:
	var holder := Node3D.new()
	build_into.call(holder)
	return holder


## Olivenöl: flache, glänzende, halb durchsichtige Lachen
static func _drizzle(parent: Node3D, y: float) -> void:
	var m := Shapes.node("oil_drops")
	m.material_override = Items.mat(OIL)
	m.position.y = y
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Items.gloss(m, 0.08)
	parent.add_child(m)


static var _heaps := {}

## Ein Haufen Pommes, kreuz und quer; in der Mitte höher.
static func _fries_heap(p: Node3D, raw: bool) -> void:
	if not _heaps.has(raw):
		var b := Shapes.Build.new()
		for i in FRIES:
			var c := fry_colour(i, raw)
			b.stick(Vector3.ONE, fry_at(i), c, c.darkened(0.04) if raw else FRIED_TIP)
		_heaps[raw] = b.done()
	var heap := MeshInstance3D.new()
	heap.mesh = _heaps[raw]
	heap.material_override = Shapes.material()
	p.add_child(heap)


## Lage des i-ten Stäbchens im Haufen (samt Größe). kitchen_fx/anrichten.gd lässt sie einzeln in die Schüssel purzeln.
static func fry_at(i: int) -> Transform3D:
	var layer := i / 15
	var a := i * 2.39996
	var r := (0.09 - layer * 0.016) * sqrt((i % 15 + 0.4) / 15.0)
	var turn := Basis(Vector3.UP, i * 1.37) * Basis(Vector3.BACK, 0.22 * sin(i * 2.3)) * Basis(Vector3.RIGHT, i * 0.7)
	return Transform3D(turn * Basis.from_scale(Vector3(0.062 + 0.018 * sin(i * 3.7), 0.0115, 0.0115)),
		Vector3(cos(a) * r, 0.01 + layer * 0.0125 + 0.003 * sin(i * 5.0) + 2.2 * r * r, sin(a) * r))


static func fry_colour(i: int, raw: bool) -> Color:
	var colour := Shapes.POTATO_RAW if raw else Shapes.FRIED
	return colour.lightened(0.1 * absf(sin(i * 1.9))) if i % 3 else colour.darkened(0.06)


static var _handfuls := []

## Derselbe rohe Haufen in 20 Teilen zu je drei Stäbchen, von unten nach oben (einmal gebaut, dann wiederverwendet)
static func fries_apart(p: Node3D) -> void:
	if _handfuls.is_empty():
		for g in FRIES / 3:
			var b := Shapes.Build.new()
			var first := (g / 5) * 15 + g % 5
			var at := fry_at(first + 5).origin
			for j in 3:
				var xf := fry_at(first + j * 5)
				xf.origin -= at
				var c := fry_colour(first + j * 5, true)
				b.stick(Vector3.ONE, xf, c, c.darkened(0.04))
			_handfuls.append([b.done(), at])
	for h in _handfuls:
		var m := MeshInstance3D.new()
		m.mesh = h[0]
		m.material_override = Shapes.material()
		m.position = h[1]
		p.add_child(m)
