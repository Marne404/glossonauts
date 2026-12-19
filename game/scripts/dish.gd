extends RefCounted
## Wie das Gericht auf dem Tisch aussieht. Jede Zutat bekommt im Gericht ihre echte Form:
## Tomatenscheiben und Gurkenscheiben im Salat, ein Stück Feta obendrauf, Olivenöl als glänzende Tropfen,
## Salz und Ρίγανη als Krümel, auf der Pizza Teig → Soße → Käse → Salami → Olivenringe usw.
## Die Reihenfolge der Schichten ist fest, egal in welcher Reihenfolge die Zutaten kommen.
##
## Koordinaten: Ursprung = Mitte des Gefäßes, etwa auf Höhe seines Bodens.
## Im μπολ passt alles in einen Kreis mit ~0.13 Radius, auf dem πιάτο in ~0.2.

const Items := preload("res://scripts/items.gd")
const K := "res://assets/kenney/"
const R := "res://assets/restaurant/"

const HERB := Color(0.27, 0.45, 0.16)
const SALT := Color(0.98, 0.98, 0.98)
const PEPPER := Color(0.12, 0.1, 0.09)
const OIL := Color(0.92, 0.75, 0.15, 0.55)
const DOUGH := Color(0.95, 0.85, 0.62)
const CRUST_BAKED := Color(0.86, 0.6, 0.3)
const SAUCE := Color(0.72, 0.12, 0.07)
const CHEESE := Color(1.0, 0.9, 0.55)
const CHEESE_BAKED := Color(1.0, 0.78, 0.32)


## finished = alle Zutaten sind drin (dann z. B. getoastet bzw. gebacken)
static func build(rec: Dictionary, done: Dictionary, finished: bool) -> Node3D:
	var root := Node3D.new()
	match rec.get("key", ""):
		"salad":
			_salad(root, done)
		"toast":
			_toast(root, done, finished)
		"pizza":
			_pizza(root, done, finished)
		"fruit":
			_fruit(root, done)
		"fries":
			_fries(root, done)
		"tzatziki":
			_tzatziki(root, done)
	return root


## Was in einem Kochgefäß liegt (Ursprung = Mitte seines Bodens): im ταψί die Pizza, im τηγάνι Öl,
## Kartoffeln oder das Τοστ. cooked = fertig gebraten bzw. gebacken.
static func in_vessel(vessel: String, inside: Dictionary, cooked: bool) -> Node3D:
	var root := Node3D.new()
	if inside.is_empty():
		return root
	if vessel == "tapsi":
		_pizza(root, inside, cooked)
		return root
	if inside.has("ladi"):
		# Öl bedeckt den Pfannenboden
		var oil := Items.disc(root, 0.1, 0.004, Vector3(0, 0.002, 0), OIL)
		oil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Items.gloss(oil, 0.05)
	if inside.has("patata"):
		var heap := Node3D.new()
		heap.scale = Vector3.ONE * 0.8
		root.add_child(heap)
		_fries_heap(heap, not cooked)
	if inside.has("psomi") or inside.has("tyri") or inside.has("salami"):
		var toast := Node3D.new()
		toast.scale = Vector3.ONE * 0.85
		root.add_child(toast)
		_toast(toast, inside, cooked)
	return root


# ---------------------------------------------------------------- Rezepte

static func _salad(p: Node3D, done: Dictionary) -> void:
	if done.has("ntomata"):
		_scatter(p, "ntomata", 7, 0.115, 0.0, 0.035, 0.6, func(_i): return _model(R + "food_ingredient_tomato_slice.gltf", 0.07))
	if done.has("angouri"):
		_scatter(p, "angouri", 8, 0.115, 0.005, 0.04, 0.6, func(_i): return _cuke())
	if done.has("kremmydi"):
		_scatter(p, "kremmydi", 3, 0.08, 0.035, 0.05, 0.25, func(_i): return _model(R + "food_ingredient_onion_rings.gltf", 0.07))
	var top := 0.055
	if done.has("feta"):
		# ein ganzes Stück Feta obendrauf, wie in Griechenland
		var f := Items.feta_slab(p, Vector3(0.0, 0.045, 0.0), 0.12)
		f.rotation = Vector3(0.05, 0.5, -0.04)
		top = 0.085
	if done.has("elies"):
		_scatter(p, "elies", 7, 0.105, 0.05, 0.062, 0.8, func(_i): return _olive())
	if done.has("rigani"):
		Items.specks(p, 40, 0.07, top, HERB, Vector3(0.01, 0.002, 0.006), 3, 0.006)
		Items.specks(p, 20, 0.11, 0.065, HERB, Vector3(0.01, 0.002, 0.006), 4, 0.01)
	if done.has("alati"):
		Items.specks(p, 40, 0.11, 0.06, SALT, Vector3.ONE * 0.004, 5, top - 0.055)
	if done.has("ladi"):
		_drizzle(p, "ladi", 10, 0.1, 0.064, top)


static func _toast(p: Node3D, done: Dictionary, finished: bool) -> void:
	var y := 0.012
	if done.has("psomi"):
		var bottom := _model(K + "bread.glb", 0.17)
		bottom.position.y = y
		if finished:
			Items.tint(bottom, Color(0.9, 0.72, 0.5))
		p.add_child(bottom)
		y += 0.016
	if done.has("salami"):
		for i in 4:
			var d := Items.salami_disc(p, Vector3((i % 2 - 0.5) * 0.06, y + i * 0.002, (i / 2 - 0.5) * 0.05 + 0.01), 0.03)
			d.rotation = Vector3(0.04 * i, i * 0.7, 0)
		y += 0.012
	if done.has("tyri"):
		var c := _model(R + "food_ingredient_cheese_slice.gltf", 0.13)
		c.position = Vector3(0.005, y - 0.004, 0.012)
		c.rotation.y = 0.2
		if finished:
			# geschmolzen: etwas flacher und goldener
			c.scale.y = 0.6
			Items.tint(c, CHEESE_BAKED)
		p.add_child(c)
		y += 0.01
	if finished:
		# Deckel drauf und getoastet: Brot mit Grillstreifen
		var lid := Node3D.new()
		Items.fit(lid, "res://assets/extra/toast.glb", 0.17, Vector3(-PI / 2.0, 0, 0))
		lid.position = Vector3(0.0, y, 0.0)
		lid.rotation.y = PI / 2.0
		p.add_child(lid)


static func _pizza(p: Node3D, done: Dictionary, finished: bool) -> void:
	var y := 0.008
	if done.has("zymi"):
		# ausgerollter Teig mit Rand
		var crust := CRUST_BAKED if finished else DOUGH
		Items.disc(p, 0.135, 0.012, Vector3(0, y + 0.006, 0), crust)
		var rim := TorusMesh.new()
		rim.inner_radius = 0.118
		rim.outer_radius = 0.142
		rim.rings = 32
		Items.mesh(p, rim, Vector3(0, y + 0.012, 0), crust.darkened(0.05)).scale.y = 0.6
		y += 0.013
	if done.has("saltsa"):
		Items.disc(p, 0.115, 0.004, Vector3(0, y + 0.002, 0), SAUCE)
		y += 0.004
	if done.has("tyri"):
		var c := CHEESE_BAKED if finished else CHEESE
		Items.disc(p, 0.1, 0.004, Vector3(0, y + 0.002, 0), c)
		# Käsestücke darauf (beim Backen verlaufen sie)
		if not finished:
			Items.specks(p, 45, 0.1, y + 0.004, c, Vector3(0.02, 0.005, 0.006), 9)
		y += 0.005
	if done.has("salami"):
		for i in 8:
			var a := TAU * i / 7.0
			var r := 0.0 if i == 7 else 0.068
			Items.salami_disc(p, Vector3(cos(a) * r, y, sin(a) * r), 0.022)
		y += 0.004
	if done.has("elies"):
		for i in 9:
			var a := TAU * i / 9.0 + 0.35
			var r := 0.035 + 0.055 * float(i % 2)
			Items.olive_ring(p, Vector3(cos(a) * r, y + 0.001, sin(a) * r), 0.009)


static func _fruit(p: Node3D, done: Dictionary) -> void:
	if done.has("karpouzi"):
		_scatter(p, "karpouzi", 3, 0.09, 0.0, 0.02, 0.4, func(_i): return _wrap(func(n): Items.melon_wedge(n, 0.075)))
	if done.has("milo"):
		_scatter(p, "milo", 3, 0.1, 0.01, 0.03, 0.5, func(_i): return _model(K + "apple-half.glb", 0.055, Vector3(0, 0, -PI / 2.0)))
	if done.has("portokali"):
		_scatter(p, "portokali", 3, 0.1, 0.015, 0.035, 0.5, func(_i): return _orange_half())
	if done.has("banana"):
		_scatter(p, "banana", 8, 0.11, 0.03, 0.05, 0.6, func(_i): return _wrap(func(n): Items.banana_disc(n, Vector3.ZERO, 0.017)))
	if done.has("fraoula"):
		_scatter(p, "fraoula", 4, 0.09, 0.04, 0.055, 0.6, func(_i): return _model(K + "strawberry.glb", 0.04))
	if done.has("kerasi"):
		_scatter(p, "kerasi", 2, 0.04, 0.06, 0.065, 0.3, func(_i): return _model(K + "cherries.glb", 0.055))


static func _fries(p: Node3D, done: Dictionary) -> void:
	var top := 0.01
	if done.has("patata"):
		# Kartoffelstäbchen als Haufen; roh hell, mit Öl gebraten golden
		_fries_heap(p, not done.has("ladi"))
		top = 0.04
	elif done.has("ladi"):
		_drizzle(p, "ladi", 8, 0.1, 0.01, 0.01)
	if done.has("alati"):
		Items.specks(p, 40, 0.07, top, SALT, Vector3.ONE * 0.004, 5, 0.02)
	if done.has("piperi"):
		Items.specks(p, 30, 0.07, top, PEPPER, Vector3.ONE * 0.004, 7, 0.02)
	if done.has("rigani"):
		Items.specks(p, 35, 0.07, top, HERB, Vector3(0.01, 0.002, 0.006), 3, 0.02)


static func _tzatziki(p: Node3D, done: Dictionary) -> void:
	var top := 0.0
	if done.has("giaourti"):
		var cream := _model(K + "whipped-cream.glb", 0.24)
		cream.scale.y *= 0.55
		cream.position.y = -0.01
		p.add_child(cream)
		top = 0.035
	if done.has("angouri"):
		# geriebene Gurke: kleine grüne und helle Stückchen
		Items.specks(p, 30, 0.08, top, Items.CUKE_SKIN, Vector3(0.012, 0.004, 0.008), 11, 0.012)
		Items.specks(p, 30, 0.08, top, Items.CUKE_FLESH, Vector3(0.012, 0.004, 0.008), 12, 0.012)
	if done.has("skordo"):
		Items.specks(p, 18, 0.06, top + 0.004, Items.GARLIC, Vector3(0.008, 0.006, 0.007), 13, 0.01)
	if done.has("alati"):
		Items.specks(p, 30, 0.07, top + 0.005, SALT, Vector3.ONE * 0.004, 5, 0.01)
	if done.has("piperi"):
		Items.specks(p, 30, 0.07, top + 0.006, PEPPER, Vector3.ONE * 0.004, 7, 0.01)


# ---------------------------------------------------------------- Hilfen

## n Stücke zufällig (aber immer gleich) im Kreis verteilen, leicht schräg und übereinander.
static func _scatter(parent: Node3D, id: String, n: int, radius: float, y0: float, y1: float, tilt: float, make: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	for i in n:
		var a := TAU * (i + rng.randf() * 0.7) / n
		var r := radius * sqrt(rng.randf_range(0.1, 1.0))
		var piece: Node3D = make.call(i)
		piece.position += Vector3(cos(a) * r, rng.randf_range(y0, y1), sin(a) * r)
		piece.rotation = Vector3(rng.randf_range(-tilt, tilt), rng.randf() * TAU, rng.randf_range(-tilt, tilt))
		parent.add_child(piece)


static func _model(path: String, size: float, rot := Vector3.ZERO) -> Node3D:
	var holder := Node3D.new()
	Items.fit(holder, path, size, rot)
	return holder


static func _wrap(build_into: Callable) -> Node3D:
	var holder := Node3D.new()
	build_into.call(holder)
	return holder


static func _cuke() -> Node3D:
	var holder := Node3D.new()
	Items.cuke_disc(holder, Vector3.ZERO, 0.02)
	return holder


static func _orange_half() -> Node3D:
	var h := _model(K + "lemon-half.glb", 0.05)
	Items.tint(h, Items.ORANGE_TINT)
	return h


static func _olive() -> Node3D:
	var holder := Node3D.new()
	Items.olive(holder, Vector3.ZERO, 0.024)
	return holder


## Olivenöl: flache, glänzende, halb durchsichtige Tropfen.
static func _drizzle(parent: Node3D, id: String, n: int, radius: float, y0: float, y1: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) + 7
	for i in n:
		var a := rng.randf() * TAU
		var r := radius * sqrt(rng.randf())
		var s := SphereMesh.new()
		s.radius = rng.randf_range(0.01, 0.018)
		s.height = 0.006
		var m := Items.mesh(parent, s, Vector3(cos(a) * r, rng.randf_range(y0, y1) + 0.006, sin(a) * r), OIL)
		m.scale.x = rng.randf_range(1.0, 1.8)
		m.rotation.y = rng.randf() * TAU
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Items.gloss(m, 0.05)


## Ein Haufen Pommes (aus dem Kenney-Modell, ohne Tüte), kreuz und quer hingelegt.
static func _fries_heap(p: Node3D, raw: bool) -> void:
	for i in 3:
		var pile := _fries_pile(0.13)
		pile.rotation = Vector3(PI / 2.0 - 0.15, i * 1.1, 0.08 * (i - 1))
		pile.position = Vector3((i - 1) * 0.02, 0.012 + i * 0.012, (i % 2) * 0.02 - 0.01)
		if raw:
			# rohe Kartoffelstäbchen: blass und matt statt goldgelb
			for m in pile.find_children("*", "MeshInstance3D", true, false):
				(m as MeshInstance3D).material_override = Items.mat(Color(0.98, 0.94, 0.74))
		p.add_child(pile)


## Pommes ohne Tüte; Ursprung in der Mitte des Haufens.
static func _fries_pile(size: float) -> Node3D:
	var node: Node3D = (load(K + "fries.glb") as PackedScene).instantiate()
	var pile := node.find_child("fries2", true, false) as Node3D
	var box := node.find_child("fries", true, false) as MeshInstance3D
	if pile and box:
		# die Tüte weglassen
		box.mesh = null
	var holder := Node3D.new()
	Items._place_fitted(holder, node, size, Vector3.ZERO)
	var b := Items.bounds(holder, Transform3D())
	holder.position -= Vector3(0, b.get_center().y, 0)
	var out := Node3D.new()
	out.add_child(holder)
	return out
