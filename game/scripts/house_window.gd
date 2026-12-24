extends Node3D
## Das Fenster zwischen Wohnzimmer und Garten: zwei Flügel, die nach draußen aufschwingen (Griff drehen, aufdrücken, auspendeln;
## beim Schließen schlagen sie an), und zwei Vorhänge, die der Wind in den Raum bläht, solange es offen ist.
## Ursprung = Fußpunkt der Wandmitte, −z = Wohnzimmer. house.gd ruft nur set_open() auf, das darf jederzeit wieder umkehren.

const Items := preload("res://scripts/items.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")

## Offene Stellung (rad), Kraft und Dämpfung beim Öffnen und Schließen
const OPEN := 1.6
const PUSH := 26.0
const PUSH_D := 5.2
const PULL := 40.0
const PULL_D := 5.0
const LOW := 1.2
const HIGH := 2.8
const HALF := 0.79

var is_open := false
## 0 = kein Wind, 1 = der Vorhang weht (kurz nach dem Öffnen auch mehr)
var wind := 0.0
var sfx: Node

var _wings: Array[Node3D] = []
var _a := [0.0, 0.0]
var _v := [0.0, 0.0]
var _handle: Node3D
var _t := 100.0
var _cloth: ShaderMaterial
var _glass := StandardMaterial3D.new()


func _init() -> void:
	var white := Items.mat(Color(0.97, 0.95, 0.9))
	var glass := _glass
	glass.emission_enabled = true
	glass.emission = Color.BLACK
	glass.albedo_texture = preload("res://assets/restaurant/room_texture.png")
	glass.roughness = 0.4
	for side in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.position = Vector3(side * HALF, 0, 0.07)
		add_child(wing)
		var m := MeshInstance3D.new()
		m.mesh = _wing_mesh(side)
		m.set_surface_override_material(0, white)
		m.set_surface_override_material(1, glass)
		wing.add_child(m)
		_wings.append(wing)
	# Griff am rechten Flügel (vom Zimmer aus gesehen)
	var metal := Color(0.36, 0.38, 0.42)
	_handle = Node3D.new()
	_handle.position = Vector3(HALF - 0.045, 1.93, -0.035)
	_wings[0].add_child(_handle)
	Items.box(_wings[0], Vector3(0.036, 0.12, 0.012), _handle.position + Vector3(0, 0, 0.007), metal)
	Items.mesh(_handle, Mesh3.blob(Vector3(0.017, 0.017, 0.022)), Vector3(0, 0, -0.012), metal)
	Items.mesh(_handle, Mesh3.blob(Vector3(0.015, 0.07, 0.012), 3.0), Vector3(0, -0.058, -0.03), metal)
	_curtains()
	# Die Sonne steht schräg: Durch das offene Fenster fiele nur ein greller weißer Splitter auf die Seitenwand. Wie bei
	# geschlossenem Fenster (dort hält ihn die Scheibe auf) kommt sie deshalb nie bis ins Zimmer.
	var shade := Items.box(self, Vector3(HALF * 2.0, HIGH - LOW, 0.02), Vector3(0, (LOW + HIGH) * 0.5, 0.12), Color.WHITE)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


static func _wing_mesh(side: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := HALF - 0.004
	var y := (LOW + HIGH) * 0.5
	var h := HIGH - LOW - 0.02
	var r := 0.075
	for p in [[Vector3(r, h, 0.05), Vector3(r * 0.5, y, 0)], [Vector3(r, h, 0.05), Vector3(w - r * 0.5, y, 0)],
			[Vector3(w - r * 2.0, r, 0.05), Vector3(w * 0.5, LOW + 0.01 + r * 0.5, 0)], [Vector3(w - r * 2.0, r, 0.05), Vector3(w * 0.5, HIGH - 0.01 - r * 0.5, 0)],
			[Vector3(w - r * 2.0, 0.03, 0.034), Vector3(w * 0.5, y + 0.1, 0)]]:
		var b := BoxMesh.new()
		b.size = p[0]
		st.append_from(b, 0, Transform3D(Basis(), Vector3(-side * p[1].x, p[1].y, p[1].z)))
	var mesh := st.commit()
	# Scheibe (zwei Seiten): dasselbe Bild wie bei den festen Fenstern des Hauses
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := []
	for q in [[r, LOW + r], [w - r, LOW + r], [w - r, HIGH - r], [r, HIGH - r]]:
		var x: float = side * (HALF - q[0])
		c.append([Vector3(-side * q[0], q[1], 0), Vector2(lerpf(0.2356, 0.0144, (x + 0.8) / 1.6), lerpf(0.98556, 0.76444, (q[1] - LOW) / (HIGH - LOW)))])
	for face in [1.0, -1.0]:
		st.set_normal(Vector3(0, 0, face))
		for i in ([0, 1, 2, 0, 2, 3] if side * face > 0.0 else [0, 2, 1, 0, 3, 2]):
			st.set_uv(c[i][1])
			st.add_vertex(c[i][0] + Vector3(0, 0, 0.006 * face))
	return st.commit(mesh)


func _curtains() -> void:
	var wood := Color(0.62, 0.42, 0.27)
	var rod := Items.mesh(self, Mesh3.capsule(0.017, 0.017, 2.36, 10), Vector3(1.18, 2.865, -0.37), wood)
	rod.rotation.z = -PI / 2.0
	for x in [-1.2, 1.2]:
		Items.mesh(self, Mesh3.blob(Vector3.ONE * 0.036), Vector3(x, 2.865, -0.37), wood)
	for x in [-1.1, 1.1]:
		Items.box(self, Vector3(0.024, 0.024, 0.13), Vector3(x, 2.865, -0.31), wood)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 36
	var rows := 14
	for side in 2:
		var s := side * 2.0 - 1.0
		for j in rows + 1:
			for i in cols + 1:
				var u := i / float(cols)
				var v := j / float(rows)
				st.set_uv(Vector2(u, v))
				st.set_color(Color(side, 0, 0))
				st.set_normal(Vector3(0, 0, -1))
				st.add_vertex(Vector3(s * (1.07 - 0.42 * u), 2.875 - 1.86 * v, -0.37))
		var first := side * (rows + 1) * (cols + 1)
		for j in rows:
			for i in cols:
				var a := first + j * (cols + 1) + i
				for n in [a, a + 1, a + cols + 2, a, a + cols + 2, a + cols + 1]:
					st.add_index(n)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	_cloth = ShaderMaterial.new()
	_cloth.shader = preload("res://shaders/curtain.gdshader")
	m.material_override = _cloth
	m.custom_aabb = AABB(Vector3(-1.2, 0.9, -1.1), Vector3(2.4, 2.1, 1.0))
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


## Schimmer des Mondes auf den Scheiben, wenn das Licht aus ist (0 = Tag, 1 = Nacht)
func shine(night: float) -> void:
	_glass.emission = Color(0.12, 0.2, 0.38) * night


## instant: ohne Bewegung (Aufbau, Beitritt); sieht gerade niemand hin, geschieht es auch so.
func set_open(on: bool, instant := false) -> void:
	if on != is_open:
		is_open = on
		_t = 0.0
	if instant or not is_visible_in_tree():
		_t = 100.0
		for i in 2:
			_a[i] = OPEN if on else 0.0
			_v[i] = 0.0
		wind = 1.0 if on else 0.0
		_show()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	delta = minf(delta, 0.05)
	_t += delta
	var calm := true
	for i in 2:
		# erst der Griff, dann der Flügel mit dem Griff, der zweite einen Moment später
		var wait := (0.16 + 0.09 * i) if is_open else 0.07 * (1 - i)
		var goal := OPEN + (0.028 * sin(_t * 1.6 + i * 2.0) if _t > 1.5 else 0.0) if is_open else 0.0
		if _t < wait:
			calm = false
			continue
		var k := PUSH if is_open else PULL
		var d := PUSH_D if is_open else PULL_D
		_v[i] += (clampf(goal - _a[i], -1.1, 1.1) * k - _v[i] * d) * delta
		_a[i] += _v[i] * delta
		if _a[i] < 0.0:
			# schlägt am Rahmen an
			if _v[i] < -1.5 and sfx != null:
				sfx.play("put", global_position + Vector3(0, 2, 0), 0.06, -3.0)
			_a[i] = 0.0
			_v[i] *= -0.22
			if absf(_v[i]) < 0.15:
				_v[i] = 0.0
		calm = calm and absf(_a[i] - goal) < 0.002 and absf(_v[i]) < 0.02
	# der erste Windstoß ist der kräftigste
	var blow := 0.0
	if is_open and _a[0] > 0.7:
		blow = 1.0 + 0.55 * exp(-maxf(_t - 0.6, 0.0) * 1.1)
	wind = lerpf(wind, blow, 1.0 - exp(-(4.5 if blow > wind else 2.2) * delta))
	if not is_open and calm and wind < 0.005 and _t < 99.0:
		wind = 0.0
		_t = 100.0
	elif not is_open and _t >= 99.0:
		return
	_show()


func _show() -> void:
	_wings[0].rotation.y = -_a[0]
	_wings[1].rotation.y = _a[1]
	_handle.rotation.z = -PI / 2.0 * (smoothstep(0.0, 0.16, _t) if is_open else 1.0 - smoothstep(0.45, 0.62, _t))
	_cloth.set_shader_parameter("wind", wind)
