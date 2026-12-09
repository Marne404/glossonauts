extends RefCounted
## Baut das Aussehen der Zutaten und kleine Hilfen für Modelle.

const Ing := preload("res://scripts/ingredients.gd")
const R := "res://assets/restaurant/"


## Aussehen einer Zutat. Ursprung = Mitte der Unterseite.
static func visual(id: String, cut: bool) -> Node3D:
	var d: Dictionary = Ing.ITEMS[id]
	var path: String = d["cut_model"] if cut else d["model"]
	var size: float = d["size"]
	var holder := Node3D.new()
	match path:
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
			if str(d.get("model", "")) == "":
				_primitive(holder, id, size, d["color"])
			elif cut and id == "paprika":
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


static func _primitive(parent: Node3D, id: String, size: float, color: Color) -> void:
	match id:
		"bread":
			box(parent, Vector3(size, size * 0.42, size * 0.6), Vector3(0, size * 0.21, 0), color)
		"banana":
			var banana := CapsuleMesh.new()
			banana.radius = size * 0.16
			banana.height = size
			mesh(parent, banana, Vector3.ZERO, color).rotation.z = 0.7
		"strawberry":
			var berry := SphereMesh.new()
			berry.radius = size * 0.42
			berry.height = size * 0.8
			mesh(parent, berry, Vector3(0, size * 0.3, 0), color).scale = Vector3(0.8, 1.2, 0.8)
		"watermelon":
			var melon := SphereMesh.new()
			melon.radius = size * 0.48
			melon.height = size * 0.85
			mesh(parent, melon, Vector3(0, size * 0.42, 0), color).scale = Vector3(1.3, 0.8, 1.0)
		"salami":
			disc(parent, size * 0.38, size * 0.8, Vector3(0, size * 0.4, 0), color)
		"dough":
			disc(parent, size * 0.48, size * 0.12, Vector3(0, size * 0.06, 0), color)
		"knife", "spoon", "fork":
			box(parent, Vector3(size * 0.12, size * 0.9, size * 0.1), Vector3(0, size * 0.45, 0), color)
			if id == "spoon":
				disc(parent, size * 0.2, size * 0.06, Vector3(0, size * 0.9, 0), color)
			elif id == "fork":
				for x in [-1.0, 0.0, 1.0]:
					box(parent, Vector3(size * 0.05, size * 0.25, size * 0.06), Vector3(x * size * 0.09, size * 0.98, 0), color)
		"salt", "pepper", "vinegar", "olivenoel", "oregano", "tomato_sauce":
			fit(parent, R + "jar_A_small.gltf", size)
		_:
			var fruit := SphereMesh.new()
			fruit.radius = size * 0.42
			fruit.height = size * 0.84
			mesh(parent, fruit, Vector3(0, size * 0.4, 0), color)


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
