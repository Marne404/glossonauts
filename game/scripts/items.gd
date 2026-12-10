extends RefCounted
## Baut das Aussehen der Zutaten und kleine Hilfen für Modelle.

const Ing := preload("res://scripts/ingredients.gd")
const R := "res://assets/restaurant/"


## Aussehen einer Zutat. Ursprung = Mitte der Unterseite.
static func visual(id: String, cut: bool) -> Node3D:
	var d: Dictionary = Ing.ITEMS[id]
	var path: String = d["cut_model"] if cut else d["model"]
	return model(path, d["size"], id if cut else "")


## Ein Modell aus einer Datei oder eines der selbst gebauten (feta, olives, oregano, dough, slices, tzatziki).
static func model(path: String, size: float, cut_id := "") -> Node3D:
	var holder := Node3D.new()
	match path:
		"dough":
			var ball := SphereMesh.new()
			ball.radius = size / 2.0
			ball.height = size * 0.42
			ball.radial_segments = 12
			ball.rings = 6
			mesh(holder, ball, Vector3(0, size * 0.2, 0), Color(0.95, 0.8, 0.55))
			# etwas Mehl obendrauf
			var flour := SphereMesh.new()
			flour.radius = size * 0.28
			flour.height = size * 0.1
			mesh(holder, flour, Vector3(size * 0.05, size * 0.4, 0), Color(0.99, 0.97, 0.92))
		"tzatziki":
			disc(holder, size * 0.42, 0.05, Vector3(0, 0.03, 0), Color(0.97, 0.97, 0.93))
			for i in 9:
				var a := TAU * i / 9.0
				box(holder, Vector3(0.02, 0.006, 0.012), Vector3(cos(a) * size * 0.22, 0.057, sin(a) * size * 0.22),
					Color(0.25, 0.5, 0.2)).rotation.y = a
			var drop := SphereMesh.new()
			drop.radius = 0.035
			drop.height = 0.02
			mesh(holder, drop, Vector3(0, 0.058, 0), Color(0.7, 0.72, 0.25))
		"slices":
			for i in 4:
				var x := -0.09 + i * 0.06
				disc(holder, 0.04, 0.02, Vector3(x, 0.012 + i * 0.003, 0), Color(0.16, 0.42, 0.15))
				disc(holder, 0.032, 0.022, Vector3(x, 0.012 + i * 0.003, 0), Color(0.72, 0.86, 0.5))
		"feta":
			box(holder, Vector3(size, size * 0.45, size * 0.7), Vector3(0, size * 0.225, 0), Color(0.99, 0.97, 0.9))
		"olives":
			fit(holder, "res://assets/kenney/bowl.glb", size)
			for i in 7:
				var a := TAU * i / 6.0
				var r := 0.0 if i == 6 else 0.038
				var olive := SphereMesh.new()
				olive.radius = 0.019
				olive.height = 0.048
				mesh(holder, olive, Vector3(cos(a) * r, 0.062, sin(a) * r),
					Color(0.2, 0.12, 0.2) if i % 2 == 0 else Color(0.35, 0.42, 0.1))
		"oregano":
			fit(holder, R + "jar_A_small.gltf", size * 0.75)
			for i in 7:
				var leaf := SphereMesh.new()
				leaf.radius = 0.022
				leaf.height = 0.018
				var a := TAU * i / 6.0
				var r := 0.0 if i == 6 else 0.032
				mesh(holder, leaf, Vector3(cos(a) * r, size * 0.75 + (0.025 if i == 6 else 0.008), sin(a) * r), Color(0.25, 0.55, 0.18))
		_:
			if cut_id == "piperia":
				for i in 3:
					var ring := fit(holder, path, size)
					ring.position += Vector3((i - 1) * 0.05, i * 0.025, 0)
			else:
				fit(holder, path, size)
	return holder


## Lädt ein Modell, skaliert die längste Seite auf `size` und stellt es mittig auf den Ursprung.
static func fit(parent: Node3D, path: String, size: float) -> Node3D:
	var node: Node3D = (load(path) as PackedScene).instantiate()
	var b := bounds(node, Transform3D())
	var k := size / b.get_longest_axis_size()
	var wrap := Node3D.new()
	wrap.add_child(node)
	wrap.scale = Vector3.ONE * k
	wrap.position = -Vector3(b.get_center().x, b.position.y, b.get_center().z) * k
	parent.add_child(wrap)
	return wrap


static func bounds(node: Node, xf: Transform3D) -> AABB:
	var result := AABB()
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	if node is MeshInstance3D:
		result = xf * (node as MeshInstance3D).get_aabb()
	for child in node.get_children():
		var b := bounds(child, xf)
		if b.size != Vector3.ZERO:
			result = b if result.size == Vector3.ZERO else result.merge(b)
	return result


static func mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.75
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
	return mesh(parent, c, pos, color)
