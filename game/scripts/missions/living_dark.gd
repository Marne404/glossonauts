extends "res://scripts/missions/mission_fx.gd"
## «Είναι σκοτεινά εδώ!» Im Dunkeln glimmt der Lichtschalter, und etwas Blasses flattert durchs Zimmer, immer wieder zum Schalter hin.
## Die Figur schaut ihm ängstlich nach und zeigt zaghaft dorthin. Licht an: Schreck, Aufatmen, Winken – und das Gespenst war nur ein
## Schmetterling: Er kreist um die Lampe und setzt sich der Figur auf den Kopf.
## Die Dunkelheit selbst (Mond, blaues Restlicht, Lampe) machen house.gd (_night) und room.gd (_lights), auch ohne diesen Auftrag.

const SWITCH := Vector3(0.75, 1.25, -3.97)
const LAMP := Vector3(-1.3, 2.36, -0.6)
## Rundflug im Dunkeln: [Ort, so lange bleibt er dort (s)]
const ROUND := [[Vector3(-0.5, 1.62, -1.35), 1.6], [Vector3(0.45, 1.85, -2.5), 0.3], [Vector3(0.78, 1.5, -3.72), 3.6], [Vector3(0.1, 1.95, -2.6), 0.3]]
## Nach dem Licht: so lange an der Lampe, dann auf dem Kopf
const AT_LAMP := 6.5
const ON_HEAD := 9.0

var _lit := true
var _lit_t := 99.0       # Zeit seit dem letzten Umschalten
var _cue := 99           # nächster Teil der Reaktion auf das Licht
var _halo: MeshInstance3D
var _halo_mat: StandardMaterial3D
var _halo_w := 0.0
var _fly: Node3D
var _fly_mat: StandardMaterial3D
var _wings: Array[Node3D] = []
var _fly_v := Vector3.ZERO
var _flap := 0.0
var _rest := 0.0         # 0 = fliegt, 1 = sitzt
var _stop := 0
var _stop_t := 0.0
var _point := 0.0


func begin() -> void:
	_lit = _light()
	_build_halo()
	_build_fly()
	_fly.position = LAMP + Vector3(0.4, -0.2, 0.2) if _lit else Vector3(-1.9, 1.7, 1.6)
	_colour(0.0 if _lit else 1.0)


func _light() -> bool:
	return int(house.state["living"]["light"]) == 1


# ---------------------------------------------------------------- Ablauf

func tick(delta: float) -> void:
	_lit_t += delta
	if _light() != _lit:
		var was := _lit_t
		_lit = not _lit
		_lit_t = 0.0
		_stop = 0
		_stop_t = 0.0
		if _lit:
			# wer nur schnell hin und her schaltet, erschreckt niemanden mehr
			_cue = 0 if was > 1.0 else 3
		else:
			_cue = 99
			scout.stop_emote()
			if house.finished[key]:
				scout.react("flinch", Vector3.ZERO, true)
	_react()
	var night := 1.0 - smoothstep(0.0, 0.35, _lit_t) if _lit else smoothstep(0.0, 0.5, _lit_t)
	_halo_w = night
	_halo.visible = night > 0.01
	if _halo.visible:
		_halo_mat.albedo_color = Color(1.0, 0.7, 0.28, night * (0.36 + 0.14 * sin(t * 2.6)))
	_colour(night)
	_fly_on(delta)
	_look(delta)


## Gefeiert wird nach Schreck und Aufatmen, wenn er winkt
func party_delay() -> float:
	return 2.45 - _lit_t if _lit else 1.0


## Schreck, Aufatmen, Winken: nur im Stehen, sonst bleibt es beim Gesicht.
func _react() -> void:
	if _cue > 3:
		return
	if posture() != "stand" or not settled():
		return
	if _cue == 0:
		if _lit_t < 0.06:
			return
		face_for({"eyes": "squeeze", "mouth": "o"}, 0.24)
		scout.play_emote("gasp")
		_cue = 1
	elif _cue == 1 and _lit_t > 0.95:
		scout.play_emote("wipe")
		_cue = 2
	elif _cue == 2 and _lit_t > 2.45:
		_cue = 3
	elif _cue == 3:
		scout.stop_emote()
		scout.wave(1.9)
		_cue = 4


func _look(delta: float) -> void:
	var at := to_global(_fly.position)
	var point := 0.0
	if _lit:
		# der Schmetterling macht sich auf den Weg: hinschauen, sich freuen
		if _lit_t > 4.6 and (_rest > 0.5 or _stop == 1 or fmod(_lit_t, 6.0) < 2.2):
			# über ihr und auf dem Kopf: nach vorn oben schielen (sonst dreht sich der Kopf mit ihm im Kreis)
			var up := _stop == 1 and Vector2(at.x, at.z).distance_to(Vector2(scout.global_position.x, scout.global_position.z)) < 0.5
			look_to(at_scout(Vector3(0.05, 2.1, -0.7)) if up else at, 0.2, 0.9)
	else:
		if _stop == 2 and _lit_t > 1.5:
			_peek(to_global(SWITCH))
			point = smoothstep(0.5, 0.9, _stop_t) * (1.0 - smoothstep(2.7, 3.2, _stop_t))
		elif _stop != 0:
			_peek(at)
		elif _stop_t > 0.2 and k._player_pos(k.my_id).distance_to(scout.global_position) < 4.0:
			# Hilfe suchend zu dem, der gerade zusieht
			_peek(k._player_pos(k.my_id) + Vector3(0, 1.45, 0))
	_point = move_toward(_point, point if posture() == "stand" and settled() else 0.0, delta * 3.5)


## Verstohlener Blick: Der Kopf bleibt oben und dreht sich nur so weit, dass man das Gesicht noch sieht.
func _peek(at: Vector3) -> void:
	var to := scout.to_local(at)
	var a := clampf(atan2(to.x, -to.z), -0.75, 0.75)
	look_to(at_scout(Vector3(sin(a) * 1.5, 1.5, -cos(a) * 1.5)), 0.2, 0.95)


func hands(_delta: float) -> bool:
	# nach dem Auftrag wieder dunkel gemacht: Der Stand sagt „froh“, zu sehen ist die Angst
	if not _lit and house.finished[key] and posture() == "stand":
		scout.mood = Scout.Mood.SCARED
	if _point <= 0.01:
		return false
	var to := scout.to_local(to_global(SWITCH))
	var side := 1 if to.x >= 0.0 else 0
	var a := clampf(atan2(absf(to.x), -to.z), 0.0, 1.75)
	var m := 1.0 if side == 1 else -1.0
	var shake := sin(t * 31.0) * 0.006
	hand(side, body_point(Vector3(m * (0.205 + sin(a) * 0.36), 1.0 + shake, -cos(a) * 0.36)), smoothstep(0.0, 1.0, _point), true)
	return true


# ---------------------------------------------------------------- Schein um den Schalter

func _build_halo() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.albedo_texture = tex
	_halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1)
	_halo = MeshInstance3D.new()
	_halo.mesh = q
	_halo.material_override = _halo_mat
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.position = SWITCH + Vector3(0, 0, 0.012)
	add_child(_halo)


# ---------------------------------------------------------------- Schmetterling

func _build_fly() -> void:
	_fly = Node3D.new()
	_fly.scale = Vector3.ONE * 1.45
	add_child(_fly)
	_fly_mat = StandardMaterial3D.new()
	_fly_mat.vertex_color_use_as_albedo = true
	_fly_mat.vertex_color_is_srgb = true
	_fly_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_fly_mat.roughness = 0.8
	_fly_mat.emission_enabled = true
	var wing := _wing_mesh()
	for i in 2:
		var pivot := Node3D.new()
		pivot.scale.x = 1.0 if i == 1 else -1.0
		_fly.add_child(pivot)
		var mi := MeshInstance3D.new()
		mi.mesh = wing
		mi.material_override = _fly_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)
		_wings.append(pivot)
	var body := MeshInstance3D.new()
	body.mesh = Mesh3.capsule(0.008, 0.006, 0.05, 10)
	body.rotation.x = PI / 2.0
	body.material_override = Items.mat(Color(0.24, 0.16, 0.14))
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fly.add_child(body)


## Ein Flügel (rechts, flach in der xz-Ebene): vorn groß, hinten klein, orange mit dunklem Rand und hellen Tupfen.
static func _wing_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var n := 14
	# [Mitte, Halbachsen, Drehung]
	for lobe in [[Vector2(0.062, -0.034), Vector2(0.062, 0.042), -0.5], [Vector2(0.046, 0.032), Vector2(0.043, 0.032), 0.55]]:
		var rings := [[0.0, Color("ffc23c")], [0.55, Color("ff9a2e")], [0.8, Color("f0701f")], [0.81, Color("4a2a26")], [1.0, Color("3a211f")]]
		for r in rings.size() - 1:
			for i in n:
				var p := []
				for q in [[r, i], [r + 1, i], [r + 1, i + 1], [r, i + 1]]:
					var a: float = TAU * q[1] / n
					var v: Vector2 = lobe[0] + (Vector2(cos(a), sin(a)) * (lobe[1] as Vector2) * float(rings[q[0]][0])).rotated(lobe[2])
					p.append([Vector3(maxf(v.x, 0.002), 0.0, v.y), rings[q[0]][1]])
				for c in [0, 1, 2, 0, 2, 3]:
					st.set_color(p[c][1])
					st.add_vertex(p[c][0])
	for d in [Vector2(0.108, -0.062), Vector2(0.092, -0.079), Vector2(0.116, -0.042), Vector2(0.08, 0.052)]:
		for i in 6:
			st.set_color(Color("fff3d6"))
			st.add_vertex(Vector3(d.x, 0.001, d.y))
			for j in 2:
				var a := TAU * (i + j) / 6.0
				st.set_color(Color("fff3d6"))
				st.add_vertex(Vector3(d.x + cos(a) * 0.0055, 0.001, d.y + sin(a) * 0.0055))
	return st.commit()


## Im Dunkeln blass und geheimnisvoll, im Licht bunt.
func _colour(night: float) -> void:
	_fly_mat.emission = Color(0.55, 0.72, 1.0).lerp(Color(1.0, 0.55, 0.2), 1.0 - night)
	_fly_mat.emission_energy_multiplier = lerpf(0.12, 0.5, night)


func _fly_on(delta: float) -> void:
	_stop_t += delta
	var goal := Vector3.ZERO
	var sit := false
	if _lit:
		if _stop == 0:
			var a := _stop_t * 2.3
			goal = LAMP + Vector3(cos(a) * 0.5, -0.12 + 0.16 * sin(_stop_t * 3.1), sin(a) * 0.5)
			if _stop_t > AT_LAMP and posture() == "stand" and settled() and scout.emote_playing() == "":
				_stop = 1
				_stop_t = 0.0
		else:
			goal = to_local(body_point(Vector3(0.03, 1.585, -0.09), "head"))
			sit = _fly.position.distance_to(goal) < 0.16 or _rest > 0.0
			if _stop_t > ON_HEAD or posture() != "stand" or moving() != "":
				_stop = 0
				_stop_t = 0.0
				sit = false
	else:
		goal = ROUND[_stop][0] + Vector3(sin(t * 1.9) * 0.1, sin(t * 2.7) * 0.07, cos(t * 2.3) * 0.06)
		var near := _fly.position.distance_to(ROUND[_stop][0]) < 0.35
		if not near and _stop_t < 6.0:
			_stop_t = minf(_stop_t, 0.0)
		elif _stop_t > float(ROUND[_stop][1]):
			_stop = (_stop + 1) % ROUND.size()
			_stop_t = 0.0
	_rest = move_toward(_rest, 1.0 if sit else 0.0, delta * 4.0)
	# weich ans Ziel, nie schneller als ein Schmetterling
	var want := (goal - _fly.position) * 2.6
	_fly_v = _fly_v.lerp(want.limit_length(1.25), 1.0 - exp(-5.0 * delta))
	_fly.position += _fly_v * delta
	if _rest > 0.0:
		_fly.position = _fly.position.lerp(goal, _rest)
	var pace := Vector2(_fly_v.x, _fly_v.z).length()
	if _rest > 0.5:
		var away := scout.global_rotation.y
		_fly.global_rotation = Vector3(0.15, lerp_angle(_fly.global_rotation.y, away + 0.5, 1.0 - exp(-5.0 * delta)), 0.0)
	elif pace > 0.08:
		var yaw := atan2(-_fly_v.x, -_fly_v.z)
		_fly.rotation = Vector3(0.35, lerp_angle(_fly.rotation.y, yaw, 1.0 - exp(-6.0 * delta)), 0.0)
	# flattern, zwischendurch kurz gleiten; im Sitzen langsam auf und zu
	_flap += delta * lerpf(21.0 if sin(t * 1.7) > -0.6 else 9.0, 2.6, _rest)
	var open := lerpf(0.25 + 0.95 * sin(_flap), 0.75 + 0.5 * sin(_flap), _rest)
	for i in 2:
		_wings[i].rotation.z = open * (1.0 if i == 1 else -1.0)
	_fly.get_child(0).position.y = 0.0
