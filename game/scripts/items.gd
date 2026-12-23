extends RefCounted
## Baut das Aussehen der Zutaten und kleine Hilfen für Modelle.
## Die meisten Dinge sind Modelle aus Asset-Paketen; selbst gebaut sind nur sehr einfache Formen
## (Scheiben, Oliven, Gewürzkrümel), für die es keine passenden Modelle gibt.

const Ing := preload("res://scripts/ingredients.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")
const R := "res://assets/restaurant/"
const K := "res://assets/kenney/"
const H := "res://assets/house/"
const F := "res://assets/furniture/"
## BloxBits-Modelle: dürfen ins Spiel, aber nicht als Dateien weitergegeben werden, deshalb fehlen sie im öffentlichen
## Repo (siehe .gitignore, tools/fetch_bloxbits.md). Immer über pick() laden, damit das Spiel auch ohne sie läuft.
const BB := "res://assets/bloxbits/"
const KK := "res://assets/kaykit/"

const OLIVE := Color(0.2, 0.09, 0.16)          # Kalamata-Olive, dunkelviolett
const SALAMI := Color(0.62, 0.13, 0.13)
const SALAMI_FAT := Color(0.96, 0.86, 0.8)
const CUKE_SKIN := Color(0.16, 0.42, 0.15)
const CUKE_FLESH := Color(0.78, 0.9, 0.58)
const BANANA_FLESH := Color(0.98, 0.94, 0.74)
const ORANGE_TINT := Color(1.0, 0.62, 0.25)
const GARLIC := Color(0.98, 0.95, 0.85)


## Aussehen einer Zutat. Ursprung = Mitte der Unterseite.
static func visual(id: String, cut: bool) -> Node3D:
	var d: Dictionary = Ing.ITEMS[id]
	var path: String = d["cut_model"] if cut else d["model"]
	if path == "clothes":
		var folded := Node3D.new()
		tint(fit(folded, H + "tshirt.glb", d["size"]), d["color"], true)
		return folded
	return model(path, d["size"], id if cut else "")


## Ein Modell aus einer Datei oder eines der zusammengesetzten (siehe match).
static func model(path: String, size: float, cut_id := "") -> Node3D:
	var holder := Node3D.new()
	match path:
		"dough":
			fit(holder, K + "bowl.glb", size)
			var ball := SphereMesh.new()
			ball.radius = size * 0.36
			ball.height = size * 0.42
			mesh(holder, ball, Vector3(0, size * 0.33, 0), Color(0.95, 0.82, 0.6))
		"pan":
			# Pfanne: Ursprung in der Mitte der Pfanne (nicht des ganzen Modells), der Griff zeigt nach +z
			fit(holder, R + "pan_A.gltf", size).position.z += size / 6.0
		"tray":
			# rundes Backblech mit Rand
			var metal := Color(0.36, 0.38, 0.42)
			gloss(disc(holder, size * 0.5, 0.008, Vector3(0, 0.004, 0), metal), 0.35)
			var rim := TorusMesh.new()
			rim.inner_radius = size * 0.5 - 0.012
			rim.outer_radius = size * 0.5
			rim.rings = 32
			gloss(mesh(holder, rim, Vector3(0, 0.012, 0), metal.darkened(0.15)), 0.35)
		"slices":
			for i in 4:
				cuke_disc(holder, Vector3(-0.09 + i * 0.06, 0.0, 0), 0.04).rotation.z = 0.15 * (i - 1.5)
		"feta":
			fit(holder, K + "plate.glb", size * 1.15)
			feta_slab(holder, Vector3(0, 0.012, 0), size * 0.75)
		"oil":
			# Olivenöl: goldgelb, damit man es sofort sieht (die Flasche im Paket ist dunkelgrün)
			tint(fit(holder, K + "bottle-oil.glb", size), Color(1.0, 0.78, 0.16), true)
		"blanket_red", "blanket_blue":
			# zusammengelegte Decke
			var cloth := fit(holder, KK + "Textiles_A.gltf", size)
			cloth.scale.y *= 0.7
			tint(cloth, Color("d9604f") if path == "blanket_red" else Color("5b82d0"), true)
		"towel":
			# gefaltetes Handtuch, blau-weiß gestreift
			fit(holder, KK + "towel_striped.scn", size).scale *= Vector3(1.35, 0.8, 1.0)
		"clothes":
			pass   # Farbe je nach Ding, siehe visual()
		"toothpaste":
			_toothpaste(holder, size)
		"dogfood":
			# Dose mit einem Knochen auf dem Etikett
			tint(fit(holder, K + "can.glb", size), Color(0.45, 0.8, 0.95))
			var bone := fit(holder, KK + "bone_A.gltf", size * 0.62)
			bone.rotation.z = 0.35
			bone.position += Vector3(size * 0.12, size * 0.38, size * 0.44)
		"watering_can":
			# Die Tülle zeigt nach +x. „Water“ ist das Wasser darin; decorate() in house.gd färbt es, wenn sie voll ist
			var can := pick("farm/watering_can_parts", H + "potistiri.glb")
			water_look(fit(holder, can, size, Vector3(0, -PI / 2.0 if can.begins_with(BB) else 0.0, 0)), false)
		"basket":
			var weave := pick("farm/basket", H + "kalathi.glb")
			if weave.begins_with(BB):
				fit(holder, weave, size).scale.y *= 1.5
				# Henkel über die schmale Seite: ohne ihn sieht der Korb aus wie eine Schüssel
				var arch: Array = []
				for i in 13:
					var a := PI * i / 12.0
					arch.append(Vector3(cos(a) * size * 0.36, size * 0.34 + sin(a) * size * 0.42, 0))
				gloss(mesh(holder, Mesh3.tube(arch, size * 0.028, 8), Vector3.ZERO, Color(0.86, 0.6, 0.27)), 0.7)
			else:
				fit(holder, weave, size)
		"soap":
			# rundes Stück Seife mit eingeprägtem Oval
			gloss(mesh(holder, Mesh3.blob(Vector3(0.33, 0.17, 0.5) * size, 3.2, 14, 28), Vector3(0, size * 0.17, 0), Color(1.0, 0.62, 0.66)), 0.3)
			gloss(mesh(holder, Mesh3.blob(Vector3(0.21, 0.05, 0.34) * size, 2.4, 8, 24), Vector3(0, size * 0.31, 0), Color(1.0, 0.78, 0.8)), 0.3)
		"comb":
			# türkis: das Braun des Modells verschwand auf dem braunen Schränkchen
			tint(fit(holder, H + "xtena.glb", size), Color(0.2, 0.78, 0.74), true)
		"seeds":
			fit(holder, pick("farm/seed_bag", H + "sporoi.glb"), size)
		"ball":
			fit(holder, pick("beach/beach_ball", H + "bala.glb"), size)
		"book":
			# steht aufrecht, der Rücken zeigt nach +z
			var book := pick("school/book", F + "book_single.gltf")
			fit(holder, book, size, Vector3(0, 0, PI / 2.0) if book.begins_with(BB) else Vector3.ZERO)
		"olive_jar":
			# Glas mit Oliven darin
			var jar := fit(holder, "res://assets/extra/jar_glass.glb", size)
			glassify(jar)
			for i in 11:
				var a := TAU * i / 5.0
				var r := 0.0 if i % 5 == 4 else 0.026
				olive(holder, Vector3(cos(a) * r, 0.02 + (i / 5) * 0.022, sin(a) * r), 0.026).rotation = Vector3(i, i * 2.0, 0)
		"oregano":
			fit(holder, R + "jar_A_small.gltf", size * 0.75)
			specks(holder, 14, size * 0.12, size * 0.75 + 0.004, Color(0.25, 0.5, 0.18), Vector3(0.012, 0.004, 0.008), 7)
		"salami":
			var whole := fit(holder, K + "sausage.glb", size)
			tint(whole, Color(0.85, 0.45, 0.42))
			# Anschnitt vorn
			var end := salami_disc(holder, Vector3(size * 0.48, size * 0.16, 0), size * 0.15)
			end.rotation.z = PI / 2.0
		"apple_halves":
			for i in 2:
				var half := fit(holder, K + "apple-half.glb", size * 0.75, Vector3(0, 0, -PI / 2.0 if i == 0 else PI / 2.0))
				half.position += Vector3((i - 0.5) * size * 0.55, 0, 0)
		"melon_wedges":
			for i in 3:
				var w := melon_wedge(holder, size * 0.5)
				w.position = Vector3((i - 1) * size * 0.24, 0, (i % 2) * 0.02)
				w.rotation.y = 0.3 * (i - 1)
		"banana_slices":
			for i in 6:
				banana_disc(holder, Vector3((i % 3 - 1) * 0.036, (i / 3) * 0.011, (i / 3) * 0.02 - 0.01), 0.017)
		"orange_halves":
			for i in 2:
				var h := fit(holder, K + "lemon-half.glb", size * 0.72)
				tint(h, ORANGE_TINT)
				h.position += Vector3((i - 0.5) * size * 0.72, 0, 0)
		"garlic_bits":
			specks(holder, 22, size * 0.35, 0.004, GARLIC, Vector3(0.012, 0.008, 0.01), 3)
		"bread_slices":
			for i in 2:
				var s := fit(holder, K + "bread.glb", size * 0.62)
				s.position += Vector3(i * 0.02, i * 0.016, -i * 0.012)
		"salami_slices":
			for i in 5:
				salami_disc(holder, Vector3((i % 3 - 1) * 0.045, (i / 3) * 0.006, (i / 3) * 0.035 - 0.017), 0.026)
		"cheese_slices":
			for i in 2:
				var c := fit(holder, R + "food_ingredient_cheese_slice.gltf", size * 0.8)
				c.position += Vector3(i * 0.015, i * 0.01, i * 0.01)
		_:
			if cut_id == "piperia":
				for i in 3:
					var ring := fit(holder, path, size)
					ring.position += Vector3((i - 1) * 0.05, i * 0.025, 0)
			else:
				fit(holder, path, size)
	return holder


## Wasser in der Gießkanne: voll = hellblau, leer = dunkel wie das Innere. Ergebnis: Gibt es das Teil überhaupt?
static func water_look(node: Node, full: bool) -> bool:
	var w := node.find_child("Water", true, false) as MeshInstance3D
	if w == null:
		return false
	w.material_override = mat(Color(0.5, 0.82, 1.0) if full else Color(0.02, 0.16, 0.1))
	if full:
		gloss(w, 0.15)
	return true


static var _tube_mesh: ArrayMesh

## Zahnpasta: weiße Tube mit rotem Streifen, steht auf dem Deckel, oben flach zugepresst.
static func _toothpaste(parent: Node3D, size: float) -> void:
	if _tube_mesh == null:
		# Ringe: [Höhe, halbe Breite, halbe Tiefe, Farbe]
		var white := Color(0.97, 0.97, 0.98)
		var red := Color(0.9, 0.24, 0.24)
		var mint := Color(0.3, 0.75, 0.72)
		var rings := [[0.0, 0.0, 0.0, mint], [0.0, 0.095, 0.095, mint], [0.17, 0.09, 0.09, mint], [0.17, 0.14, 0.13, white], [0.21, 0.17, 0.15, white],
			[0.42, 0.176, 0.14, white], [0.42, 0.177, 0.141, red], [0.6, 0.182, 0.115, red], [0.6, 0.181, 0.114, white], [0.9, 0.19, 0.03, white],
			[0.9, 0.195, 0.014, mint], [1.0, 0.195, 0.014, mint], [1.0, 0.0, 0.0, mint]]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 20
		for r in rings.size() - 1:
			for i in n:
				for q in [[r, i], [r, i + 1], [r + 1, i + 1], [r, i], [r + 1, i + 1], [r + 1, i]]:
					var ring: Array = rings[q[0]]
					var a: float = TAU * float(q[1]) / n
					var slope := Vector2(rings[r + 1][1] - rings[r][1], rings[r + 1][0] - rings[r][0]).normalized()
					var flat := absf(slope.y) < 0.01
					st.set_color(rings[r + 1][3] if r in [0, 2, 5, 7, 9] else ring[3])
					st.set_normal(Vector3(0, -1.0 if r == 0 else 1.0, 0) if flat else Vector3(cos(a) / maxf(ring[1], 0.02), -slope.x / 0.17, sin(a) / maxf(ring[2], 0.02)).normalized())
					st.add_vertex(Vector3(cos(a) * ring[1], ring[0], sin(a) * ring[2]))
		st.index()
		_tube_mesh = st.commit()
	var m := mesh(parent, _tube_mesh, Vector3.ZERO, Color.WHITE)
	m.scale = Vector3.ONE * size
	(m.material_override as StandardMaterial3D).vertex_color_use_as_albedo = true
	(m.material_override as StandardMaterial3D).vertex_color_is_srgb = true
	gloss(m, 0.35)


# ---------------------------------------------------------------- kleine Stücke

## Olive (Ellipsoid, glänzend). `length` = Länge der Olive.
static func olive(parent: Node3D, pos: Vector3, length := 0.024) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = length * 0.38
	s.height = length
	s.radial_segments = 10
	s.rings = 6
	var m := mesh(parent, s, pos + Vector3(0, length * 0.38, 0), OLIVE)
	m.rotation.z = PI / 2.0
	gloss(m, 0.2)
	return m


## Halbe Olive als Ring (auf der Pizza).
static func olive_ring(parent: Node3D, pos: Vector3, r := 0.009) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r * 0.45
	t.outer_radius = r
	t.rings = 10
	t.ring_segments = 6
	var m := mesh(parent, t, pos + Vector3(0, r * 0.25, 0), OLIVE.darkened(0.3))
	m.scale.y = 0.5
	gloss(m, 0.3)
	return m


## Salamischeibe: rot mit hellen Fettpunkten.
static func salami_disc(parent: Node3D, pos: Vector3, r: float) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	disc(holder, r, r * 0.16, Vector3(0, r * 0.08, 0), SALAMI)
	for i in 6:
		var a := TAU * i / 6.0 + 0.4
		var d := r * (0.25 + 0.45 * float(i % 2))
		disc(holder, r * 0.12, r * 0.17, Vector3(cos(a) * d, r * 0.085, sin(a) * d), SALAMI_FAT)
	return holder


## Gurkenscheibe: grüner Rand, helles Inneres.
static func cuke_disc(parent: Node3D, pos: Vector3, r: float) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	disc(holder, r, r * 0.4, Vector3(0, r * 0.2, 0), CUKE_SKIN)
	disc(holder, r * 0.85, r * 0.42, Vector3(0, r * 0.2, 0), CUKE_FLESH)
	disc(holder, r * 0.35, r * 0.44, Vector3(0, r * 0.2, 0), CUKE_FLESH.lightened(0.25))
	return holder


## Bananenscheibe.
static func banana_disc(parent: Node3D, pos: Vector3, r: float) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	disc(holder, r, r * 0.6, Vector3(0, r * 0.3, 0), BANANA_FLESH)
	disc(holder, r * 0.25, r * 0.62, Vector3(0, r * 0.3, 0), BANANA_FLESH.darkened(0.12))
	return holder


## Ein Stück Wassermelone (ein Schnitz aus dem Kenney-Modell, hingelegt).
static func melon_wedge(parent: Node3D, size: float) -> Node3D:
	var node: Node3D = (load(K + "watermelon.glb") as PackedScene).instantiate()
	var first := true
	for c in node.get_children():
		if first:
			(c as Node3D).position = Vector3.ZERO
			first = false
		else:
			c.queue_free()
			node.remove_child(c)
	var wrap := Node3D.new()
	parent.add_child(wrap)
	_place_fitted(wrap, node, size, Vector3(PI / 2.0, 0, 0))
	return wrap


## Fetastück: weißer Block mit leicht gelblicher Kante.
static func feta_slab(parent: Node3D, pos: Vector3, size: float) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = Vector3(size, size * 0.32, size * 0.62)
	var m := mesh(parent, b, pos + Vector3(0, size * 0.16, 0), Color(0.98, 0.97, 0.9))
	(m.material_override as StandardMaterial3D).roughness = 0.95
	return m


## Viele kleine Krümel (Salz, Pfeffer, Kräuter) als ein MultiMesh.
## Verteilt in einem Kreis mit Radius `radius` auf Höhe `y` (±`size.y`).
static func specks(parent: Node3D, count: int, radius: float, y: float, color: Color, size: Vector3, rseed := 1, height := 0.0) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rseed
	var b := BoxMesh.new()
	b.size = size
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = b
	mm.instance_count = count
	for i in count:
		var a := rng.randf() * TAU
		var r := radius * sqrt(rng.randf())
		var basis := Basis.from_euler(Vector3(rng.randf() * 0.6, rng.randf() * TAU, rng.randf() * 0.6))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(a) * r, y + rng.randf() * height, sin(a) * r)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


# ---------------------------------------------------------------- Modelle laden

## Das BloxBits-Modell (z. B. "farm/watering_can"), wenn es da ist, sonst das bisherige.
static func pick(bloxbits: String, old: String) -> String:
	var p := BB + bloxbits + ".scn"
	return p if ResourceLoader.exists(p) else old


## Lädt ein Modell, dreht es (`rot`), skaliert die längste Seite auf `size` und stellt es mittig auf den Ursprung.
static func fit(parent: Node3D, path: String, size: float, rot := Vector3.ZERO) -> Node3D:
	var node: Node3D = (load(path) as PackedScene).instantiate()
	var wrap := Node3D.new()
	parent.add_child(wrap)
	_place_fitted(wrap, node, size, rot)
	return wrap


static func _place_fitted(wrap: Node3D, node: Node3D, size: float, rot: Vector3) -> void:
	var inner := Node3D.new()
	inner.rotation = rot
	inner.add_child(node)
	var b := bounds(inner, Transform3D())
	var k := size / b.get_longest_axis_size()
	wrap.add_child(inner)
	wrap.scale = Vector3.ONE * k
	wrap.position += -Vector3(b.get_center().x, b.position.y, b.get_center().z) * k


static func bounds(node: Node, xf: Transform3D) -> AABB:
	var result := AABB()
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		result = xf * (node as MeshInstance3D).get_aabb()
	for child in node.get_children():
		if child.is_queued_for_deletion():
			continue
		var b := bounds(child, xf)
		if b.size != Vector3.ZERO:
			result = b if result.size == Vector3.ZERO else result.merge(b)
	return result


## Färbt ein geladenes Modell ein (Textur bleibt, Farbe wird darübergelegt).
## plain: nur die Farbe, ohne die Farbtafel des Modells (sonst wird mit ihr multipliziert)
static func tint(node: Node, color: Color, plain := false) -> void:
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src:
				var dup := src.duplicate() as BaseMaterial3D
				dup.albedo_color = color
				if plain:
					dup.albedo_texture = null
				mi.set_surface_override_material(i, dup)


## Zerlegt ein Modell aus einem Guss in seine zusammenhängenden Teile (z. B. Hahn, Hebel und Becken der
## KayKit-Spüle, einzelne Teller des Abtropfgestells). Ergebnis je Teil: {"mesh": ArrayMesh, "aabb": AABB}
## in den Maßen des Modells, mit dessen Material.
static func parts(path: String) -> Array:
	var scene: Node = (load(path) as PackedScene).instantiate()
	var out: Array = []
	var list: Array = scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		list.append(scene)
	for m in list:
		var mi := m as MeshInstance3D
		for surface in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(surface)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var has_n: bool = arr[Mesh.ARRAY_NORMAL] != null
			var has_uv: bool = arr[Mesh.ARRAY_TEX_UV] != null
			var idx := PackedInt32Array(range(vs.size()))
			if arr[Mesh.ARRAY_INDEX] != null:
				idx = arr[Mesh.ARRAY_INDEX]
			# Punkte an derselben Stelle gehören zusammen; Dreiecke verbinden ihre Punkte
			var first := {}
			var parent := PackedInt32Array()
			parent.resize(vs.size())
			for i in vs.size():
				var key := Vector3i(roundi(vs[i].x * 2000.0), roundi(vs[i].y * 2000.0), roundi(vs[i].z * 2000.0))
				if not first.has(key):
					first[key] = i
				parent[i] = first[key]
			for t in range(0, idx.size(), 3):
				var a := _root_of(parent, idx[t])
				for j in [1, 2]:
					var b := _root_of(parent, idx[t + j])
					if a != b:
						parent[b] = a
			var groups := {}
			for t in range(0, idx.size(), 3):
				var r := _root_of(parent, idx[t])
				if not groups.has(r):
					groups[r] = []
				(groups[r] as Array).append(t)
			for r in groups:
				var pv := PackedVector3Array()
				var pn := PackedVector3Array()
				var pu := PackedVector2Array()
				var box := AABB(vs[idx[groups[r][0]]], Vector3.ZERO)
				for t in groups[r]:
					for j in 3:
						var i: int = idx[t + j]
						pv.append(vs[i])
						box = box.expand(vs[i])
						if has_n:
							pn.append(arr[Mesh.ARRAY_NORMAL][i])
						if has_uv:
							pu.append(arr[Mesh.ARRAY_TEX_UV][i])
				var data := []
				data.resize(Mesh.ARRAY_MAX)
				data[Mesh.ARRAY_VERTEX] = pv
				if has_n:
					data[Mesh.ARRAY_NORMAL] = pn
				if has_uv:
					data[Mesh.ARRAY_TEX_UV] = pu
				var am := ArrayMesh.new()
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
				am.surface_set_material(0, mi.get_active_material(surface))
				out.append({"mesh": am, "aabb": box})
	scene.free()
	return out


static func _root_of(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


## Das Teil, dessen Mitte am nächsten an `centre` liegt (Modellmaße).
static func part_at(list: Array, centre: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for p in list:
		var d: float = (p["aabb"] as AABB).get_center().distance_to(centre)
		if d < best_d:
			best_d = d
			best = p
	return best


## Macht ein Modell durchsichtig wie Glas (Deckel bleibt, wie er ist, wenn er rot ist).
static func glassify(node: Node) -> void:
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src and src.albedo_color.r > 0.6 and src.albedo_color.g < 0.4:
				continue   # Deckel
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(0.85, 0.95, 1.0, 0.25)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.roughness = 0.05
			g.metallic_specular = 0.9
			g.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.set_surface_override_material(i, g)


static func gloss(m: GeometryInstance3D, roughness: float) -> void:
	var sm := m.material_override as StandardMaterial3D
	if sm:
		sm.roughness = roughness
		sm.metallic_specular = 0.8


static func mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.75
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func mesh(parent: Node3D, m: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mesh(parent, b, pos, color)


static func disc(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 20
	c.rings = 1
	return mesh(parent, c, pos, color)
