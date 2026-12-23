extends RefCounted
## Baut das Aussehen der Zutaten und kleine Hilfen für Modelle.
## Zuerst BloxBits (weich, rund, satte Farben), sonst KayKit und Kenney. Was es bei BloxBits nicht gibt oder was zu
## einem BloxBits-Modell passen muss (geschnittene Stücke, Flaschen, Dosen), ist im selben Stil gebaut: shapes.gd.

const Ing := preload("res://scripts/ingredients.gd")
const Shapes := preload("res://scripts/shapes.gd")
const R := "res://assets/restaurant/"
const K := "res://assets/kenney/"
const H := "res://assets/house/"
## BloxBits-Modelle: dürfen ins Spiel, aber nicht als Dateien weitergegeben werden, deshalb fehlen sie im öffentlichen
## Repo (siehe .gitignore, tools/fetch_bloxbits.md). Immer über pick() laden, damit das Spiel auch ohne sie läuft.
const BB := "res://assets/bloxbits/"

const OLIVE := Shapes.OLIVE
const CUKE_SKIN := Shapes.CUKE
const CUKE_FLESH := Color(0.81, 0.91, 0.56)
const GARLIC := Color(0.98, 0.95, 0.85)


## Aussehen einer Zutat. Ursprung = Mitte der Unterseite.
static func visual(id: String, cut: bool) -> Node3D:
	var d: Dictionary = Ing.ITEMS[id]
	var path: String = d["cut_model"] if cut else d["model"]
	if path == "clothes":
		var folded := Node3D.new()
		tint(fit(folded, H + "tshirt.glb", d["size"]), d["color"], true)
		return folded
	var node := model(path, d["size"])
	# Dinge der Küche werden ein einziges Mesh; die im Haus haben teils bewegliche oder umgefärbte Teile (room)
	return node if d.has("room") else bake(node)


## Modelle aus einem Stück: Name -> [BloxBits-Modell, Ersatz ohne BloxBits, Drehung, Drehung des Ersatzes].
## Die Drehung legt sie so hin wie alle Dinge hier: Langes längs x (Griffe am Besteck bei +x), Vorderseite nach +z.
const WHOLE := {
	"tomato": ["food/tomato", R + "food_ingredient_tomato.gltf"],
	"apple": ["food/apple", K + "apple.glb"],
	"banana": ["food/banana", K + "banana.glb"],
	"cheese": ["food/cheese_block", R + "food_ingredient_cheese.gltf", Vector3(0, PI / 2.0, 0)],
	"loaf": ["food/bread_loaf", K + "loaf.glb", Vector3(0, PI / 2.0, 0)],
	"egg": ["food/egg", K + "egg.glb", Vector3(-PI / 2.0, 0, 0)],
	"milk": ["school/canteen_milk", K + "carton.glb", Vector3(0, -PI / 2.0, 0)],
	"knife": ["food/knife_chef", K + "utensil-knife.glb", Vector3(0, -PI / 2.0, 0)],
	"plate": ["food/plate", K + "plate.glb"],
	"bowl": ["food/bowl", K + "bowl.glb"],
	"pot": ["food/pot", R + "pot_A.gltf", Vector3(0, PI / 2.0, 0)],
}
## Der BloxBits-Teller ist fast eine Schale: flacher, damit Essen darauf liegt und nicht darin versinkt
const PLATE_FLAT := 0.62


## Ein Modell aus einer Datei, eine Form aus shapes.gd ("shape:orange") oder eines der zusammengesetzten (siehe match).
static func model(path: String, size: float) -> Node3D:
	var holder := Node3D.new()
	if path.begins_with("shape:"):
		shape(holder, path.trim_prefix("shape:"), size)
		return holder
	if WHOLE.has(path):
		whole(holder, path, size)
		return holder
	match path:
		"dough":
			whole(holder, "bowl", size)
			shape(holder, "dough", size * 0.72, Vector3(0, size * 0.09, 0))
		"pan":
			# Pfanne: Ursprung in der Mitte der Pfanne (nicht des ganzen Modells), der Griff zeigt nach +z
			if blox("food/frying_pan"):
				fit(holder, BB + "food/frying_pan.scn", size, Vector3(0, PI, 0)).position.z += size * 0.183
			else:
				fit(holder, R + "pan_A.gltf", size).position.z += size / 6.0
		"spoon", "fork":
			shape(holder, path, size).rotation.y = PI
		"feta":
			whole(holder, "plate", size * 1.15)
			feta_slab(holder, Vector3(0, size * 0.05, 0), size * 0.72)
		"blanket_red", "blanket_blue":
			# zusammengelegte Decke
			tint(fit(holder, H + "petseta.glb", size), Color("d9604f") if path == "blanket_red" else Color("5b82d0"), true)
		"clothes":
			pass   # Farbe je nach Ding, siehe visual()
		"toothpaste":
			# Tube, die auf dem Deckel steht
			fit(holder, H + "sampouan.glb", size, Vector3(0, 0, PI)).scale.z = 0.7
		"dogfood":
			tint(fit(holder, K + "can.glb", size), Color(0.45, 0.8, 0.95))
		"olive_jar":
			# Glas mit Oliven darin
			var jar := fit(holder, "res://assets/extra/jar_glass.glb", size)
			glassify(jar)
			var fill := Node3D.new()
			holder.add_child(fill)
			for i in 19:
				var ring := 6
				var a := TAU * (i % ring) / float(ring) + (i / ring) * 0.5
				var r := 0.0 if i == 18 else 0.031
				var o := olive(fill, Vector3(cos(a) * r, 0.014 + (i / ring) * 0.022, sin(a) * r), 0.027)
				o.rotation = Vector3(i, i * 2.0, 0)
			bake(fill)
		"apple_halves":
			for i in 2:
				var half := shape(holder, "apple_half", size * 0.86, Vector3((i - 0.5) * size * 0.95, 0, 0))
				half.rotation = Vector3(0, 0.5 - i * 1.3, 0)
		"melon_wedges":
			for i in 3:
				var w := shape(holder, "melon_wedge", size * 0.52, Vector3((i - 1) * size * 0.4, [0.0, 0.012, 0.0][i], (i % 2) * -0.03))
				w.rotation = Vector3(0, 0.35 * (i - 1), [0.0, 0.05, 0.0][i])
		"banana_slices":
			for i in 7:
				banana_disc(holder, Vector3((i % 4 - 1.5 + (i / 4) * 0.5) * 0.034, (i / 4) * 0.01, (i / 4) * 0.026 - 0.012), 0.019) \
					.rotation = Vector3(0.1 * (i % 3 - 1), i, 0.12 * (i / 4))
		"orange_halves":
			for i in 2:
				shape(holder, "orange_half", size * 0.92, Vector3((i - 0.5) * size, 0, 0)).rotation.y = i * 0.7
		"tomato_slices":
			for i in 4:
				tomato_disc(holder, Vector3((i - 1.5) * size * 0.32, 0.004 + size * 0.03 * i, (i % 2) * 0.012), size * 0.3) \
					.rotation = Vector3(0.04, i * 0.9, -0.16 if i > 0 else 0.0)
		"cuke_slices":
			for i in 6:
				cuke_disc(holder, Vector3((i % 4 - 1.5 + (i / 4) * 1.0) * 0.05, 0.002 + (i % 4) * 0.004, (i / 4) * 0.05 - 0.015), 0.031) \
					.rotation = Vector3(0, i, -0.12 if i % 4 else 0.0)
		"onion_cut":
			shape(holder, "onion_half", size * 0.82, Vector3(-size * 0.4, 0, -size * 0.1)).rotation = Vector3(0.12, 0, 0.1)
			shape(holder, "onion_rings", size * 0.66, Vector3(size * 0.42, 0, size * 0.16))
			shape(holder, "onion_rings", size * 0.5, Vector3(size * 0.3, size * 0.12, -size * 0.2)).rotation = Vector3(0.2, 1.0, -0.12)
		"bread_slices":
			for i in 2:
				shape(holder, "bread_slice", size * 0.53, Vector3(i * 0.03 - 0.015, i * 0.0165, i * -0.018)).rotation.y = -0.18 * i
		"salami_slices":
			for i in 5:
				salami_disc(holder, Vector3((i % 3 - 1 + (i / 3) * 0.5) * 0.047, (i / 3) * 0.006, (i / 3) * 0.036 - 0.017), 0.028) \
					.rotation = Vector3(0.1 * (i / 3), i, 0.05)
		"cheese_slices":
			for i in 3:
				shape(holder, "cheese_slice", size * 0.72, Vector3(i * 0.013 - 0.013, i * 0.007, i * 0.008)).rotation.y = 0.16 * i
		_:
			fit(holder, path, size)
	return holder


## Gibt es das BloxBits-Modell?
static func blox(what: String) -> bool:
	return ResourceLoader.exists(BB + what + ".scn")


## Ein Modell aus WHOLE, längste Seite = size, mittig auf dem Ursprung.
static func whole(parent: Node3D, what: String, size: float) -> Node3D:
	var w: Array = WHOLE[what]
	var rot := Vector3.ZERO
	if blox(w[0]):
		rot = w[2] if w.size() > 2 else Vector3.ZERO
	elif w.size() > 3:
		rot = w[3]
	var node := fit(parent, pick(w[0], w[1]), size, rot)
	if what == "plate" and blox(w[0]):
		node.scale.y *= PLATE_FLAT
	return node


## Eine Form aus shapes.gd, längste Seite = size, Unterseite auf pos.
static func shape(parent: Node3D, what: String, size: float, pos := Vector3.ZERO) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	parent.add_child(holder)
	var wrap := Node3D.new()
	holder.add_child(wrap)
	_place_fitted(wrap, Shapes.node(what), size, Vector3.ZERO)
	return holder


# ---------------------------------------------------------------- kleine Stücke

## Alle Scheiben: r = Radius, liegen mit der Unterseite auf pos.
static func _piece(parent: Node3D, what: String, pos: Vector3, scl: float) -> Node3D:
	var m := Shapes.node(what)
	m.position = pos
	m.scale = Vector3.ONE * scl
	parent.add_child(m)
	return m


## Olive. `length` = Länge der Olive.
static func olive(parent: Node3D, pos: Vector3, length := 0.024) -> Node3D:
	return _piece(parent, "olive", pos + Vector3(0, length * 0.38, 0), length * 0.38)


## Olivenring (auf der Pizza).
static func olive_ring(parent: Node3D, pos: Vector3, r := 0.009) -> Node3D:
	return _piece(parent, "olive_ring", pos, r)


static func salami_disc(parent: Node3D, pos: Vector3, r: float) -> Node3D:
	return _piece(parent, "salami_slice", pos, r)


static func cuke_disc(parent: Node3D, pos: Vector3, r: float) -> Node3D:
	return _piece(parent, "cuke_slice", pos, r)


static func tomato_disc(parent: Node3D, pos: Vector3, r: float) -> Node3D:
	return _piece(parent, "tomato_slice", pos, r)


static func banana_disc(parent: Node3D, pos: Vector3, r: float) -> Node3D:
	return _piece(parent, "banana_slice", pos, r)


## Fetastück, size = Länge
static func feta_slab(parent: Node3D, pos: Vector3, size: float) -> Node3D:
	return _piece(parent, "feta", pos, size * 0.5)


## Viele kleine Krümel (Salz, Pfeffer, Kräuter) als ein MultiMesh.
## Verteilt in einem Kreis mit Radius `radius` auf Höhe `y` (bis `height` darüber); am Rand um `dome` tiefer (Haufen).
static func specks(parent: Node3D, count: int, radius: float, y: float, color: Color, size: Vector3, rseed := 1, height := 0.0, dome := 0.0) -> MultiMeshInstance3D:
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
		mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(a) * r, y + rng.randf() * height - dome * r * r / (radius * radius), sin(a) * r)))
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


## Fasst alle Meshes unter node zu einem einzigen zusammen (je Material eine Fläche): aus einem Salat mit 40 Stücken
## wird ein Zeichenaufruf. Einfarbige Teile werden Eckpunktfarben. Nur für das, was sich danach nicht mehr einzeln bewegt.
## Durchsichtiges und MultiMeshes bleiben, wie sie sind. single: auch ein einzelnes Mesh in die Maße von node umrechnen.
static func bake(node: Node3D, single := false) -> Node3D:
	var tools := {}   # Material -> SurfaceTool
	var gone: Array = []
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or not mi.visible or mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			continue
		var mats := []
		for i in mi.mesh.get_surface_count():
			mats.append(mi.material_override if mi.material_override else mi.get_active_material(i))
		if mats.any(func(x): return not x is BaseMaterial3D or (x as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
			continue
		var xf := mi.transform
		var up := mi.get_parent()
		while up != node:
			if up is Node3D:
				xf = (up as Node3D).transform * xf
			up = up.get_parent()
		for i in mats.size():
			var bm: BaseMaterial3D = mats[i]
			var plain: bool = bm.albedo_texture == null and not bm.emission_enabled and not bm.vertex_color_use_as_albedo \
				and bm.cull_mode == BaseMaterial3D.CULL_BACK
			var key: BaseMaterial3D = Shapes.material(0.38 if bm.roughness < 0.5 else 0.7) if plain else bm
			if not tools.has(key):
				tools[key] = SurfaceTool.new()
				(tools[key] as SurfaceTool).begin(Mesh.PRIMITIVE_TRIANGLES)
			(tools[key] as SurfaceTool).append_from(_simple(mi.mesh, i, bm.albedo_color if plain else Color.WHITE, plain), 0, xf)
		gone.append(mi)
	if gone.size() < (1 if single else 2):
		return node
	for g in gone:
		(g as MeshInstance3D).mesh = null
	for g in gone:
		# leere Halter weg, von innen nach außen; was noch etwas zeigt (Durchsichtiges, Krümel), bleibt
		var n: Node = g if is_instance_valid(g) else null
		while n != null and n != node and n.get_child_count() == 0 and (not n is GeometryInstance3D or (n is MeshInstance3D and n.mesh == null)):
			var up := n.get_parent()
			up.remove_child(n)
			n.free()
			n = up
	var mesh_out := ArrayMesh.new()
	for key in tools:
		(tools[key] as SurfaceTool).commit(mesh_out)
		mesh_out.surface_set_material(mesh_out.get_surface_count() - 1, key)
	var one := MeshInstance3D.new()
	one.mesh = mesh_out
	node.add_child(one)
	return node


## Eine Fläche mit nur Ort, Normale, UV und Farbe (append_from verlangt überall denselben Aufbau).
static func _simple(m: Mesh, surface: int, color: Color, plain: bool) -> ArrayMesh:
	var key := [m, surface, color if plain else null]
	if _flat.has(key):
		return _flat[key]
	var src := m.surface_get_arrays(surface)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	for i in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_INDEX]:
		arr[i] = src[i]
	var n := (src[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	if arr[Mesh.ARRAY_INDEX] == null:
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array(range(n))
	var uv := PackedVector2Array()
	uv.resize(n)
	arr[Mesh.ARRAY_TEX_UV] = src[Mesh.ARRAY_TEX_UV] if src[Mesh.ARRAY_TEX_UV] != null else uv
	var col := PackedColorArray()
	col.resize(n)
	col.fill(color)
	arr[Mesh.ARRAY_COLOR] = col if plain or src[Mesh.ARRAY_COLOR] == null else src[Mesh.ARRAY_COLOR]
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if not m is PrimitiveMesh:
		_flat[key] = out
	return out


static var _flat := {}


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
