extends SceneTree
## Gleicht Paketmodelle (KayKit, Kenney …) für die Küche an BloxBits an: satte Farben, weiche Schattierung.
## Form und Maße bleiben. Ergebnis: assets/kitchen/<name>.res, ein Mesh mit Eckpunktfarben (Material: Shapes.material).
##   godot --headless --path . -s res://tools/kitchen_packs.gd      danach: --import
## LIST: Name (wie in shapes.gd) -> [Modell, {Farbe im Paket: neue Farbe}, Drehung]. Jeder Eckpunkt bekommt die neue
## Farbe zur ähnlichsten Paketfarbe, seine Helligkeit darin bleibt erhalten.

const Shapes := preload("res://scripts/shapes.gd")
const R := "res://assets/restaurant/"
const K := "res://assets/kenney/"
const X := "res://assets/extra/"
const OUT := "res://assets/kitchen/"
const SKIN := "dca050"
const LIST := {
	"onion": [R + "food_ingredient_onion.gltf", {"cd9662": SKIN}],
	"onion_cut": [R + "food_ingredient_onion_chopped.gltf", {"cd9662": SKIN, "e2c2a3": "fbeedd", "f3e6d9": "fffaf0"}],
	"onion_rings": [R + "food_ingredient_onion_rings.gltf", {"e7ccb1": "f3dfe6", "f2e3d4": "fffaf2"}],
	"potato": [R + "food_ingredient_potato.gltf", {"e0ad51": "d8a860", "c78a3e": "c08a48", "ecbe5a": "dfb26c"}, Vector3(0, 0, PI / 2.0)],
	"potato_cut": [R + "food_ingredient_potato_chopped.gltf", {"d09645": "cf9d57", "e8b856": "f7e39b", "eec15b": "fbeaa8"}],
	"tomato_slice": [R + "food_ingredient_tomato_slice.gltf", {"e34a2e": "f0503a", "d94035": "dc1a10", "c32844": "c01008"}],
	"cheese_slice": [R + "food_ingredient_cheese_slice.gltf", {"f79b47": "f08a0c", "fbbb58": "ffb02a", "fbc05b": "ffb835"}],
	"ketchup": [R + "ketchup.gltf", {"c62c41": "b80f0a", "d73e36": "d8140c", "e74f2b": "e4180e", "b2164f": "a80c08"}],
	"yogurt": [R + "jar_A_medium.gltf", {"6cadd7": "2f6db5", "bcc7cc": "f4f7fc", "dde2e5": "ffffff", "73b6dc": "4a86cc"}],
	"oregano": [R + "jar_A_small.gltf", {"6daed7": "c99660", "dbe1e3": "64862f", "74b7dc": "d8a872"}],
	"oil": [K + "bottle-oil.glb", {"58c387": "f0b81a", "20896b": "dc9a08", "f7d3a9": "fbf6e6", "c2704d": "3d5a1c"}, Vector3(0, -PI / 2.0, 0)],
	"vinegar": [K + "wine-red.glb", {"453533": "6a1022", "4e3e3a": "7a1226", "fbdcb9": "fbf6e6", "d3554d": "b98450", "f46743": "d8ad78", "eb9268": "d8ad78"}, Vector3(0, -PI / 2.0, 0)],
	"can": [K + "can.glb", {"8187a2": "a8b0bd", "de5b4a": "b80f0a", "f46743": "e4180e"}],
	"salt": [K + "shaker-pepper.glb", {"c1c1d8": "f4f6fa", "6f748b": "a8b0bd", "a25c41": "5b9bd8"}, Vector3(0, -PI / 2.0, 0)],
	"pepper_shaker": [K + "shaker-salt.glb", {"845442": "43302a", "6f748b": "a8b0bd", "cfcfe1": "e9d9bf"}, Vector3(0, -PI / 2.0, 0)],
	"spoon": [K + "utensil-spoon.glb", {"c1c1d8": "b4bcc8"}, Vector3(0, PI, 0)],
	"fork": [K + "utensil-fork.glb", {"c1c1d8": "b4bcc8"}, Vector3(0, PI, 0)],
	"orange": [K + "orange.glb", {"ff7a44": "f07c08", "ff9644": "ff941c", "53bd84": "2d7f0e"}],
	"watermelon": [K + "watermelon.glb", {"4db781": "stripe", "319a73": "stripe", "39a378": "stripe", "419777": "stripe", "eb9268": "8aa848"}],
	"melon_wedge": [K + "watermelon.glb", {"4db781": "1c6b26", "319a73": "1c6b26", "39a378": "1c6b26", "419777": "1c6b26", "eb9268": "1c6b26", "da594b": "e01f32", "e15d49": "f0263a",
		"ff9731": "fbe3d6", "ffc154": "fbe3d6", "ffd363": "fbe3d6", "3e2e2d": "2a1410", "4e3e3a": "2a1410"}, Vector3(PI / 2.0, 0, 0)],
	"strawberry": [K + "strawberry.glb", {"ee6445": "ee2230", "d7574c": "cc101f", "e8b08a": "e02838", "4db781": "3f9a1e"}],
	"cherries": [K + "cherries.glb", {"58c387": "3f9a1e", "e15d49": "d01024", "d3554d": "b00818", "e68d64": "5f9a2c"}, Vector3(0, -PI / 2.0, 0)],
	"pepper": [K + "paprika.glb", {"fd6c40": "f04a14", "d3554d": "cc3408", "20896b": "3a7f16", "58c387": "4a9a1e"}],
	"pepper_rings": [K + "paprika-slice.glb", {"d3554d": "cc3408", "fd6c40": "f4581e"}],
	"salami": [K + "sausage.glb", {"dda079": "94291f", "c9835b": "7d1a18"}],
	"garlic": [X + "garlic.glb", {"eaca8f": "fbf3e4", "d5b593": "ead6cc"}],
	"cucumber": [X + "cucumber.glb", {"84b717": "2f7a1f", "d6dc18": "63a83a"}],
}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	for name in LIST:
		var m := adapt(name)
		print(name, " ", m.surface_get_array_index_len(0) / 3, " Dreiecke, ", error_string(ResourceSaver.save(m, OUT + name + ".res", ResourceSaver.FLAG_COMPRESS)))
	quit()


func adapt(name: String) -> ArrayMesh:
	var spec: Array = LIST[name]
	var rot: Vector3 = spec[2] if spec.size() > 2 else Vector3.ZERO
	var scene: Node3D = (load(spec[0]) as PackedScene).instantiate()
	var list: Array = scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		list.append(scene)
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	for n in list.size():
		if name == "melon_wedge" and n > 0:
			break
		var mi := list[n] as MeshInstance3D
		var xf := Transform3D()
		var up: Node = mi
		while up is Node3D:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		xf = Transform3D(Basis.from_euler(rot), Vector3.ZERO) * xf
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var mat := mi.get_active_material(s) as BaseMaterial3D
			var img: Image = mat.albedo_texture.get_image() if mat.albedo_texture else null
			if img and img.is_compressed():
				img.decompress()
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for t in range(0, idx.size(), 3):
				var tri := []
				for j in 3:
					var c := mat.albedo_color
					if img:
						var uv: Vector2 = a[Mesh.ARRAY_TEX_UV][idx[t + j]]
						c = img.get_pixel(int(fposmod(uv.x, 0.9999) * img.get_width()), int(fposmod(uv.y, 0.9999) * img.get_height()))
					tri.append(_new_colour(spec[1], c, n))
				if name == "watermelon" and tri.any(func(c): return c == null):
					continue   # Fruchtfleisch innen: sieht man an der ganzen Melone nie
				for j in 3:
					pts.append(xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)[idx[t + j]])
					cols.append(tri[j])
	scene.free()
	if name == "pepper_rings":
		var one := pts.duplicate()
		var col := cols.duplicate()
		pts.clear()
		cols.clear()
		for i in 3:
			var at := Transform3D(Basis(Vector3.UP, i * 0.9) * Basis(Vector3.RIGHT, [0.0, 0.2, -0.24][i]), Vector3([-0.13, 0.0, 0.13][i], [0.0, 0.03, 0.035][i], [0.01, -0.03, 0.02][i]))
			pts.append_array(at * one)
			cols.append_array(col)
	# genormt: mittig, Unterseite auf 0, halbe längste Seite = 1
	var box := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		box = box.expand(p)
	var k := 2.0 / box.get_longest_axis_size()
	for i in pts.size():
		pts[i] = (pts[i] - Vector3(box.get_center().x, box.position.y, box.get_center().z)) * k
	return _soft(pts, cols, 58.0)


## Neue Farbe zur ähnlichsten Paketfarbe; null = gibt es in der Liste nicht (nur Melone)
func _new_colour(table: Dictionary, c: Color, part: int) -> Variant:
	var best := ""
	var best_d := INF
	for key in table:
		var o := Color(str(key))
		var d := Vector3(c.r - o.r, c.g - o.g, c.b - o.b).length()
		if d < best_d:
			best_d = d
			best = key
	if table[best] is String and table[best] == "stripe":
		if best_d > 0.3:
			return null
		return Color("7cc244") if part % 2 else Color("14601f")
	if table.values().has("stripe") and best_d > 0.12:
		return null
	var out := Color(str(table[best]))
	var f := clampf(c.v / Color(best).v, 0.8, 1.15)
	return Color(minf(out.r * f, 1.0), minf(out.g * f, 1.0), minf(out.b * f, 1.0))


## Normalen über Kanten bis `limit` Grad hinweg mitteln: Rundes wirkt rund, echte Kanten bleiben scharf.
func _soft(pts: PackedVector3Array, cols: PackedColorArray, limit: float) -> ArrayMesh:
	var at := {}
	var face := PackedVector3Array()
	for t in range(0, pts.size(), 3):
		var n := (pts[t + 2] - pts[t]).cross(pts[t + 1] - pts[t])
		for j in 3:
			face.append(n)
			var key := Vector3i((pts[t + j] * 1000.0).round())
			if not at.has(key):
				at[key] = []
			at[key].append(t + j)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cosine := cos(deg_to_rad(limit))
	for i in pts.size():
		var mine := face[i].normalized()
		var sum := Vector3.ZERO
		for o in at[Vector3i((pts[i] * 1000.0).round())]:
			if mine.dot(face[o].normalized()) > cosine:
				sum += face[o]
		st.set_color(cols[i])
		st.set_normal(sum.normalized())
		st.add_vertex(pts[i])
	st.index()
	return st.commit()
