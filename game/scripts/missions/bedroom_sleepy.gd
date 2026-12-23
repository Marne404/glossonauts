extends "res://scripts/missions/mission_fx.gd"
## Νυστάζω! Ελένη gähnt, freut sich über den Schlafanzug und zieht ihn im Stoffwirbel an (bedroom_outfit.gd). Klick, das Licht geht aus:
## Mondlicht. Sie schlägt die Decke zurück, legt sich hin, zieht die Decke bis ans Kinn und schläft.
##
## Die Decke ist ein Gitter mit eigenem Shader (shaders/duvet.gdshader), es ersetzt für diesen Auftrag die Decke des Bettmodells.
## Fürs Mondlicht werden die beiden Fülllichter des Zimmers blau, neue Lichter gibt es nicht.

const Outfit := preload("res://scripts/missions/bedroom_outfit.gd")

const MOON := Color(0.42, 0.6, 1.0)
const DAY := Color(1.0, 0.95, 0.86)
## Helligkeit der Fülllichter in der Nacht (am Fenster, am Bett)
const MOON_LIGHT := [0.8, 0.62]
## Decke: zurückschlagen und hochziehen (s), oberer Saum zugedeckt und zurückgeschlagen (wie im Shader)
const FOLD_TIME := 0.6
const PULL_TIME := 1.15
const HEM := 2.92
const HEM_BACK := 1.93
## So weit ist das Hinlegen, wenn sie nach der Decke greift
const PULL_AT := 1.3
const TIRED_LOOP := 9.0

var outfit: Outfit
var _duvet: MeshInstance3D
var _duvet_mat: ShaderMaterial
var _fold := 0.0          # 1 = zurückgeschlagen
var _body := 0.0
var _folding := false
var _pull_t := -1.0       # Zeit seit dem Griff nach der Decke
var _night := 0.0
var _lamp_t := -1.0
var _cold := false        # der Schirm glimmt nicht mehr
var _patch: MeshInstance3D
var _patch_mat: StandardMaterial3D
var _dust: CPUParticles3D
var _awake := false
var _seen_t := -1.0
var _nod := -1
var _zs: Array[Node3D] = []
var _sleep_t := 0.0


func begin() -> void:
	outfit = Outfit.make(self)
	# ihre Tageskleidung liegt nachher gefaltet am Fußende
	outfit.old_to = room.to_global(Vector3(-1.72, 0.43, 1.92))
	_make_zs()
	_duvet = MeshInstance3D.new()
	_duvet.mesh = _grid(56, 58)
	_duvet_mat = ShaderMaterial.new()
	_duvet_mat.shader = preload("res://shaders/duvet.gdshader")
	_duvet.material_override = _duvet_mat
	_duvet.custom_aabb = AABB(Vector3(-2.4, 0, 1.3), Vector3(3.0, 1.3, 2.0))
	_duvet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_duvet)
	_moon_patch()
	_star_dust()
	_night = 1.0 if int(house.state["bedroom"]["lamp"]) == 0 else 0.0
	_bed()


func step_done(i: int, _who: int, _item: String) -> void:
	match i:
		0:
			if t > 0.3:
				_seen_t = 0.0
				scout.bubble("sparkle", 1.2, 0.6, 0.9)
		1:
			outfit.ensure()
		2:
			if t > 0.3:
				_lamp_t = 0.0


func tick(delta: float) -> void:
	outfit.tick(delta)
	_sleepy(delta)
	_bed()
	_cover(delta)
	_light(delta)
	_dream(delta)


# ---------------------------------------------------------------- müde

func _sleepy(delta: float) -> void:
	var tired: bool = scout._mood_last == Scout.Mood.TIRED and posture() == "stand"
	if not _awake and settled() and tired:
		# zuerst gähnen, dann einnicken: so versteht man den Wunsch sofort
		_awake = true
		scout._mood_t = maxf(scout._mood_t, 4.45)
	if outfit.playing and tired:
		scout._mood_t = 4.3
		return
	if _seen_t >= 0.0:
		# oh, der Schlafanzug! Sie sieht ihm nach
		_seen_t += delta
		var pj := _clothes()
		if _seen_t < 1.7 and pj != Vector3.INF:
			look_to(pj, 0.1)
			face_for({"eyes": "sclera", "lid": 0.25, "mouth": "grin", "brow_r": 0.6, "brow_a": 0.0, "blush": 0.5}, 0.1)
			if tired:
				scout._mood_t = 3.9
		else:
			_seen_t = -1.0
	if _lamp_t >= 0.0:
		_lamp_t += delta
		if posture() == "stand" and moving() == "":
			if _lamp_t < 0.7:
				look_to(room.to_global(Vector3(0.94, 1.0, 3.6)), 0.1)
			elif _lamp_t < 2.6:
				# der Mond scheint herein
				look_to(room.to_global(Vector3(-3.9, 1.9, -1.8)), 0.1, 0.8)
				face_for({"eyes": "sclera", "lid": 0.4, "mouth": "smile", "brow_r": 0.3, "brow_a": -0.3, "blush": 0.4}, 0.1)
		if _lamp_t < 2.6 and tired:
			scout._mood_t = 4.0
	# beim Einnicken ein kleines Z
	var n := int(scout._mood_t / TIRED_LOOP)
	if tired and settled() and fmod(scout._mood_t, TIRED_LOOP) > 2.0 and n != _nod:
		_nod = n
		if fmod(scout._mood_t, TIRED_LOOP) < 3.0:
			scout.bubble("zzz", 1.5, 0.6, 0.6)


func _clothes() -> Vector3:
	for uid in k.items:
		if k.items[uid]["id"] == "pitzames":
			return (k.items[uid]["node"] as Node3D).global_position
	return Vector3.INF


# ---------------------------------------------------------------- Bett und Decke

## Die Decke des Modells macht unserer Platz (die weiße Matratze darunter bleibt).
func _bed() -> void:
	var on := int(house.state["bedroom"]["bed"]) & 1 != 0
	_duvet.visible = on
	for part in room._parts["cover"]:
		(part as Node3D).visible = false


func _cover(delta: float) -> void:
	var motion = npc["motion"]
	var to_bed: bool = npc["at"] == "bed_lie"
	var move := moving()
	var lying: bool = posture() == "lie" and move == "" or move == "lie_down"
	var open := false
	if to_bed:
		var near := (npc["node"] as Node3D).position.distance_to(Vector3(0.56, 0, 2.55)) < 0.8
		open = move == "walk" and near or move == "sit_down" or posture() == "sit" and move == "" or move == "lie_down" and motion.move_t < PULL_AT
	else:
		open = posture() != "stand"
	if posture() == "lie" and move == "" and to_bed and _pull_t < 0.0:
		# war schon im Bett (gerade erst dazugekommen)
		_pull_t = 99.0
		_fold = 0.0
		_body = 1.0
	if open and not _folding:
		_folding = true
		_pull_t = -1.0
		k.sfx.play("throw", room.to_global(Vector3(-0.3, 0.5, 2.4)))
	elif not open and _folding:
		_folding = false
		if lying:
			_pull_t = 0.0
			k.sfx.play("throw", room.to_global(Vector3(-0.3, 0.5, 2.4)))
	if _pull_t >= 0.0:
		_pull_t += delta
	_fold = move_toward(_fold, 1.0 if open else 0.0, delta / (FOLD_TIME if open else PULL_TIME))
	_body = move_toward(_body, 1.0 if lying or posture() != "stand" else 0.0, delta * 4.0)
	_duvet_mat.set_shader_parameter("fold", _fold_now())
	_duvet_mat.set_shader_parameter("body", _body)
	var asleep: bool = scout.mood == Scout.Mood.ASLEEP
	_duvet_mat.set_shader_parameter("breath", sin(scout._t * 1.35) * 0.028 if asleep else 0.0)
	if _pull_t >= 0.0 and _pull_t < 2.7:
		# noch wach: zieht die Decke hoch, kuschelt sich ein, dann fallen die Augen zu
		var shut := smoothstep(1.3, 2.4, _pull_t)
		face_for({"eyes": "sclera" if shut < 0.9 else "closed", "lid": 0.55 + 0.45 * shut, "mouth": "smile", "blush": 0.6, "brow_a": 0.0, "brow_r": 0.2}, 0.1)


func _fold_now() -> float:
	return smoothstep(0.0, 1.0, _fold)


func hands(_delta: float) -> bool:
	if outfit.hands():
		return true
	if _folding and posture() == "stand":
		# im Ankommen mit der rechten Hand die Decke zurückschlagen
		var at := Vector3(0.12, 0.52, clampf(lerpf(HEM, HEM_BACK, _fold_now()), 2.2, 2.9))
		hand(1, room.to_global(at), smoothstep(0.0, 0.2, _fold) * (1.0 - smoothstep(0.75, 1.0, _fold)))
		return true
	if _pull_t < 0.0:
		return false
	# beide Hände am Saum: hochziehen, danach liegen sie darauf
	var w := smoothstep(0.0, 0.3, _pull_t)
	var z := maxf(lerpf(HEM, HEM_BACK, _fold_now()) - 0.13, 2.68)
	for i in 2:
		var p := Vector3(-0.42 if i == 0 else -0.15, 1.0, z)
		hand(i, room.to_global(p), w)
	return true


## Gitter für den Shader: nur UV zählt, die Orte rechnet er selbst aus.
static func _grid(cols: int, rows: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in rows + 1:
		for i in cols + 1:
			var u := Vector2(i / float(cols) * 2.0 - 1.0, j / float(rows))
			uvs.append(u)
			verts.append(Vector3(u.x, 0.4, u.y))
			norms.append(Vector3.UP)
			if i < cols and j < rows:
				var a := j * (cols + 1) + i
				idx.append_array([a, a + 1, a + cols + 1, a + 1, a + cols + 2, a + cols + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# ---------------------------------------------------------------- Nacht

func _light(delta: float) -> void:
	var dark := int(house.state["bedroom"]["lamp"]) == 0
	_night = move_toward(_night, 1.0 if dark else 0.0, delta * (0.9 if dark else 3.0))
	# erst wird es dunkel, dann kommt der Mond
	var w := smoothstep(0.25, 1.0, _night)
	for i in 2:
		var l: OmniLight3D = room._fills[i]
		l.light_color = DAY.lerp(MOON, smoothstep(0.2, 0.35, _night))
		if dark and _night > 0.42:
			l.light_energy = maxf(MOON_LIGHT[i] * w, 0.0)
	_patch.visible = w > 0.01
	_patch_mat.albedo_color = Color(0.5, 0.68, 1.0) * (0.5 * w)
	_dust.emitting = dark
	_dust.visible = w > 0.01
	_duvet_mat.set_shader_parameter("moon", w)
	if dark and _night < 0.5:
		# der Schirm glimmt nach
		for mat in room._parts["shade2"]:
			(mat as BaseMaterial3D).emission_energy_multiplier = 1.2 * pow(1.0 - _night / 0.5, 2.0)
	elif dark and not _cold:
		for mat in room._parts["shade2"]:
			(mat as BaseMaterial3D).emission_energy_multiplier = 0.0
	_cold = dark and _night >= 0.5


## Mondlicht vom Fenster auf dem Boden: vier Scheiben mit weichem Rand, schräg gezogen
func _moon_patch() -> void:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) / n, (y + 0.5) / n)
			var v := 1.0
			for q in [p.x, p.y]:
				v *= smoothstep(0.03, 0.16, q) * (1.0 - smoothstep(0.84, 0.97, q)) * smoothstep(0.015, 0.05, absf(q - 0.5))
			img.set_pixel(x, y, Color(v, v, v))
	_patch_mat = StandardMaterial3D.new()
	_patch_mat.albedo_texture = ImageTexture.create_from_image(img)
	_patch_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_patch_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_patch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_patch_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_patch = MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE
	quad.material = _patch_mat
	_patch.mesh = quad
	_patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_patch.transform = Transform3D(Basis(Vector3(1.75, 0, 0.75), Vector3.UP, Vector3(-0.45, 0, 1.15)), Vector3(-0.2, 0.045, 0.35))
	_patch.visible = false
	add_child(_patch)


## Ein paar Lichtstäubchen, die im Mondlicht über dem Bett schweben
func _star_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.mesh = Outfit.star_mesh(0.014, Color(0.8, 0.88, 1.0))
	_dust.amount = 12
	_dust.lifetime = 6.0
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(1.2, 0.45, 1.1)
	_dust.direction = Vector3.UP
	_dust.spread = 60.0
	_dust.initial_velocity_min = 0.02
	_dust.initial_velocity_max = 0.07
	_dust.gravity = Vector3.ZERO
	var c := Curve.new()
	for p in [Vector2(0, 0), Vector2(0.25, 1), Vector2(0.4, 0.5), Vector2(0.6, 1), Vector2(1, 0)]:
		c.add_point(p)
	_dust.scale_amount_curve = c
	_dust.position = Vector3(-0.6, 1.25, 2.3)
	_dust.emitting = false
	_dust.visible = false
	add_child(_dust)


## Drei weiche, helle Z steigen nacheinander vom Kopf auf (die kleinen dunklen der Figur sieht man nachts kaum).
func _make_zs() -> void:
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.8, 0.9, 1.0)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var rim := glow.duplicate() as StandardMaterial3D
	rim.albedo_color = Color(0.2, 0.26, 0.5)
	var up := [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK]
	var pts := [Vector3(-0.05, 0.05, 0), Vector3(0.05, 0.05, 0), Vector3(-0.05, -0.05, 0), Vector3(0.05, -0.05, 0)]
	var front := _strokes(pts, 0.013, up, 0.012)
	var back := _strokes(pts, 0.023, up, -0.004)
	for i in 3:
		var n := Node3D.new()
		for pair in [[front, glow], [back, rim]]:
			var mi := MeshInstance3D.new()
			mi.mesh = pair[0]
			mi.material_override = pair[1]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(mi)
		n.visible = false
		add_child(n)
		_zs.append(n)


## Drei gerade Striche zu einem Mesh
func _strokes(pts: Array, r: float, up: Array, z: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	for i in 3:
		st.append_from(Mesh3.tube([pts[i] + Vector3(0, 0, z), pts[i + 1] + Vector3(0, 0, z)], r, 8, up.slice(0, 2), 0.35), 0, Transform3D())
	return st.commit()


func _dream(delta: float) -> void:
	var asleep: bool = scout.mood == Scout.Mood.ASLEEP and (_pull_t > 2.4 or _pull_t < 0.0)
	_sleep_t = _sleep_t + delta if asleep else 0.0
	if scout._mood_last == Scout.Mood.ASLEEP:
		# die eigenen Z der Figur bleiben aus
		scout._mood_st["z"] = int((scout._mood_t + minf(delta, 0.05) - 0.9) / ScoutMoods.ZZZ_EVERY)
	var cam := get_viewport().get_camera_3d()
	for i in 3:
		var n := _zs[i]
		var p := _sleep_t / 3.6 - i / 3.0
		n.visible = asleep and p > 0.0 and cam != null
		if not n.visible:
			continue
		var u := fposmod(p, 1.0)
		var right := cam.global_basis.x
		n.global_position = body_point(Vector3(0, 1.62, 0), "head") + Vector3(0, 0.04 + 0.4 * u, 0) + right * (0.12 + 0.42 * u + 0.035 * sin(u * 9.0 + i))
		var k := smoothstep(0.0, 0.16, u) * (1.0 - smoothstep(0.78, 1.0, u)) * (0.6 + 0.65 * u)
		n.global_basis = cam.global_basis.orthonormalized() * Basis(Vector3.BACK, 0.16 * sin(u * 7.0 + i * 2.0)) * Basis.from_scale(Vector3.ONE * maxf(k, 0.001))


func end() -> void:
	outfit.end()
	for i in 2:
		var l: OmniLight3D = room._fills[i]
		l.light_color = DAY
		if int(house.state["bedroom"]["lamp"]) == 0:
			l.light_energy = 0.0
	room.show_state("bed", int(house.state["bedroom"]["bed"]), true)
