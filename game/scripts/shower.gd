extends Node3D
## Die Dusche im Bad: Vorhang an der Stange (zwei Hälften, jede wird zu ihrer Wand geschoben), Wasser und Dampf.
## Oben ist der Vorhang durchsichtig: man sieht das Gesicht über der Stoffkante, der Körper ist nur ein weicher Schatten.
## room.gd zeigt damit den Zustand (set_closed, set_water); der Auftrag (missions/bathroom_shower.gd) darf mit `lead` selbst ziehen.
## Alles einmal gebaut; bewegt wird nur in den Shadern.

const Items := preload("res://scripts/items.gd")

const WIDTH := 1.29           # von der Wand bis zur Ecke
const GATHERED := 0.17        # zusammengeschoben
const LOW := 0.13
const EDGE := 1.33            # Oberkante Stoff
const CLEAR := 2.05           # Oberkante Folie
const TOP := 2.17
const HEAD := Vector3(0.0, 1.98, 0.2)   # Brause (an der Rückwand, sie zielt auf die Mitte)

var lead := false             # der Auftrag zieht selbst am Vorhang
var closed := false           # Ziel
var water := false
var stir := 0.0               # Schlenkern, klingt aus
var head := Vector4(0, -9, 0, 0)

var _state := false
var _o := Vector2(1, 0)       # offen 0 … 1 und Tempo, oben
var _l := Vector2(1, 0)       # unten
var _t := 0.0
var _on := 0.0
var _off := 9.0
var _mats: Array[ShaderMaterial] = []
var _cloth: ShaderMaterial
var _wet: ShaderMaterial
var _rain: MultiMeshInstance3D
var _steam: CPUParticles3D
var _floor: CPUParticles3D


func _ready() -> void:
	_cloth = _shader("shower_cloth")
	var film := _shader("shower_film")
	_mats = [_cloth, film]
	var a := _sheet([[LOW, EDGE, 9], [CLEAR, TOP, 1]], true)
	var b := _sheet([[EDGE, CLEAR, 5]], false)
	for side in 2:
		var h := Node3D.new()
		h.position = Vector3(-0.63, 0, 0.64) if side == 0 else Vector3(0.64, 0, -0.65)
		h.rotation.y = PI / 2.0 if side == 0 else PI
		add_child(h)
		for part in [[a, _cloth], [b, film]]:
			var mi := MeshInstance3D.new()
			mi.mesh = part[0]
			mi.material_override = part[1]
			mi.custom_aabb = AABB(Vector3(-0.1, 0, -0.25), Vector3(1.5, 2.3, 0.5))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[1] == _cloth else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			h.add_child(mi)
	_make_water()
	_make_steam()
	set_shadow([])
	_push()


## Die Kabine aus dem Möbelpaket: ohne Glas (vorn ginge man sonst durch die Scheibe), ohne den vorderen Pfosten (er stand genau vor
## dem Gesicht) und mit der Brause höher, über dem Kopf.
static func cabin(holder: Node3D) -> void:
	for d in holder.find_children("door*", "", true, false):
		(d as Node3D).visible = false
	for m in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if str(mi.name).begins_with("door"):
			continue
		var xf := holder.global_transform.affine_inverse() * mi.global_transform
		var back := xf.affine_inverse()
		var mesh := ArrayMesh.new()
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat is BaseMaterial3D and (mat as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var arr := mi.mesh.surface_get_arrays(i)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var post := PackedByteArray()
			post.resize(v.size())
			for j in v.size():
				var p := xf * v[j]
				post[j] = int(p.x > 0.5 and p.z > 0.5)
				if p.y > 1.65 and p.y < 2.1 and absf(p.x) < 0.12 and p.z > -0.53 and p.z < 0.3:
					v[j] = back * (p + Vector3(0, 0.2, 0))
			arr[Mesh.ARRAY_VERTEX] = v
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			for j in range(0, idx.size(), 3):
				var y := Vector3((xf * v[idx[j]]).y, (xf * v[idx[j + 1]]).y, (xf * v[idx[j + 2]]).y)
				var tall := y[y.max_axis_index()] - y[y.min_axis_index()] > 0.5
				if not tall or post[idx[j]] + post[idx[j + 1]] + post[idx[j + 2]] < 3:
					keep.append_array([idx[j], idx[j + 1], idx[j + 2]])
			arr[Mesh.ARRAY_INDEX] = keep
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		mi.mesh = mesh
	# wo der Pfosten stand, bleiben unten und oben die Ecken zu
	for y in [[0.0, 0.258], [2.232, 2.298]]:
		Items.box(holder, Vector3(0.066, y[1] - y[0], 0.066), Vector3(0.559, (y[0] + y[1]) * 0.5, 0.559), Color(0.97, 1.0, 1.0))


func _shader(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file)
	return m


## Stoffbahn: bands = [unten, oben, Reihen]; dazu die Ringe an der Stange.
func _sheet(bands: Array, rings: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 72
	var base := 0
	for band in bands:
		var rows: int = band[2]
		for j in rows + 1:
			for i in cols + 1:
				st.set_uv(Vector2.ZERO)
				st.set_uv2(Vector2.ZERO)
				st.set_normal(Vector3(0, 0, 1))
				st.add_vertex(Vector3(float(i) / cols, lerpf(band[0], band[1], float(j) / rows), 0))
		for j in rows:
			for i in cols:
				var q := base + j * (cols + 1) + i
				for v in [q, q + cols + 2, q + 1, q, q + cols + 1, q + cols + 2]:
					st.add_index(v)
		base += (rows + 1) * (cols + 1)
	if rings:
		for k in 9:
			var u := (k + 0.12) / 8.25
			for i in 11:
				for j in 5:
					var a := TAU * i / 10.0
					var b := TAU * j / 4.0
					var r := 0.026 + 0.0055 * cos(b)
					# der Ring umfasst die Stange: Ebene quer zu ihr (y, z)
					st.set_uv(Vector2(sin(b) * 0.0055, 0.02 + sin(a) * r))
					st.set_uv2(Vector2(1, 0))
					st.set_normal(Vector3(sin(b), sin(a) * cos(b), cos(a) * cos(b)))
					st.add_vertex(Vector3(u, TOP, cos(a) * r))
			for i in 10:
				for j in 4:
					var q := base + i * 5 + j
					for v in [q, q + 6, q + 1, q, q + 5, q + 6]:
						st.add_index(v)
			base += 55
	return st.commit()


func _make_water() -> void:
	var drop := SphereMesh.new()
	drop.radius = 0.009
	drop.height = 0.085
	drop.radial_segments = 6
	drop.rings = 4
	_wet = _shader("shower_water")
	_wet.set_shader_parameter("aim", Vector3(-0.03, 0, -HEAD.z - 0.02))
	drop.material = _wet
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = drop
	mm.instance_count = 58
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D())
		mm.set_instance_custom_data(i, Color(fmod(i * 0.618, 1.0), sqrt(rng.randf()), rng.randf(), rng.randf()))
	_rain = MultiMeshInstance3D.new()
	_rain.multimesh = mm
	_rain.position = HEAD
	_rain.custom_aabb = AABB(Vector3(-0.4, -2.1, -0.6), Vector3(0.8, 2.2, 0.9))
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.visible = false
	add_child(_rain)
	# Spritzer in der Wanne
	_floor = CPUParticles3D.new()
	var s := SphereMesh.new()
	s.radius = 0.008
	s.height = 0.016
	s.radial_segments = 6
	s.rings = 3
	s.material = Items.mat(Color(0.75, 0.92, 1.0))
	_floor.mesh = s
	_floor.amount = 10
	_floor.lifetime = 0.35
	_floor.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_floor.emission_box_extents = Vector3(0.3, 0.0, 0.3)
	_floor.direction = Vector3.UP
	_floor.spread = 40.0
	_floor.initial_velocity_min = 0.5
	_floor.initial_velocity_max = 1.0
	_floor.gravity = Vector3(0, -6, 0)
	_floor.position = Vector3(0, 0.19, 0)
	_floor.emitting = false
	_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_floor)


func _make_steam() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true      # sonst stehen noch nicht geborene Schwaden als schwarze Kugel da
	m.vertex_color_use_as_albedo = true
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	q.material = m
	_steam = CPUParticles3D.new()
	_steam.mesh = q
	_steam.amount = 12
	_steam.lifetime = 3.0
	_steam.randomness = 0.4
	_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_steam.emission_box_extents = Vector3(0.4, 0.15, 0.4)
	_steam.direction = Vector3.UP
	_steam.spread = 25.0
	_steam.initial_velocity_min = 0.15
	_steam.initial_velocity_max = 0.32
	_steam.gravity = Vector3(-0.02, 0.05, -0.02)
	_steam.angle_min = 0.0
	_steam.angle_max = 360.0
	_steam.angular_velocity_min = -15.0
	_steam.angular_velocity_max = 15.0
	_steam.scale_amount_min = 0.8
	_steam.scale_amount_max = 1.4
	var c := Curve.new()
	c.add_point(Vector2(0, 0.45))
	c.add_point(Vector2(1, 1.0))
	_steam.scale_amount_curve = c
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.34), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0)])
	_steam.color_ramp = ramp
	_steam.position = Vector3(0, 1.75, 0)
	_steam.emitting = false
	_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_steam)


# ---------------------------------------------------------------- Zustand

func set_closed(on: bool, instant := false) -> void:
	_state = on
	if not lead:
		pull(on, instant)


func pull(on: bool, instant := false) -> void:
	closed = on
	if instant:
		_o = Vector2(0.0 if on else 1.0, 0.0)
		_l = _o
		stir = 0.0
		if is_node_ready():
			_push()


## Der Auftrag gibt den Vorhang wieder ab.
func release() -> void:
	lead = false
	head = Vector4(0, -9, 0, 0)
	set_shadow([])
	pull(_state)


func openness() -> float:
	return _o.x


func set_water(on: bool) -> void:
	if on == water:
		return
	water = on
	_steam.emitting = on
	_floor.emitting = on
	if on:
		_on = 0.0
		_rain.visible = true
		_off = 0.0
	else:
		_off = 0.0


## Wer dahinter steht: Kapseln [a, b, Radius, Stärke] in Weltkoordinaten, höchstens sechs
func set_shadow(caps: Array) -> void:
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	for i in 6:
		if i < caps.size():
			var p: Vector3 = caps[i][0]
			var q: Vector3 = caps[i][1]
			a.append(Vector4(p.x, p.y, p.z, caps[i][2]))
			b.append(Vector4(q.x, q.y, q.z, caps[i][3]))
		else:
			a.append(Vector4())
			b.append(Vector4())
	_cloth.set_shader_parameter("cap_a", a)
	_cloth.set_shader_parameter("cap_b", b)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	delta = minf(delta, 0.05)
	_t += delta
	var goal := 0.0 if closed else 1.0
	for i in 3:
		var h := delta / 3.0
		_o.y += ((goal - _o.x) * 62.0 - _o.y * 14.5) * h
		_o.x += _o.y * h
		# der Saum hängt hinterher und schwingt nach
		_l.y += ((_o.x - _l.x) * 95.0 - _l.y * 9.0) * h
		_l.x += _l.y * h
	stir = maxf(stir, minf(absf(_o.y) * 0.022, 0.05))
	stir = lerpf(stir, 0.004 if water else 0.0, 1.0 - exp(-1.6 * delta))
	if water:
		_on += delta
	elif _rain.visible:
		_off += delta
		if _off > 0.6:
			_rain.visible = false
	_push()


func _push() -> void:
	for m in _mats:
		m.set_shader_parameter("w_top", lerpf(WIDTH, GATHERED, clampf(_o.x, 0.0, 1.02)))
		m.set_shader_parameter("w_low", lerpf(WIDTH, GATHERED, clampf(_l.x, -0.02, 1.03)))
		m.set_shader_parameter("bunch", clampf(-_o.y * 0.12, -0.45, 0.45))
		m.set_shader_parameter("stir", stir)
		m.set_shader_parameter("clock", fmod(_t, 739.2))
	if _rain.visible:
		_wet.set_shader_parameter("clock", fmod(_t, 46.0))
		_wet.set_shader_parameter("since_on", _on)
		_wet.set_shader_parameter("since_off", 0.0 if water else _off)
		_wet.set_shader_parameter("head", head - Vector4(HEAD.x, HEAD.y, HEAD.z, 0.0))
