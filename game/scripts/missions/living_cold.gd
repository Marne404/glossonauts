extends "res://scripts/missions/mission_fx.gd"
## Νίκος friert: Durch das offene Fenster weht es herein (Vorhänge, Blätter, kalte Luft), er sitzt zitternd auf dem Sofa, reibt sich
## die Arme und haucht in die Hände. Fenster zu: der Wind hört auf, er atmet auf, friert aber noch. Die Decke fängt er auf, hebt sie
## an zwei Ecken hoch, sie rollt über die Beine ab, legt sich um ihn, und er zieht sie bis ans Kinn.
## Wind und Flügel hängen am Zustand des Fensters (man kann es auch später wieder öffnen), nicht am Schritt.


## Ein Tuch mit etwas Dicke aus rows × cols Punkten (p: Zeile für Zeile von oben, Spalten nach +x; außen = −z). push() bringt neue
## Punkte in dasselbe Mesh, ohne etwas anzulegen.
class Cloth:
	var node := MeshInstance3D.new()
	var p := PackedVector3Array()
	var rows := 0
	var cols := 0
	var thick := 0.03
	var _mesh := ArrayMesh.new()
	var _v := PackedVector3Array()
	var _n := PackedInt32Array()
	var _step := 1

	func _init(rows_in: int, cols_in: int, thick_in: float, material: Material, box: AABB) -> void:
		rows = rows_in
		cols = cols_in
		thick = thick_in
		var m := rows * cols
		p.resize(m)
		_v.resize(m * 2)
		var norms := PackedVector3Array()
		var uv := PackedVector2Array()
		norms.resize(m * 2)
		norms.fill(Vector3(0, 0, -1))
		uv.resize(m * 2)
		var idx := PackedInt32Array()
		for r in rows:
			for c in cols:
				var i := r * cols + c
				p[i] = Vector3(c, -r, 0) * 0.01
				uv[i] = Vector2(c / float(cols - 1), r / float(rows - 1))
				uv[m + i] = uv[i]
				if r < rows - 1 and c < cols - 1:
					var d := i + cols
					idx.append_array([i, d, i + 1, i + 1, d, d + 1, m + i, m + i + 1, m + d, m + i + 1, m + d + 1, m + d])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _v
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_INDEX] = idx
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_mesh.custom_aabb = box
		# Normalen liegen hinter allen Orten, je nach Format mit Platz für eine Tangente daneben
		_step = RenderingServer.mesh_surface_get_format_normal_tangent_stride(_mesh.surface_get_format(0), m * 2) / 4
		_n.resize(m * 2 * _step)
		node.mesh = _mesh
		node.material_override = material

	func push() -> void:
		var m := rows * cols
		var half := thick * 0.5
		var i := 0
		for r in rows:
			var up := cols if r > 0 else 0
			var down := cols if r < rows - 1 else 0
			for c in cols:
				var a := p[i + (1 if c < cols - 1 else 0)] - p[i - (1 if c > 0 else 0)]
				var b := p[i + down] - p[i - up]
				var n := a.cross(b).normalized()
				if up == 0 or down == 0 or c == 0 or c == cols - 1:
					# Saum: beide Seiten treffen sich, rund nach außen
					var e := Vector3.ZERO
					if c == 0:
						e -= a
					elif c == cols - 1:
						e += a
					if up == 0:
						e -= b
					elif down == 0:
						e += b
					e = e.normalized()
					_v[i] = p[i] - n * half
					_v[m + i] = _v[i]
					_n[i * _step] = _oct((e + n * 0.6).normalized())
					_n[(m + i) * _step] = _oct((e - n * 0.6).normalized())
				else:
					_v[i] = p[i]
					_v[m + i] = p[i] - n * thick
					_n[i * _step] = _oct(n)
					_n[(m + i) * _step] = _oct(-n)
				i += 1
		var bytes := _v.to_byte_array()
		bytes.append_array(_n.to_byte_array())
		_mesh.surface_update_vertex_region(0, 0, bytes)

	static func _oct(n: Vector3) -> int:
		var o := n.octahedron_encode()
		return int(o.x * 65535.0) | (int(o.y * 65535.0) << 16)


const SEAT := 0.45
## Fenster in Raumkoordinaten (Mitte der Öffnung auf der Zimmerseite)
const WINDOW := Vector3(-2.0, 2.0, 4.0)
const ROD_Y := 2.98
const CURTAIN_LEN := 1.86
const OPEN_A := 1.45           # so weit stehen die Fensterflügel offen
## Wohin die Blätter wehen (Raumkoordinaten); das erste landet auf seinem Kopf
const LEAVES := [Vector3.INF, Vector3(-2.35, 0.035, -0.5), Vector3(-0.55, 0.47, 0.42), Vector3(-0.35, 0.035, -0.75),
	Vector3(-2.2, 0.47, 0.5), Vector3(-1.75, 0.035, -0.62), Vector3(0.3, 0.012, -0.2)]
const LEAF_FLY := 2.4
const LEAF_REST := 2.6

## Decke: Länge und halber Winkel, den sie um ihn herumreicht
const LEN := 0.62
const WRAP := 1.92
const TAB := 28
## Hände an der Oberkante: [Zeit, Ort] (rechte Hand, links gespiegelt; Figurkoordinaten)
const LIFT := [[0.0, Vector3(0.19, 0.80, -0.34)], [0.3, Vector3(0.2, 1.05, -0.37)], [0.52, Vector3(0.2, 1.11, -0.36)], [0.86, Vector3(0.18, 1.0, -0.33)],
	[1.15, Vector3(0.14, 0.92, -0.265)], [1.45, Vector3(0.12, 0.99, -0.25)], [1.8, Vector3(0.13, 0.955, -0.255)]]
const HEM := Vector3(0.0, 0.945, -0.254)

static var _drape := PackedVector3Array()     # Form der liegenden Decke, einmal ausgerechnet
static var _wool: ImageTexture
static var _soft: GradientTexture2D

var _open := false
var _wind := 0.0
var _wind_t := 0.0
var _curtains: Array[Cloth] = []
var _hang := 0.0
var _sway := 0.0               # Nachschwingen der Vorhänge, wenn das Fenster zugeht
var _sway_v := 0.0
var _still := false
var _sash: Array[Node3D] = []
var _sash_a := 0.0
var _swinging := false
var _leaves: Array = []        # [Node, Zeit]
var _mist: CPUParticles3D
var _breath: CPUParticles3D
var _hiss: AudioStreamPlayer

var _cold := 1.0
var _cold_t := 0.0
var _hope := 0.0
var _sigh := -1.0
var _puffed := -1
var _hint := 2.5
var _fly := -1.0
var _fly_from := Vector3.ZERO
var _given := false
var _seen_t := -1.0
var _seen_at := Vector3.ZERO
var _c := -1.0                 # Zeit seit dem Ausbreiten der Decke
var _blanket: Cloth
var _hold := Vector3.INF
var _said := 0
var _parked := {}


# ---------------------------------------------------------------- Ablauf

func begin() -> void:
	prop_auto = false
	_open = int(house.state[key]["window"]) == 1
	_wind = 1.0 if _open else 0.0
	_build_curtains()
	_build_sash()
	_build_leaves()
	_build_air()
	_build_blanket()


func step_done(i: int, _who: int, _item: String) -> void:
	if i == 0:
		_sigh = 0.0
	elif i == 2:
		_given = true
		if t < 0.05:
			# gerade dazugekommen: die Decke liegt schon
			_c = 20.0
			_said = 9


func finish() -> void:
	quiet()


func end() -> void:
	if _swinging:
		house._show_window()
	_park(false)
	if npc.has("cover"):
		npc["cover_w"] = 0.0
		(npc["cover"] as Node3D).visible = false
	for c in _curtains:
		_leave(c.node, Vector3(1, 0.02, 1))
	if _c >= 0.0:
		_leave(_blanket.node, Vector3(0.6, 0.02, 0.6))


## Etwas weich verschwinden lassen, auch wenn es diesen Auftrag nicht mehr gibt.
func _leave(n: Node3D, to: Vector3) -> void:
	n.reparent(room)
	var tw := n.create_tween()
	tw.tween_property(n, "scale", n.scale * to, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(n.queue_free)


func tick(delta: float) -> void:
	_tick_window(delta)
	_tick_curtains(delta)
	_tick_leaves(delta)
	_tick_air(delta)
	_tick_gift(delta)


# ---------------------------------------------------------------- Wind

func gust(x: float) -> float:
	return 0.45 + 0.55 * smoothstep(-0.3, 0.8, sin(x * 1.5))


func _tick_window(delta: float) -> void:
	_wind_t += delta
	var open := int(house.state[key]["window"]) == 1
	if open != _open:
		_open = open
		_swinging = true
		_still = false
		if not open:
			_sway_v = -1.6
	_wind = move_toward(_wind, 1.0 if open else 0.0, delta * (1.2 if open else 3.6))
	if _swinging:
		_sash_a = move_toward(_sash_a, OPEN_A if open else 0.0, delta * 6.0)
		if _sash_a == (OPEN_A if open else 0.0):
			_swinging = false
	# solange die Flügel schwingen, bleibt die Öffnung offen; ganz zu sehen sie aus wie das geschlossene Fenster
	var shut := not open and not _swinging
	(house._window["open"] as Node3D).visible = not shut
	(house._window["closed"] as Node3D).visible = shut
	for i in 2:
		_sash[i].visible = not shut
		var flap := 0.05 * sin(_wind_t * 6.0 + i * 1.7) * gust(_wind_t) * _wind
		_sash[i].rotation.y = (minf(_sash_a, OPEN_A) - absf(flap)) * (1.0 if i == 0 else -1.0)


## Zwei Flügel aus der Scheibe des geschlossenen Fensters (gleiche Stelle auf der Farbtafel), Scharniere außen.
func _build_sash() -> void:
	var mat: Material = null
	for m in (house._window["closed"] as Node3D).find_children("*", "MeshInstance3D", true, false):
		mat = (m as MeshInstance3D).get_active_material(0)
	var frame := Node3D.new()
	frame.position = Vector3(WINDOW.x, 0, 4.25)
	frame.rotation.y = PI
	add_child(frame)
	for i in 2:
		var x0 := -0.8 if i == 0 else 0.0
		var hinge := -0.8 if i == 0 else 0.8
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, nrm: Vector3, edge: bool) -> void:
			for q in [a, b, c, a, c, d]:
				v.append(q - Vector3(hinge, 0, 0))
				n.append(nrm)
				var u: float = (q.x + 0.8) / 1.6 if nrm.z > 0.0 else (0.8 - q.x) / 1.6
				uv.append(Vector2(0.437, 0.07) if edge else Vector2(lerpf(0.014, 0.236, u), lerpf(0.986, 0.764, (q.y - 1.2) / 1.6)))
		var x1 := x0 + 0.8
		for z in [0.05, -0.05]:
			var l := x0 if z > 0.0 else x1
			var r := x1 if z > 0.0 else x0
			quad.call(Vector3(l, 2.8, z), Vector3(r, 2.8, z), Vector3(r, 1.2, z), Vector3(l, 1.2, z), Vector3(0, 0, signf(z)), false)
		for x in [x0, x1]:
			var s := -0.05 if x == x0 else 0.05
			quad.call(Vector3(x, 2.8, s), Vector3(x, 2.8, -s), Vector3(x, 1.2, -s), Vector3(x, 1.2, s), Vector3(-1 if x == x0 else 1, 0, 0), true)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_TEX_UV] = uv
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position.x = hinge
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frame.add_child(mi)
		_sash.append(mi)
	_sash_a = OPEN_A if _open else 0.0


func _build_curtains() -> void:
	var rod := Node3D.new()
	rod.position = Vector3(WINDOW.x, ROD_Y + 0.02, 3.88)
	add_child(rod)
	var bar := MeshInstance3D.new()
	bar.mesh = Mesh3.capsule(0.022, 0.022, 2.36, 10)
	bar.rotation.z = PI / 2.0
	bar.position.x = -1.18
	bar.material_override = Items.mat(Color("8a5a3c"))
	rod.add_child(bar)
	for s in [-1.0, 1.0]:
		var knob := Items.mesh(rod, Mesh3.blob(Vector3(0.045, 0.045, 0.045), 2.0, 8, 12), Vector3(1.2 * s, 0, 0), Color("8a5a3c"))
		knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cloth := Items.mat(Color("86bddb"))
	for s in 2:
		var c := Cloth.new(10, 11, 0.016, cloth, AABB(Vector3(-0.8, -2.1, -1.8), Vector3(1.6, 2.3, 2.0)))
		c.node.position = Vector3(WINDOW.x + (-1.1 if s == 0 else 1.1), ROD_Y, 3.88)
		c.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(c.node)
		_curtains.append(c)
	_shape_curtains()


func _tick_curtains(delta: float) -> void:
	_hang = minf(_hang + delta / 0.45, 1.0)
	# Pendel: hängt nach, wenn der Wind plötzlich aufhört
	_sway_v += (-34.0 * _sway - 3.2 * _sway_v) * delta
	_sway += _sway_v * delta
	for c in _curtains:
		c.node.scale.y = maxf(ease_out_back(_hang), 0.02)
	if _still:
		return
	_shape_curtains()
	_still = _wind <= 0.0 and absf(_sway) < 0.003 and absf(_sway_v) < 0.02 and _hang >= 1.0


static func ease_out_back(x: float) -> float:
	return 1.0 + 2.2 * pow(x - 1.0, 3.0) + 1.2 * pow(x - 1.0, 2.0)


## Jede Spalte hängt als Kette von der Stange; der Wind stellt sie schräg ins Zimmer, unten mehr, und Wellen laufen hinunter.
func _shape_curtains() -> void:
	var g := gust(_wind_t)
	for s in 2:
		var c := _curtains[s]
		var ds := CURTAIN_LEN / (c.rows - 1)
		var last := c.cols - 1.0
		for j in c.cols:
			var u := j / last
			# 0 = außen an der Wand, 1 = zur Fenstermitte
			var inner := u if s == 0 else 1.0 - u
			var fold := cos(u * TAU * 2.5)
			var y := 0.0
			var z := 0.0
			for i in c.rows:
				var v := i / float(c.rows - 1)
				var a := _wind * (0.2 + 0.75 * g) * (0.45 + 0.75 * inner) * (0.35 + 0.65 * sqrt(v)) \
					+ _wind * 0.34 * v * sin(v * 5.0 - _wind_t * 6.2 + inner * 1.4 + s * 0.9) + _sway * (0.4 + v)
				var x := lerpf(-0.24, 0.24, u) * (1.0 + 0.16 * v)
				x += (0.16 if s == 0 else -0.16) * _wind * g * inner * v * sin(_wind_t * 3.1 + s)
				c.p[i * c.cols + j] = Vector3(x, y, z - fold * (0.028 + 0.02 * v))
				y -= cos(a) * ds
				z = minf(z - sin(a) * ds, 0.02)
		c.push()


func _build_leaves() -> void:
	var pts := []
	for i in 7:
		var x := i / 6.0
		pts.append(Vector3(0, 0.02 * sin(x * PI), lerpf(-0.075, 0.075, x)))
	var ups := []
	for i in 7:
		ups.append(Vector3.UP)
	var mesh := Mesh3.tube(pts, [0.004, 0.026, 0.04, 0.043, 0.036, 0.02, 0.003], 8, ups, 0.13)
	var mats := [Items.mat(Color("6fae3d")), Items.mat(Color("e88a2e")), Items.mat(Color("a7c64a"))]
	for i in LEAVES.size():
		var l := MeshInstance3D.new()
		l.mesh = mesh
		l.material_override = mats[i % 3]
		l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.visible = false
		add_child(l)
		_leaves.append([l, -0.25 - i * 0.62])


func _tick_leaves(delta: float) -> void:
	for i in _leaves.size():
		var l: MeshInstance3D = _leaves[i][0]
		var x: float = _leaves[i][1]
		var new_x := x + delta
		if x < 0.0 and _wind < 0.5:
			new_x = x              # ohne Wind kommt kein neues mehr
		elif x > LEAF_FLY + 0.1 and x < LEAF_FLY + LEAF_REST and (_wind < 0.5 or i == 0):
			new_x = LEAF_FLY + 0.1 # und die gelandeten bleiben liegen
		if i == 0 and x >= LEAF_FLY and _c > 1.35:
			# rutscht ihm vom Kopf, wenn er sich einkuschelt
			new_x = maxf(x, LEAF_FLY + LEAF_REST) + delta
			if x > LEAF_FLY + LEAF_REST + 1.0:
				new_x = x
		elif new_x > LEAF_FLY + LEAF_REST + 0.4:
			new_x = -0.3 - 0.5 * randf()
		_leaves[i][1] = new_x
		x = new_x
		l.visible = x > 0.0
		if x <= 0.0:
			continue
		var to: Vector3 = LEAVES[i]
		var flat := Quaternion(Vector3.UP, i * 2.1) * Quaternion(Vector3.RIGHT, 0.12)
		if i == 0:
			to = room.to_local(body_point(Vector3(0.07, 1.572, -0.09), "head"))
			flat = room.global_basis.get_rotation_quaternion().inverse() * scout.neck.global_basis.get_rotation_quaternion() * Quaternion(Vector3.UP, 0.8) * Quaternion(Vector3.RIGHT, -0.2)
		var f := clampf(x / LEAF_FLY, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - f, 1.45)
		var a := Vector3(WINDOW.x + sin(i * 2.4) * 0.5, 1.75 + 0.22 * (i % 3), 4.5)
		var b := Vector3(lerpf(a.x, to.x, 0.3), 2.25, 2.9)
		var c := Vector3(lerpf(a.x, to.x, 0.9), 1.95 if to.y > 1.0 else 1.5, maxf(to.z + 0.5, 0.75))
		var p := a.bezier_interpolate(b, c, to, e)
		var free := 1.0 - smoothstep(0.75, 1.0, f)
		p += Vector3(sin(f * 11.0 + i) * 0.13, sin(f * 15.0 + i * 2.0) * 0.06, 0) * free * smoothstep(0.0, 0.2, f)
		var q := Quaternion.from_euler(Vector3(f * 9.0 + i, f * 5.0 + i * 1.3, sin(f * 12.0) * 0.9))
		l.quaternion = flat.slerp(q, free) if free > 0.0 else flat * Quaternion(Vector3.UP, 0.12 * sin(_wind_t * 7.0 + i) * _wind * gust(_wind_t))
		var big := smoothstep(0.0, 0.06, f)
		var gone := x - LEAF_FLY - LEAF_REST
		if gone > 0.0:
			if i == 0:
				var s := minf(gone / 0.8, 1.0)
				p = to.bezier_interpolate(to + Vector3(0.25, 0.12, -0.1), Vector3(-0.72, 0.9, 0.1), Vector3(-0.78, 0.47, 0.25), smoothstep(0.0, 1.0, s))
				l.quaternion = flat.slerp(Quaternion(Vector3.UP, 2.0), s) * Quaternion(Vector3.BACK, sin(s * PI) * 1.2)
			else:
				big = 1.0 - smoothstep(0.0, 0.4, gone)
		l.position = p
		l.scale = Vector3.ONE * maxf(big, 0.01)


func _build_air() -> void:
	if _soft == null:
		_soft = GradientTexture2D.new()
		_soft.width = 64
		_soft.height = 64
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.6))
		_soft.gradient = g
	var m := StandardMaterial3D.new()
	m.albedo_texture = _soft
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = m
	_mist = _air(q, 12, 2.6, Color(0.86, 0.95, 1.0, 0.3), 0.5, 0.95)
	_mist.position = WINDOW + Vector3(0, -0.25, 0.1)
	_mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_mist.emission_box_extents = Vector3(0.55, 0.35, 0.05)
	_mist.direction = Vector3(0.18, -0.12, -1)
	_mist.spread = 9.0
	_mist.initial_velocity_min = 1.0
	_mist.initial_velocity_max = 1.5
	_mist.gravity = Vector3(0, -0.12, 0)
	_mist.preprocess = 0.8
	_mist.emitting = _open
	_breath = _air(q, 9, 1.2, Color(1, 1, 1, 0.55), 0.14, 0.28)
	_breath.one_shot = true
	_breath.explosiveness = 0.55
	_breath.direction = Vector3(0, 0, -1)
	_breath.spread = 13.0
	_breath.initial_velocity_min = 0.25
	_breath.initial_velocity_max = 0.5
	_breath.damping_min = 0.3
	_breath.damping_max = 0.4
	_breath.gravity = Vector3(0, 0.12, 0)
	_breath.emitting = false
	# Wind: das Wasserrauschen, viel tiefer abgespielt
	_hiss = AudioStreamPlayer.new()
	_hiss.stream = load("res://assets/sounds/water.wav")
	_hiss.pitch_scale = 0.4
	add_child(_hiss)


func _air(q: Mesh, amount: int, life: float, color: Color, s0: float, s1: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = q
	p.amount = amount
	p.lifetime = life
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.scale_amount_min = s0
	p.scale_amount_max = s1
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(1, 1))
	p.scale_amount_curve = c
	var g := Gradient.new()
	g.set_color(0, Color(color, 0.0))
	g.set_color(1, Color(color, 0.0))
	g.add_point(0.2, color)
	g.add_point(0.5, Color(color, color.a * 0.7))
	p.color_ramp = g
	add_child(p)
	return p


func _tick_air(_delta: float) -> void:
	_mist.emitting = _wind > 0.5
	var loud := _wind * gust(_wind_t)
	if loud > 0.02:
		var ear: Node3D = k.sfx.listener
		var far: float = ear.global_position.distance_to(room.to_global(WINDOW)) if is_instance_valid(ear) else 3.0
		_hiss.volume_db = -17.0 + linear_to_db(loud) - clampf(far - 1.5, 0.0, 9.0) * 1.3
		if not _hiss.playing:
			_hiss.play()
	elif _hiss.playing:
		_hiss.stop()


## Ein Atemwölkchen aus dem Mund
func _puff(down := 0.0) -> void:
	_breath.global_position = body_point(Vector3(0, 1.11, -0.36), "head")
	_breath.direction = room.global_basis.inverse() * (scout.neck.global_basis.orthonormalized() * Vector3(0, -down, -1))
	_breath.restart()


# ---------------------------------------------------------------- die Decke kommt

## Fliegt die Decke gerade zu ihm? Dann fängt er sie auf (statt dass sie im Sofa verschwindet).
func _tick_gift(delta: float) -> void:
	if _c >= 0.0:
		_c += delta
		if _c < 20.0:
			if prop != null:
				prop.scale = Vector3.ONE * maxf(1.0 - _c / 0.14, 0.01)
				if _c > 0.6:
					drop_prop()
		_shape_blanket()
		return
	if _fly < 0.0:
		_watch(delta)
		if _given and _fly < 0.0:
			_fly_from = body_point(Vector3(0, 0.9, -0.7))
			_fly = 0.0
		if _fly >= 0.0:
			take_prop("kouverta")
			# die letzten Atemwölkchen lösen sich auf, bevor sie vor der Decke hängen
			_breath.speed_scale = 3.0
			prop.global_position = _fly_from
			_park(true)
	if _fly < 0.0:
		return
	_fly += delta
	var x := clampf(_fly / 0.36, 0.0, 1.0)
	var lap := body_point(Vector3(0, 0.755, -0.4))
	prop.global_position = _fly_from.lerp(lap, smoothstep(0.0, 1.0, x)) + Vector3(0, sin(x * PI) * 0.22, 0)
	prop.global_rotation = Vector3(0, lerp_angle(k.player.global_rotation.y, (npc["node"] as Node3D).global_rotation.y, x), 0)
	# kleiner Plumps beim Auffangen
	var land := _fly - 0.36
	var squash := 0.22 * exp(-land * 9.0) * cos(land * 20.0) if land > 0.0 else 0.0
	prop.scale = Vector3(1.0 + squash * 0.4, 1.0 - squash, 1.0 + squash * 0.4)
	prop.global_position.y -= squash * 0.12
	if not _given and _fly > 0.9:
		# doch nicht für ihn
		drop_prop()
		_park(false)
		_fly = -1.0
		_breath.speed_scale = 1.0
	elif _given and x >= 1.0 and posture() == "sit" and moving() == "":
		_c = 0.0
		k.sfx.play("throw", lap, 0.1, -2.0)


## Ist die Decke auf dem Weg zu ihm? (Sie kann auch irgendwo hingelegt oder geworfen werden: erst schauen, wohin sie fliegt.)
func _watch(delta: float) -> void:
	var flying: Node3D = null
	if house.steps[key].has("1"):
		for uid in k.items:
			var it: Dictionary = k.items[uid]
			if it["id"] == "kouverta" and it["holder"] == 0 and it["busy"]:
				flying = it["node"]
	if flying == null:
		_seen_t = -1.0
		return
	if _seen_t < 0.0:
		_seen_t = 0.0
		_seen_at = flying.global_position
		return
	_seen_t += delta
	if _seen_t < 0.06 or _seen_t > 0.3:
		return
	var way := flying.global_position - _seen_at
	var to := body_point(Vector3(0, 0.9, 0.1)) - _seen_at
	if Vector2(way.x, way.z).normalized().dot(Vector2(to.x, to.z).normalized()) > 0.8:
		_fly_from = flying.global_position
		_fly = 0.0


## Solange er die Decke hat, liegt auf der Bank unter dem Fenster keine zweite.
func _park(on: bool) -> void:
	if on == not _parked.is_empty():
		return
	if on:
		for n in (k.source_looks["kouverta"] as Node3D).get_children():
			if n is Node3D and (n as Node3D).visible:
				(n as Node3D).visible = false
				_parked[n] = true
		for b in [k.sources.get("kouverta"), k.source_grabs.get("kouverta")]:
			if b != null:
				_parked[b] = (b as Node3D).position
				(b as Node3D).position.y -= 40.0
		return
	for n in _parked:
		if is_instance_valid(n):
			if _parked[n] is Vector3:
				(n as Node3D).position = _parked[n]
			else:
				(n as Node3D).visible = true
	_parked = {}


func _build_blanket() -> void:
	if _wool == null:
		var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
		var red := Color("d9604f")
		for y in 128:
			var v := y / 127.0
			var c := red
			var d := minf(absf(v - 0.1), absf(v - 0.88))
			if d < 0.028:
				c = Color("f6dcc0")
			elif d > 0.042 and d < 0.054:
				c = Color("f6dcc0")
			var row := 0.93 if y % 26 < 12 else 1.0
			for x in 128:
				# leises Karo, damit sie nach Wolldecke aussieht
				var k_ := row * (0.93 if (x + 7) % 16 < 7 else 1.0)
				img.set_pixel(x, y, c if c != red else Color(c.r * k_, c.g * k_, c.b * k_))
		img.generate_mipmaps()
		_wool = ImageTexture.create_from_image(img)
	if _drape.is_empty():
		_drape.resize((TAB + 1) * (TAB + 1))
		for r in TAB + 1:
			for c in TAB + 1:
				_drape[r * (TAB + 1) + c] = _lay((c / float(TAB) * 2.0 - 1.0) * WRAP, r / float(TAB))
		# Knicke in Längsrichtung glätten
		for n in 2:
			var was := _drape.duplicate()
			for i in range(TAB + 1, TAB * (TAB + 1)):
				_drape[i] = was[i] * 0.5 + (was[i - TAB - 1] + was[i + TAB + 1]) * 0.25
	var m := Items.mat(Color.WHITE)
	m.albedo_texture = _wool
	m.roughness = 0.9
	_blanket = Cloth.new(17, 23, 0.034, m, AABB(Vector3(-0.9, 0, -0.9), Vector3(1.8, 1.7, 1.6)))
	_blanket.node.visible = false
	add_child(_blanket.node)


static func _lut(y: float, list: Array) -> float:
	for i in range(1, list.size()):
		if y >= list[i].x:
			return lerpf(list[i].y, list[i - 1].y, clampf(inverse_lerp(list[i].x, list[i - 1].x, y), 0.0, 1.0))
	return list[-1].y


## Die fertig liegende Decke: th = Winkel um ihn herum (0 = vorn), v = 0 Oberkante … 1 unten. Figurkoordinaten im Sitzen.
## Vorn fällt sie von der Brust über die Knie bis über die Schienbeine, an den Seiten liegt sie auf dem Polster auf.
static func _lay(th: float, v: float) -> Vector3:
	var c := cos(th)
	var side := 1.0 - smoothstep(0.34, 0.62, c)
	# die hinteren Ecken sacken ab und liegen am Rücken an
	var back := smoothstep(1.15, WRAP, absf(th))
	var y := 0.945 - 0.055 * (1.0 - c) - 0.13 * back * (1.0 - v) + 0.012 * sin(th * 1.6 + 0.4) - v * LEN * (0.93 + 0.05 * sin(th * 2.3 + 1.0))
	var amp := 0.004 + 0.033 * v
	var wave := cos(th * 6.6 + 0.7 + 0.8 * sin(th * 2.1))
	var floor_y := SEAT + 0.04 + side * amp * (1.0 + wave)
	var over := maxf(floor_y - y, 0.0) * side
	y = lerpf(y, maxf(y, floor_y), side)
	var a := _lut(y, [Vector2(0.96, 0.335), Vector2(0.88, 0.38), Vector2(0.74, 0.4), Vector2(0.58, 0.4), Vector2(0.45, 0.41), Vector2(0.3, 0.42)])
	var b := _lut(y, [Vector2(0.96, 0.284), Vector2(0.89, 0.325), Vector2(0.8, 0.352), Vector2(0.7, 0.366), Vector2(0.6, 0.38), Vector2(0.5, 0.385), Vector2(0.3, 0.395)])
	# die beiden Knie zeichnen sich ab
	b += 0.018 * exp(-pow((y - 0.6) / 0.09, 2.0)) * (exp(-pow((absf(th) - 0.3) / 0.16, 2.0)) - 0.6 * exp(-pow(th / 0.12, 2.0)))
	a *= 1.0 - 0.13 * back
	var out := amp * wave * (1.0 - side * 0.5) + over * 0.6
	return Vector3((a + out) * sin(th), y, -(b + out * (1.0 - 0.5 * side)) * c)


func _drape_at(u: float, v: float) -> Vector3:
	var x := clampf((u * 0.5 + 0.5) * TAB, 0.0, TAB - 0.001)
	var y := clampf(v * TAB, 0.0, TAB - 0.001)
	var i := int(y) * (TAB + 1) + int(x)
	var fx_ := x - int(x)
	return _drape[i].lerp(_drape[i + 1], fx_).lerp(_drape[i + TAB + 1].lerp(_drape[i + TAB + 2], fx_), y - int(y))


## Oberkante in den Händen, darunter hängt ein Bündel, das über die Beine abrollt; dann fallen die Seiten nach außen.
func _shape_blanket() -> void:
	var node := npc["node"] as Node3D
	_blanket.node.visible = true
	_blanket.node.transform = node.transform
	var hold := Vector3.ZERO
	for i in 2:
		hold += node.to_local(hand_xf(i) * Vector3(0, -0.05, 0)) * 0.5
	hold = (hold - HEM).limit_length(0.4)
	if _c > 2.6 and hold.distance_to(_hold) < 0.003:
		return
	_hold = hold
	var x := clampf((_c - 0.26) / 0.6, 0.0, 1.0)
	var rolled := lerpf(0.16, 1.0, pow(x, 1.4))
	var wave := smoothstep(0.55, 0.9, _c) * (1.0 - smoothstep(1.1, 2.2, _c))
	var cols := _blanket.cols
	var last := _blanket.rows - 1.0
	var rad := sqrt(maxf(1.0 - rolled, 0.0) * LEN * 0.036 / PI) + 0.012
	for r in _blanket.rows:
		var v := r / last
		var vv := minf(v, rolled)
		var spread := smoothstep(0.5 + 0.12 * v, 1.12 + 0.16 * v, _c)
		var wide := lerpf(0.4, 1.0, spread)
		var fling := sin(spread * PI)
		var pull := hold * (1.0 - vv) * (1.0 - vv)
		for c in cols:
			var u := (c / (cols - 1.0) * 2.0 - 1.0) * wide
			var th := u * WRAP
			var out := Vector3(sin(th), 0, -cos(th))
			var q := _drape_at(u, vv) + pull
			if v > rolled:
				var turn := (v - rolled) * LEN / rad
				var rr := rad * (1.0 - 0.45 * (v - rolled) / (1.0 - rolled))
				q += Vector3(0, -rr * sin(turn), rr * cos(turn) - rad)
			if fling > 0.0:
				q += (out * 0.09 + Vector3(0, 0.07, 0)) * fling * absf(u) * (0.4 + v)
			if wave > 0.0:
				q += out * (0.035 * wave * v * sin(v * 8.0 - _c * 13.0 + u * 1.5) + 0.02 * wave * v)
			_blanket.p[r * cols + c] = q
	_blanket.push()


# ---------------------------------------------------------------- Νίκος

func hands(delta: float) -> bool:
	if npc.has("cover"):
		(npc["cover"] as Node3D).visible = false
	if _given and _c < 0.0:
		# noch auf dem Weg zum Sofa: gefaltet vor dem Bauch tragen
		_carry(1.0)
		return true
	if _c >= 0.0:
		_cosy()
		return true
	return _freeze(delta)


func _carry(w: float) -> void:
	for i in 2:
		hand(i, body_point(Vector3(-0.17 + 0.34 * i, 0.77, -0.38)), w)


## Frieren: Arme reiben, in die Hände hauchen; ohne Wind nur noch halb so schlimm.
func _freeze(delta: float) -> bool:
	_cold_t += delta
	_cold = move_toward(_cold, 1.0 if _open else 0.5, delta * 0.8)
	var sits := posture() == "sit" and moving() == ""
	scout.mood_w = minf(scout.mood_w, _cold)
	if _fly >= 0.0:
		_carry(smoothstep(0.05, 0.3, _fly))
		look_to(prop.global_position, 0.3)
		face_for({"eyes": "wide", "mouth": "open", "open": 0.5, "brow_r": 0.6}, 0.2)
		return true
	var c := fmod(_cold_t, 5.4)
	var blow := smoothstep(2.9, 3.25, c) * (1.0 - smoothstep(5.0, 5.35, c))
	# zweimal in die Hände hauchen, sonst ab und zu ein Wölkchen
	var n := int(_cold_t / 5.4) * 3 + (0 if c < 0.7 else 1 if c < 3.35 else 2 if c < 4.25 else 3)
	if n != _puffed:
		_puffed = n
		_puff(-0.15 if c > 3.0 else 0.0)
		if c > 3.0:
			face_for({"mouth": "o", "eyes": "closed"}, 0.6)
	if _sigh >= 0.0 and sits:
		return _relief(delta)
	# Bringt jemand die Decke? Dann streckt er die Hände danach aus.
	var near := false
	if house.steps[key].has("1"):
		for uid in k.items:
			var it: Dictionary = k.items[uid]
			if it["id"] == "kouverta" and it["holder"] != 0:
				near = scout.global_position.distance_to(k._player_pos(it["holder"])) < 3.2
				look_to(k._player_pos(it["holder"]) + Vector3(0, 1.3, 0), 0.3)
	_hope = move_toward(_hope, 1.0 if near and sits else 0.0, delta * 2.2)
	if near and sits:
		face_for({"eyes": "sclera", "mouth": "open", "open": 0.35, "brow_r": 0.6}, 0.2)
	elif not _open and house.steps[key].has("0"):
		# wo liegt denn die Decke? Er schaut hin.
		_hint -= delta
		if _hint < 1.2:
			look_to((k.source_looks["kouverta"] as Node3D).global_position, 0.3)
			if _hint < 0.0:
				_hint = 4.5
	if not sits and posture() == "sit":
		return false
	if blow > 0.0 and _hope <= 0.0:
		look_to(scout.to_global(Vector3(0, 1.27, -1.5)), 0.3)
	var rub := sin(_cold_t * 12.5) * 0.042 * smoothstep(0.1, 0.5, fmod(_cold_t, 1.8)) * _cold
	var shake := Vector3(sin(_cold_t * 47.0), sin(_cold_t * 41.0 + 1.0), 0) * 0.004 * _cold
	var h := smoothstep(0.0, 1.0, _hope)
	for i in 2:
		var m := -1.0 if i == 0 else 1.0
		var hug := body_point(Vector3(-0.15 * m, (0.95 if i == 0 else 0.885) + rub * m, -0.232 if i == 0 else -0.255) + shake)
		var warm := body_point(Vector3(0.048 * m, 1.05 + 0.022 * m * sin(_cold_t * 15.0), -0.352), "head")
		var give := body_point(Vector3(0.16 * m, 0.86, -0.38) + shake * 1.6)
		hand(i, hug.lerp(warm, blow).lerp(give, h), 1.0, blow > 0.5 or h > 0.5)
	if sits:
		var bow := blow * (1.0 - h)
		_bend(Vector3(-0.06 * _cold * (1.0 - bow), 0, 0), Vector3(-0.08 + 0.1 * bow, 0, sin(_cold_t * 45.0) * 0.012 * _cold), Vector3(0.06 * bow, 0, 0))
		_legs_still(sin(_cold_t * 44.0) * 0.03 * _cold)
	return true


## Fenster zu: hinschauen, aufatmen, Schultern fallen – aber warm ist ihm noch nicht.
func _relief(delta: float) -> bool:
	var s := _sigh
	_sigh += delta
	if s < 0.75:
		look_to(room.to_global(WINDOW), 0.3)
	if s < 0.7 and _sigh >= 0.7:
		face_for({"eyes": "closed", "mouth": "o", "brow_a": -0.3, "brow_r": 0.3}, 0.75)
	if s < 0.85 and _sigh >= 0.85:
		_puff(0.1)
	if s < 1.45 and _sigh >= 1.45:
		face_for({"eyes": "sclera", "mouth": "smile", "brow_a": -0.5}, 0.8)
	if _sigh > 2.2:
		_sigh = -1.0
		_cold_t = 0.0
		_puffed = 0
	scout.mood_w = minf(scout.mood_w, 0.25)
	var breath := smoothstep(0.3, 0.8, s) * (1.0 - smoothstep(0.8, 1.2, s))
	var drop := smoothstep(0.8, 1.2, s) * (1.0 - smoothstep(1.8, 2.2, s))
	_bend(Vector3.ZERO, Vector3(0.12 * breath - 0.1 * drop, 0, 0), Vector3(0.12 * breath - 0.1 * drop, 0, 0))
	_legs_still(0.0)
	for i in 2:
		var m := -1.0 if i == 0 else 1.0
		hand(i, body_point(Vector3(0.1 * m, 0.78 - 0.03 * drop, -0.3)), 1.0)
	return true


func _bend(hip: Vector3, chest: Vector3, head: Vector3) -> void:
	if scout.body.is_empty():
		return
	scout.body["hip"] += hip
	scout.body["chest"] += chest
	scout.body["head"] += head


func _legs_still(wobble: float) -> void:
	if not scout.body.is_empty():
		scout.body["leg"] = [[1.536, -1.466 + wobble], [1.536, -1.466 - wobble]]


## Mit der Decke: hochheben, fallen lassen, bis ans Kinn ziehen, einkuscheln.
func _cosy() -> void:
	var p: Vector3 = LIFT[-1][1]
	for i in LIFT.size() - 1:
		if _c < LIFT[i + 1][0]:
			var t0: float = LIFT[i][0]
			var t1: float = LIFT[i + 1][0]
			var a: Array = LIFT[maxi(i - 1, 0)]
			var b: Array = LIFT[mini(i + 2, LIFT.size() - 1)]
			p = (LIFT[i][1] as Vector3).cubic_interpolate_in_time(LIFT[i + 1][1], a[1], b[1], (_c - t0) / (t1 - t0), t1 - t0,
				a[0] - t0 if i > 0 else -0.2, b[0] - t0 if i + 2 < LIFT.size() else t1 - t0 + 0.2)
			break
	var up := smoothstep(0.1, 0.5, _c) * (1.0 - smoothstep(0.6, 1.1, _c))
	# einkuscheln: gleich nach dem Hochziehen, danach alle paar Sekunden
	var s := _c - 1.3
	var turn := 1.0
	if _c > 4.6:
		s = fmod(_c - 4.6, 5.2)
		turn = -1.0 if int((_c - 4.6) / 5.2) % 2 == 0 else 1.0
	var snug := bell(s, 1.5, 0.35) if s > 0.0 and s < 1.5 else 0.0
	p.y += 0.03 * snug
	var wig := sin(s * 9.0) * snug
	for i in 2:
		var m := -1.0 if i == 0 else 1.0
		hand(i, body_point(Vector3(p.x * m, p.y + 0.012 * wig * m, p.z)), 1.0)
	_bend(Vector3(0, 0, 0.03 * wig), Vector3(0.1 * up - 0.03 * snug, 0.05 * wig, 0.05 * wig), Vector3(0.12 * up - 0.12 * snug, 0, (0.17 * snug + 0.03 * sin(_c * 1.1)) * turn))
	_legs_still(0.0)
	if not scout.body.is_empty():
		# die Zehen freuen sich mit
		var toes := 0.14 * sin(_c * 7.0) * smoothstep(1.6, 2.0, _c) * (1.0 - smoothstep(3.4, 4.0, _c))
		scout.body["foot"] = [-0.2 + toes, -0.2 - toes]
	if _said == 0:
		_said = 1
		face_for({"eyes": "wide", "mouth": "open", "open": 0.7, "brow_r": 0.6}, 1.1)
	elif _said == 1 and _c > 1.05:
		_said = 2
		k.sfx.play("put", scout.global_position, 0.1, -5.0)
		face_for({"eyes": "closed", "mouth": "smile", "blush": 0.5}, 0.9)
	elif _said == 2 and _c > 1.9:
		_said = 3
		face_for({"eyes": "happy", "mouth": "grin", "blush": 0.9, "brow_r": 0.4}, 2.7)
		scout.bubble("heart", 1.7, 0.5, 0.8)
	elif _said >= 3 and _c > 4.6:
		var n := 4 + int((_c - 4.6) / 5.2) * 2 + (1 if s > 1.6 else 0)
		if n != _said:
			_said = n
			if n % 2 == 0:
				face_for({"eyes": "closed", "mouth": "smile", "blush": 0.9}, 1.6)
			else:
				face_for({"mouth": "smile", "blush": 0.8, "brow_r": 0.2}, 3.7)
