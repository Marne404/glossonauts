extends Node3D
## Die Feier, wenn ein Rezept oder ein Auftrag geschafft ist – auf jedem Gerät für sich und nur fürs Auge (der Spielstand gilt schon).
##
## dish(result)      Rezept fertig: Das Gericht macht einen Hüpfer, dreht sich einmal stolz auf dem Tisch, glitzert (und dampft, wenn es
##                   heiß ist), die Lampe darüber wird wärmer, Mitspielende jubeln. Ergebniskarte und Papierschnipsel dazu.
## room(key, i, sub) Auftrag fertig: Karte und Schnipsel warten, bis die Figur wirklich so weit ist (mission_fx.party_delay()):
##                   sie sitzt, liegt, hat das neue Kleid an. Wer weiterklickt, wartet auf nichts: dann entfällt der Rest.
## confetti(at, n)   nur Schnipsel (Teddy gefunden)
## wish(key)         was solange über der Figur steht: 0 = wie immer, 1 = noch der Wunsch, 2 = nichts (die Karte sagt es gerade)
##
## Schnipsel: ein MultiMesh für alle. Jeder steigt hinter dem Gefeierten auf, segelt herunter, bleibt auf Tisch, Sofa oder Boden kurz
## liegen und schrumpft weg. Zwischen einem selbst und dem Gefeierten fällt keiner, sie verdecken also nie etwas.

const World := preload("res://scripts/world.gd")
const Rooms := preload("res://scripts/rooms.gd")
const Items := preload("res://scripts/items.gd")
const UI := preload("res://scripts/ui_theme.gd")

## So lange nach dem letzten Handgriff kommt die Feier in der Küche (die Hand mit dem Streuer ist dann weg, das Gericht liegt)
const DISH_AFTER := 0.45
## Länger als das wartet kein Auftrag auf seine Figur (s)
const WAIT_MAX := 8.0
## Drehung des Gerichts, Höhe des Hüpfers
const TURN := 3.8
const HOP := 0.13
const STEAM_FOR := 14.0
const PAPERS := 60
const COLORS := [Color("e8503f"), Color("f6b52c"), Color("4fa7dc"), Color("7cbb4a"), Color("f59ab5"), Color("fff3d6")]
## Papier in der Luft: Abbremsen, Steigen (m/s), Sinken (m/s)
const DRAG := 3.0
const RISE := 5.2
const SINK := 0.85

var k: Node3D

## Auftrag, der noch auf seine Figur wartet: {"key", "i", "sub", "t", "seen"}
var _wait := {}
var _card_key := ""          # Raum, dessen Karte gerade zu sehen ist
var _look_in := 0.0
## Gericht: Zeit seit dem letzten Handgriff (-1 = nichts zu feiern)
var _dish_t := -1.0
var _dish_of := ""
var _result := ""
var _hot := false
var _ware: Node3D
var _ware_at := Vector3.ZERO
var _food_at := Vector3.ZERO
var _food_yaw := 0.0
var _lamp_was := 0.0
var _steam_t := -1.0
var _glints: CPUParticles3D
var _steam: CPUParticles3D
var _paper: MultiMeshInstance3D
var _paper_t := -1.0
var _bits: Array = []        # je Schnipsel [Start, Weg waagerecht, Steigen, Sinken, Boden, landet bei, liegt so lange, Achse, Tempo, Phase, Drehung am Boden, Start nach]
var _warm := 0


func _ready() -> void:
	process_priority = 60
	_build_paper()
	_glints = _build_glints()
	_steam = _build_steam()


# ---------------------------------------------------------------- Anlässe

func dish(result: String) -> void:
	stop_dish()
	var rec: Dictionary = k.recipe()
	_result = result
	_dish_of = rec["key"]
	_hot = (rec["steps"] as Array).any(func(s): return s["do"] == "cook")
	_dish_t = 0.0
	# der Text steht gleich fest, gezeigt wird er einen Augenblick später
	k.hud.celebrate_text.text = rec["done"]
	k.hud.celebrate_sub.text = _sub()


func room(key: String, i: int, sub: String) -> void:
	_flush()
	_wait = {"key": key, "i": i, "sub": sub, "t": 0.0, "seen": false}
	k.house._show_wish(key)


func confetti(at: Vector3, count := PAPERS, lift := 1.0) -> void:
	_throw(at, mini(count, PAPERS), lift)


func wish(key: String) -> int:
	if _wait.get("key", "") == key:
		return 1
	return 2 if _card_key == key else 0


## Neues Rezept, neuer Auftrag, von vorn: Karte weg, Gericht steht wieder still. Schnipsel in der Luft dürfen zu Ende fallen.
func next() -> void:
	k.hud.end_celebrate()
	if _paper_t >= 0.0:
		for b in _bits:
			b[6] = minf(b[6], 0.3)


# ---------------------------------------------------------------- Ablauf

func _process(delta: float) -> void:
	if _warm < 12:
		# die ersten Bilder (Startmenü): einmal winzig mitzeichnen, damit der Browser die Shader nicht erst bei der Feier übersetzt
		_warm += 1
		if _warm == 12:
			_paper.visible = _paper_t >= 0.0
			_glints.emitting = false
			_steam.emitting = false
			_glints.visible = false
			_steam.visible = false
			_glints.scale = Vector3.ONE
			_steam.scale = Vector3.ONE
	if not _wait.is_empty():
		_wait_tick(delta)
	if _dish_t >= 0.0:
		_dish_tick(delta)
	if _steam_t >= 0.0:
		_steam_t += delta
		if _steam_t > STEAM_FOR:
			_steam.emitting = false
		if _steam_t > STEAM_FOR + 2.2 or not _still_there() or not k.world.visible:
			_steam_t = -1.0
			_steam.emitting = false
			_steam.visible = false
	if _paper_t >= 0.0:
		_paper_tick(delta)
	if _card_key != "":
		_card_tick(delta)


func _wait_tick(delta: float) -> void:
	var key: String = _wait["key"]
	var h: Node3D = k.house
	_wait["t"] += delta
	if int(h.mission[key]) != int(_wait["i"]):
		# schon beim nächsten Auftrag: kein Lob hinterher, aber eine neue Tür soll niemand verpassen
		var sub: String = _wait["sub"]
		_wait = {}
		if sub != h.talk_to(key):
			k.hud.say(sub)
		return
	# (bei der Klasse kommt die Nachricht ein wenig vor dem Stand an)
	if h.finished[key]:
		_wait["seen"] = true
	elif _wait["seen"]:
		_wait = {}
		h._show_wish(key)
		return
	var ready: bool = _wait["seen"] and h._fx_seen.get(key, {}).get("done", false) and h.fx[key].party_delay() <= 0.0
	if ready or _wait["t"] > WAIT_MAX or h.here != key:
		_flush(h.here == key)


## Die wartende Feier jetzt zeigen.
func _flush(papers := true) -> void:
	if _wait.is_empty():
		return
	var key: String = _wait["key"]
	var m: Dictionary = Rooms.missions(key)[int(_wait["i"])]
	var sub: String = _wait["sub"]
	_wait = {}
	_card_key = key
	k.sfx.play("done", Vector3.INF, 0.0)
	k.hud.celebrate(m["done"], sub, str(m["icon"]), faces(key))
	k.house._show_wish(key)
	if papers:
		var scout: Scout = k.house.npcs[key]["scout"]
		# wer einschläft, bekommt nur ein paar leise Schnipsel
		var calm: bool = k.house.npcs[key]["mood"] == "asleep"
		_throw(scout.body_point(Vector3(0, 0.9, 0)), 26 if calm else PAPERS, 0.6 if calm else 1.0)


## Solange die Karte zu sehen ist: dem Gesicht ausweichen; danach darf der Satz wieder über der Figur stehen.
func _card_tick(delta: float) -> void:
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = 0.2
	if k.hud.celebrating():
		k.hud.keep_clear(faces(_card_key))
		return
	var key := _card_key
	_card_key = ""
	if key != "kitchen":
		k.house._show_wish(key)


## Wo auf dem Bildschirm Gesichter sind: die Figur des Raums und wer mitspielt
func faces(key: String) -> Array:
	var out := []
	var cam: Camera3D = k.get_viewport().get_camera_3d()
	if cam == null or k.house.here != key:
		return out
	var all: Array = k.peers.values().map(func(p): return p["scout"])
	if k.house.npcs.has(key):
		all.append(k.house.npcs[key]["scout"])
	for scout: Scout in all:
		var at := scout.body_point(Vector3(0, 1.27, 0), "head")
		if not scout.is_visible_in_tree() or cam.is_position_behind(at) or cam.global_position.distance_to(at) > 6.0:
			continue
		var mid := cam.unproject_position(at)
		var r := mid.distance_to(cam.unproject_position(at + cam.global_basis.y * 0.33))
		out.append(Rect2(mid - Vector2(r, r), Vector2(r, r) * 2.0))
	return out


# ---------------------------------------------------------------- Das Gericht

func _still_there() -> bool:
	return k.recipe()["key"] == _dish_of and k.steps.size() > 0 and k._current_step() < 0


## Alles am Gericht wieder an seinen Platz (auch mitten in der Drehung). steam: es darf weiterdampfen.
func stop_dish(steam := false) -> void:
	_dish_t = -1.0
	# (gleich unsichtbar: sonst blieben sie auf dem leeren Teller des nächsten Rezepts stehen)
	_glints.emitting = false
	_glints.visible = false
	if not steam:
		_steam.emitting = false
		_steam.visible = false
		_steam_t = -1.0
	if _ware != null:
		_pose_dish(0.0, 0.0, Vector3.ONE)
		_ware = null
		k.world.table_lamp.light_energy = _lamp_was


func _pose_dish(lift: float, turn: float, s: Vector3) -> void:
	_ware.position.y = _ware_at.y + lift
	_ware.rotation.y = turn
	_ware.scale = s
	var food: Node3D = k.bowl_contents
	food.position = _food_at + Vector3(0, lift, 0)
	food.rotation.y = _food_yaw + turn
	food.scale = s


func _dish_tick(delta: float) -> void:
	_dish_t += delta
	var t := _dish_t - DISH_AFTER
	if t < 0.0:
		return
	if _ware == null:
		_start_dish()
		return
	if not _still_there():
		stop_dish()
		return
	# Hüpfer: kurz in die Knie, hoch, weich landen
	var air := clampf((t - 0.13) / 0.46, 0.0, 1.0)
	var lift := HOP * 4.0 * air * (1.0 - air)
	var squash := -0.12 * _bell(t, 0.0, 0.13, 0.2) + 0.06 * _bell(t, 0.14, 0.24, 0.45) - 0.1 * _bell(t, 0.57, 0.64, 0.78) + 0.03 * _bell(t, 0.76, 0.85, 1.0)
	# einmal herum, schwungvoll los und sanft aus
	var u := clampf((t - 0.13) / TURN, 0.0, 1.0)
	var turn := TAU * (1.0 - pow(1.0 - u, 2.4))
	var s := Vector3(1.0 - squash * 0.5, 1.0 + squash, 1.0 - squash * 0.5)
	_pose_dish(lift, turn, s)
	k.world.table_lamp.light_energy = _lamp_was * (1.0 + 0.9 * smoothstep(0.0, 0.8, t) * (1.0 - smoothstep(TURN - 0.8, TURN + 0.6, t)))
	if _glints.emitting and t > TURN - 1.0:
		_glints.emitting = false
	if t > TURN + 0.7:
		stop_dish(true)


func _start_dish() -> void:
	if not _still_there():
		# (bei der Klasse kommt die Nachricht ein wenig vor dem Stand an)
		if _dish_t > 2.0 or k.recipe()["key"] != _dish_of:
			_dish_t = -1.0
		return
	if k.serving.active():
		return   # das Essen rutscht noch auf den Teller (anrichten.gd)
	_dish_t = DISH_AFTER
	_ware = k.world.dishes[k.recipe()["dish"]]["node"]
	_ware_at = _ware.position
	_lamp_was = k.world.table_lamp.light_energy
	_food_at = k.bowl_contents.position
	_food_yaw = k.bowl_contents.rotation.y
	var here: bool = k.house.here == "kitchen"
	if here:
		k.sfx.play("done", Vector3.INF, 0.0)
	k.hud.celebrate(k.recipe()["done"], _sub(), "dish_" + _dish_of, faces("kitchen"))
	_card_key = "kitchen"
	if not here and not k.world.visible:
		return
	_glints.visible = true
	_glints.restart()
	_glints.emitting = true
	if _hot and k.serving._steam_left <= 0.0:
		# (frisch angerichtet dampft es schon von selbst)
		_steam_t = 0.0
		_steam.visible = true
		_steam.restart()
		_steam.emitting = true
	_throw(World.BOWL_POS, PAPERS, 1.0)
	_cheer()


func _sub() -> String:
	return _result if _result != "" else "Καλή όρεξη!"


## Mitspielende freuen sich mit; im Wettkampf jubelt, wer gewonnen hat, die anderen klatschen.
func _cheer() -> void:
	var best: Array = k.winners() if k.competitive else []
	var n := 0
	for id in k.peers:
		var scout: Scout = k.peers[id]["scout"]
		if not k.house.sees(scout.position) or Rooms.room_at(scout.position) != "kitchen":
			continue
		var won: bool = best.is_empty() or best.has(id)
		var tw := scout.create_tween()
		# (wer eben noch am Tisch war, tritt erst zurück)
		tw.tween_interval(0.5 + 0.17 * (n % 4))
		tw.tween_callback(func():
			if scout.speed < 0.8:
				scout.play_emote("cheer" if won else "clap")
			scout.bubble("sparkle" if won else "heart", 1.8))
		n += 1


static func _bell(t: float, a: float, top: float, b: float) -> float:
	return smoothstep(a, top, t) * (1.0 - smoothstep(top, b, t))


# ---------------------------------------------------------------- Schnipsel

func _throw(at: Vector3, count: int, lift: float) -> void:
	var cam: Camera3D = k.get_viewport().get_camera_3d()
	var eye: Vector3 = cam.global_position if cam != null else at + Vector3(0, 0, 2)
	var away := Vector3(at.x - eye.x, 0, at.z - eye.z)
	var dist := maxf(away.length(), 0.3)
	away = away / dist
	var side := Vector3(-away.z, 0, away.x)
	var room := Rooms.room_at(at)
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = World.L_SOLID | World.L_SURFACE
	_bits.clear()
	for i in count:
		var s := -1.0 if i % 2 == 0 else 1.0
		var from := at + away * 0.22 + side * s * randf_range(0.2, 0.36) + Vector3(0, randf_range(-0.05, 0.12), 0)
		# Landeplatz: rundherum, aber nie im Gericht, nie zwischen einem selbst und dem Gefeierten; auch der Weg dorthin führt nie dicht
		# an den eigenen Augen vorbei (sonst weht ein Schnipsel riesengroß durchs Bild)
		var land := Vector3.ZERO
		var near := Vector2(from.x - eye.x, from.z - eye.z)
		for n in 12:
			var a := randf() * TAU
			var r := randf_range(0.34, 0.8) if i % 5 < 3 else randf_range(0.8, 1.6)
			land = at + Vector3(cos(a) * r, 0, sin(a) * r)
			if n == 11:
				land = at + away * (0.4 + randf()) + side * randf_range(-1.2, 1.2)
			if room != "":
				land = Rooms.clamp_to_room(land, room, 0.25)
			var d := land - eye
			var ahead := d.dot(away)
			if Vector2(land.x - at.x, land.z - at.z).length() > 0.3 and (ahead > dist + 0.1 or absf(d.dot(side)) > 0.38) \
					and Geometry2D.get_closest_point_to_segment(Vector2.ZERO, near, Vector2(d.x, d.z)).length() > minf(1.25, near.length() - 0.02):
				break
		var up := RISE * lift * randf_range(0.62, 1.0)
		var sink := SINK * randf_range(0.8, 1.15)
		ray.from = Vector3(land.x, from.y + 0.9, land.z)
		ray.to = Vector3(land.x, -0.4, land.z)
		var hit := space.intersect_ray(ray)
		var ground: float = (hit["position"].y if not hit.is_empty() else 0.0) + 0.004 + 0.0004 * (i % 10)
		var top := (up + sink) / DRAG
		var land_t := (from.y + top - ground) / sink
		var axis := Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized()
		_bits.append([from, land - from, up, sink, ground, land_t, randf_range(1.2, 2.6), axis, randf_range(3.5, 7.5) * (1.0 if randf() < 0.5 else -1.0),
			randf() * TAU, randf() * TAU, randf_range(0.0, 0.16)])
	_paper_t = 0.0
	_paper.multimesh.visible_instance_count = count
	_paper.visible = true
	_paper_tick(0.0)


func _paper_tick(delta: float) -> void:
	_paper_t += delta
	var mm := _paper.multimesh
	var busy := false
	for i in _bits.size():
		var b: Array = _bits[i]
		var t: float = _paper_t - b[11]
		var land: float = b[5]
		var size := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(land + b[6], land + b[6] + 0.45, t))
		if t <= 0.0 or size <= 0.001:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), b[0]))
			busy = busy or t < land
			continue
		busy = true
		var fly := minf(t, land)
		var e := 1.0 - exp(-DRAG * fly)
		var p: Vector3 = b[0] + (b[1] as Vector3) * e
		p.y = maxf((b[0] as Vector3).y + (b[2] + b[3]) / DRAG * e - b[3] * fly, b[4])
		# beim Sinken pendelt es, kurz vor dem Boden legt es sich flach
		var flat := smoothstep(land - 0.35, land, t)
		var sway := e * (1.0 - flat)
		p.x += 0.07 * sin(fly * 3.1 + b[9]) * sway
		p.z += 0.05 * cos(fly * 2.6 + b[9]) * sway
		var spin: float = b[9] + b[8] * fly
		var turn := Basis(b[7] as Vector3, spin)
		if flat > 0.0:
			turn = Basis(turn.get_rotation_quaternion().slerp(Quaternion(Vector3.UP, b[10]), flat))
		mm.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * size), p))
	if not busy:
		_paper_t = -1.0
		_paper.visible = false


# ---------------------------------------------------------------- Bauen (einmal)

func _build_paper() -> void:
	# leicht gewölbtes Papier, von beiden Seiten zu sehen
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 4:
		for c in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var x: float = (i + c[0]) / 4.0 - 0.5
			st.set_normal(Vector3(-x * 0.9, 1.0, 0).normalized())
			st.add_vertex(Vector3(x * 0.052, 0.006 * (1.0 - 4.0 * x * x), (c[1] - 0.5) * 0.034))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.9
	mat.emission_enabled = true
	mat.emission = Color(0.12, 0.11, 0.1)
	st.set_material(mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = st.commit()
	mm.instance_count = PAPERS
	for i in PAPERS:
		mm.set_instance_color(i, COLORS[i % COLORS.size()])
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), World.BOWL_POS))
	_paper = MultiMeshInstance3D.new()
	_paper.multimesh = mm
	_paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paper.custom_aabb = AABB(Vector3(-15, -1, -6), Vector3(30, 6, 34))
	add_child(_paper)


## Weicher Tupfen oder vierzackiger Stern als kleines Bild
func _spot(star: bool) -> ImageTexture:
	var n := 48
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5) / n * 2.0 - Vector2.ONE
			var a := 0.0
			if star:
				a = clampf((1.0 - pow(pow(absf(p.x), 0.55) + pow(absf(p.y), 0.55), 1.0 / 0.55) * 1.02) * 7.0, 0.0, 1.0)
			else:
				a = pow(clampf(1.0 - p.length(), 0.0, 1.0), 1.4)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _soft(star: bool, color: Color, side: float) -> QuadMesh:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# sonst hätten auch noch nicht gestartete Teilchen (Größe 0) volle Größe: schwarze Sterne
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = color
	mat.albedo_texture = _spot(star)
	var q := QuadMesh.new()
	q.size = Vector2(side, side)
	q.material = mat
	return q


func _emitter(mesh: Mesh, amount: int, life: float, radius: float, at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius
	p.emission_ring_inner_radius = radius * 0.5
	p.direction = Vector3.UP
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = at
	p.scale = Vector3.ONE * 0.01
	add_child(p)
	return p


func _curve(points: Array) -> Curve:
	var c := Curve.new()
	for p in points:
		c.add_point(p)
	return c


func _build_glints() -> CPUParticles3D:
	var p := _emitter(_soft(true, Color("fff0b0"), 0.115), 9, 0.8, 0.21, World.BOWL_POS + Vector3(0, 0.06, 0))
	p.emission_ring_height = 0.14
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.02
	p.initial_velocity_max = 0.07
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.2
	p.scale_amount_curve = _curve([Vector2(0, 0), Vector2(0.35, 1), Vector2(1, 0)])
	return p


func _build_steam() -> CPUParticles3D:
	var p := _emitter(_soft(false, Color(1, 1, 1, 0.5), 0.16), 9, 1.9, 0.09, World.BOWL_POS + Vector3(0, 0.03, 0))
	p.emission_ring_height = 0.02
	p.gravity = Vector3(0, 0.05, 0)
	p.spread = 12.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.19
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.25
	p.scale_amount_curve = _curve([Vector2(0, 0.35), Vector2(1, 1.4)])
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.25, Color(1, 1, 1, 1))
	g.add_point(0.6, Color(1, 1, 1, 0.6))
	p.color_ramp = g
	return p
