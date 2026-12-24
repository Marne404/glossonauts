extends "res://scripts/missions/mission_fx.gd"
## «Θέλω να κοιμηθώ στον καναπέ.» Νίκος ist hundemüde: gähnt, reibt sich die Augen (die Brille rutscht dabei hoch), nickt ein.
## Das Kissen fliegt aufs Sofa, plumpst, wird zweimal geklopft und bauscht sich auf; er zeigt, wie gern er darauf schlafen würde.
## Beim Hinlegen klopft er es selbst noch einmal, der Kopf sinkt wirklich ein (Kissen: living_nap_pillow.gdshader), er schiebt die
## Brille hoch, kuschelt sich an und schläft.
##
## Das Kissen hier ersetzt fürs Auge das fliegende Ding und das feste Kissen des Raums (_parts["cushion"]).

const Grip := preload("res://scripts/grip.gd")
const PILLOW := "res://assets/furniture/pillow_A.gltf"
const PILLOW_SHADER := preload("res://scripts/missions/living_nap_pillow.gdshader")
## Unterseite des Kissens auf dem Sofa (Raumkoordinaten) und Drehung
const REST := Vector3(-0.60, 0.44, 0.745)
const TURN := Vector3(0.06, PI / 2.0, 0.0)
## Größe des Modells in der Hand; aufgeschüttelt wird es breiter und dicker
const SIZE := 0.7385
const PUFF := Vector3(1.16, 1.42, 1.16)
const FLY := 0.52
const HEAD_R := 0.272
## Runde der Müdigkeit (scout_moods.gd, TIRED): 0.8 einnicken, 3.6 hochschrecken, 5.0 bis 7.6 gähnen; die Lücke danach gehört dem Augenreiben
const ROUND := ScoutMoods.TIRED_LOOP
const YAWN_AT := 4.6
const STARTLE_AT := 3.6
const RUB_AT := 7.55
const RUB_FOR := 1.9
## Klopfen: Sekunden nach der Landung
const PATS := [0.42, 0.74]
const DREAM_FOR := 2.5

static var _mesh: ArrayMesh
static var _tex: Texture2D

var pil: MeshInstance3D
var mat: ShaderMaterial
var feather: Mesh
var glasses: Node3D
var phase := "none"        # none, warm, fly, rest
var fly_t := 0.0
var from := Transform3D()
var land_t := -1.0
var who_put := 0
var pats := 0
var from_size := 1.0       # in der Hand ist es kleiner (holding.gd)
var puff := 0.0            # 0 = wie in der Hand, 1 = aufgeschüttelt
var sq := 0.0              # Stauchen und Nachfedern
var sq_v := 0.0
var taken := false
var primed := false
var look_t := 0.0
var dream_t := -1.0        # zeigt: Hände an die Wange, so möchte ich schlafen
var lie_t := -1.0
var loved := false
var head_down := false
var hand_down := false
var lift := 0.0            # Brille: 0 auf der Nase, 1 auf der Stirn
var lift_goal := 0.0


func begin() -> void:
	glasses = scout._extras["glasses"]
	pil = MeshInstance3D.new()
	pil.mesh = _pillow_mesh()
	mat = ShaderMaterial.new()
	mat.shader = PILLOW_SHADER
	mat.set_shader_parameter("tex", _tex)
	pil.material_override = mat
	add_child(pil)
	# einmal winzig im Sofa zeichnen, damit der Browser den Shader nicht erst bei der Landung übersetzt
	phase = "warm"
	pil.position = REST - Vector3(0, 0.2, 0)
	pil.scale = Vector3.ONE * 0.01
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 8
	s.rings = 4
	s.material = Items.mat(Color(1.0, 0.98, 0.93))
	feather = s


func step_done(i: int, who: int, _item: String) -> void:
	match i:
		0:
			taken = true
			look_t = 0.0
			_wake(STARTLE_AT)
		1:
			who_put = who
			if phase == "fly":
				return
			# kein Flug gesehen (später dazugekommen oder nicht im Raum): es liegt schon da
			phase = "rest"
			puff = 1.0
			land_t = 9.0
			pats = PATS.size()
		2:
			dream_t = -1.0
			if t > 0.5:
				face_for({"eyes": "happy", "mouth": "open", "open": 0.5, "brow_r": 0.4}, 1.1)


func tick(delta: float) -> void:
	_pillow(delta)
	_tired(delta)


# ---------------------------------------------------------------- Kissen

func _pillow(delta: float) -> void:
	(room._parts["cushion"] as Node3D).visible = false
	var uid := _flying()
	if uid and phase in ["none", "warm"] and given("maxilari"):
		phase = "fly"
		fly_t = 0.0
		var it: Dictionary = k.items[uid]
		from = global_transform.affine_inverse() * (it["node"] as Node3D).global_transform
		from_size = it.get("vs", 1.0)
		_throw(it)
		house.fx_hides["maxilari"] = true
		k.sfx.play("throw", to_global(from.origin), 0.05, -3.0)
	elif not uid and house.fx_hides.has("maxilari"):
		house.fx_hides.erase("maxilari")
	match phase:
		"warm":
			if t > 0.3:
				phase = "none"
				pil.scale = Vector3.ONE
		"fly":
			fly_t += delta
			if fly_t >= FLY:
				phase = "rest"
				land_t = 0.0
				sq_v = -6.5
				k.sfx.play("step", to_global(REST), 0.1, 9.0)
				k.sfx.play("throw", to_global(REST), 0.05, -8.0)
				_feathers(to_global(REST + Vector3(0, 0.12, 0)), 4)
				if not head_down:
					_wake(STARTLE_AT)
		"rest":
			land_t += delta
			_pat()
	pil.visible = phase != "none"
	if not phase in ["fly", "rest"]:
		return
	# Stauchen: Feder, die nachschwingt
	var d := minf(delta, 0.04)
	sq_v += (-sq * 230.0 - sq_v * 13.0) * d
	sq = clampf(sq + sq_v * d, -0.42, 0.3)
	puff = move_toward(puff, clampf(pats / float(PATS.size()), 0.0, 1.0), delta * 4.0)
	var p := smoothstep(0.0, 1.0, puff)
	var size := SIZE * Vector3.ONE.lerp(PUFF, p) * Vector3(1.0 - sq * 0.35, 1.0 + sq, 1.0 - sq * 0.35)
	var goal := Transform3D(Basis.from_euler(TURN), REST + Vector3(0, 0.1 * size.y, 0))
	if phase == "fly":
		var u := fly_t / FLY
		var e := smoothstep(0.0, 1.0, u)
		var a := from
		a.origin += a.basis.y * 0.1 * SIZE * from_size
		size *= lerpf(from_size, 1.0, e)
		var q := a.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), e)
		# im Bogen, dabei etwas gekippt: es fällt flach auf
		pil.transform = Transform3D(Basis(q) * Basis(Vector3.RIGHT, sin(u * PI) * 0.45), a.origin.lerp(goal.origin, e) + Vector3(0, sin(u * PI) * 0.32, 0))
	else:
		pil.transform = goal
	mat.set_shader_parameter("size", size)
	_press(size, goal)


## Kopf und Hand drücken sich ein (nur, was wirklich da ist).
func _press(size: Vector3, xf: Transform3D) -> void:
	var inv := (global_transform * xf).affine_inverse()
	var top := 0.1 * size.y
	var head := Vector3(0, 9, 0)
	var hand := Vector3(0, 9, 0)
	var deep := 0.0
	if phase == "rest" and posture() != "stand" and pats >= PATS.size():
		head = inv * body_point(Scout.HEAD_C, "head")
		hand = inv * hand_pos(1)
		if absf(head.x) < 0.3 and absf(head.z) < 0.3:
			deep = maxf(top - (head.y - HEAD_R), 0.0)
		var on := hand.y - 0.065 < top and absf(hand.x) < 0.33 and absf(hand.z) < 0.27
		if on and not hand_down and not head_down:
			sq_v -= 1.6
			k.sfx.play("step", to_global(REST), 0.1, 4.0)
		hand_down = on
	if deep > 0.004 and not head_down:
		head_down = true
		sq_v -= 2.2
		k.sfx.play("step", to_global(REST), 0.1, 6.0)
		k.sfx.play("throw", to_global(REST), 0.05, -9.0)
		_feathers(to_global(REST + Vector3(0, 0.18, -0.12)), 5)
	mat.set_shader_parameter("head", Vector4(head.x, head.y, head.z, HEAD_R))
	mat.set_shader_parameter("hand", Vector4(hand.x, hand.y, hand.z, 0.065))
	mat.set_shader_parameter("bulge", clampf(deep, 0.0, 0.12))


## Die Hände geben dem Kissen Schwung und lassen dann los (dem unsichtbaren Original folgen sie nicht).
func _throw(it: Dictionary) -> void:
	var who := int(it.get("hand", 0))
	if who == 0:
		return
	it["let_go"] = 0.0
	it["hand"] = 0
	var grip: Dictionary = Grip.of("maxilari").duplicate()
	grip["at"] = Vector3.ZERO
	grip["w"] = float(grip["w"]) * lerpf(from_size, 1.0, 0.15)
	for h in 2:
		k.holding.guide(who, pil, 0.17, {"hand": h, "grip": grip, "pose": "grip"})


## Zweimal klopfen: die Hand dessen, der es hingelegt hat (wenn sie frei und nahe genug ist).
func _pat() -> void:
	if land_t > PATS[-1] + 0.6:
		return
	var top := REST + Vector3(0, 0.2 * SIZE * lerpf(1.0, PUFF.y, puff) + 0.03, -0.02)
	var near := INF
	for p in PATS:
		near = minf(near, absf(land_t - p))
	if land_t > 0.12 and land_t < PATS[-1] + 0.12 and who_put != 0 and k.held_by(who_put) == 0 and k._player_pos(who_put).distance_to(to_global(REST)) < 2.6:
		var to := to_global(top + Vector3(0, 0.26 * smoothstep(0.02, 0.15, near), 0))
		if who_put == k.my_id:
			# ist der Arm zu kurz, dann wenigstens im Blick genau auf dem Kissen
			var eye: Vector3 = k.player.camera.global_position
			to = eye + (to - eye).limit_length(1.05)
		k._show_reach(who_put, to)
	if pats < PATS.size() and land_t >= PATS[pats]:
		pats += 1
		sq_v = -4.6
		k.sfx.play("step", to_global(REST), 0.12, 6.0)
		_feathers(to_global(top), 3)


## Das Kissen ist gerade unterwegs zum Sofa: seine Nummer, sonst 0.
func _flying() -> int:
	if house.steps[key].has("2") or not house.steps[key].has("0"):
		return 0
	for uid in k.items:
		var it: Dictionary = k.items[uid]
		if it["id"] == "maxilari" and it["holder"] == 0 and it["busy"]:
			return uid
	return 0


func _feathers(at: Vector3, n: int) -> void:
	var p := burst(at, Color.WHITE, {"mesh": feather, "amount": n, "life": 1.7, "speed": 0.55, "spread": 75.0, "gravity": -0.35, "radius": 0.1})
	# kleine flache Daunen, die taumelnd sinken
	p.scale_amount_min = 0.02
	p.scale_amount_max = 0.034
	p.damping_min = 0.5
	p.damping_max = 0.9
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ---------------------------------------------------------------- Νίκος

## Müdigkeitsrunde an eine Stelle setzen (z. B. hochschrecken, wenn etwas passiert)
func _wake(c: float) -> void:
	if t > 0.5 and scout.mood == Scout.Mood.TIRED and posture() == "stand":
		scout._mood_t = c


func _tired(delta: float) -> void:
	lift_goal = 0.0
	if posture() != "stand" or moving() != "" or scout.mood != Scout.Mood.TIRED:
		dream_t = -1.0
		if moving() == "walk" and phase == "rest" and house.steps[key].has("2"):
			look_to(to_global(REST + Vector3(0, 0.15, 0)), 0.3, 0.8)
		return
	if not primed:
		# zuerst sieht man das Gähnen: das sagt am schnellsten, was er möchte
		primed = true
		scout._mood_t = YAWN_AT
	var c := fmod(scout._mood_t, ROUND)
	if phase == "rest" and land_t > PATS[-1] + 0.15 and dream_t < 0.0 and c > 4.1 and c < YAWN_AT:
		dream_t = 0.0
	if dream_t >= 0.0:
		dream_t += delta
		scout._mood_t = floorf(scout._mood_t / ROUND) * ROUND + 4.2
		_force("nz", -0.45 * _dream_w(), 70.0, delta)
		var asleep := dream_t > 0.55 and dream_t < 1.75
		face_for({"eyes": "closed", "mouth": "smile", "brow_r": 0.2} if asleep else \
			{"eyes": "sclera", "lid": 0.3, "mouth": "smile", "brow_r": 0.5, "brow_a": -0.7}, 0.12)
		# erst zum Kissen, dann zeigt er es denen, die zusehen
		var eyes: Vector3 = k.player.camera.global_position
		var to := scout.to_local(eyes)
		var watched := Vector2(to.x, to.z).length() < 3.5 and absf(atan2(-to.x, -to.z)) < 1.3
		look_to(eyes if watched and dream_t > 0.4 and dream_t < 1.9 else _pillow_at(), 0.2)
		if dream_t > DREAM_FOR:
			dream_t = -1.0
			scout._mood_t = floorf(scout._mood_t / ROUND) * ROUND + YAWN_AT
		return
	var r := _rub(c)
	if r > 0.5:
		face_for({"eyes": "squeeze", "mouth": "wavy", "brow_a": -0.4}, 0.12)
	lift_goal = smoothstep(0.25, 0.7, r)
	_force("nx", -0.2 * r, 70.0, delta)
	# dem Kissen nachsehen, mit Pausen (dazwischen sieht er die Spielenden an)
	if taken and c > STARTLE_AT and r < 0.1:
		look_t += delta
		if fmod(look_t, 4.0) < 2.6:
			look_to(_pillow_at(), 0.15)


func _pillow_at() -> Vector3:
	if phase in ["fly", "rest"]:
		# etwas darüber: sonst verschwindet das Gesicht hinter der Stirn, die Augen reichen
		return pil.global_position + Vector3(0, 0.6, 0)
	for uid in k.items:
		if k.items[uid]["id"] == "maxilari":
			return (k.items[uid]["node"] as Node3D).global_position
	return (k.source_looks["maxilari"] as Node3D).global_position


func _dream_w() -> float:
	return smoothstep(0.1, 0.6, dream_t) * (1.0 - smoothstep(DREAM_FOR - 0.6, DREAM_FOR - 0.1, dream_t))


static func _rub(c: float) -> float:
	return bell(fposmod(c - RUB_AT, ROUND), RUB_FOR, 0.4)


## Zusatzwinkel im Stehen: eine gleichmäßige Kraft auf die Feder des Gelenks (Steife k), klingt von selbst aus
func _force(spring: String, angle: float, stiff: float, delta: float) -> void:
	scout._kick(spring, angle * stiff * minf(delta, 0.05))


func hands(delta: float) -> bool:
	if posture() == "stand" and moving() == "" and scout.mood == Scout.Mood.TIRED:
		_hands_standing()
	elif moving() in ["sit_down", "lie_down"]:
		_hands_down()
	elif posture() == "lie":
		_asleep(delta)
	lift = lerpf(lift, lift_goal, 1.0 - exp(-14.0 * delta))
	_glasses(lift)
	return true


func _hands_standing() -> void:
	if dream_t >= 0.0:
		# Hände aneinander an die Wange, der Kopf legt sich darauf
		var w := _dream_w()
		if w > 0.01:
			hand(1, body_point(Vector3(0.25, 1.12, -0.16), "head"), w)
			hand(0, body_point(Vector3(0.16, 1.05, -0.24), "head"), w)
		return
	var r := _rub(fmod(scout._mood_t, ROUND))
	if r > 0.01:
		# mit den Fäusten kleine Kreise über die Augen
		for i in 2:
			var m := -1.0 if i == 0 else 1.0
			var a := t * 11.0 + i * PI
			hand(i, body_point(Vector3(m * (0.1 + 0.018 * cos(a)), 1.27 + 0.014 * sin(a), -0.28), "head"), r)
		return
	# beim Gähnen die Hand vor den Mund, sie klopft leise mit
	var y := bell(fmod(scout._mood_t, ROUND) - 5.1, 2.3, 0.45)
	if y > 0.01:
		hand(1, body_point(Vector3(0.035, 1.1, -0.35 - 0.012 * sin(t * 9.0)), "head"), y, true)


## Beim Hinlegen: das Kissen noch zweimal klopfen, dann darauf stützen.
func _hands_down() -> void:
	if phase != "rest" or not house.steps[key].has("2"):
		return
	var x: float = npc["motion"].move_t - (0.0 if moving() == "lie_down" else 0.78)
	if x < 0.3:
		look_to(to_global(REST + Vector3(0, 0.6, 0)), 0.1, 0.75)
	var w := smoothstep(-0.25, -0.05, x) * (1.0 - smoothstep(0.34, 0.52, x))
	if w > 0.01:
		var up := 0.11 * smoothstep(0.0, 0.09, minf(absf(x - 0.02), maxf(0.24 - x, 0.0)))
		hand(1, to_global(REST + Vector3(-0.13, 0.2 * SIZE * PUFF.y + 0.03 + up, -0.12)), w)


func _asleep(delta: float) -> void:
	if moving() != "":
		return
	lie_t = maxf(lie_t, 0.0) + delta
	var u := lie_t
	# Brille auf die Stirn schieben, dann die Hand unter die Wange
	var push := smoothstep(0.45, 0.85, u)
	lift_goal = push
	var rim := body_point(Vector3(0.12, 1.21, -0.345), "head").lerp(body_point(Vector3(0.12, 1.4, -0.31), "head"), push)
	var cheek := body_point(Vector3(0.235, 1.12, -0.205), "head")
	hand(1, rim.lerp(cheek, smoothstep(0.95, 1.45, u)), smoothstep(0.0, 0.3, u))
	# ankuscheln: erst kräftig, später ab und zu im Schlaf
	var again := fmod(u - 1.5, 9.0)
	var n := bell(again, 1.5, 0.35) * (1.0 if u < 9.0 else 0.6) if u > 1.5 else 0.0
	var s := sin(again * 8.0) * n
	var b := scout.body
	if b.is_empty():
		return
	# auf die Seite, das Gesicht zum Zimmer
	var side := smoothstep(1.3, 2.3, u)
	b["roll"] -= 0.32 * side
	b["head"] += Vector3(-0.05 * n, s * 0.13 - 0.3 * side, s * 0.05)
	# tief und ruhig atmen, im Takt von scout.gd
	b["chest"] += Vector3(-0.05 * smoothstep(1.4, 2.4, u) + 0.04 * sin(scout._t * 1.35), s * 0.03, 0)
	if u > 3.0 and not loved:
		loved = true
		scout.bubble("heart", 1.8, -0.5, 0.8)
	# die Knie etwas anziehen, die Füße kuscheln mit
	var curl := smoothstep(1.5, 2.6, u)
	b["leg"][1][0] += 0.22 * curl
	b["leg"][1][1] -= 0.42 * curl
	b["foot"][0] += s * 0.25
	b["foot"][1] -= s * 0.25
	if n > 0.3:
		face_for({"eyes": "closed", "mouth": "cheeky"}, 0.15)
	elif u > 1.5:
		face_for({"eyes": "closed", "mouth": "smile"}, 0.15)


## Brille um die Kopfmitte nach oben drehen (sie bleibt dabei am Kopf)
func _glasses(w: float) -> void:
	var c := Transform3D(Basis(), Scout.HEAD_C)
	glasses.transform = c * Transform3D(Basis(Vector3.RIGHT, 0.62 * w), Vector3.ZERO) * c.affine_inverse() if w > 0.002 else Transform3D()


func end() -> void:
	house.fx_hides.erase("maxilari")
	(room._parts["cushion"] as Node3D).visible = int(house.state[key]["cushion"]) == 1
	if lift > 0.01 and is_instance_valid(glasses):
		# rutscht zurück auf die Nase, während er aufsteht
		var g := glasses
		var tw := g.create_tween()
		tw.tween_method(func(w: float):
			var c := Transform3D(Basis(), Scout.HEAD_C)
			g.transform = c * Transform3D(Basis(Vector3.RIGHT, 0.62 * w), Vector3.ZERO) * c.affine_inverse(), lift, 0.0, 0.35)


# ---------------------------------------------------------------- Modell

## Das Kissen des Spiels, feiner unterteilt (nur einmal gerechnet), damit eine runde Mulde hineinpasst.
static func _pillow_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var scene: Node = (load(PILLOW) as PackedScene).instantiate()
	var mi := scene as MeshInstance3D if scene is MeshInstance3D else scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var arr := mi.mesh.surface_get_arrays(0)
	_tex = (mi.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for pass_ in 2:
		var out := PackedInt32Array()
		var mids := {}
		for f in range(0, idx.size(), 3):
			var c := [idx[f], idx[f + 1], idx[f + 2]]
			var m := []
			for e in 3:
				var a: int = c[e]
				var b: int = c[(e + 1) % 3]
				var id := Vector2i(mini(a, b), maxi(a, b))
				if not mids.has(id):
					mids[id] = v.size()
					v.append((v[a] + v[b]) * 0.5)
					n.append((n[a] + n[b]).normalized())
					uv.append((uv[a] + uv[b]) * 0.5)
				m.append(mids[id])
			out.append_array([c[0], m[0], m[2], m[0], c[1], m[1], m[2], m[1], c[2], m[0], m[1], m[2]])
		idx = out
	scene.free()
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = v
	made[Mesh.ARRAY_NORMAL] = n
	made[Mesh.ARRAY_TEX_UV] = uv
	made[Mesh.ARRAY_INDEX] = idx
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made)
	return _mesh
