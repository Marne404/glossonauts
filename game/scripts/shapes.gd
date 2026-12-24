extends RefCounted
## Weiche, runde Formen im Stil der BloxBits-Modelle für alles, was es dort nicht gibt: Orange, Zwiebel, Flaschen,
## Dosen und vor allem die geschnittenen Stücke (Tomatenscheibe, Brotscheibe …), damit Ganzes und Geschnittenes
## zusammenpassen. Alles in Eckpunktfarben mit einem gemeinsamen Material: Items.bake() macht daraus einen Zeichenaufruf.
## Jede Form wird nur einmal gebaut (mesh) und dann wiederverwendet. Einheiten: beliebig, die Größe setzt Items.

const LEAF := Color("2d7f0e")
const GREEN := Color("3f9a1e")
const TOMATO := Color("d8140c")
const APPLE := Color("df140e")
const PEPPER := Color("f04a14")
const CUKE := Color("2f7a1f")
const CUKE_LIGHT := Color("63a83a")
const ORANGE := Color("ff8a0f")
const RIND := Color("1c6b26")
const CRUST := Color("c2601a")
const CRUMB := Color("f6dba4")
const CHEESE := Color("ffa91c")
const POTATO := Color("cf9d57")
const POTATO_RAW := Color("f7e39b")
const FRIED := Color("f3ae2a")
const SKIN := Color("e0a050")          # Zwiebelschale
const SKIN_DARK := Color("b86f2c")
const OLIVE := Color("4a2230")         # Kalamata
const MEAT := Color("c0322c")
const CASING := Color("7d1a18")
const CREAM := Color("fbf6e6")
const STEEL := Color("b4bcc8")
const WOOD := Color("7a3a1c")
const GLOSSY := ["oil", "vinegar", "juice", "olive", "cherries", "tray", "can", "spoon", "fork"]

static var _made := {}
static var _mats := {}


## Gemeinsames Material: Farbe aus den Eckpunkten
static func material(rough := 0.7) -> StandardMaterial3D:
	if not _mats.has(rough):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = rough
		m.metallic_specular = 0.35
		_mats[rough] = m
	return _mats[rough]


static func node(what: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(what)
	return mi


static func mesh(what: String) -> ArrayMesh:
	if not _made.has(what):
		var b := Build.new()
		new().call("_" + what, b)
		var m := b.done()
		m.surface_set_material(0, material(0.38 if what in GLOSSY else 0.7))
		_made[what] = m
	return _made[what]


## Sammelt Flächen; jede bekommt ihre eigene Glättung (Kanten zwischen zwei Flächen bleiben scharf).
class Build:
	var st := SurfaceTool.new()
	var group := 0

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func done() -> ArrayMesh:
		st.generate_normals()
		st.index()
		return st.commit()

	func _tri(p0: Vector3, p1: Vector3, p2: Vector3, c0: Color, c1: Color, c2: Color) -> void:
		if (p1 - p0).cross(p2 - p0).length_squared() < 1e-14:
			return
		st.set_smooth_group(group)
		st.set_color(c0)
		st.add_vertex(p0)
		st.set_color(c1)
		st.add_vertex(p1)
		st.set_color(c2)
		st.add_vertex(p2)

	## Viereck, von außen gesehen im Uhrzeigersinn
	func quad(p: Array, c: Array) -> void:
		_tri(p[0], p[1], p[2], c[0], c[1], c[2])
		_tri(p[0], p[2], p[3], c[0], c[2], c[3])

	func flat(p: Array, c: Color) -> void:
		quad(p, [c, c, c, c])

	## Fläche aus einem Gitter: at(u, v) -> Ort, colour(u, v) -> Farbe, u (rundherum) und v (unten nach oben) von 0 bis 1
	func grid(nu: int, nv: int, at: Callable, colour: Callable) -> void:
		group += 1
		var ps := []
		var cs := []
		for j in nv + 1:
			for i in nu:
				ps.append(at.call(float(i) / nu, float(j) / nv))
				cs.append(colour.call(float(i) / nu, float(j) / nv))
		for j in nv:
			for i in nu:
				var a := j * nu + i
				var b := j * nu + (i + 1) % nu
				quad([ps[a], ps[b], ps[b + nu], ps[a + nu]], [cs[a], cs[b], cs[b + nu], cs[a + nu]])

	## Drehkörper. rings = [[Radius, Höhe, Farbe], …] von unten nach oben; gleicher Ort mit neuer Farbe = harte Farbgrenze.
	## lobes(winkel) -> Faktor auf den Radius
	func lathe(rings: Array, segs := 20, xf := Transform3D(), lobes := Callable(), sweep := TAU, start := 0.0) -> void:
		group += 1
		var dirs := []
		for i in segs + 1:
			var a := start + sweep * (i % segs if sweep == TAU else i) / segs
			dirs.append(Vector3(cos(a), 0, sin(a)) * (float(lobes.call(a)) if lobes.is_valid() else 1.0))
		for j in rings.size() - 1:
			var lo: Array = rings[j]
			var hi: Array = rings[j + 1]
			if is_equal_approx(lo[0], hi[0]) and is_equal_approx(lo[1], hi[1]):
				continue
			var y0 := Vector3(0, lo[1], 0)
			var y1 := Vector3(0, hi[1], 0)
			for i in segs:
				quad([xf * (dirs[i] * lo[0] + y0), xf * (dirs[i + 1] * lo[0] + y0), xf * (dirs[i + 1] * hi[0] + y1), xf * (dirs[i] * hi[0] + y1)],
					[lo[2], lo[2], hi[2], hi[2]])

	## Ellipsoid (low = Farbe unten)
	func blob(at: Vector3, radii: Vector3, colour: Color, segs := 10, rows := 6, turn := Basis(), low := Color(0, 0, 0, 0)) -> void:
		var rings := []
		for j in rows + 1:
			var v := PI * j / rows
			rings.append([sin(v), -cos(v), (low if low.a > 0.0 else colour).lerp(colour, float(j) / rows)])
		lathe(rings, segs, Transform3D(turn * Basis.from_scale(radii), at))

	## Schlauch durch die Punkte (Stiele, Schnüre, Zinken)
	func tube(points: Array, r0: float, r1: float, colour: Color, segs := 6) -> void:
		group += 1
		var last := []
		for i in points.size():
			var p: Vector3 = points[i]
			var dir: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
			var side := dir.cross(Vector3(0.31, 0.2, 0.93)).normalized()
			var up := side.cross(dir)
			var r := lerpf(r0, r1, float(i) / (points.size() - 1))
			var now := []
			for s in segs:
				now.append(p + (side * cos(TAU * s / segs) + up * sin(TAU * s / segs)) * r)
			for s in segs:
				var t := (s + 1) % segs
				if i > 0:
					flat([last[s], last[t], now[t], now[s]], colour)
				if i == points.size() - 1:
					_tri(p, now[s], now[t], colour, colour, colour)
			last = now

	## Scheibe: bands = äußere Radien von innen nach außen, colour(band, segment) -> Farbe, shape(winkel) -> Radius.
	## Liegt mit der Unterseite auf y = 0; under = false: ohne Unterseite (sitzt auf etwas anderem).
	func slice(bands: Array, colour: Callable, skin: Color, thick: float, segs := 24, shape := Callable(), xf := Transform3D(), under := true) -> void:
		var dirs := []
		for i in segs + 1:
			var a := TAU * (i % segs) / segs
			dirs.append(Vector3(cos(a), 0, sin(a)) * (float(shape.call(a)) if shape.is_valid() else 1.0))
		var bevel := minf(thick * 0.18, 0.04)
		var last: float = bands[-1]
		for top in [true, false] if under else [true]:
			group += 1
			var y := Vector3(0, thick if top else 0.0, 0)
			var r0 := 0.0
			for k in bands.size():
				var r1: float = bands[k] - (bevel if k == bands.size() - 1 else 0.0)
				for i in segs:
					var a: Vector3 = dirs[i]
					var b: Vector3 = dirs[i + 1]
					var p := [xf * (a * r0 + y), xf * (b * r0 + y), xf * (b * r1 + y), xf * (a * r1 + y)]
					if top:
						p.reverse()
					flat(p, colour.call(k, i))
				r0 = r1
		lathe([[last - bevel, 0.0, skin], [last, bevel, skin], [last, thick - bevel, skin], [last - bevel, thick, skin]], segs, xf, shape)

	## Stäbchen (Pommes): Kasten längs x, Enden in eigener Farbe
	func stick(size: Vector3, xf: Transform3D, colour: Color, tip: Color) -> void:
		var h := size * 0.5
		for f in [[Vector3.UP, Vector3.RIGHT], [Vector3.DOWN, Vector3.RIGHT], [Vector3.BACK, Vector3.RIGHT], [Vector3.FORWARD, Vector3.RIGHT],
				[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP]]:
			group += 1
			var n: Vector3 = f[0]
			var u: Vector3 = f[1]
			var w := n.cross(u)
			flat([xf * ((n - u - w) * h), xf * ((n - u + w) * h), xf * ((n + u + w) * h), xf * ((n + u - w) * h)],
				tip if absf(n.x) > 0.5 else (colour if n.y > -0.5 else colour.darkened(0.08)))


## Glatte Kurve durch die Punkte [Radius, Höhe], je Abschnitt n Stücke, Farbe von a (unten) nach b (oben)
static func _curve(points: Array, n: int, a: Color, b: Color) -> Array:
	var out := []
	var total := (points.size() - 1) * n
	for i in total + 1:
		var k := mini(i / n, points.size() - 2)
		var p := []
		for d in [-1, 0, 1, 2]:
			var q: Array = points[clampi(k + d, 0, points.size() - 1)]
			p.append(Vector2(q[0], q[1]))
		var v: Vector2 = (p[1] as Vector2).cubic_interpolate(p[2], p[0], p[3], float(i - k * n) / n)
		out.append([maxf(v.x, 0.0), v.y, a.lerp(b, float(i) / total)])
	return out


## Rechteck mit runden Ecken als Umriss für slice (w, h = halbe Breite und Tiefe, soft: 2 = Ellipse, 9 = fast eckig)
static func _box_shape(a: float, w: float, h: float, soft: float) -> float:
	return 1.0 / pow(pow(absf(cos(a)) / w, soft) + pow(absf(sin(a)) / h, soft), 1.0 / soft)


# ---------------------------------------------------------------- Obst

## Halber Apfel, liegt auf der Schale: rot wie der ganze, helles Fruchtfleisch, Kerngehäuse mit zwei Kernen
func _apple_half(b: Build) -> void:
	var rings := _curve([[0.0, 0.07], [0.2, 0.0], [0.5, 0.06], [0.78, 0.28], [0.95, 0.62], [0.9, 0.9], [0.62, 1.04], [0.3, 0.98],
		[0.1, 0.84], [0.0, 0.82]], 2, APPLE.darkened(0.3), APPLE)
	# der Apfel liegt: seine Achse zeigt nach +z, die Schnittfläche nach oben
	var lay := Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO)
	b.lathe(rings, 12, lay, Callable(), PI, 0.0)
	b.group += 1
	for j in rings.size() - 1:
		for s in [-1.0, 1.0]:
			for k in [[0.0, 0.93, Color("fdf1cd")], [0.93, 1.0, APPLE]]:
				var p := [Vector3(s * rings[j][0] * k[0], 0, rings[j][1]), Vector3(s * rings[j][0] * k[1], 0, rings[j][1]),
					Vector3(s * rings[j + 1][0] * k[1], 0, rings[j + 1][1]), Vector3(s * rings[j + 1][0] * k[0], 0, rings[j + 1][1])]
				if s < 0.0:
					p.reverse()
				b.flat(p, k[2])
	b.blob(Vector3(0, 0, 0.48), Vector3(0.24, 0.015, 0.3), Color("f0d592"), 14, 4)
	for s in [-1.0, 1.0]:
		b.blob(Vector3(s * 0.1, 0.015, 0.46), Vector3(0.055, 0.04, 0.11), Color("5a2a12"), 8, 4)
	b.tube([Vector3(0, -0.02, 0.84), Vector3(0.03, 0.0, 1.0), Vector3(0.09, 0.02, 1.16)], 0.04, 0.05, Color("5a3014"))


func _orange(b: Build) -> void:
	b.lathe(_curve([[0.0, -0.95], [0.45, -0.88], [0.86, -0.5], [1.0, 0.0], [0.88, 0.5], [0.5, 0.87], [0.16, 0.93], [0.0, 0.88]], 2,
		ORANGE.darkened(0.2), ORANGE.lightened(0.06)), 22)
	b.slice([1.0], func(_k, _i): return LEAF, LEAF.darkened(0.2), 0.05, 20, func(a): return 0.17 + 0.07 * cos(a * 5.0),
		Transform3D(Basis(), Vector3(0, 0.89, 0)), false)
	b.blob(Vector3(0, 0.95, 0), Vector3(0.05, 0.05, 0.05), Color("8a5a2a"), 6, 4)


## Schnittfläche einer Orange: acht Spalten mit hellen Häutchen
static func _citrus(k: int, i: int) -> Color:
	match k:
		0: return Color("ffe9b0")
		1: return Color("ffd98c") if i % 4 == 3 else (Color("ff9f28") if i % 4 == 1 else Color("ff8f12"))
		2: return Color("fff0c8")
	return ORANGE


func _orange_half(b: Build) -> void:
	b.lathe(_curve([[0.0, 0.0], [0.45, 0.07], [0.86, 0.45], [1.0, 0.9]], 3, ORANGE.darkened(0.2), ORANGE), 32)
	b.slice([0.1, 0.84, 0.92, 1.0], _citrus, ORANGE, 0.02, 32, Callable(), Transform3D(Basis(), Vector3(0, 0.89, 0)), false)


func _orange_slice(b: Build) -> void:
	b.slice([0.1, 0.84, 0.92, 1.0], _citrus, ORANGE, 0.24, 32)


func _watermelon(b: Build) -> void:
	var at := func(u: float, v: float) -> Vector3:
		return Vector3(cos(u * TAU) * sin(v * PI), -cos(v * PI) * 0.93, sin(u * TAU) * sin(v * PI))
	var colour := func(u: float, v: float) -> Color:
		var s := sin(u * TAU * 10.0 + sin(v * 19.0) * 0.55)
		return Color("7cc244").lerp(Color("14601f"), smoothstep(-0.35, 0.25, s)).darkened(0.2 * (1.0 - v))
	b.grid(60, 14, at, colour)
	b.tube([Vector3(0, 0.9, 0), Vector3(0.02, 1.02, 0), Vector3(0.09, 1.1, 0.02)], 0.05, 0.035, Color("8a9a4a"))


## Melonenspalte: liegt flach, Spitze hinten, Schale vorn (+z)
func _melon_wedge(b: Build) -> void:
	const SPAN := 1.24
	const THICK := 0.34
	const N := 8
	var bands := [[0.0, 0.82, Color("f0263a")], [0.82, 0.9, Color("fbe3d6")], [0.9, 1.0, RIND]]
	var up := Vector3(0, THICK, 0)
	var dirs := []
	for i in N + 1:
		var a := PI / 2.0 - SPAN / 2.0 + SPAN * i / N
		dirs.append(Vector3(cos(a), 0, sin(a)))
	for y in [up, Vector3.ZERO]:
		b.group += 1
		for k in bands:
			for i in N:
				var p := [dirs[i] * k[0] + y, dirs[i + 1] * k[0] + y, dirs[i + 1] * k[1] + y, dirs[i] * k[1] + y]
				if y != Vector3.ZERO:
					p.reverse()
				b.flat(p, k[2])
	for side in [0, N]:
		b.group += 1
		for k in bands:
			var p := [dirs[side] * k[0], dirs[side] * k[0] + up, dirs[side] * k[1] + up, dirs[side] * k[1]]
			if side == 0:
				p.reverse()
			b.flat(p, k[2])
	b.group += 1
	for i in N:
		b.flat([dirs[i], dirs[i + 1], dirs[i + 1] + up, dirs[i] + up], RIND)
	for s in [[-0.14, 0.62], [0.05, 0.68], [0.22, 0.6], [-0.05, 0.48], [0.1, 0.42], [0.0, 0.28]]:
		b.blob(Vector3(s[0], THICK, s[1]), Vector3(0.022, 0.012, 0.038), Color("2a1410"), 6, 2)


func _banana_slice(b: Build) -> void:
	var colour := func(k: int, i: int) -> Color:
		if k == 0:
			return Color("dfae50") if i % 6 < 3 else Color("f3d68a")
		return Color("fff0bd") if k == 1 else Color("f6da84")
	b.slice([0.24, 0.9, 1.0], colour, Color("f8df90"), 0.55, 18)


func _strawberry(b: Build) -> void:
	b.lathe(_curve([[0.0, 0.0], [0.24, 0.09], [0.56, 0.5], [0.74, 0.98], [0.62, 1.28], [0.3, 1.38], [0.0, 1.38]], 2, Color("c40d1c"), Color("ee2230")), 16)
	for row in [[0.36, 0.25, 5], [0.6, 0.55, 7], [0.77, 0.9, 8]]:
		for i in int(row[2]):
			var a: float = TAU * (i + row[1]) / row[2]
			b.blob(Vector3(cos(a) * row[0] * 0.97, row[1], sin(a) * row[0] * 0.97), Vector3(0.035, 0.06, 0.035), Color("ffd96a"), 4, 2)
	for i in 6:
		var a := TAU * i / 6.0
		b.blob(Vector3(cos(a) * 0.32, 1.38, sin(a) * 0.32), Vector3(0.32, 0.05, 0.13), GREEN, 8, 4, Basis(Vector3.UP, -a) * Basis(Vector3.BACK, -0.25))
	b.tube([Vector3(0, 1.38, 0), Vector3(0.02, 1.55, 0), Vector3(0.08, 1.68, 0)], 0.05, 0.045, GREEN.lightened(0.1))


func _cherries(b: Build) -> void:
	var red := Color("c80a1c")
	for c in [[Vector3(-0.55, 0.5, 0.0), 0.5], [Vector3(0.5, 0.47, 0.12), 0.47]]:
		var at: Vector3 = c[0]
		var r: float = c[1]
		b.blob(at, Vector3(r, r * 0.95, r), red, 16, 10, Basis(), red.darkened(0.35))
		b.tube([at + Vector3(0, r * 0.85, 0), at.lerp(Vector3(0.05, 2.0, 0), 0.5) + Vector3(signf(at.x) * 0.1, 0.25, 0), Vector3(0.05, 2.0, 0)], 0.045, 0.05, Color("5f9a2c"))
	b.blob(Vector3(0.38, 1.98, 0), Vector3(0.4, 0.04, 0.2), GREEN, 10, 4, Basis(Vector3.BACK, -0.35))


# ---------------------------------------------------------------- Gemüse

## Tomatenscheibe: Schale, Fruchtfleisch, sechs saftige Kammern mit Kernen
func _tomato_slice(b: Build) -> void:
	var flesh := Color("f0604a")
	var colour := func(k: int, i: int) -> Color:
		if k == 2:
			return flesh if i % 5 == 4 else Color("d92418")
		return [Color("f7a08a"), flesh, flesh, Color("ea4a36"), TOMATO][k]
	b.slice([0.2, 0.36, 0.78, 0.92, 1.0], colour, TOMATO, 0.2, 30)
	for i in 12:
		var a := TAU * (i / 2 + (0.27 if i % 2 == 0 else 0.55)) / 6.0
		var r := 0.52 if i % 2 == 0 else 0.66
		b.blob(Vector3(cos(a) * r, 0.2, sin(a) * r), Vector3(0.05, 0.02, 0.03), Color("ffd98a"), 6, 2, Basis(Vector3.UP, -a))


## Gurke: liegt längs x, leicht gebogen, helle Längsstreifen
func _cucumber(b: Build) -> void:
	var at := func(u: float, v: float) -> Vector3:
		var x := v * 2.0 - 1.0
		var r := 0.2 * sqrt(maxf(1.0 - pow(absf(x), 5.0), 0.0))
		return Vector3(x, sin(u * TAU) * r, cos(u * TAU) * r + 0.12 * x * x)
	var colour := func(u: float, v: float) -> Color:
		return CUKE.lerp(CUKE_LIGHT, minf(pow(maxf(sin(u * TAU * 5.0), 0.0), 2.0) * 0.8 + pow(absf(v * 2.0 - 1.0), 8.0) * 0.5, 1.0))
	b.grid(20, 18, at, colour)
	b.tube([Vector3(-0.98, 0, 0.12), Vector3(-1.07, 0.02, 0.14)], 0.05, 0.035, Color("8fae4a"))


func _cuke_slice(b: Build) -> void:
	var colour := func(k: int, i: int) -> Color:
		return [Color("e3f2b4"), Color("cfe88f") if i % 8 != 7 else Color("e3f2b4"), Color("a9d468"), CUKE][k]
	b.slice([0.34, 0.78, 0.9, 1.0], colour, CUKE, 0.26, 24)
	for i in 9:
		var a := TAU * (i + 0.45) / 9.0
		b.blob(Vector3(cos(a) * 0.5, 0.26, sin(a) * 0.5), Vector3(0.075, 0.02, 0.035), Color("f6fbdc"), 6, 2, Basis(Vector3.UP, -a))


## Drehkörper mit Rippen und Streifen (Zwiebel, Knoblauch): pts aus _curve
static func _bulb(b: Build, pts: Array, segs: int, rib: Callable, colour: Callable) -> void:
	var at := func(u: float, v: float) -> Vector3:
		var p: Array = pts[roundi(v * (pts.size() - 1))]
		var r: float = p[0] * float(rib.call(u, v))
		return Vector3(cos(u * TAU) * r, p[1], sin(u * TAU) * r)
	b.grid(segs, pts.size() - 1, at, colour)


func _onion(b: Build) -> void:
	var pts := _curve([[0.0, 0.05], [0.3, 0.0], [0.75, 0.2], [1.0, 0.68], [0.84, 1.14], [0.42, 1.44], [0.17, 1.66], [0.12, 1.92], [0.0, 1.94]], 2, SKIN, SKIN)
	var colour := func(u: float, v: float) -> Color:
		return SKIN.lerp(SKIN_DARK, 0.75 * pow(absf(sin(u * TAU * 6.5)), 3.0)).lerp(SKIN_DARK.darkened(0.2), smoothstep(0.72, 1.0, v))
	_bulb(b, pts, 26, func(_u, _v): return 1.0, colour)
	for i in 6:
		var a := TAU * i / 6.0
		b.tube([Vector3(cos(a) * 0.08, 0.06, sin(a) * 0.08), Vector3(cos(a) * 0.2, 0.0, sin(a) * 0.2)], 0.03, 0.012, Color("d9c08a"), 4)


## Zwiebelringe: drei lose Ringe ineinander
func _onion_rings(b: Build) -> void:
	var white := Color("fffaf2")
	for r in [[1.0, 0.0, 0.0, 0.0], [0.68, 0.06, 0.02, 0.12], [0.38, -0.04, 0.05, -0.1]]:
		var ro: float = r[0]
		var outer := Color("e9d3ec") if ro < 0.9 else Color("d9a8d0")
		b.lathe([[ro - 0.17, 0.03, white], [ro - 0.03, 0.0, outer], [ro, 0.06, outer], [ro, 0.2, outer], [ro - 0.03, 0.25, outer], [ro - 0.03, 0.25, white],
			[ro - 0.17, 0.23, white], [ro - 0.17, 0.03, white]], 22, Transform3D(Basis(Vector3.RIGHT, r[3]), Vector3(r[1], r[2], 0)))


## Halbe Zwiebel mit Schale, Schnittfläche nach oben
func _onion_half(b: Build) -> void:
	b.lathe(_curve([[0.0, 0.0], [0.5, 0.08], [0.88, 0.45], [1.0, 0.85]], 3, SKIN_DARK, SKIN), 24)
	var colour := func(k: int, _i: int) -> Color:
		if k == 8:
			return SKIN
		return Color("fffaf0") if k % 2 == 1 or k == 0 else Color("dfc3dc")
	b.slice([0.16, 0.3, 0.36, 0.52, 0.58, 0.74, 0.8, 0.94, 1.0], colour, SKIN, 0.03, 24, Callable(), Transform3D(Basis(), Vector3(0, 0.83, 0)), false)


func _potato(b: Build) -> void:
	var at := func(u: float, v: float) -> Vector3:
		var s := sin(v * PI)
		var p := Vector3(-cos(v * PI), sin(u * TAU) * s, cos(u * TAU) * s)
		var k := 1.0 + 0.07 * sin(p.x * 3.1 + 1.0) * cos(p.z * 2.7) + 0.05 * sin(p.y * 4.0 + p.x * 2.0)
		return Vector3(p.x * 1.4, p.y * 0.86, p.z * 0.98) * k
	var colour := func(u: float, v: float) -> Color:
		return POTATO.lerp(POTATO.darkened(0.22), clampf(0.35 - sin(u * TAU) * sin(v * PI) * 0.8, 0.0, 1.0))
	b.grid(18, 12, at, colour)
	for e in [Vector3(0.55, 0.74, 0.3), Vector3(-0.35, 0.8, 0.28), Vector3(0.05, 0.62, 0.72), Vector3(-0.85, 0.42, 0.5), Vector3(0.9, 0.3, 0.55), Vector3(0.2, 0.7, -0.52), Vector3(-0.6, 0.35, -0.75)]:
		b.blob(e, Vector3(0.09, 0.035, 0.05), POTATO.darkened(0.38), 8, 4, Basis(Quaternion(Vector3.UP, (e * Vector3(0.5, 1, 1)).normalized())))


## Rohe Kartoffelstäbchen, ordentlich gestapelt
func _potato_sticks(b: Build) -> void:
	var n := 0
	for row in [5, 4, 3]:
		for i in int(row):
			var turn := Basis(Vector3.UP, 0.11 * sin(n * 2.4)) * Basis(Vector3.RIGHT, 0.12 * cos(n * 1.7))
			b.stick(Vector3(1.7 + 0.3 * sin(n * 1.9), 0.27, 0.27), Transform3D(turn, Vector3(0.1 * sin(n * 3.1), 0.14 + (5 - row) * 0.27, (i - (row - 1) / 2.0) * 0.36)),
				POTATO_RAW, POTATO if n % 4 == 1 else POTATO_RAW.darkened(0.06))
			n += 1


func _garlic(b: Build) -> void:
	var white := Color("fbf3e4")
	var pts := _curve([[0.0, 0.06], [0.34, 0.0], [0.86, 0.22], [1.0, 0.6], [0.72, 1.0], [0.3, 1.24], [0.15, 1.5], [0.13, 1.8], [0.0, 1.82]], 2, white, white)
	# sieben Zehen: außen rund, dazwischen Furchen, zur Spitze hin glatt
	var rib := func(u: float, v: float) -> float:
		return lerpf(0.8 + 0.22 * pow(absf(sin(u * TAU * 3.5)), 0.6), 1.0, smoothstep(0.55, 0.75, v))
	var colour := func(u: float, v: float) -> Color:
		return white.lerp(Color("cfa9b4"), 0.55 * pow(1.0 - absf(sin(u * TAU * 3.5)), 2.0) + 0.25 * smoothstep(0.7, 1.0, v))
	_bulb(b, pts, 28, rib, colour)


## Geschnittener Knoblauch: zwei Zehen und feine Scheibchen
func _garlic_bits(b: Build) -> void:
	for c in [[Vector3(-0.45, 0.2, -0.25), 0.5], [Vector3(-0.1, 0.2, -0.5), 1.3]]:
		b.blob(c[0], Vector3(0.5, 0.2, 0.22), Color("f3e4c8"), 10, 6, Basis(Vector3.UP, c[1]), Color("d9bfae"))
	for i in 7:
		var a := i * 2.4
		var turn := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.12 * sin(a)) * Basis.from_scale(Vector3.ONE * 0.2)
		b.slice([0.72, 1.0], func(k, _i): return Color("fffaea") if k == 0 else Color("eddcb8"), Color("eddcb8"), 0.25, 12,
			func(t): return 1.0 + 0.35 * cos(t * 2.0), Transform3D(turn, Vector3(0.28 + cos(a) * 0.42, 0.012 * i, 0.25 + sin(a) * 0.38)))


static func _four(a: float) -> float:
	return 0.86 + 0.14 * absf(cos(a * 2.0 + 0.4))


func _pepper(b: Build) -> void:
	b.lathe(_curve([[0.0, 0.16], [0.22, 0.04], [0.46, 0.0], [0.7, 0.3], [0.86, 0.9], [0.95, 1.45], [0.78, 1.78], [0.4, 1.8], [0.14, 1.66], [0.0, 1.64]], 2,
		PEPPER.darkened(0.2), PEPPER), 32, Transform3D(), _four)
	b.slice([1.0], func(_k, _i): return Color("4a9a1e"), Color("3a7f16"), 0.06, 16, func(a): return 0.26 + 0.06 * cos(a * 4.0), Transform3D(Basis(), Vector3(0, 1.66, 0)), false)
	b.tube([Vector3(0, 1.66, 0), Vector3(0.02, 1.92, 0), Vector3(0.14, 2.12, 0.04)], 0.1, 0.085, Color("4a9a1e"), 8)


## Paprikaringe: außen glatt, innen hell
func _pepper_rings(b: Build) -> void:
	var pale := Color("ffb08a")
	for i in 3:
		b.lathe([[0.8, 0.02, pale], [0.97, 0.0, PEPPER], [1.0, 0.05, PEPPER], [1.0, 0.24, PEPPER], [0.97, 0.29, PEPPER], [0.8, 0.27, pale], [0.8, 0.02, pale]], 32,
			Transform3D(Basis(Vector3.UP, i * 0.9) * Basis(Vector3.RIGHT, [0.0, 0.16, -0.2][i]), Vector3([-0.95, 0.0, 0.95][i], [0.0, 0.17, 0.2][i], [0.1, -0.2, 0.15][i])), _four)


# ---------------------------------------------------------------- Kühlschrank und Brot

func _olive(b: Build) -> void:
	b.blob(Vector3.ZERO, Vector3(1.32, 1.0, 1.0), OLIVE.lightened(0.05), 12, 8, Basis(), OLIVE.darkened(0.35))
	b.blob(Vector3(1.29, 0, 0), Vector3(0.06, 0.22, 0.22), Color("2a1018"), 8, 4)


func _olive_ring(b: Build) -> void:
	var inner := OLIVE.lightened(0.18)
	b.lathe([[0.42, 0.04, inner], [0.92, 0.0, OLIVE], [1.0, 0.12, OLIVE], [1.0, 0.3, OLIVE], [0.92, 0.42, OLIVE], [0.42, 0.38, inner], [0.42, 0.04, inner]], 14)


func _salami_slice(b: Build) -> void:
	b.slice([0.92, 1.0], func(k, _i): return MEAT if k == 0 else CASING, CASING, 0.16, 22)
	_fat(b, Transform3D(Basis(), Vector3(0, 0.16, 0)))


## Fettstückchen auf dem Anschnitt
static func _fat(b: Build, xf: Transform3D) -> void:
	for i in 15:
		var r := 0.82 * sqrt((i + 0.6) / 15.0)
		var a := i * 2.4 + 0.5
		var s := 0.06 + 0.035 * absf(sin(i * 1.7))
		b.blob(xf * Vector3(cos(a) * r, 0, sin(a) * r), Vector3(s * 1.3, 0.02, s) * xf.basis.get_scale().x, Color("f8d6c4"), 7, 2, xf.basis.orthonormalized() * Basis(Vector3.UP, a))


## Ganze Salami: liegt längs x, vorn (+x) angeschnitten, mit Schnüren
func _salami(b: Build) -> void:
	var skin := Color("8f2a22")
	var string := Color("f2e2c4")
	var lay := Basis(Vector3.BACK, -PI / 2.0)
	b.lathe(_curve([[0.0, -1.36], [0.12, -1.34], [0.32, -1.2], [0.42, -0.95], [0.43, 0.0], [0.42, 0.95]], 3, skin.darkened(0.1), skin.lightened(0.05)), 18, Transform3D(lay, Vector3.ZERO))
	for x in [-1.12, -0.62, -0.12, 0.38]:
		var r := 0.375 if x < -1.0 else 0.43
		b.lathe([[r, x - 0.035, string], [r + 0.025, x, string], [r, x + 0.035, string]], 16, Transform3D(lay, Vector3.ZERO))
	b.tube([Vector3(-1.34, 0, 0), Vector3(-1.46, 0.05, 0), Vector3(-1.52, -0.02, 0.05)], 0.06, 0.03, string)
	var cut := lay * Basis.from_scale(Vector3.ONE * 0.42)
	b.slice([0.9, 1.0], func(k, _i): return MEAT if k == 0 else CASING, skin, 0.05, 22, Callable(), Transform3D(cut, Vector3(0.95, 0, 0)), false)
	_fat(b, Transform3D(cut, Vector3(0.972, 0, 0)))


## Fetastück: weißer Block mit weichen Kanten und kleinen Löchern
func _feta(b: Build) -> void:
	b.slice([1.0], func(_k, _i): return Color("fffcf2"), Color("f4ecd6"), 0.62, 40, func(a): return _box_shape(a, 1.0, 0.62, 9.0))
	for i in 11:
		var a := i * 2.4 + 0.3
		var r := sqrt((i + 0.5) / 11.0)
		b.blob(Vector3(cos(a) * r * 0.85, 0.62, sin(a) * r * 0.5), Vector3(0.035 + 0.02 * (i % 3), 0.006, 0.03), Color("e6d9b8"), 7, 3, Basis(Vector3.UP, a))
	for p in [Vector3(-0.6, 0.34, 0.615), Vector3(0.1, 0.2, 0.62), Vector3(0.5, 0.42, 0.615)]:
		b.blob(p, Vector3(0.05, 0.035, 0.006), Color("e0d2ae"), 7, 3)


## Käsescheibe: weiches Viereck mit Löchern
func _cheese_slice(b: Build) -> void:
	b.slice([0.94, 1.0], func(k, _i): return CHEESE.lightened(0.12) if k == 0 else CHEESE, Color("f08a0c"), 0.09, 32, func(a): return _box_shape(a, 1.0, 0.92, 7.0))
	for h in [[-0.45, -0.35, 0.17], [0.38, -0.5, 0.1], [0.3, 0.32, 0.2], [-0.4, 0.45, 0.12], [-0.02, -0.08, 0.08], [0.72, 0.0, 0.08]]:
		b.blob(Vector3(h[0], 0.09, h[1]), Vector3(h[2], 0.006, h[2] * 0.85), Color("e07c08"), 12, 4)


## Umriss einer Brotscheibe (breiter Hut, schmalerer Fuß) wie der Querschnitt des Laibs; oben = -z
static func _toast_shape(a: float) -> float:
	return _box_shape(a, 0.9, 0.92, 5.0) + exp(-pow((sin(a) + 0.42) * 2.6, 2.0)) * 0.13


func _bread_slice(b: Build) -> void:
	b.slice([0.86, 0.93, 1.0], func(k, _i): return [CRUMB, CRUMB.darkened(0.08), CRUST][k], CRUST, 0.2, 36, _toast_shape)
	for i in 14:
		var a := i * 2.4
		var r := 0.76 * sqrt((i + 0.5) / 14.0)
		b.blob(Vector3(cos(a) * r, 0.2, sin(a) * r), Vector3(0.03 + 0.012 * (i % 3), 0.005, 0.025), Color("e6bf7c"), 6, 2, Basis(Vector3.UP, a))


## Getoastete Scheibe: goldbraun mit Grillstreifen
func _bread_toasted(b: Build) -> void:
	b.slice([0.6, 0.86, 0.93, 1.0], func(k, _i): return [Color("eeb765"), Color("e5a650"), Color("cf8436"), Color("96481a")][k], Color("9c4b1a"), 0.2, 36, _toast_shape)
	for i in 5:
		var x := (i - 2) * 0.34
		b.blob(Vector3(x, 0.2, -0.02), Vector3(0.055, 0.014, sqrt(1.0 - pow(absf(x) / 0.95, 4.0)) * 0.76), Color("6d3212"), 8, 6)


func _dough(b: Build) -> void:
	var at := func(u: float, v: float) -> Vector3:
		var s := sin(v * PI) * (1.0 + 0.03 * sin(u * TAU * 3.0))
		return Vector3(cos(u * TAU) * s, -cos(v * PI) * 0.66, sin(u * TAU) * s)
	b.grid(20, 10, at, func(_u, v): return Color("e9c58a").lerp(Color("fae6bd"), v))
	# etwas Mehl obendrauf
	b.blob(Vector3(0.12, 0.63, 0.1), Vector3(0.42, 0.05, 0.3), Color("fffaf0"), 12, 4, Basis(Vector3.UP, 0.5) * Basis(Vector3.BACK, -0.1))


# ---------------------------------------------------------------- Flaschen, Dosen, Gläser (Etikett vorn = +z)

func _oil(b: Build) -> void:
	var oil := Color("e6a80c")
	var deep := Color("c98a06")
	var glass := Color("f0cf5a")
	var cap := Color("3d5a1c")
	b.lathe([[0.0, 0.0, deep], [0.42, 0.0, deep], [0.5, 0.06, deep], [0.5, 0.5, oil], [0.5, 0.5, CREAM], [0.505, 0.52, CREAM], [0.505, 1.18, CREAM], [0.5, 1.2, CREAM], [0.5, 1.2, oil],
		[0.5, 1.42, oil], [0.46, 1.58, oil], [0.32, 1.76, oil], [0.2, 1.9, oil], [0.17, 2.02, oil], [0.17, 2.02, glass], [0.16, 2.3, glass], [0.2, 2.32, glass], [0.2, 2.38, glass]], 22)
	b.lathe([[0.17, 2.38, cap], [0.19, 2.4, cap], [0.19, 2.6, cap], [0.16, 2.64, cap], [0.0, 2.64, cap]], 16)
	# Etikett: ein Olivenzweig
	b.blob(Vector3(-0.12, 0.78, 0.47), Vector3(0.12, 0.16, 0.07), Color("6f8f1f"), 12, 8, Basis(Vector3.BACK, 0.35))
	b.blob(Vector3(0.14, 0.76, 0.47), Vector3(0.11, 0.15, 0.07), Color("55751a"), 12, 8, Basis(Vector3.BACK, -0.4))
	for l in [[-0.17, 1.02, 0.9], [0.02, 1.07, 0.0], [0.2, 1.0, -0.9]]:
		b.blob(Vector3(l[0], l[1], 0.485), Vector3(0.045, 0.12, 0.025), Color("3f7a22"), 8, 6, Basis(Vector3.BACK, l[2]))


func _vinegar(b: Build) -> void:
	var wine := Color("7a1226")
	var deep := Color("560a1a")
	var neck := Color("a83a4c")
	b.lathe([[0.0, 0.0, deep], [0.4, 0.0, deep], [0.46, 0.05, deep], [0.46, 0.42, wine], [0.46, 0.42, CREAM], [0.465, 0.44, CREAM], [0.465, 1.0, CREAM], [0.46, 1.02, CREAM], [0.46, 1.02, wine],
		[0.46, 1.2, wine], [0.38, 1.4, wine], [0.22, 1.6, wine], [0.16, 1.78, wine], [0.15, 2.12, neck], [0.19, 2.14, neck], [0.19, 2.2, neck], [0.12, 2.2, neck]], 22)
	b.lathe([[0.12, 2.18, Color("c99a62")], [0.13, 2.34, Color("d8ad78")], [0.0, 2.36, Color("d8ad78")]], 12)
	# Etikett: rote Trauben
	for g in [[-0.13, 0.84], [0.0, 0.84], [0.13, 0.84], [-0.065, 0.73], [0.065, 0.73], [0.0, 0.62]]:
		b.blob(Vector3(g[0], g[1], 0.44), Vector3(0.075, 0.075, 0.06), Color("8a1c4a"), 10, 6)
	b.blob(Vector3(0.05, 0.94, 0.455), Vector3(0.12, 0.05, 0.03), GREEN, 8, 5, Basis(Vector3.BACK, 0.4))


func _juice(b: Build) -> void:
	var juice := Color("ff9a14")
	var deep := Color("ee7d06")
	var clear := Color("ffd9a0")
	b.lathe([[0.0, 0.0, deep], [0.42, 0.0, deep], [0.5, 0.07, deep], [0.5, 0.36, juice], [0.46, 0.44, juice], [0.46, 0.44, CREAM], [0.465, 0.46, CREAM], [0.465, 1.16, CREAM], [0.46, 1.18, CREAM], [0.46, 1.18, juice],
		[0.5, 1.26, juice], [0.48, 1.5, juice], [0.36, 1.74, juice], [0.24, 1.88, juice], [0.24, 1.88, clear], [0.21, 1.98, clear], [0.21, 2.04, clear]], 22)
	b.lathe([[0.22, 2.02, GREEN], [0.25, 2.03, GREEN], [0.25, 2.24, GREEN], [0.22, 2.28, GREEN], [0.0, 2.28, GREEN]], 16)
	# Etikett: eine halbe Orange mit Blatt
	b.slice([0.12, 0.8, 0.9, 1.0], _citrus, ORANGE, 0.22, 32, Callable(),
		Transform3D(Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3.ONE * 0.27), Vector3(0, 0.78, 0.43)), false)
	b.blob(Vector3(0.15, 1.07, 0.45), Vector3(0.14, 0.06, 0.04), GREEN, 8, 5, Basis(Vector3.BACK, 0.5))


func _ketchup(b: Build) -> void:
	var deep := Color("a80c08")
	b.lathe([[0.0, 0.0, deep], [0.42, 0.0, deep], [0.5, 0.08, deep], [0.5, 0.36, TOMATO], [0.46, 0.7, TOMATO], [0.48, 1.05, TOMATO], [0.46, 1.32, TOMATO], [0.34, 1.46, TOMATO], [0.28, 1.5, TOMATO]], 20)
	b.lathe([[0.3, 1.48, CREAM], [0.32, 1.5, CREAM], [0.32, 1.66, CREAM], [0.24, 1.72, CREAM], [0.13, 1.78, CREAM], [0.07, 2.06, CREAM], [0.07, 2.06, TOMATO], [0.05, 2.1, TOMATO], [0.0, 2.11, TOMATO]], 16)
	b.blob(Vector3(0, 0.72, 0.45), Vector3(0.3, 0.3, 0.05), CREAM, 18, 6)
	_tomato_sign(b, Vector3(0, 0.7, 0.51), 0.2)


## Kleine Tomate als Bild auf einem Etikett
static func _tomato_sign(b: Build, at: Vector3, r: float) -> void:
	b.blob(at, Vector3(r, r * 0.86, 0.05), TOMATO, 14, 8)
	for i in 5:
		var a := PI / 2.0 + (i - 2) * 0.75
		b.blob(at + Vector3(cos(a) * r * 0.3, r * 0.72 + sin(a) * r * 0.16, 0.035), Vector3(r * 0.32, r * 0.1, 0.025), LEAF, 6, 4, Basis(Vector3.BACK, a))


func _can(b: Build) -> void:
	b.lathe([[0.0, 0.03, STEEL], [0.44, 0.03, STEEL], [0.47, 0.0, STEEL], [0.5, 0.03, STEEL], [0.5, 0.07, STEEL], [0.48, 0.1, STEEL], [0.48, 0.1, TOMATO], [0.48, 0.2, TOMATO], [0.48, 0.2, CREAM], [0.48, 0.24, CREAM], [0.48, 0.24, TOMATO],
		[0.48, 1.0, TOMATO], [0.48, 1.0, CREAM], [0.48, 1.04, CREAM], [0.48, 1.04, TOMATO], [0.48, 1.14, TOMATO], [0.48, 1.14, STEEL], [0.5, 1.17, STEEL], [0.5, 1.21, STEEL], [0.47, 1.24, STEEL], [0.44, 1.21, STEEL]], 24)
	b.slice([0.5, 0.56, 0.8, 0.86, 1.0], func(k, _i): return STEEL.darkened(0.14) if k % 2 == 1 else STEEL.lightened(0.12), STEEL, 0.02, 24, Callable(),
		Transform3D(Basis.from_scale(Vector3(0.45, 1, 0.45)), Vector3(0, 1.17, 0)), false)
	b.blob(Vector3(0, 0.62, 0.43), Vector3(0.32, 0.32, 0.06), CREAM, 18, 6)
	_tomato_sign(b, Vector3(0, 0.6, 0.49), 0.21)


func _yogurt(b: Build) -> void:
	var white := Color("fbfcff")
	var blue := Color("2f6db5")
	var lid := blue.lightened(0.15)
	b.lathe([[0.0, 0.0, white], [0.36, 0.0, white], [0.4, 0.04, white], [0.43, 0.24, white], [0.43, 0.24, blue], [0.437, 0.3, blue], [0.437, 0.3, white], [0.442, 0.34, white], [0.442, 0.34, blue], [0.482, 0.68, blue], [0.482, 0.68, white],
		[0.486, 0.72, white], [0.486, 0.72, blue], [0.492, 0.78, blue], [0.492, 0.78, white], [0.5, 0.88, white]], 24)
	b.lathe([[0.5, 0.88, blue], [0.55, 0.89, blue], [0.55, 0.94, blue], [0.52, 0.97, lid], [0.44, 0.97, lid], [0.42, 0.955, lid], [0.0, 0.955, lid]], 24)
	# ein Klecks Joghurt auf dem Etikett
	b.blob(Vector3(0, 0.48, 0.45), Vector3(0.19, 0.1, 0.04), white, 14, 6)
	b.blob(Vector3(0.02, 0.58, 0.465), Vector3(0.1, 0.075, 0.035), white, 12, 6)


func _shaker(b: Build, body: Color, low: Color, band: Color) -> void:
	b.lathe([[0.0, 0.0, low], [0.36, 0.0, low], [0.42, 0.05, low], [0.4, 0.4, body], [0.4, 0.4, band], [0.395, 0.62, band], [0.395, 0.62, body], [0.36, 0.98, body], [0.34, 1.02, body]], 18)
	b.lathe([[0.37, 1.0, STEEL.darkened(0.15)], [0.39, 1.02, STEEL], [0.39, 1.14, STEEL], [0.35, 1.28, STEEL.lightened(0.1)], [0.22, 1.38, STEEL.lightened(0.2)], [0.0, 1.42, STEEL.lightened(0.2)]], 18)
	for i in 6:
		var a := TAU * i / 5.0
		var r := 0.0 if i == 5 else 0.17
		b.blob(Vector3(cos(a) * r, 1.42 - r * 0.24, sin(a) * r), Vector3(0.035, 0.012, 0.035), Color("2b2f36"), 7, 3)


func _salt(b: Build) -> void:
	_shaker(b, Color("ffffff"), Color("dfe5ee"), Color("5b9bd8"))


func _pepper_shaker(b: Build) -> void:
	_shaker(b, Color("3b2c26"), Color("261b17"), Color("e9d9bf"))


## Glas voll getrockneter Blättchen, Korkdeckel, Etikett mit einem Zweig
func _oregano(b: Build) -> void:
	var dark := Color("3f5a1e")
	var rim := Color("d5e4d6")
	b.lathe([[0.0, 0.0, dark], [0.4, 0.0, dark], [0.46, 0.06, dark], [0.46, 0.76, Color("55752a")], [0.42, 0.88, Color("6d8f38")], [0.42, 0.88, rim], [0.36, 0.98, rim], [0.36, 1.02, rim]], 20)
	for i in 46:
		var a := i * 2.4
		var y := 0.08 + 0.74 * fposmod(i * 0.377, 1.0)
		if sin(a) > 0.45 and y > 0.2 and y < 0.68:
			continue
		b.blob(Vector3(cos(a) * 0.455, y, sin(a) * 0.455), Vector3(0.075, 0.035, 0.012), [Color("86a94a"), dark, Color("9ab65c")][i % 3], 5, 3,
			Basis(Vector3.UP, PI / 2.0 - a) * Basis(Vector3.BACK, i * 1.3))
	b.lathe([[0.34, 1.0, Color("b98450")], [0.4, 1.02, Color("c99660")], [0.42, 1.2, Color("d8a872")], [0.38, 1.24, Color("d8a872")], [0.0, 1.24, Color("d8a872")]], 18)
	b.blob(Vector3(0, 0.44, 0.42), Vector3(0.25, 0.25, 0.075), CREAM, 18, 8)
	b.tube([Vector3(0, 0.27, 0.485), Vector3(0.01, 0.45, 0.496), Vector3(0, 0.6, 0.485)], 0.014, 0.01, dark, 5)
	for l in [[-0.08, 0.38, 0.6], [0.08, 0.42, -0.6], [-0.07, 0.5, 0.6], [0.07, 0.54, -0.6], [0.0, 0.62, 0.0]]:
		b.blob(Vector3(l[0], l[1], 0.492), Vector3(0.04, 0.07, 0.014), Color("4f8a26"), 7, 5, Basis(Vector3.BACK, l[2]))


## Eisbecher: drei Kugeln (Erdbeere, Vanille, Schokolade) und eine Waffel
func _ice_cream(b: Build) -> void:
	var cup := Color("4fb3e8")
	b.lathe([[0.0, 0.0, cup.darkened(0.15)], [0.34, 0.0, cup.darkened(0.15)], [0.42, 0.3, cup], [0.42, 0.3, CREAM], [0.45, 0.42, CREAM], [0.45, 0.42, cup], [0.5, 0.62, cup], [0.53, 0.64, CREAM], [0.53, 0.68, CREAM], [0.48, 0.68, CREAM], [0.45, 0.56, CREAM]], 22)
	for s in [[-0.22, 0.12, Color("ff8fb0")], [0.23, 0.1, Color("7a4526")], [0.0, -0.2, Color("ffe9a8")]]:
		var c: Color = s[2]
		b.blob(Vector3(s[0], 0.8, s[1]), Vector3(0.27, 0.25, 0.27), c, 16, 10, Basis(), c.darkened(0.12))
	b.slice([1.0], func(_k, i): return Color("e3a65a") if i % 2 else Color("d39446"), Color("c98a3c"), 0.05, 24, func(a): return _box_shape(a, 0.1, 0.34, 8.0),
		Transform3D(Basis(Vector3.BACK, -0.3) * Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.2, 1.12, -0.18)))


# ---------------------------------------------------------------- Besteck und Blech

## Griff aus dunklem Holz mit zwei Nieten, wie am BloxBits-Messer. Liegt längs x, das Werkzeug zeigt nach +x.
static func _handle(b: Build) -> void:
	b.lathe(_curve([[0.0, -1.5], [0.085, -1.46], [0.12, -1.2], [0.095, -0.8], [0.1, -0.5], [0.06, -0.42], [0.0, -0.42]], 3, WOOD.darkened(0.12), WOOD.lightened(0.06)), 12,
		Transform3D(Basis(Vector3.BACK, -PI / 2.0) * Basis.from_scale(Vector3(0.62, 1, 1)), Vector3(0, 0.07, 0)))
	for x in [-1.12, -0.72]:
		b.blob(Vector3(x, 0.135, 0), Vector3(0.028, 0.014, 0.028), STEEL.lightened(0.25), 8, 4)


func _spoon(b: Build) -> void:
	_handle(b)
	b.tube([Vector3(-0.46, 0.07, 0), Vector3(-0.1, 0.055, 0), Vector3(0.42, 0.06, 0)], 0.045, 0.06, STEEL, 8)
	# Laffe: außen, innen (versetzt) und der Rand dazwischen
	var bowl := func(a: float, r: float, y: float) -> Vector3:
		return Vector3(0.8 + cos(a) * r * 0.44, 0.11 * r * r + y, sin(a) * r * (0.3 - 0.035 * cos(a) * r))
	b.grid(20, 4, func(u, v): return bowl.call(u * TAU, v, 0.0), func(_u, v): return STEEL.lightened(0.1 * v))
	b.grid(20, 1, func(u, v): return bowl.call(u * TAU, 1.0 - 0.1 * v, 0.022 * v), func(_u, _v): return STEEL.lightened(0.3))
	b.grid(20, 4, func(u, v): return bowl.call(u * TAU, 0.9 * (1.0 - v), 0.022), func(_u, v): return STEEL.darkened(0.15 * v))


func _fork(b: Build) -> void:
	_handle(b)
	b.tube([Vector3(-0.46, 0.07, 0), Vector3(-0.1, 0.055, 0), Vector3(0.36, 0.05, 0)], 0.045, 0.06, STEEL, 8)
	b.slice([1.0], func(_k, _i): return STEEL.lightened(0.12), STEEL, 0.05, 20, func(a): return _box_shape(a, 0.2, 0.25, 3.0), Transform3D(Basis(), Vector3(0.5, 0.03, 0)))
	for i in 4:
		var z := (i - 1.5) * 0.142
		b.tube([Vector3(0.6, 0.055, z), Vector3(0.85, 0.05, z), Vector3(1.05, 0.07, z), Vector3(1.24, 0.12, z)], 0.042, 0.02, STEEL.lightened(0.08), 6)


## Rundes Backblech mit gerolltem Rand
func _tray(b: Build) -> void:
	var m := Color("7d848f")
	b.lathe([[0.0, 0.0, m.darkened(0.25)], [0.46, 0.0, m.darkened(0.25)], [0.49, 0.03, m], [0.5, 0.075, m.lightened(0.15)], [0.49, 0.085, m.lightened(0.2)], [0.478, 0.075, m.lightened(0.1)], [0.465, 0.04, m.darkened(0.05)],
		[0.44, 0.022, m.darkened(0.12)], [0.0, 0.02, m.darkened(0.12)]], 36)


## Eintopf im Topf auf dem Herd: rote Brühe mit Karotten, Kartoffeln und Kräutern (Radius 1)
func _stew(b: Build) -> void:
	b.lathe([[1.0, 0.0, Color("9c3a12")], [0.9, 0.03, Color("b8481a")], [0.0, 0.05, Color("c65520")]], 24)
	for i in 14:
		var a := i * 2.4
		var r := 0.82 * sqrt((i + 0.5) / 14.0)
		var at := Vector3(cos(a) * r, 0.03, sin(a) * r)
		var turn := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.25 * sin(i * 2.0))
		if i % 2 == 0:
			b.slice([0.5, 1.0], func(k, _i): return Color("ffb04a") if k == 0 else Color("ff8a1c"), Color("f07810"), 0.4, 14, Callable(), Transform3D(turn * Basis.from_scale(Vector3.ONE * 0.17), at), false)
		else:
			b.blob(at, Vector3(0.19, 0.1, 0.15), Color("f0cf7a") if i % 4 == 1 else Color("8a4a24"), 9, 6, turn)
	for i in 9:
		var a := i * 2.1 + 0.4
		b.blob(Vector3(cos(a) * 0.6 * absf(sin(i * 1.3)), 0.08, sin(a) * 0.7), Vector3(0.05, 0.012, 0.03), GREEN, 6, 3, Basis(Vector3.UP, a))


# ---------------------------------------------------------------- für die Gerichte (Maße in Metern)

## Pizzaboden mit aufgegangenem Rand; gebacken mit dunkleren Blasen
static func _crust(b: Build, base: Color, rim: Color) -> void:
	var rings := _curve([[0.0, 0.0], [0.122, 0.0], [0.137, 0.007], [0.133, 0.019], [0.12, 0.021], [0.108, 0.013], [0.1, 0.011], [0.0, 0.011]], 2, rim.darkened(0.1), rim)
	for r in rings:
		if r[0] < 0.11 and r[1] > 0.01:
			r[2] = base
	b.lathe(rings, 32, Transform3D(), func(a): return 1.0 + 0.012 * sin(a * 5.0) + 0.01 * sin(a * 8.0 + 1.0))


func _pizza_raw(b: Build) -> void:
	_crust(b, Color("f7e3b4"), Color("f9e8c0"))


func _pizza_baked(b: Build) -> void:
	_crust(b, Color("e9b25e"), Color("d98a35"))
	for i in 13:
		var a := i * 0.49 + 0.13 * sin(i * 3.0)
		b.blob(Vector3(cos(a) * 0.126, 0.0195, sin(a) * 0.126), Vector3(0.006 + 0.002 * (i % 3), 0.0022, 0.005), Color("8f4312"), 8, 4, Basis(Vector3.UP, -a))


## Verlaufener Rand (Soße, Käse)
static func _splash(a: float, r: float, w: float) -> float:
	return r * (1.0 + w * (sin(a * 7.0) * 0.5 + sin(a * 11.0 + 1.0) * 0.35 + sin(a * 4.0 + 2.0) * 0.4))


func _sauce(b: Build) -> void:
	b.lathe([[1.0, 0.0, Color("a81a0a")], [0.985, 0.003, Color("c4220d")], [0.9, 0.0042, Color("d62c12")], [0.5, 0.0034, Color("cb2610")], [0.0, 0.0045, Color("d62c12")]], 40, Transform3D(),
		func(a): return _splash(a, 0.112, 0.03))


func _cheese_melted(b: Build) -> void:
	b.lathe([[1.0, 0.0, Color("e8901f")], [0.98, 0.003, Color("f7ab30")], [0.88, 0.0045, Color("ffc64a")], [0.5, 0.0038, Color("ffcf57")], [0.0, 0.0045, Color("ffcf57")]], 44, Transform3D(),
		func(a): return _splash(a, 0.102, 0.07))
	for i in 12:
		var a := i * 2.4
		var r := 0.09 * sqrt((i + 0.5) / 12.0)
		b.blob(Vector3(cos(a) * r, 0.0042, sin(a) * r), Vector3(0.011, 0.0012, 0.008), Color("ffe08a") if i % 3 else Color("d97a1c"), 9, 4, Basis(Vector3.UP, a))


## Olivenöl: eine große Lache in der Mitte (auf der Feta) und Kleckse ringsum, flach und mit unregelmäßigem Rand
func _oil_drops(b: Build) -> void:
	var c := Color.WHITE
	for i in 8:
		var a := i * 0.898 + 0.3
		var r := 0.0 if i == 7 else 0.082 + 0.012 * sin(i * 2.0)
		var s := 0.03 if i == 7 else 0.017 + 0.004 * sin(i * 1.7)
		b.lathe([[1.0, 0.0, c], [0.9, 0.0012, c], [0.6, 0.002, c], [0.0, 0.0022, c]], 28, Transform3D(Basis.from_scale(Vector3(s * 1.25, 1, s)), Vector3(cos(a) * r, -0.024 if r > 0.0 else 0.0, sin(a) * r)),
			func(t): return _splash(t + i, 1.0, 0.16))


## Joghurt in der Schüssel: cremige Fläche mit Löffelspirale
func _cream(b: Build) -> void:
	var at := func(u: float, v: float) -> Vector3:
		var r := (1.0 - v) * 0.132
		var k := 1.0 - v
		var wave := sin(u * TAU - k * TAU * 2.6) * smoothstep(0.03, 0.25, k) * (1.0 - smoothstep(0.85, 1.0, k))
		return Vector3(cos(u * TAU) * r, 0.046 - 0.014 * k * k + 0.0045 * wave, sin(u * TAU) * r)
	var colour := func(u: float, v: float) -> Color:
		return Color("fffdf6").darkened(0.07 * (0.5 - 0.5 * sin(u * TAU - (1.0 - v) * TAU * 2.6 + 0.9)))
	b.grid(40, 14, at, colour)
