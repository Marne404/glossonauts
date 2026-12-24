extends "res://scripts/missions/mission_fx.gd"
## „Ζεσταίνομαι!“: Nikos fächelt sich mit einem Fächer Luft zu, schwitzt und pustet, um ihn flirrt warme Luft. Geht das Fenster auf
## (house_window.gd), zieht ein Luftzug mit Blättern herein; er steckt den Fächer in die Schürzentasche, dreht sich zum Fenster und genießt es.
## Ob es zieht, folgt immer dem Zustand des Fensters: Macht es jemand wieder zu, hört auch der Wind auf.

const RIBBON := preload("res://shaders/ribbon.gdshader")
const WINDOW := Vector3(-2.0, 1.9, 4.2)
## So lange genießt er es, bevor er sich wieder zu den Spielenden dreht (s)
const ENJOY := 14.0
const LEAVES := 26
## Der Luftzug vom Garten bis vor Nikos (Raumkoordinaten); das Ende geht ohne Knick in den Bogen um ihn über (_along)
const WAY := [Vector3(-2.1, 2.1, 5.4), Vector3(-2.0, 2.0, 4.3), Vector3(-1.75, 1.85, 3.1), Vector3(-1.15, 1.72, 1.9), Vector3(-0.3, 1.5, 0.95),
	Vector3(0.42, 1.36, 0.22), Vector3(0.88, 1.28, -0.26)]
const BLADES := 9

var _heat := 0.0                 # 1 = heiß, 0 = kühl
var _wind := 0.0
var _clock := 0.0                # Zeit, seit es zieht
var _cool := -1.0                # Zeit seit dem Öffnen (−1 = noch nicht)
var _joy := false                # fertig mit Genießen
var _was_open := true
var _leaf_t := 0.0
var _fan: Node3D
var _blades: Array[MeshInstance3D] = []
var _fan_open := 1.0
var _flap := 0.0
var _drops: CPUParticles3D
var _steam: CPUParticles3D
var _puffed := -1
var _air: ShaderMaterial
var _warm: ShaderMaterial
var _warm_at: Node3D
var _leaves: MultiMesh
var _leaf := []
var _curve := Curve3D.new()


func begin() -> void:
	_heat = 1.0
	_make_fan()
	_drops = _emitter(_drop_mesh(), 7, 1.0)
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_drops.emission_sphere_radius = 0.2
	_drops.direction = Vector3.UP
	_drops.spread = 65.0
	_drops.initial_velocity_min = 0.7
	_drops.initial_velocity_max = 1.15
	_drops.gravity = Vector3(0, -4.2, 0)
	_drops.particle_flag_align_y = true
	_drops.emitting = true
	var ball := SphereMesh.new()
	ball.radius = 0.042
	ball.height = 0.084
	ball.radial_segments = 12
	ball.rings = 6
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	white.albedo_color = Color(1, 1, 1, 0.55)
	ball.material = white
	_steam = _emitter(ball, 7, 0.9)
	_steam.one_shot = true
	_steam.explosiveness = 0.55
	_steam.spread = 12.0
	_steam.initial_velocity_min = 0.45
	_steam.initial_velocity_max = 0.7
	_steam.damping_min = 0.5
	_steam.damping_max = 0.7
	_steam.gravity = Vector3(0, 0.25, 0)
	# warme Luft: wellige, weiche Bänder, die um ihn aufsteigen
	_warm = _ribbon_mat(Color(1.0, 0.48, 0.18, 0.62), 0.085, 0.6)
	_warm_at = Node3D.new()
	add_child(_warm_at)
	var lines := []
	for i in 6:
		var a := TAU * (i + 0.3) / 6.0
		var pts := PackedVector3Array()
		for j in 25:
			var v := j / 24.0
			pts.append(Vector3(cos(a) * 0.44 + sin(v * 13.0 + i * 2.0) * 0.04, 0.45 + 1.25 * v, sin(a) * 0.44))
		lines.append([pts, fmod(i * 0.37, 1.0)])
	_ribbons(_warm_at, lines, _warm)
	# Luftzug: drei Bänder vom Fenster her, eines mit einem Kringel
	for p in WAY.size():
		var before: Vector3 = WAY[maxi(p - 1, 0)]
		var after: Vector3 = WAY[mini(p + 1, WAY.size() - 1)]
		_curve.add_point(WAY[p], (before - after) / 6.0, (after - before) / 6.0)
	_air = _ribbon_mat(Color(1, 1, 1, 0.7), 0.1, 0.6)
	lines = []
	for i in 4:
		var pts := PackedVector3Array()
		var total := _curve.get_baked_length() + 0.9
		for j in 121:
			var v := j / 120.0
			var p := _along(v * total)
			var out := Vector3([-0.3, 0.12, 0.34, -0.1][i], [0.12, -0.2, 0.2, 0.34][i], 0.0) * (0.75 + 0.35 * v)
			p += out + Vector3(0.0, sin(v * 7.0 + i * 1.7) * 0.07, 0.0)
			if i % 2 == 0:
				# Kringel: einmal rundherum
				var w := smoothstep(0.34 + 0.07 * i, 0.56 + 0.07 * i, v)
				p += Vector3(0.42, 0.0, -0.9) * 0.29 * sin(w * TAU) + Vector3(0, 0.29 * (1.0 - cos(w * TAU)), 0)
			pts.append(p)
		lines.append([pts, [0.0, 0.22, 0.47, 0.7][i]])
	_ribbons(self, lines, _air)
	_make_leaves()


func end() -> void:
	# der Fächer hängt an der Hand der Figur, alles andere an diesem Knoten
	if _fan != null and is_instance_valid(_fan):
		_fan.queue_free()
	_fan = null


func finish() -> void:
	_cool = 0.0
	quiet()


func _open() -> bool:
	return int(house.state[key]["window"]) == 1


func tick(delta: float) -> void:
	var fresh := _cool >= 0.0 and _open()
	if _cool >= 0.0:
		_cool += delta
		if fresh and not _was_open and _joy:
			# nach dem Schließen wieder aufgemacht: er genießt es noch einmal
			_joy = false
			quiet()
			if _cool > 1.4:
				_cool = 1.0
		_was_open = fresh
		_react(fresh)
	# Wind: ein Augenblick, bis die Flügel offen sind
	_wind = move_toward(_wind, 1.0 if fresh and _cool > 0.45 else 0.0, delta * (2.5 if fresh else 1.2))
	if _wind > 0.0:
		_clock += delta
	else:
		_clock = 0.0
	_air.set_shader_parameter("clock", _clock * 0.42)
	_air.set_shader_parameter("amount", _wind)
	_move_leaves(delta, fresh)
	_heat_look(delta)
	_fan_look(delta)


## Was er tut, wenn es kühl wird: aufhorchen, sich zum Fenster drehen, genießen, sich danach freuen.
func _react(fresh: bool) -> void:
	if _joy:
		return
	if _cool > ENJOY or not fresh:
		_joy = true
		quiet(false)
		turn_to(Vector3.INF)
		return
	if _cool > 0.25:
		turn_to(room.to_global(WINDOW))
	if _cool < 1.7:
		look_to(room.to_global(WINDOW))
	if _cool < 1.35:
		face_for({"eyes": "wide" if _cool < 0.9 else "happy", "mouth": "o" if _cool < 0.9 else "smile", "blush": 0.7, "sweat": 1.0 if _cool < 1.0 else 0.0}, 0.1)


func hands(_delta: float) -> bool:
	# nur fürs Auge: der Spielstand kennt danach gleich „joy“, zu sehen ist erst das Aufatmen
	if _cool >= 0.0 and not _joy:
		scout.mood = Scout.Mood.NORMAL if _cool < 1.3 else Scout.Mood.FRESH
	if not settled() or posture() != "stand":
		return false
	if _cool < 0.0:
		# der Fächer neben der Wange: schnell, beim Stirnwischen gemächlich, beim Pusten sinkt er
		var c := fmod(scout._mood_t, ScoutMoods.HOT_LOOP)
		var low := smoothstep(4.6, 5.0, c) * (1.0 - smoothstep(6.0, 6.4, c))
		scout.hand_goal[1] = {"pos": scout.body_point(Vector3(0.31, 0.98 - 0.12 * low, -0.27) + Vector3(-0.02, 0, 0.02) * sin(_flap)), "w": 1.0, "open": false}
	elif _cool < 1.35 and _fan != null:
		# zusammengeklappt in die Schürzentasche
		var w := smoothstep(0.35, 0.75, _cool)
		scout.hand_goal[1] = {"pos": scout.body_point(Vector3(0.31, 0.98, -0.27).lerp(Vector3(0.03, 0.86, -0.31), w)), "w": 1.0, "open": false}
	return true


# ---------------------------------------------------------------- Hitze

func _heat_look(delta: float) -> void:
	_heat = move_toward(_heat, 1.0 if _cool < 0.0 else (1.0 if _cool < 0.8 else 0.0), delta * 1.8)
	var on := settled() and posture() == "stand"
	_warm_at.global_position = (npc["node"] as Node3D).global_position
	_warm.set_shader_parameter("clock", t * 0.34 + 1.0)
	_warm.set_shader_parameter("amount", _heat)
	_drops.global_position = body_point(Vector3(0, 1.42, 0), "head")
	_drops.emitting = _heat > 0.9 and on
	# beim Durchatmen pustet er ein Wölkchen aus
	var n := int(scout._mood_t / ScoutMoods.HOT_LOOP)
	if _cool < 0.0 and on and scout.mood == Scout.Mood.HOT and n != _puffed and fmod(scout._mood_t, ScoutMoods.HOT_LOOP) > 5.05:
		_puffed = n
		var mouth := body_point(Vector3(0, 1.12, -0.36), "head")
		_steam.global_position = mouth
		_steam.direction = (mouth - body_point(Vector3(0, 1.16, 0), "head")).normalized()
		_steam.restart()


func _emitter(mesh: Mesh, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.scale_amount_min = 1.0
	p.scale_amount_max = 1.6
	var c := Curve.new()
	c.add_point(Vector2(0, 0.2)); c.add_point(Vector2(0.2, 1)); c.add_point(Vector2(0.7, 1)); c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	add_child(p)
	return p


static func _drop_mesh() -> Mesh:
	var m := Mesh3.lathe([Vector2(0.0, -0.026), Vector2(0.013, -0.022), Vector2(0.0195, -0.011), Vector2(0.017, 0.002), Vector2(0.009, 0.018), Vector2(0.0, 0.034)], 10)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.76, 1.0)
	mat.roughness = 0.15
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.6, 0.95)
	mat.emission_energy_multiplier = 0.35
	m.surface_set_material(0, mat)
	return m


# ---------------------------------------------------------------- Fächer

## Neun Blätter an einem Punkt; −y der Hand = weg vom Arm. Aufgeklappt ein Halbkreis, zugeklappt ein schmaler Stab.
func _make_fan() -> void:
	_fan = Node3D.new()
	(scout._arms[1][2] as Node3D).add_child(_fan)
	_fan.position = Vector3(0, -0.055, -0.02)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# ein Blatt: Holzstab unten, bunter Bogen mit hellem Rand (in der Ebene x-y, nach +y)
	var half := PI * 0.86 / BLADES * 0.56
	var rings := [[0.0, 0], [0.085, 0], [0.085, 1], [0.2, 1], [0.2, 2], [0.232, 2]]
	var cols := [Color(0.72, 0.5, 0.32), Color(0.93, 0.33, 0.3), Color(1.0, 0.93, 0.8)]
	for face in [1.0, -1.0]:
		for i in range(0, rings.size(), 2):
			st.set_color(cols[rings[i][1]])
			st.set_normal(Vector3(0, 0, face))
			var q := []
			for r in [rings[i][0], rings[i + 1][0]]:
				var wide: float = r * tan(half) if i > 0 else 0.007
				q.append(Vector3(-wide, r, 0.0015 * face))
				q.append(Vector3(wide, r, 0.0015 * face))
			for n in ([0, 2, 1, 1, 2, 3] if face > 0.0 else [0, 1, 2, 1, 3, 2]):
				st.add_vertex(q[n])
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mesh.surface_set_material(0, mat)
	for i in BLADES:
		var b := MeshInstance3D.new()
		b.mesh = mesh
		_fan.add_child(b)
		_blades.append(b)


func _fan_look(delta: float) -> void:
	if _fan == null:
		return
	var c := fmod(scout._mood_t, ScoutMoods.HOT_LOOP)
	var speed := 14.0 if c < 2.9 else (7.0 if c < 4.6 else 3.0)
	if _cool < 0.0:
		_flap += delta * speed
	_fan_open = move_toward(_fan_open, 0.0 if _cool > 0.2 else 1.0, delta * 4.0)
	var o := smoothstep(0.0, 1.0, _fan_open)
	for i in BLADES:
		var a := (i / (BLADES - 1.0) - 0.5) * PI * 0.86
		# Falten: jedes zweite Blatt steht etwas schräg
		_blades[i].basis = Basis(Vector3(0, 0, 1), -a * o) * Basis(Vector3.UP, (0.3 if i % 2 else -0.3) * o)
		_blades[i].position.z = (i - BLADES * 0.5) * 0.0016
	# Richtung: neben dem Kopf nach oben, die Fläche zur Wange; zum Einstecken nach unten in die Tasche
	var chest := scout.chest.global_basis.orthonormalized()
	var beat := sin(_flap) * 0.5
	var up := Basis.from_euler(Vector3(0.1, 0.75 + beat, -0.32))
	var down := Basis.from_euler(Vector3(-0.12, 0.0, PI))
	var w := smoothstep(0.3, 0.75, _cool)
	_fan.global_basis = chest * Basis(up.get_rotation_quaternion().slerp(down.get_rotation_quaternion(), w))
	if _cool > 0.8:
		# gleitet in die Tasche
		var gone := smoothstep(0.8, 1.12, _cool)
		_fan.position = Vector3(0, -0.055, -0.02)
		_fan.global_position += chest * Vector3(0, -0.1 * gone, 0.05 * gone)
		_fan.scale = Vector3(1, 1.0 - 0.75 * gone, 1)
		if gone >= 1.0:
			end()


# ---------------------------------------------------------------- Luftzug

func _ribbon_mat(c: Color, width: float, piece: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = RIBBON
	m.set_shader_parameter("tint", c)
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("piece", piece)
	m.set_shader_parameter("amount", 0.0)
	return m


## Mehrere Bänder als ein Mesh: lines = [[Punkte, Verzögerung], …]
static func _ribbons(parent: Node3D, lines: Array, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := 0
	for l in lines:
		var p: PackedVector3Array = l[0]
		for j in p.size():
			st.set_color(Color(l[1], 0, 0))
			st.set_normal((p[mini(j + 1, p.size() - 1)] - p[maxi(j - 1, 0)]).normalized())
			for y in 3:
				st.set_uv(Vector2(j / float(p.size() - 1), y * 0.5))
				st.add_vertex(p[j])
			if j > 0:
				for y in 2:
					var a := first + (j - 1) * 3 + y
					for n in [a, a + 3, a + 1, a + 1, a + 3, a + 4]:
						st.add_index(n)
		first += p.size() * 3
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.extra_cull_margin = 0.2
	parent.add_child(m)


## Punkt auf dem Weg nach d Metern; hinter dem Ende geht es im Bogen um Nikos weiter.
func _along(d: float) -> Vector3:
	var l := _curve.get_baked_length()
	if d <= l:
		return _curve.sample_baked(d, true)
	var a := (d - l) / 0.72
	var mid: Vector3 = house.POSES[key]["stand"][0]
	var from: Vector3 = WAY[-1] - mid
	from.y = 0.0
	return mid + from.rotated(Vector3.UP, a) + Vector3(0, WAY[-1].y - 0.12 * a, 0)


## Blätter und Blüten: ein MultiMesh, die Bewegung wird gerechnet (Weg vom Fenster, um Nikos herum, trudeln, liegen bleiben).
func _make_leaves() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		for j in 3:
			var v := i / 9.0
			var x := (j - 1) * 0.5 * sin(PI * pow(lerpf(0.04, 0.985, v), 0.8))
			st.set_color(Color.WHITE if j != 1 else Color(0.86, 0.86, 0.86))
			st.set_uv(Vector2(j * 0.5, v))
			st.add_vertex(Vector3(x, absf(x) * 0.45 - 0.3 * (v - 0.5) * (v - 0.5), v * 1.25 - 0.62))
	for i in 9:
		for j in 2:
			var a := i * 3 + j
			for n in [a, a + 3, a + 1, a + 1, a + 3, a + 4]:
				st.add_index(n)
	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.8
	mesh.surface_set_material(0, mat)
	_leaves = MultiMesh.new()
	_leaves.transform_format = MultiMesh.TRANSFORM_3D
	_leaves.use_colors = true
	_leaves.mesh = mesh
	_leaves.instance_count = LEAVES
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var colors := [Color(0.5, 0.78, 0.3), Color(1.0, 0.62, 0.74), Color(0.66, 0.85, 0.36), Color(1.0, 0.8, 0.86), Color(0.36, 0.66, 0.3)]
	for i in LEAVES:
		_leaves.set_instance_color(i, colors[i % colors.size()])
		_leaves.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -1, 0)))
		# die ersten kommen als Schwall, die übrigen nach und nach
		var a := rng.randf() * TAU
		_leaf.append({"wait": 0.35 + i * 0.1 if i < 12 else 1.9 + (i - 12) * 0.45, "d": -1.0, "speed": rng.randf_range(2.3, 3.1), "a": a,
			"off": Vector3(rng.randf_range(-0.42, 0.42), rng.randf_range(-0.3, 0.4), rng.randf_range(-0.2, 0.2)),
			"far": rng.randf_range(0.5, 4.2), "size": rng.randf_range(0.075, 0.11), "spin": rng.randf_range(2.5, 5.0), "p": Vector3.ZERO, "v": Vector3.ZERO, "lie": 0.0})
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _leaves
	mi.custom_aabb = AABB(Vector3(-4, 0, -4), Vector3(8, 3, 10))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _move_leaves(delta: float, fresh: bool) -> void:
	if _cool < 0.0:
		return
	_leaf_t += delta
	var l := _curve.get_baked_length()
	for i in LEAVES:
		var f: Dictionary = _leaf[i]
		if f["d"] < 0.0:
			if not fresh:
				continue
			f["wait"] -= delta
			if f["wait"] > 0.0:
				continue
			f["d"] = 0.0
			f["lie"] = 0.0
		var size: float = f["size"]
		var turn: float = _leaf_t * f["spin"] + f["a"]
		var b := Basis.from_euler(Vector3(turn, turn * 0.6 + f["a"], sin(turn * 0.7)))
		if f["lie"] > 0.0:
			# liegt auf dem Teppich, am Ende wird es kleiner und fliegt später wieder herein
			f["lie"] += delta
			var out := smoothstep(3.0, 3.6, f["lie"])
			b = f["b"].slerp(Basis(Vector3.UP, f["a"]), minf(f["lie"] * 5.0, 1.0))
			size *= 1.0 - 0.999 * out
			if out >= 1.0:
				f["d"] = -1.0
				f["wait"] = 0.3 + fmod(f["a"] * 3.0, 2.5)
		elif f["d"] < l + f["far"]:
			f["d"] += f["speed"] * delta * lerpf(1.0, 0.62, smoothstep(l * 0.7, l + 0.6, f["d"]))
			var u := clampf(f["d"] / l, 0.0, 1.0)
			var p: Vector3 = _along(f["d"]) + f["off"] * (0.6 + 0.4 * sin(f["d"] * 1.8 + f["a"])) + Vector3(0, 0.09 * sin(f["d"] * 3.1 + f["a"]), 0)
			f["v"] = (p - f["p"]) / maxf(delta, 0.001) if f["d"] > 0.3 else Vector3.ZERO
			f["p"] = p
			size *= smoothstep(0.0, 0.12, u) * lerpf(0.7, 1.0, u)
		else:
			# der Wind lässt es los: es trudelt zu Boden
			var v: Vector3 = f["v"]
			v = v.lerp(Vector3(sin(turn * 0.9) * 0.45, -0.5, cos(turn * 0.9) * 0.3), 1.0 - exp(-2.6 * delta))
			f["v"] = v
			var p: Vector3 = (f["p"] as Vector3) + v * delta
			# nicht auf Sofa und Tisch, sondern vor ihn auf den Boden
			p = p.lerp(Vector3(maxf(p.x, -0.42), p.y, minf(p.z, 0.2)), 1.0 - exp(-4.0 * delta))
			if p.y < 0.035:
				p.y = 0.035
				f["lie"] = 0.001
				f["b"] = b.orthonormalized()
			f["p"] = p
		_leaves.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * size), f["p"]))
