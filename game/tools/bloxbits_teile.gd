extends SceneTree
## Zerlegt zwei BloxBits-Modelle in Teile, die das Spiel einzeln braucht, und legt sie daneben ab
## (sie bleiben damit wie die Originale außerhalb des Repos, siehe .gitignore):
##   farm/tree_apple_parts.scn    Baum ohne Äpfel + 11 einzelne Äpfel „Apple0“ … (Ursprung in der Mitte des Apfels)
##   farm/watering_can_parts.scn  Gießkanne + das Wasser darin als eigenes Teil „Water“
## Nach jedem Umwandeln der Pakete einmal: godot --headless --path . -s res://tools/bloxbits_teile.gd

const Items := preload("res://scripts/items.gd")
const BB := "res://assets/bloxbits/farm/"


func _init() -> void:
	_split("tree_apple", func(p, c): return "Apple" if (p["aabb"] as AABB).size.x < 0.45 and c.r > 0.6 and c.g < 0.2 else "")
	_split("watering_can", func(_p, c): return "Water" if c.b > 0.75 else "")
	quit()


## Ein Mesh aus mehreren Teilen (nicht indizierte Dreiecke), um off verschoben
func _merged(list: Array, off := Vector3.ZERO) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	for p in list:
		var a: Array = (p["mesh"] as ArrayMesh).surface_get_arrays(0)
		for q: Vector3 in a[Mesh.ARRAY_VERTEX]:
			v.append(q - off)
		n.append_array(a[Mesh.ARRAY_NORMAL])
		u.append_array(a[Mesh.ARRAY_TEX_UV])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in v.size():
		st.set_normal(n[i])
		st.set_uv(u[i])
		st.add_vertex(v[i])
	st.index()
	var m := st.commit()
	m.surface_set_material(0, (list[0]["mesh"] as ArrayMesh).surface_get_material(0))
	return m


func _split(name: String, kind: Callable) -> void:
	var path := BB + name + ".scn"
	var src: Node = (load(path) as PackedScene).instantiate()
	var mi: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
	var xf := mi.transform
	var up := mi.get_parent()
	while up is Node3D:
		xf = (up as Node3D).transform * xf
		up = up.get_parent()
	var img: Image = null
	var rest: Array = []
	var root := Node3D.new()
	root.name = name
	var count := 0
	for p in Items.parts(path):
		var a: Array = (p["mesh"] as ArrayMesh).surface_get_arrays(0)
		if img == null:
			img = ((p["mesh"] as ArrayMesh).surface_get_material(0) as BaseMaterial3D).albedo_texture.get_image()
			if img.is_compressed():
				img.decompress()
		# mittlere Farbe des Teils
		var c := Color.BLACK
		var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		for uv in uvs:
			c += img.get_pixel(clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1), clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1)) / uvs.size()
		var what: String = kind.call(p, c)
		if what == "":
			rest.append(p)
			continue
		var m := MeshInstance3D.new()
		var mid := (p["aabb"] as AABB).get_center()
		m.mesh = _merged([p], mid)
		m.name = what + (str(count) if what == "Apple" else "")
		m.transform = xf * Transform3D(Basis(), mid)
		root.add_child(m)
		m.owner = root
		count += 1
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _merged(rest)
	body.transform = xf
	root.add_child(body)
	body.owner = root
	var out := PackedScene.new()
	out.pack(root)
	print(name, ": ", count, " Teile, ", error_string(ResourceSaver.save(out, BB + name + "_parts.scn", ResourceSaver.FLAG_COMPRESS)))
	src.free()
	root.free()
