extends Node3D
## Haare für eine Figur: eine Kappe auf dem Kopf und darauf dicke, weiche Strähnen, von der Stirn nach hinten gekämmt.
## Hängt am Kopf (geht bei jeder Haltung mit), ist ein eigener Node und lässt sich mit `visible` zeigen und verstecken.
##   var hair := ScoutHair.of(scout)       # die Haare dieser Figur oder null (Rooms.PEOPLE[..]["hair"])
##   hair.muss(1.0)                        # zerzaust; 0.0 = ordentlich; muss(x, true) sofort, sonst federnd
##   hair.smooth_at(p, 0.12)               # Strähnen um p (Kopf-Koordinaten wie body_point(…, "head")) legen sich hin
##   hair.wetness(1.0)                     # nass: dunkler und angeklebt (Dusche); 0.0 = trocken
##   hair.lock_to(i, 1.0, 9.0)             # eine einzelne Strähne (ScoutHair.COWLICK = Wirbel), mit Schwung
##   hair.jolt(Vector3(0, 1, 0))           # kleiner Stoß, die Strähnen wippen nach
## Zwei Zeichenaufrufe (Kappe, MultiMesh); gerechnet wird nur, solange sich etwas bewegt.

const Me := "res://scripts/scout/scout_hair.gd"
## Mitte und Halbmesser des Kopfs (scout.gd) und wie dick die Kappe aufträgt
const C := Scout.HEAD_C
const R := Scout.HEAD_R
const THICK := 0.026
## Strähne: Länge und halbe Breite (Ruhemaß; jede hat ihren eigenen Maßstab)
const LEN := 0.2
const WIDE := 0.056
## Nummer der widerspenstigen Strähne am Wirbel
const COWLICK := 0

var color := Color("743d1e")
var locks: Array = []        # je Strähne: {"p", "base", "size", "rest", "wild", "goal", "m", "v", "lag"}
var _mats: Array[ShaderMaterial] = []   # Kappe, Strähnen
var _mm: MultiMesh
var _wet := 0.0
var _wet_goal := 0.0
var _sway := Vector3.ZERO    # Ausschlag und Tempo des gemeinsamen Nachschwingens
var _sway_v := Vector3.ZERO
var _last := Vector3.INF
var _last_v := Vector3.ZERO
var _awake := 1.0


static func put_on(scout: Scout, c: Color) -> Node3D:
	var h: Node3D = (load(Me) as GDScript).new()
	h.name = "Hair"
	h.color = c
	scout.neck.get_child(0).add_child(h)
	return h


static func of(scout: Scout) -> Node3D:
	return scout.neck.get_child(0).get_node_or_null("Hair")


## Richtung auf dem Kopf: phi = zur Seite (+ = rechte Seite der Figur), theta = vom Scheitel nach vorn (− = nach hinten), in Grad
static func dir(phi: float, theta: float) -> Vector3:
	var p := deg_to_rad(phi)
	var t := deg_to_rad(theta)
	return Vector3(sin(p), cos(p) * cos(t), -cos(p) * sin(t))


## Punkt auf den gekämmten Haaren (off = Abstand davon)
static func on_hair(phi: float, theta: float, off := 0.0) -> Vector3:
	return C + dir(phi, theta) * Scout.HEAD_SCALE * (R + THICK + 0.018 + off)


func muss(to: float, at_once := false) -> void:
	for l in locks:
		l["goal"] = to
		if at_once:
			l["m"] = to
			l["v"] = 0.0
	_awake = 1.0


func smooth_at(p: Vector3, radius: float, to := 0.0, skip := -1) -> int:
	var hit := 0
	for i in locks.size():
		var l: Dictionary = locks[i]
		if i != skip and absf(float(l["goal"]) - to) > 0.01 and (l["mid"] as Vector3).distance_to(p) < radius:
			l["goal"] = to
			hit += 1
	if hit > 0:
		_awake = 1.0
	return hit


func lock_to(i: int, to: float, kick := 0.0) -> void:
	locks[i]["goal"] = to
	locks[i]["v"] += kick
	_awake = 1.0


func wetness(w: float, at_once := false) -> void:
	_wet_goal = w
	if at_once:
		_wet = w
		_paint()
	_awake = 1.0


func jolt(v: Vector3) -> void:
	_sway_v += v
	_awake = 1.0


# ---------------------------------------------------------------- Bauen

func _ready() -> void:
	for i in 2:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/hair.gdshader")
		mat.set_shader_parameter("per_lock", i == 1)
		mat.set_shader_parameter("shade", 0.85 if i == 0 else 1.0)
		_mats.append(mat)
	var cap := MeshInstance3D.new()
	cap.mesh = _cap_mesh()
	cap.material_override = _mats[0]
	add_child(cap)
	_make_locks()
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = _lock_mesh()
	_mm.instance_count = locks.size()
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.material_override = _mats[1]
	mi.custom_aabb = AABB(C - Vector3.ONE * 0.62, Vector3.ONE * 1.24)
	add_child(mi)
	for i in locks.size():
		_mm.set_instance_color(i, Color(0.5 + 0.17 * float(locks[i]["tint"]), 0, 0))
	_paint()
	_place()


## Haaransatz: Höhe (Bogenmaß) für jede Richtung; vorn hoch über den Brauen, an der Schläfe herunter, im Nacken tief
static func _hairline(az: float) -> float:
	var a := absf(az)
	var e := lerpf(0.60, 0.50, smoothstep(0.0, 0.7, a))
	e = lerpf(e, -0.10, smoothstep(0.75, 1.35, a))
	e = lerpf(e, -0.26, smoothstep(1.4, 2.0, a))
	return lerpf(e, -0.52, smoothstep(2.0, 2.8, a))


static func _cap_point(az: float, u: float) -> Vector3:
	var el := lerpf(PI * 0.5, _hairline(az), u)
	var d := Vector3(cos(el) * sin(az), sin(el), -cos(el) * cos(az))
	# am Rand rund auslaufend
	var e := clampf((u - 0.8) / 0.2, 0.0, 1.0)
	var off := THICK * sqrt(maxf(1.0 - e * e, 0.0)) - 0.004 * e
	return C + d * Scout.HEAD_SCALE * (R + off)


func _cap_mesh() -> ArrayMesh:
	var us := [0.0, 0.1, 0.22, 0.34, 0.46, 0.58, 0.68, 0.76, 0.82, 0.88, 0.93, 0.97, 0.99, 1.0]
	var cols := 41
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for u: float in us:
		for j in cols:
			var az := TAU * j / (cols - 1) - PI
			var p := _cap_point(az, u)
			var v := clampf(u, 0.03, 0.985)
			var n := (_cap_point(az + 0.02, v) - _cap_point(az - 0.02, v)).cross(_cap_point(az, v + 0.012) - _cap_point(az, v - 0.012)).normalized()
			if n.dot(p - C) < 0.0:
				n = -n
			verts.append(p)
			norms.append(n if u > 0.0 else Vector3.UP)
	return Mesh3.grid(verts, norms, us.size(), cols)


## Eine Strähne: liegt längs +z auf dem Kopf (y = weg vom Kopf), folgt seiner Rundung und läuft spitz aus
func _lock_mesh() -> ArrayMesh:
	var r := R + THICK
	var pts := []
	var ups := []
	var radii := []
	for i in 9:
		var u := i / 8.0
		var a := u * LEN / r
		pts.append(Vector3(0, r * cos(a) - r + 0.012 * sin(u * PI), r * sin(a)))
		ups.append(Vector3(0, cos(a), sin(a)))
		radii.append(WIDE * lerpf(0.72, 1.0, smoothstep(0.0, 0.35, u)) * pow(1.0 - pow(u, 2.4) * 0.93, 0.8))
	return Mesh3.tube(pts, radii, 9, ups, 0.5)


func _make_locks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# der Wirbel zuerst (COWLICK), dann Reihe für Reihe von der Stirn in den Nacken, versetzt wie Dachziegel
	var spots := [[6.0, -22.0, 1.0]]
	for row in [[46.0, [-46, -23, 0, 23, 46], 1.12], [14.0, [-60, -36, -12, 14, 37, 60], 1.05], [-20.0, [-66, -44, -20, 28, 47, 67], 1.0],
			[-56.0, [-52, -30, -8, 14, 34, 54], 1.0], [-88.0, [-44, -22, 0, 22, 44], 0.86]]:
		for phi in row[1]:
			spots.append([float(phi), float(row[0]), float(row[2])])
	# Schläfen
	for phi in [-73.0, 73.0]:
		spots.append([phi, 38.0, 0.8])
		spots.append([phi, -30.0, 0.9])
	for i in spots.size():
		var phi: float = spots[i][0]
		var theta: float = spots[i][1]
		var n := (dir(phi, theta) / Scout.HEAD_SCALE).normalized()
		var t := Vector3(0, sin(deg_to_rad(theta)), cos(deg_to_rad(theta)))
		t = (t - n * t.dot(n)).normalized()
		var base := Basis(n.cross(t), n, t)
		var p := C + dir(phi, theta) * Scout.HEAD_SCALE * (R + THICK - 0.008)
		var front: bool = theta > 40.0 and absf(phi) < 60.0
		# ordentlich: liegt an, vorn mit etwas Schwung; zerzaust: steht ab, verdreht, jede anders
		var side := signf(phi) if absf(phi) > 4.0 else (1.0 if i % 2 == 0 else -1.0)
		var rest := Vector3(0.13 if front else 0.04, rng.randf_range(-0.05, 0.05) + (0.34 if front else 0.1), rng.randf_range(-0.05, 0.05))
		var wild := Vector3(rng.randf_range(0.55, 1.25), rng.randf_range(-0.9, 0.9), rng.randf_range(-0.4, 0.4))
		if front:
			wild = Vector3(rng.randf_range(1.1, 2.1), side * rng.randf_range(0.1, 0.8), wild.z)
		var size: float = spots[i][2]
		var long := rng.randf_range(1.0, 1.35)
		if i == COWLICK:
			wild = Vector3(1.35, 0.25, 0.1)
			long = 1.45
		locks.append({"p": p, "mid": p + (n * 0.02 + t * LEN * 0.35 * size), "base": base, "size": size, "long": long, "rest": rest, "wild": wild,
			"goal": 0.0, "m": 0.0, "v": 0.0, "stiff": rng.randf_range(150.0, 260.0), "tint": rng.randf_range(-1.0, 1.0)})


func _paint() -> void:
	for mat in _mats:
		mat.set_shader_parameter("color", color.lerp(color.darkened(0.45), _wet))
		mat.set_shader_parameter("wet", _wet)


# ---------------------------------------------------------------- Bewegen

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_last = Vector3.INF
		return
	delta = minf(delta, 0.05)
	# Kopf bewegt sich: die Strähnen bleiben ein wenig zurück und schwingen nach
	var top := global_transform * Vector3(0, C.y + R, 0)
	if _last == Vector3.INF:
		_last = top
		_last_v = Vector3.ZERO
	var v := (top - _last) / maxf(delta, 1e-3)
	var push := global_basis.inverse() * (v - _last_v)
	_last = top
	_last_v = v
	if push.length() < 3.0:
		_sway_v -= push * 1.1
	_sway_v += (-_sway * 190.0 - _sway_v * 9.0) * delta
	_sway += _sway_v * delta
	_sway = _sway.limit_length(0.35)
	if absf(_wet - _wet_goal) > 0.001:
		_wet = move_toward(_wet, _wet_goal, delta * 1.2)
		_paint()
		_awake = 1.0
	if _sway.length() > 0.004 or _sway_v.length() > 0.05:
		_awake = maxf(_awake, 0.3)
	if _awake <= 0.0:
		return
	_awake -= delta
	for l in locks:
		var m: float = l["m"]
		var a: float = (float(l["goal"]) - m) * float(l["stiff"]) - float(l["v"]) * 11.0
		l["v"] = float(l["v"]) + a * delta
		l["m"] = m + float(l["v"]) * delta
		if absf(l["v"]) > 0.03:
			_awake = maxf(_awake, 0.2)
	_place()


func _place() -> void:
	for i in locks.size():
		var l: Dictionary = locks[i]
		# ein Überschwingen unter null drückt die Strähne nur leicht an, nicht in den Kopf
		var m := maxf(float(l["m"]), -0.12) * (1.0 - 0.85 * _wet)
		var w := clampf(m, 0.0, 1.3)
		var rest: Vector3 = l["rest"]
		var rot := rest.lerp(l["wild"], m)
		var base: Basis = l["base"]
		var s := base.inverse() * _sway * (0.35 + 1.1 * w)
		rot.x += s.y * 0.5 - s.z * 0.6
		rot.y += s.x
		rot.x = maxf(lerpf(rot.x, -0.02, _wet * 0.8), -0.06)
		var size: float = l["size"]
		var b := base * Basis(Vector3.UP, rot.y) * Basis(Vector3.RIGHT, -rot.x) * Basis(Vector3.BACK, rot.z)
		_mm.set_instance_transform(i, Transform3D(b.scaled_local(Vector3(size * lerpf(1.22, 0.84, minf(w, 1.0)), size * lerpf(0.8, 1.05, minf(w, 1.0)), size * lerpf(1.12, l["long"], minf(w, 1.0)))), l["p"]))
