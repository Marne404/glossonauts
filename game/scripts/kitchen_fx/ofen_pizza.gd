extends RefCounted
## Die belegte Pizza als ein einziges Mesh, das beide Zustände kennt: roh (wie dish.gd sie baut) und gebacken.
## Der Shader (pizza.gdshader) blendet stufenlos: bake 0 … 1. So sieht man ihr beim Backen zu, und wer das Blech zu früh
## herausnimmt, hat eine halb gebackene Pizza. Wird einmal gebaut und dann wiederverwendet.

const Shapes := preload("res://scripts/shapes.gd")
const SHADER := preload("res://shaders/pizza.gdshader")

## So viel höher liegt der Belag, wenn der Teig aufgegangen ist
const LIFT := 0.004
const FLAGS := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) \
	| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)

## Roh liegt der Käse auf der Salami oder darunter, je nachdem, was zuletzt kam: je Fall ein Mesh, gebacken sehen beide gleich aus
static var _built := {}
static var _live: ShaderMaterial
static var _plate: ShaderMaterial


## Die im Blech (wird gebacken: ofen.gd stellt bake, simmer und glow)
static func live() -> ShaderMaterial:
	if _live == null:
		_live = ShaderMaterial.new()
		_live.shader = SHADER
	return _live


## fill(node) legt die rohe Pizza aus dish.gd hinein (nur beim ersten Mal nötig). plate = fertig auf dem Teller, sonst die im Blech.
static func node(fill: Callable, plate: bool, cheese_last := false) -> MeshInstance3D:
	if not _built.has(cheese_last):
		var raw := Node3D.new()
		fill.call(raw)
		_built[cheese_last] = _build(raw, 0.005 if cheese_last else 0.0)
		raw.free()
	if plate and _plate == null:
		_plate = ShaderMaterial.new()
		_plate.shader = SHADER
		_plate.set_shader_parameter("bake", 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _built[cheese_last]
	mi.material_override = _plate if plate else live()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ---------------------------------------------------------------- Bauen

## Sammelt Eckpunkte: Lage und Farbe roh, Lage und Farbe gebacken.
class Morph:
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var q := PackedVector3Array()      # Lage gebacken
	var tone := PackedFloat32Array()
	var from := PackedFloat32Array()   # ab wann
	var beat := PackedFloat32Array()   # Takt der Blase
	var idx := PackedInt32Array()

	## bake_to(Ort, Farbe) -> [Ort, Farbe, ab wann, Glanz] gebacken
	func add(mesh: Mesh, xf: Transform3D, tint: Color, bake_to: Callable, phase := 0.0) -> void:
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var cs = a[Mesh.ARRAY_COLOR]
			var base := p.size()
			var turn := xf.basis.orthonormalized()
			for i in vs.size():
				var at := xf * vs[i]
				var col: Color = (cs[i] if cs != null else Color.WHITE) * tint
				var to: Array = bake_to.call(at, col)
				p.append(at)
				n.append((turn * ns[i]).normalized())
				c.append(col)
				q.append(to[0])
				var t: Color = to[1]
				tone.append_array([t.r, t.g, t.b, float(to[3])])
				from.append(to[2])
				beat.append(phase)
			if a[Mesh.ARRAY_INDEX] != null:
				for i in a[Mesh.ARRAY_INDEX]:
					idx.append(base + i)
			else:
				for i in vs.size():
					idx.append(base + i)

	func done() -> ArrayMesh:
		# Normalen der gebackenen Form aus ihren Dreiecken
		var m := PackedVector3Array()
		m.resize(p.size())
		for i in range(0, idx.size(), 3):
			var f := (q[idx[i + 2]] - q[idx[i]]).cross(q[idx[i + 1]] - q[idx[i]])
			for j in 3:
				m[idx[i + j]] += f
		var way := PackedFloat32Array()
		var norm := PackedFloat32Array()
		for i in p.size():
			var d := q[i] - p[i]
			way.append_array([d.x, d.y, d.z, from[i]])
			var v := m[i].normalized() if m[i].length_squared() > 1e-18 else n[i]
			norm.append_array([v.x, v.y, v.z, beat[i]])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = p
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_CUSTOM0] = way
		arr[Mesh.ARRAY_CUSTOM1] = tone
		arr[Mesh.ARRAY_CUSTOM2] = norm
		arr[Mesh.ARRAY_INDEX] = idx
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, FLAGS)
		return out


## rise = so viel liegt die Salami roh tiefer als gebacken
static func _build(raw: Node3D, rise: float) -> ArrayMesh:
	var m := Morph.new()
	var crust: Mesh = Shapes.mesh("pizza_raw")
	var sauce: Mesh = Shapes.mesh("sauce")
	var top := 0.0      # Oberseite der Soße
	var cheese := 0.0   # Unterseite des geschmolzenen Käses
	var pieces := 0
	for child in raw.get_children():
		var xf := (child as Node3D).transform
		if child is MultiMeshInstance3D:
			# geriebener Käse: jeder Streifen sinkt für sich zusammen und geht in der Käsedecke auf
			var mm := (child as MultiMeshInstance3D).multimesh
			var tint := ((child as MultiMeshInstance3D).material_override as StandardMaterial3D).albedo_color
			for i in mm.instance_count:
				var one := mm.get_instance_transform(i)
				var o := one.origin
				var when := 0.1 + 0.22 * _noise(o * 1.7)
				m.add(mm.mesh, one, tint, func(at: Vector3, _c: Color) -> Array:
					return [Vector3(o.x + (at.x - o.x) * 1.35, cheese - 0.0008 + (at.y - o.y) * 0.3, o.z + (at.z - o.z) * 1.35), Color("ffc64a"), when, 0.6])
			continue
		var mi := child as MeshInstance3D
		var col := (mi.get_active_material(0) as StandardMaterial3D).albedo_color
		if mi.mesh == crust:
			m.add(mi.mesh, xf, col, _crust.bind(xf.origin.y))
		elif mi.mesh == sauce:
			top = xf.origin.y + 0.0045
			cheese = xf.origin.y + 0.0025 + LIFT
			m.add(mi.mesh, xf, col, func(at: Vector3, c: Color) -> Array:
				return [at + Vector3(0, LIFT, 0), c.darkened(0.18), 0.2, 0.5])
			_cheese(m, top, cheese)
		else:
			# acht Scheiben Salami, dann die Olivenringe (Reihenfolge aus dish.gd)
			var i := pieces
			pieces += 1
			if i < 8:
				m.add(mi.mesh, xf, col, _salami.bind(xf.origin, i, rise))
			else:
				m.add(mi.mesh, xf, col, func(at: Vector3, c: Color) -> Array:
					var o := xf.origin
					return [o + (at - o) * Vector3(0.9, 0.95, 0.9) + Vector3(0, LIFT - 0.0012, 0), c.darkened(0.3), 0.3, 0.4])
	_blisters(m)
	return m.done()


static func _noise(p: Vector3) -> float:
	return clampf(0.5 + 0.3 * sin(p.x * 71.0 + 1.3 * sin(p.z * 53.0)) + 0.25 * sin(p.z * 97.0 + p.x * 31.0 + 0.7), 0.0, 1.0)


## Wie weit außen ein Punkt auf dem Teig liegt: 0 = unter dem Belag, 1 = Rand
static func _rim(at: Vector3) -> float:
	return smoothstep(0.1, 0.124, Vector2(at.x, at.z).length())


static func _raise(at: Vector3, base: float) -> Vector3:
	var a := atan2(at.z, at.x)
	var w := _rim(at)
	var puff := 1.0 + 0.16 * sin(a * 7.0 + 0.5) + 0.12 * sin(a * 11.0)
	var h := at.y - base
	return Vector3(at.x * (1.0 + 0.012 * w), base + h * (1.0 + LIFT / 0.011 * (1.0 - w) + 0.85 * puff * w), at.z * (1.0 + 0.012 * w))


static func _crust(at: Vector3, _c: Color, base: float) -> Array:
	var w := _rim(at)
	var a := atan2(at.z, at.x)
	var high := clampf((at.y - base) / 0.02, 0.0, 1.0)
	var brown := Color("e3a04a").lerp(Color("b9681f"), clampf(0.35 + 0.35 * sin(a * 5.0 + 2.0) + 0.3 * high, 0.0, 1.0) * w)
	return [_raise(at, base), brown, 0.18 + 0.18 * _noise(at), 0.15]


## Die Käsedecke: wartet unter der Soße und kommt fleckenweise hoch, wo der Käse zuerst schmilzt. Dazu Blasen.
static func _cheese(m: Morph, top: float, cheese: float) -> void:
	var sheet: Mesh = Shapes.mesh("cheese_melted")
	m.add(sheet, Transform3D(Basis.from_scale(Vector3(0.9, 1.0, 0.9)), Vector3(0, top - 0.011, 0)), Color.WHITE, func(at: Vector3, c: Color) -> Array:
		var spot := c.g < 0.55    # die gebräunten Flecken
		return [Vector3(at.x / 0.9 * 1.04, cheese + (at.y - (top - 0.011)), at.z / 0.9 * 1.04), c, 0.5 if spot else 0.14 + 0.24 * _noise(at), 0.8])
	var dome := Shapes.Build.new()
	dome.blob(Vector3.ZERO, Vector3.ONE, Color("ffd873"), 10, 6, Basis(), Color("f7ab30"))
	var ball := dome.done()
	for i in 12:
		var a := i * 2.39996 + 0.9
		var r := 0.088 * sqrt((i + 0.6) / 12.0)
		var o := Vector3(cos(a) * r, cheese + 0.0025, sin(a) * r)
		var s := 0.0065 + 0.0035 * absf(sin(i * 1.9))
		var flat := Transform3D(Basis.from_scale(Vector3(s * 0.7, 0.0002, s * 0.7)), o - Vector3(0, 0.0025, 0))
		m.add(ball, flat, Color.WHITE, func(at: Vector3, c: Color) -> Array:
			var u := (at - flat.origin) / Vector3(s * 0.7, 0.0002, s * 0.7)
			return [o + u * Vector3(s, s * 0.85, s), c, 0.0, 0.9], (i + 1) / 13.0)


## Salami wölbt sich am Rand hoch und wird dort dunkel und knusprig.
static func _salami(at: Vector3, c: Color, o: Vector3, i: int, rise: float) -> Array:
	var d := at - o
	var r := Vector2(d.x, d.z).length() / 0.0235
	var a := atan2(d.z, d.x)
	var curl := (0.0062 + 0.002 * sin(i * 2.3)) * r * r * (1.0 + 0.3 * sin(a * 2.0 + i * 1.7))
	return [o + Vector3(d.x * 0.9, d.y + rise + LIFT - 0.0012 + curl, d.z * 0.9), c.darkened(0.12 + 0.3 * r * r), 0.34 + 0.12 * absf(sin(i * 3.1)), 0.7]


## Dunkle Blasen am Rand; roh stecken sie im Teig.
static func _blisters(m: Morph) -> void:
	var b := Shapes.Build.new()
	b.blob(Vector3.ZERO, Vector3.ONE, Color("f9e8c0"), 8, 4)
	var spot := b.done()
	for i in 13:
		var a := i * 0.49 + 0.13 * sin(i * 3.0)
		var seat := _raise(Vector3(cos(a) * 0.1255, 0.0243, sin(a) * 0.1255), 0.004)
		var size := Vector3(0.007 + 0.002 * (i % 3), 0.0024, 0.006)
		var turn := Basis(Vector3.UP, -a)
		var hide := Vector3(cos(a) * 0.124, 0.014, sin(a) * 0.124)
		m.add(spot, Transform3D(turn * Basis.from_scale(size * 0.3), hide), Color.WHITE, func(at: Vector3, _c: Color) -> Array:
			return [seat + (at - hide) / 0.3, Color("7e3a10").lerp(Color("9c5218"), (i % 4) / 3.0), 0.46 + 0.04 * sin(i * 2.0), 0.1])
