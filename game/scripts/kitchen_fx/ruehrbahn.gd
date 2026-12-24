extends RefCounted
## Umrühren: der Weg des Löffels und was er mit dem Essen macht. Benutzt von umruehren.gd (die Bewegung), dish.gd
## (Endzustand: gemischtes Obst, Spirale im Tzatziki) und tools/ruehren_backen.gd.
## Wie die Obststücke purzeln und wohin Gurke und Knoblauch treiben, ist vorher ausgerechnet (echte Physik, siehe
## tools/ruehren_backen.gd) und liegt als Spur in assets/kitchen/ruehren.res: auf jedem Gerät gleich und ohne Rechenarbeit.
## Koordinaten wie in dish.gd: Ursprung = Mitte des Schüsselbodens. Der Weg liegt fest in der Welt (nicht zum Spieler gedreht),
## damit das Ergebnis für alle dasselbe ist.

const Shapes := preload("res://scripts/shapes.gd")
const SHADER := preload("res://shaders/yogurt.gdshader")
const TRACKS := "res://assets/kitchen/ruehren.res"

## Zeiten seit dem Klick (Sekunden): Löffel taucht ein, kommt heraus, das Essen liegt still
const DIP := 0.3
const OUT := 1.42
const STILL := 1.85
## Winkel zu Beginn (vorn rechts) und Anzahl der Runden
const START := 0.9
const TURNS := 2.55
const FPS := 30.0
## Gemischt liegt das Obst flacher: die Stücke wachsen beim Rühren unmerklich, damit die Schüssel voll bleibt
const PLUMP := 1.16


## Wie viel des Wegs ist zur Zeit t geschafft (0..1)? Schwer beim Anfahren, dann zügig, am Ende ruhiger.
static func progress(t: float) -> float:
	var u := clampf((t - DIP) / (OUT - DIP), 0.0, 1.0)
	return lerpf(u, u * u * (3.0 - 2.0 * u), 0.7)


## Abstand von der Mitte: erst weiter hinaus, dann als Spirale nach innen (steht genauso in yogurt.gdshader)
static func radius(p: float) -> float:
	return lerpf(0.048, 0.097, smoothstep(0.0, 0.32, p)) - 0.069 * pow(clampf((p - 0.32) / 0.68, 0.0, 1.0), 1.25)


## Mitte der Laffe zur Zeit t
static func scoop(t: float) -> Vector3:
	var p := progress(t)
	var a := START + p * TURNS * TAU
	var r := radius(p)
	return Vector3(cos(a) * r, 0.034 + 0.005 * sin(a * 2.0), sin(a) * r)


## Drehung des Löffels, wenn die Laffe bei `centre` steckt: der Stiel lehnt nach rechts oben zum Spieler (near = Richtung zu
## ihm) und schwenkt oben nur halb so weit wie unten. Löffel: Stiel bei +x, offene Seite +y.
static func lean(centre: Vector3, near: Vector3) -> Basis:
	var right := Vector3.UP.cross(near)
	var x := (right * 0.2 + near * 0.03 + Vector3(centre.x, 0.0, centre.z) * -0.5 + Vector3.UP * 0.15).normalized()
	var z := x.cross(Vector3.UP).normalized()
	return Basis(x, z.cross(x), z)


# ---------------------------------------------------------------- Spuren

static var _tracks: Resource


static func _track(what: String) -> PackedFloat32Array:
	if _tracks == null:
		_tracks = load(TRACKS) if ResourceLoader.exists(TRACKS) else Resource.new()
	return _tracks.get_meta(what, PackedFloat32Array())


## Anzahl der Stücke in einer Spur ("fruit": 7 Werte je Stück, "yogurt": 4)
static func count(what: String) -> int:
	return int(_tracks.get_meta(what + "_n", 0)) if not _track(what).is_empty() else 0


## Lage des Obststücks i zur Zeit t (t >= STILL: Endlage), in den Maßen von dish.gd vor FILL
static func fruit_at(i: int, t: float) -> Transform3D:
	var d := _track("fruit")
	var s := _spot(d.size() / (7 * count("fruit")), t)
	var a := (int(s.x) * count("fruit") + i) * 7
	var b := (int(s.y) * count("fruit") + i) * 7
	var q := Quaternion(d[a + 3], d[a + 4], d[a + 5], d[a + 6]).slerp(Quaternion(d[b + 3], d[b + 4], d[b + 5], d[b + 6]), s.z)
	return Transform3D(Basis(q).scaled(Vector3.ONE * plump(t)), Vector3(d[a], d[a + 1], d[a + 2]).lerp(Vector3(d[b], d[b + 1], d[b + 2]), s.z))


static func plump(t: float) -> float:
	return lerpf(1.0, PLUMP, smoothstep(DIP, OUT, t))


## Krümel i im Joghurt zur Zeit t: Ort und (w) wie weit er sich gedreht hat
static func speck_at(i: int, t: float) -> Vector4:
	var d := _track("yogurt")
	var n := count("yogurt")
	var s := _spot(d.size() / (4 * n), t)
	var a := (int(s.x) * n + i) * 4
	var b := (int(s.y) * n + i) * 4
	return Vector4(d[a], d[a + 1], d[a + 2], d[a + 3]).lerp(Vector4(d[b], d[b + 1], d[b + 2], d[b + 3]), s.z)


## Der Krümel, der anfangs bei `from` lag, zur Zeit t (am Anfang weich von dort weg, falls er doch woanders lag)
static func speck_now(i: int, from: Transform3D, t: float) -> Transform3D:
	var s := speck_at(i, t)
	var w := smoothstep(DIP, DIP + 0.25, t)
	return Transform3D(Basis(Vector3.UP, s.w) * from.basis, from.origin.lerp(Vector3(s.x, s.y + 0.0015, s.z), w))


## [Bild davor, Bild danach, dazwischen]
static func _spot(frames: int, t: float) -> Vector3:
	var f := clampf((t - DIP) * FPS, 0.0, frames - 1.0)
	return Vector3(floorf(f), minf(floorf(f) + 1.0, frames - 1.0), fmod(f, 1.0))


# ---------------------------------------------------------------- Joghurt

static var _disc: ArrayMesh
static var _done_mat: ShaderMaterial


## Die Joghurtfläche; ihre Form (Furche hinter dem Löffel, zum Schluss die Spirale) rechnet der Shader. Ohne eigenes
## Material: fertig gerührt.
static func cream(mat: ShaderMaterial = null) -> MeshInstance3D:
	if _disc == null:
		var b := Shapes.Build.new()
		b.grid(80, 26, func(u, v): return Vector3(cos(u * TAU), 0.0, sin(u * TAU)) * 0.132 * (1.0 - v), func(_u, _v): return Color.WHITE)
		_disc = b.done()
		_disc.custom_aabb = AABB(Vector3(-0.14, 0, -0.14), Vector3(0.28, 0.08, 0.28))
	if mat == null:
		if _done_mat == null:
			_done_mat = cream_material()
			show_stirred(_done_mat, STILL)
		mat = _done_mat
	var mi := MeshInstance3D.new()
	mi.mesh = _disc
	mi.material_override = mat
	return mi


static func cream_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("start", START)
	m.set_shader_parameter("sweep", TURNS * TAU)
	return m


static func show_stirred(m: ShaderMaterial, t: float) -> void:
	m.set_shader_parameter("now", progress(t))
	m.set_shader_parameter("in_it", smoothstep(DIP - 0.06, DIP + 0.04, t) * (1.0 - smoothstep(OUT - 0.02, OUT + 0.1, t)))
	m.set_shader_parameter("peak", smoothstep(OUT, OUT + 0.09, t) * (1.0 - 0.45 * smoothstep(OUT + 0.09, STILL, t)))


## Höhe der Fläche (wie im Shader, für die Krümel): nur beim Ausrechnen der Spuren benutzt
static func height(x: float, z: float, t: float) -> float:
	var rho := Vector2(x, z).length()
	var a := atan2(z, x)
	var k := rho / 0.132
	var h := 0.046 - 0.014 * k * k + 0.0045 * sin(a - k * TAU * 2.6) * smoothstep(0.03, 0.25, k) * (1.0 - smoothstep(0.85, 1.0, k))
	var first := fposmod(a - START, TAU)
	var now := progress(t)
	for i in 4:
		var p := (first + i * TAU) / (TURNS * TAU)
		if p > now or t < DIP:
			break
		var d := (rho - radius(p)) / 0.0135
		var fresh := smoothstep(0.0, 0.02, now - p)
		var cover := exp(-d * d * 0.3) * fresh
		h = lerpf(h, 0.0455 - 0.012 * k * k - 0.0115 * exp(-d * d) + 0.004 * exp(-(absf(d) - 1.6) * (absf(d) - 1.6) * 3.0), cover)
	return h
