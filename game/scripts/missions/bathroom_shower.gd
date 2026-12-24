extends "res://scripts/missions/mission_fx.gd"
## «Θέλω να κάνω ντους.» Γιάννης steigt in die Dusche, erst dann geht der Vorhang zu; sein Gesicht schaut durch den klaren Streifen
## über den Stoff. Seife (Schaumbart, Blasen über dem Vorhang), Shampoo (Schaumhut, beide Hände kneten), abspülen, summen. Wasser aus:
## Vorhang auf, hinaus auf die Matte, schütteln wie ein Hund (der letzte Schaum fliegt weg), frieren, bis das Handtuch kommt,
## rubbeln – und dann blitzblank, mit einer letzten Seifenblase auf der Nase.
##
## Vorhang, Wasser und Dampf gehören zum Raum (scripts/shower.gd). Seife und Shampoo fliegen über den Vorhang hinweg hinein und hinaus.

const Shower := preload("res://scripts/shower.gd")
const FaceFx := preload("res://scripts/scout/scout_face_fx.gd")
const ScoutHair := preload("res://scripts/scout/scout_hair.gd")

const AT := Vector3(2.35, 0, 2.35)
const RAIL := 2.62             # so hoch fliegen die Dinge über die Stange
const FLY := 0.5
const PINK := Color(1.0, 0.70, 0.82)
const CROWN := Vector3(0, 1.635, 0)       # oben auf den Haaren

enum {ENTER, WAIT, SOAP, HUM, SHAMPOO, KNEAD, RINSE, OUT, SHAKE, COLD, DRY, CLEAN}

var stage := ENTER
var s := 0.0                   # Zeit in diesem Abschnitt
var shower: Shower
var hair: Node3D               # seine Haare: nass, unter dem Handtuch zerzaust
var _seen := -1.0              # wann tick() zuletzt lief
var _holds: Array[Node3D] = [] # an der Figur befestigt, in end() weg
var _foam := {}                # Name -> {"node", "mat", "now", "goal", "rate"}
var _tuft: Node3D
var _tuft_on := false
var _tuft_v := Vector3.INF     # fliegt weg
var _blob: MeshInstance3D
var _bubbles: Array[CPUParticles3D] = []
var _splash: CPUParticles3D
var _suds: CPUParticles3D
var _towel: MeshInstance3D
var _towel_mat: ShaderMaterial
var _glints: Array[MeshInstance3D] = []
var _last: MeshInstance3D      # die letzte Seifenblase
var _drop_mesh: SphereMesh
var _drips: Array[MeshInstance3D] = []
var _drip_t := 0.0
var _fly := {}                 # {"from", "to", "t", "home"}
var _did := {}                 # einmalige Dinge je Abschnitt
var _clock := 0.0
var _reach := false            # streckt die Hände nach dem Handtuch aus


func begin() -> void:
	shower = room._parts["bath"]
	shower.lead = true
	shower.pull(false)
	hair = ScoutHair.of(scout)
	_build()


func end() -> void:
	shower.release()
	for n in _holds:
		if is_instance_valid(n):
			n.queue_free()
	_holds.clear()
	if is_instance_valid(hair):
		hair.wetness(0.0)
		hair.muss(0.0)
	scout._react = ""


# ---------------------------------------------------------------- Bauen (einmal)

func _build() -> void:
	var head := (scout.neck as Node3D).get_child(0) as Node3D
	var chest := (scout.chest as Node3D).get_child(0) as Node3D
	var P := func(el: float, az: float, off: float) -> Vector3: return Scout.head_point(el, az, off)[0]
	# Bart: von Ohr zu Ohr, der Mund bleibt frei
	var beard := []
	for i in 9:
		var u := i / 8.0 * 2.0 - 1.0
		beard.append([P.call(-0.16 - 0.5 * (1.0 - u * u), u * 1.12, 0.012), 0.062 + 0.014 * absf(sin(i * 2.3)), absf(u) * 0.6])
	for i in 6:
		var u := i / 5.0 * 2.0 - 1.0
		beard.append([P.call(-0.62 - 0.22 * (1.0 - u * u), u * 0.8, 0.03), 0.06 + 0.012 * sin(i * 1.7), 0.2 + absf(u) * 0.5])
	beard.append([P.call(-0.78, 0.0, 0.06) + Vector3(0, -0.03, 0), 0.055, 0.45])
	_add_foam("beard", beard, head)
	# Schaum auf Schultern und Brust
	var ruff := []
	for i in 12:
		var a := TAU * i / 12.0
		ruff.append([Vector3(sin(a) * 0.235, 1.03 + 0.02 * sin(i * 2.1), -cos(a) * 0.19), 0.062 + 0.016 * absf(sin(i * 1.9)), 0.1 + 0.07 * (i * 5 % 12)])
	for x in [-1.0, 1.0]:
		ruff.append([Vector3(0.25 * x, 0.97, -0.06), 0.07, 0.5])
		ruff.append([Vector3(0.09 * x, 0.9, -0.2), 0.06, 0.7])
	_add_foam("ruff", ruff, chest)
	# Hut: Kranz über den Ohren, Haube, oben ein Kringel wie Softeis
	var hat := [[Vector3(0, 1.585, 0), 0.125, 0.0]]
	for i in 6:
		var a := TAU * (i + 0.5) / 6.0
		hat.append([Vector3(sin(a) * 0.145, 1.535, -cos(a) * 0.14), 0.105 + 0.012 * sin(i * 2.7), 0.16 + 0.04 * i])
	for i in 10:
		var a := TAU * i / 10.0
		var front := maxf(cos(a), 0.0)
		hat.append([Vector3(sin(a) * 0.245, 1.355 + 0.115 * front * front, -cos(a) * 0.232), 0.088 + 0.014 * sin(i * 3.1), 0.42 + 0.04 * (i * 3 % 10)])
	hat.append_array([[Vector3(0.015, 1.7, 0.01), 0.085, 0.5], [Vector3(-0.012, 1.775, 0), 0.056, 0.7], [Vector3(0.018, 1.82, -0.01), 0.032, 0.9]])
	# (alles liegt auf den Haaren, nicht auf der Haut)
	for b in hat:
		var out: Vector3 = b[0] - Scout.HEAD_C
		b[0] += Vector3(out.x, maxf(out.y, 0.0) * 0.6, out.z).normalized() * 0.05
	_add_foam("hat", hat, head)
	# das vergessene Häubchen
	_tuft = _foam_node([[Vector3.ZERO, 0.058, 0.0], [Vector3(0.05, 0.0, 0.02), 0.042, 0.0], [Vector3(-0.045, -0.003, 0.012), 0.044, 0.0], [Vector3(0.004, 0.055, 0), 0.036, 0.0]], 1.0)[0]
	_tuft.visible = false
	add_child(_tuft)

	_blob = MeshInstance3D.new()
	_blob.mesh = Mesh3.blob(Vector3(0.05, 0.03, 0.05), 2.0, 8, 14)
	_blob.material_override = Items.mat(Color(0.96, 0.45, 0.66))
	(_blob.material_override as StandardMaterial3D).roughness = 0.2
	_blob.position = CROWN
	_blob.visible = false
	head.add_child(_blob)
	_holds.append(_blob)

	# Seifenblasen: drinnen hoch, und über die Stange hinweg nach vorn ins Bad
	var ball := SphereMesh.new()
	ball.radius = 0.058
	ball.height = 0.116
	ball.radial_segments = 14
	ball.rings = 8
	var bm := ShaderMaterial.new()
	bm.shader = load("res://shaders/soap_bubble.gdshader")
	ball.material = bm
	var pop := Curve.new()
	for p in [[0.0, 0.1], [0.12, 0.85], [0.3, 1.0], [0.95, 1.05], [0.98, 1.3], [1.0, 0.0]]:
		pop.add_point(Vector2(p[0], p[1]))
	for i in 2:
		var b := CPUParticles3D.new()
		b.mesh = ball
		b.amount = 8 if i == 0 else 14
		b.lifetime = 1.6 if i == 0 else 3.4
		b.randomness = 0.3
		b.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		b.emission_box_extents = Vector3(0.32, 0.12, 0.32) if i == 0 else Vector3(0.45, 0.05, 0.45)
		b.direction = Vector3.UP if i == 0 else Vector3(-0.85, 0.3, -0.6)
		b.spread = 20.0 if i == 0 else 38.0
		b.initial_velocity_min = 0.25 if i == 0 else 0.3
		b.initial_velocity_max = 0.5 if i == 0 else 0.62
		b.gravity = Vector3(0, 0.05, 0) if i == 0 else Vector3(-0.03, -0.2, -0.03)
		b.damping_min = 0.05
		b.damping_max = 0.15
		b.scale_amount_min = 0.35
		b.scale_amount_max = 1.25
		b.scale_amount_curve = pop
		b.position = AT + (Vector3(0, 1.45, 0) if i == 0 else Vector3(-0.1, 2.22, -0.1))
		b.emitting = false
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(b)
		_bubbles.append(b)
	_last = MeshInstance3D.new()
	_last.mesh = ball
	_last.visible = false
	_last.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_last)

	_drop_mesh = SphereMesh.new()
	_drop_mesh.radius = 0.015
	_drop_mesh.height = 0.034
	_drop_mesh.radial_segments = 8
	_drop_mesh.rings = 4
	var wm := Items.mat(Color(0.62, 0.87, 1.0))
	wm.roughness = 0.1
	wm.emission_enabled = true
	wm.emission = Color(0.25, 0.5, 0.7)
	wm.emission_energy_multiplier = 0.4
	_drop_mesh.material = wm
	_splash = _spray(_drop_mesh, 14, 0.42, 1.25, -6.0, 65.0, 0.6)
	_splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_splash.emission_sphere_radius = 0.09
	# Schaumflocken, die das Wasser mitnimmt
	var fm := SphereMesh.new()
	fm.radius = 0.026
	fm.height = 0.052
	fm.radial_segments = 8
	fm.rings = 5
	var fmat := Items.mat(Color(0.97, 0.98, 1.0))
	fmat.emission_enabled = true
	fmat.emission = Color(0.12, 0.13, 0.15)
	fm.material = fmat
	_suds = _spray(fm, 14, 0.7, 0.5, -3.2, 80.0, 1.0)
	_suds.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_suds.emission_sphere_radius = 0.26
	for i in 3:
		var d := MeshInstance3D.new()
		d.mesh = _drop_mesh
		d.visible = false
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.set_meta("v", 0.0)
		add_child(d)
		_drips.append(d)

	_make_towel()
	# Blitzen: vierzackige Sterne, die zur Kamera schauen
	var star := FaceFx.flat(FaceFx.star_pts(0.1, 0.021, 4))
	var gm := Items.mat(Color(1.0, 0.98, 0.86))
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 3:
		var g := MeshInstance3D.new()
		g.mesh = star
		g.material_override = gm
		g.visible = false
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(g)
		_glints.append(g)


func _spray(mesh: Mesh, amount: int, life: float, speed: float, gravity: float, spread: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity, 0)
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.2
	var c := Curve.new()
	c.add_point(Vector2(0, 0.6)); c.add_point(Vector2(0.2, 1)); c.add_point(Vector2(0.7, 0.9)); c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## Schaum: Kugeln [Mitte, Radius, Reihenfolge 0…1] als ein Mesh
func _foam_node(balls: Array, grow: float) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for b in balls:
		var c: Vector3 = b[0]
		var arr := Mesh3.blob(Vector3.ONE * float(b[1]), 2.0, 8, 12).surface_get_arrays(0)
		var base := verts.size()
		for v in arr[Mesh.ARRAY_VERTEX]:
			verts.append(c + v)
			uv.append(Vector2(c.x, c.y))
			uv2.append(Vector2(c.z, b[2]))
		norms.append_array(arr[Mesh.ARRAY_NORMAL])
		for i in arr[Mesh.ARRAY_INDEX]:
			idx.append(base + i)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foam.gdshader")
	m.set_shader_parameter("grow", grow)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [mi, m]


func _add_foam(name_: String, balls: Array, parent: Node3D) -> void:
	var f := _foam_node(balls, 0.0)
	f[0].visible = false
	parent.add_child(f[0])
	_holds.append(f[0])
	_foam[name_] = {"node": f[0], "mat": f[1], "now": 0.0, "goal": 0.0, "rate": 1.0}


## Handtuch als Haube: hinten bis in den Nacken, vorn schaut das Gesicht heraus.
func _make_towel() -> void:
	var rows := 14
	var cols := 40
	var r := 0.405                 # über den Haaren
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in rows + 1:
		for i in cols + 1:
			var th := TAU * i / cols
			var az := absf(angle_difference(th, 0.0))      # 0 = vorn
			var hem := lerpf(1.43, 1.08, smoothstep(0.66, 1.08, az))
			var arc := r * acos(clampf((hem - 1.29) / r, 0.0, 1.0))
			var total := arc + maxf(1.29 - hem, 0.0)
			var d := total * j / rows
			var p: Vector3
			var n: Vector3
			if d < r * PI / 2.0:
				var f := d / r
				p = Vector3(sin(th) * sin(f) * r, 1.29 + cos(f) * r, -cos(th) * sin(f) * r)
				n = (p - Vector3(0, 1.29, 0)).normalized()
			else:
				var down := d - r * PI / 2.0
				var rr := r + down * 0.12
				p = Vector3(sin(th) * rr, 1.29 - down, -cos(th) * rr)
				n = Vector3(sin(th), 0.1, -cos(th)).normalized()
			verts.append(p)
			norms.append(n)
			uv.append(Vector2(float(i) / cols, d / 0.75))
	for j in rows:
		for i in cols:
			var q := j * (cols + 1) + i
			idx.append_array([q, q + cols + 2, q + 1, q, q + cols + 1, q + cols + 2])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_NORMAL] = norms
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_towel_mat = ShaderMaterial.new()
	_towel_mat.shader = load("res://shaders/towel_wrap.gdshader")
	_towel = MeshInstance3D.new()
	_towel.mesh = mesh
	_towel.material_override = _towel_mat
	_towel.visible = false
	add_child(_towel)


# ---------------------------------------------------------------- Ablauf

func _go(next: int) -> void:
	stage = next
	s = 0.0
	_did = {}


func _once(name_: String, when := 0.0) -> bool:
	if s < when or _did.has(name_):
		return false
	_did[name_] = true
	return true


## Steht er in der Wanne?
func _inside() -> bool:
	var p: Vector3 = npc["node"].position
	return Vector2(p.x - AT.x, p.z - AT.z).length() < 0.3


## Läuft gerade ein Handgriff? (give_… zählt nicht: da ist das Ding erst unterwegs)
func _at_work() -> bool:
	return act_name != "" and not act_name.begins_with("give_")


func act(what: String, _seconds: float) -> bool:
	match what:
		"foam":
			_go(SOAP if not house.steps[key].has("1") else SHAMPOO)
			var id := "sapouni" if stage == SOAP else "sampouan"
			if prop_id != id:
				take_prop(id)
				prop_auto = false
				_fly = {}
		"dry":
			_go(DRY)
			quiet()
		_:
			return false
	return true


func step_done(i: int, _who: int, _item: String) -> void:
	if i == 3 and stage < OUT:
		_go(OUT)
		quiet()


func finish() -> void:
	_go(CLEAN)


func tick(delta: float) -> void:
	_clock += delta
	s += delta
	if t - _seen > 0.35 or _seen < 0.0:
		_catch_up()
	_seen = t
	var inside := _inside()
	var washing: bool = npc["at"] == "shower"
	# erst wenn er drin steht, geht der Vorhang zu
	var shut: bool = washing and inside and stage < OUT
	if shut != shower.closed:
		shower.pull(shut)
		k.sfx.play("drawer_open", room.to_global(AT + Vector3(-0.6, 2, 0)), 0.05, -3.0)
	_shadow(washing and inside or not washing and inside)
	_items(delta)
	match stage:
		ENTER:
			if washing and inside and settled():
				_go(WAIT)
		WAIT, HUM:
			_hum()
		SOAP:
			_soap()
		SHAMPOO:
			_shampoo()
		KNEAD:
			_foam["hat"]["goal"] = 1.0
			face_for({"eyes": "happy", "mouth": "grin", "blush": 0.4}, 0.2)
			if s > 0.9:
				_go(RINSE)
		RINSE:
			_rinse()
		OUT:
			_leave()
		SHAKE:
			_shake()
		COLD:
			_cold()
		DRY:
			_dry()
		CLEAN:
			_clean()
	_foam_tick(delta)
	_water(inside)
	_tuft_tick(delta)
	_drip_tick(delta)


## Gerade erst (wieder) ins Bild gekommen: gleich so, wie es jetzt steht.
func _catch_up() -> void:
	var washing: bool = npc["at"] == "shower"
	shower.pull(washing and _inside(), true)
	if not washing and stage < OUT:
		_go(COLD if not house.finished[key] else CLEAN)
	if stage in [OUT, SHAKE]:
		_go(COLD)
	for f in _foam.values():
		f["goal"] = 0.0
		f["now"] = 0.0
	if stage in [SOAP, SHAMPOO, KNEAD, RINSE] and not _at_work():
		_go(HUM)
	_tuft_on = false
	_towel.visible = false
	_fly = {}
	_bubble_rain(false, false)
	_suds.emitting = false
	_blob.visible = false
	if not _at_work():
		drop_prop()


func _bubble_rain(inside: bool, outside: bool) -> void:
	_bubbles[0].emitting = inside
	_bubbles[1].emitting = outside


func _hum() -> void:
	_bubble_rain(false, false)
	if not shower.water:
		if stage == HUM and s > 0.8 and fmod(s - 0.8, 4.0) < 0.1 and scout.reaction_playing() == "":
			# das Wasser ist weg, dabei ist er noch voller Seife
			scout.react("shiver", Vector3.ZERO, true)
		return
	face_for({"eyes": "happy", "mouth": "o" if fmod(s, 1.1) < 0.5 else "smile", "blush": 0.4}, 0.2)
	if scout._fidget != "hum":
		scout.fidget("hum")
	var n := int(s / 1.25)
	if n > 0 and _once("note%d" % n):
		scout.bubble("note", 1.5, 0.7 if n % 2 else -0.7, 0.85)


# ---------------------------------------------------------------- Seife und Shampoo

func _soap() -> void:
	_bubble_rain(true, s > 0.5)
	_foam["ruff"]["goal"] = 1.0
	_foam["ruff"]["rate"] = 0.6
	_foam["beard"]["goal"] = 1.0
	_foam["beard"]["rate"] = 0.55
	for i in 4:
		if _once("rub%d" % i, 0.15 + i * 0.55):
			k.sfx.play("shake", at_scout(Vector3(0, 1.2, 0)), 0.15, -7.0)
	face_for({"eyes": "happy" if s < 1.3 or s > 2.0 else "squeeze", "mouth": "grin", "blush": 0.4}, 0.2)
	if not _at_work() and s > 0.3:
		_send_home()
		_go(HUM)


func _shampoo() -> void:
	_bubble_rain(s > 0.9, s > 1.1)
	if _once("squirt", 0.2):
		k.sfx.play("plop", at_scout(Vector3(0, 1.6, 0)), 0.05)
	_blob.visible = s > 0.2 and s < 1.5
	_blob.scale = Vector3.ONE * maxf(smoothstep(0.2, 0.62, s) * (1.0 - smoothstep(0.95, 1.45, s)), 0.01)
	if s > 0.72 and _once("away"):
		_send_home()
	var f: Dictionary = _foam["hat"]
	if s > 0.8:
		f["goal"] = 1.0
		f["rate"] = 0.55
		if _once("tuft", 1.6):
			_tuft_on = true
	(f["mat"] as ShaderMaterial).set_shader_parameter("tint", PINK.lerp(Color.WHITE, smoothstep(0.9, 2.3, s)))
	for i in 4:
		if _once("rub%d" % i, 0.9 + i * 0.42):
			k.sfx.play("shake", at_scout(Vector3(0, 1.5, 0)), 0.15, -8.0)
	face_for({"eyes": "sclera" if s < 0.75 else ("squeeze" if fmod(s, 0.9) < 0.45 else "happy"), "mouth": "o" if s < 0.75 else "grin", "blush": 0.4}, 0.2)
	if not _at_work() and s > 0.3:
		_send_home()
		_go(KNEAD)


func _rinse() -> void:
	_bubble_rain(false, s < 0.4)
	if not shower.water:
		return
	for f in _foam.values():
		f["goal"] = 0.0
		f["rate"] = 0.42
	_suds.emitting = s < 1.8
	face_for({"eyes": "closed", "mouth": "smile", "brow_r": 0.5}, 0.2)
	if _once("wash", 0.1):
		k.sfx.play("pour", at_scout(Vector3(0, 1.4, 0)), 0.1, -5.0)
	if s > 2.6:
		_go(HUM)


## Seife und Shampoo fliegen im Bogen über den Vorhang, hinein in seine Hand und wieder zurück an ihren Platz.
func _items(delta: float) -> void:
	_reach = false
	if prop == null and not _at_work():
		for uid in k.items:
			var it: Dictionary = k.items[uid]
			if it["id"] == "petseta" and it["holder"] == 0 and it["busy"] and stage in [OUT, SHAKE, COLD] and given("petseta"):
				_reach = true
			if it["id"] in ["sapouni", "sampouan"] and it["holder"] == 0 and it["busy"] and given(it["id"]):
				take_prop(it["id"])
				prop_auto = false
				_fly = {"from": room.to_local((it["node"] as Node3D).global_position), "t": 0.0, "home": false}
				prop.position = _fly["from"]
				k.sfx.play("throw", (it["node"] as Node3D).global_position)
				break
	if prop == null or prop_id == "petseta":
		return
	if _fly.is_empty():
		return
	_fly["t"] += delta
	var u := clampf(float(_fly["t"]) / (FLY if not _fly["home"] else 0.62), 0.0, 1.0)
	var from: Vector3 = _fly["from"]
	var to: Vector3
	if _fly["home"]:
		to = room.to_local((k.source_looks[prop_id] as Node3D).global_position)
	else:
		to = room.to_local(_grip().origin)
	# zwei Stützpunkte: über der Stange
	var over := shower.openness() < 0.7
	var c1 := from.lerp(to, 0.2)
	var c2 := from.lerp(to, 0.75)
	c1.y = RAIL + 0.35 if over else maxf(from.y, to.y) + 0.4
	c2.y = RAIL + 0.2 if over else c1.y
	if over and _fly["home"]:
		c1 = Vector3(from.x, RAIL + 0.7, from.z)
	elif over:
		c2 = Vector3(to.x - 0.1, RAIL + 0.7, to.z - 0.05)
	var e := u * u * (3.0 - 2.0 * u)
	prop.position = from.bezier_interpolate(c1, c2, to, e)
	prop.rotation = Vector3(u * TAU, u * 2.0, 0) if _fly["home"] else Vector3((1.0 - u) * -TAU, 0, 0)
	if not _fly["home"]:
		look_to(prop.global_position, 0.25)
	if u >= 1.0:
		var gone := true
		for uid in k.items:
			if k.items[uid]["id"] == prop_id and k.items[uid]["busy"]:
				gone = false
		if not _fly["home"]:
			if _at_work():
				_fly = {}
			elif _fly["t"] > 1.2:
				drop_prop()
				_fly = {}
		elif gone or _fly["t"] > 3.5:
			drop_prop()
			_fly = {}


func _send_home() -> void:
	if prop == null or not _fly.is_empty() and _fly["home"]:
		return
	_fly = {"from": prop.position, "t": 0.0, "home": true}
	k.sfx.play("throw", prop.global_position)


## So liegt das Ding in der rechten Hand (Welt); Shampoo kopfüber über dem Scheitel
func _grip() -> Transform3D:
	var hand := hand_xf(1)
	var b := scout.chest.global_basis.orthonormalized()
	if prop_id == "sampouan":
		var tip := smoothstep(0.0, 0.22, s) if stage == SHAMPOO else 0.0
		var turn := b * Basis(Vector3(0, 0, 1), 2.25 * tip) * Basis(Vector3.UP, PI)
		return Transform3D(turn, hand * Vector3(0, -0.06, -0.02) - turn * Vector3(0, 0.1, 0))
	return Transform3D(b * Basis(Vector3.UP, 0.5), hand * Vector3(0, -0.075, -0.045) - b * Vector3(0, 0.02, 0))


# ---------------------------------------------------------------- hinaus, schütteln, frieren

func _leave() -> void:
	_bubble_rain(false, false)
	_suds.emitting = s < 0.3 and _foam["ruff"]["now"] > 0.2
	for f in _foam.values():
		f["goal"] = 0.0
		f["rate"] = 1.7
	# kurz warten, bis der Vorhang offen ist
	if s < 0.32:
		npc["motion"]._v = 0.0
	face_for({"eyes": "happy", "mouth": "smile", "blush": 0.3}, 0.2)
	if s > 0.4 and npc["at"] == "mat" and settled():
		_go(SHAKE)


func _shake() -> void:
	face_for({"eyes": "squeeze", "mouth": "grin"} if s < 1.25 else {"eyes": "sclera", "mouth": "o", "lid": 0.0}, 0.2)
	if _once("go", 0.05):
		scout.react("shake_dry", Vector3.ZERO, true)
		k.sfx.play("shake", at_scout(Vector3(0, 1, 0)), 0.1, -2.0)
	for i in 4:
		if _once("spray%d" % i, 0.22 + i * 0.2):
			burst(body_point(Vector3(0, 1.35 - 0.2 * (i % 2), 0), "head" if i % 2 == 0 else "chest"), Color.WHITE, {"mesh": _drop_mesh, "amount": 14, "life": 0.6,
				"speed": 2.4, "spread": 85.0, "gravity": -6.0, "radius": 0.24, "explosive": 0.75})
			if hair:
				hair.jolt(Vector3(2.5 if i % 2 else -2.5, 1.0, 0))
	if hair and _once("damp", 0.6):
		hair.wetness(0.55)
	if _tuft_on and _once("fling", 0.42):
		_tuft_on = false
		_tuft_v = scout.global_basis.orthonormalized() * Vector3(-1.1, 2.0, -0.9)
		k.sfx.play("plop", _tuft.global_position)
	if s > 1.6:
		_go(COLD)


## Nass wartet er auf das Handtuch: schlingt die Arme um sich, bibbert und schaut hinüber, wo es liegt.
func _cold() -> void:
	var c := fmod(s, 4.6)
	if c < 2.0 and scout.reaction_playing() == "" and _once("brr%d" % int(s / 4.6)):
		scout.react("shiver", Vector3.ZERO, true)
	face_for({"eyes": "squeeze", "mouth": "teeth", "brow_a": -0.7} if c < 1.9 else {"eyes": "sclera", "mouth": "wavy", "brow_a": -0.6, "lid": 0.0}, 0.2)
	if c > 2.3 and c < 3.6 and prop == null:
		var towel := k.source_looks["petseta"] as Node3D
		if towel.visible:
			look_to(towel.global_position + Vector3(0, 0.1, 0), 0.25)


# ---------------------------------------------------------------- abtrocknen

func _dry() -> void:
	var up := smoothstep(0.0, 0.24, s) * (1.0 - smoothstep(1.2, 1.45, s))
	var fold := 1.0 - smoothstep(0.08, 0.3, s) * (1.0 - smoothstep(1.2, 1.42, s))
	var rub := sin((s - 0.2) * 17.0) * smoothstep(0.24, 0.36, s) * (1.0 - smoothstep(1.05, 1.2, s))
	if s < 1.46 and _at_work():
		if prop_id == "":
			take_prop("petseta")
			prop_auto = true
			prop.visible = false
		_towel.visible = true
		_towel_mat.set_shader_parameter("rub", rub)
		_towel_mat.set_shader_parameter("fold", fold)
		var head := (scout.neck.get_child(0) as Node3D).global_transform
		var c := Vector3(0, 1.3, 0)
		var low := body_point(Vector3(0, 0.95, -0.40))
		var b := head.basis
		# im Bogen vor dem Gesicht hinauf und von oben über den Kopf (und zurück), nicht durch ihn hindurch
		var arc := scout.global_basis.orthonormalized() * Vector3(0, 0.2, -0.32) * sin(up * PI)
		_towel.global_transform = Transform3D(b, low.lerp(head * c, up) + arc - b * c)
	else:
		_towel.visible = false
		if prop != null:
			prop.visible = true
			var b := scout.chest.global_basis.orthonormalized()
			prop.global_transform = Transform3D(b, (hand_pos(0) + hand_pos(1)) * 0.5 - b * Vector3(0, 0.05, 0))
	if hair and _once("dry", 0.35):
		hair.wetness(0.0)
	if hair and _once("poof", 1.33):
		# unter dem Handtuch kommt ein Wuschelkopf hervor
		hair.muss(0.9)
		hair.jolt(Vector3(0, 2.5, 0))
	if s > 0.3:
		_tuft_on = false      # kam das Handtuch vor dem Schütteln, wischt es den letzten Schaum weg
	for i in 3:
		if _once("rub%d" % i, 0.3 + i * 0.3):
			k.sfx.play("throw", at_scout(Vector3(0, 1.4, 0)), 0.2, -3.0)
	if s < 1.2:
		face_for({"eyes": "squeeze", "mouth": "grin", "blush": 0.5}, 0.2)
	else:
		face_for({"eyes": "happy", "mouth": "smile", "blush": 0.6}, 0.2)


func _clean() -> void:
	_towel.visible = false
	if _once("cheer") and s < 0.5:
		scout.play_emote("cheer")
	if hair and _once("neat", 2.1):
		hair.wetness(0.0)
		hair.muss(0.0)
	# blitzblank: kurze Sterne auf dem Kopf, erst viele, dann ab und zu einer
	var cam := get_viewport().get_camera_3d()
	for i in 3:
		var g := _glints[i]
		var every := 1.5 if s < 4.0 else 4.2
		var u := fmod(s + every - i * every / 3.0, every) / 0.55
		g.visible = u < 1.0 and s > i * 0.3 and cam != null
		if g.visible:
			var n := int((s + every - i * every / 3.0) / every)
			var az := sin(n * 2.4 + i * 2.1) * 0.75
			var face := scout.to_local(cam.global_position)
			var p := body_point(Scout.head_point(0.5 + 0.35 * sin(n * 1.7 + i), atan2(face.x, -face.z) + az, 0.085)[0], "head")
			g.global_transform = Transform3D(cam.global_basis * Basis(Vector3(0, 0, 1), u * 0.9), p + (cam.global_position - p).normalized() * 0.03)
			g.scale = Vector3.ONE * maxf(sin(u * PI), 0.01)
			if _once("ping%d" % n) and s < 3.0 and i == 0:
				k.sfx.play("pick", p, 0.1, -4.0)
	# eine Seifenblase ist noch da: sie schwebt herunter und setzt sich auf seine Nase
	const FROM := 2.5
	const LAND := 5.0
	const POP := 6.85
	if s > FROM and s < POP and not _did.has("popped"):
		var nose := body_point(Vector3(0, 1.225, -0.345), "head")
		var u := smoothstep(FROM, LAND, s)
		var side := scout.global_basis.orthonormalized()
		var p := nose + side * Vector3(0.42 * sin(u * 5.0) * (1.0 - u) + 0.15 * (1.0 - u), 0.95 * (1.0 - u), -0.3 * sin(u * PI))
		_last.visible = true
		_last.global_position = p
		_last.scale = Vector3.ONE * minf((s - FROM) / 0.4, 1.0) * (1.0 + 0.05 * sin(s * 9.0))
		if s < LAND:
			look_to(p, 0.25)
			face_for({"eyes": "sclera", "mouth": "o", "brow_r": 0.6, "lid": 0.0}, 0.2)
		else:
			face_for({"lid": 0.0}, 0.2)
			if _once("nose"):
				scout.react("butterfly", Vector3.ZERO, true)
	elif s >= POP and s < POP + 1.0 and _last.visible and _once("popped"):
		_last.visible = false
		burst(_last.global_position, Color.WHITE, {"mesh": _drop_mesh, "amount": 8, "life": 0.4, "speed": 0.9, "spread": 180.0, "radius": 0.04, "scale_max": 0.8})
		k.sfx.play("plop", _last.global_position)
		face_for({"eyes": "happy", "mouth": "grin", "blush": 0.6}, 1.8)
	elif s >= POP:
		_last.visible = false


# ---------------------------------------------------------------- jedes Bild

func _foam_tick(delta: float) -> void:
	for name_ in _foam:
		var f: Dictionary = _foam[name_]
		f["now"] = move_toward(f["now"], f["goal"], delta * float(f["rate"]))
		var n := f["node"] as Node3D
		n.visible = f["now"] > 0.01
		if n.visible:
			var m := f["mat"] as ShaderMaterial
			m.set_shader_parameter("grow", f["now"])
			m.set_shader_parameter("clock", _clock)
			m.set_shader_parameter("sag", (1.0 - float(f["now"])) if f["goal"] == 0.0 else 0.0)
			m.set_shader_parameter("knead", 1.0 if name_ == "hat" and stage in [SHAMPOO, KNEAD] and s > 0.3 else 0.0)


## Wasser prallt auf dem Kopf ab
func _water(inside: bool) -> void:
	if hair and shower.water and inside and _once("wet"):
		hair.wetness(1.0)
	var c := body_point(Vector3(0, 1.29, 0), "head")
	var l := shower.to_local(c)
	shower.head = Vector4(l.x, l.y, l.z, 0.35)
	_splash.global_position = c + Vector3(0, 0.34 + 0.2 * float(_foam["hat"]["now"]), 0)
	_splash.emitting = shower.water and inside


## Umriss auf dem Vorhang: Rumpf, Beine, Kopf, Unterarme (höchstens sechs Teile)
func _shadow(on: bool) -> void:
	if not on:
		shower.set_shadow([])
		return
	var caps := []
	caps.append([body_point(Vector3(0, 0.66, 0)), body_point(Vector3(0, 0.94, 0)), 0.2, 0.9])
	for i in 2:
		caps.append([(scout._legs[i][2] as Node3D).global_position, (scout._legs[i][0] as Node3D).global_position, 0.088, 0.85])
	var head := body_point(Vector3(0, 1.29, 0), "head")
	caps.append([head, head + Vector3(0, 0.02, 0), 0.28, 0.9])
	for i in 2:
		caps.append([(scout._arms[i][1] as Node3D).global_position, hand_xf(i) * Vector3(0, -0.05, 0), 0.062, 0.95])
	shower.set_shadow(caps)


func _tuft_tick(delta: float) -> void:
	if _tuft_v != Vector3.INF:
		# im Bogen davon, landet und zerfällt
		_tuft_v.y -= 7.0 * delta
		_tuft.global_position += _tuft_v * delta
		if _tuft.global_position.y < room.global_position.y + 0.04:
			_tuft.global_position.y = room.global_position.y + 0.04
			_tuft_v = Vector3(0, -0.01, 0)
			_tuft.scale *= 1.0 - 1.6 * delta
			if _tuft.scale.x < 0.15:
				_tuft.visible = false
				_tuft_v = Vector3.INF
		return
	_tuft.visible = _tuft_on
	if _tuft_on:
		_tuft.global_transform = (scout.neck.get_child(0) as Node3D).global_transform.translated_local(CROWN + Vector3(0, 0.01, 0))
		_tuft.scale = Vector3.ONE


## Letzte Tropfen: aus der Brause, solange er noch darunter steht, dann von ihm selbst, bis er trocken ist
func _drip_tick(delta: float) -> void:
	_drip_t -= delta
	var wet: bool = stage in [OUT, SHAKE, COLD] and not shower.water
	if wet and _drip_t <= 0.0:
		_drip_t = 0.45
		for d in _drips:
			if not d.visible:
				d.visible = true
				d.set_meta("v", 0.0)
				if stage == OUT and s < 1.6:
					d.position = AT + Shower.HEAD + Vector3(randf_range(-0.05, 0.05), -0.02, randf_range(-0.05, 0.05))
				else:
					d.global_position = hand_pos(randi() % 2) + Vector3(0, -0.1, 0)
				break
	for d in _drips:
		if d.visible:
			var v: float = d.get_meta("v") + 9.0 * delta
			d.set_meta("v", v)
			d.position.y -= v * delta
			if d.position.y < 0.02:
				d.visible = false


## Schütteln wie ein Hund: Hüfte zuerst, dann Brust, der Kopf schleudert nach. Geht an den Federn der Figur vorbei (die sind dafür zu träge).
func _twist() -> void:
	if stage != SHAKE or s > 1.35:
		return
	var k := smoothstep(0.05, 0.3, s) * (1.0 - smoothstep(0.85, 1.35, s))
	var a := s * 23.0
	for part in [["hy", 0.30, 0.0], ["cy", 0.32, 0.6], ["ny", 0.5, 1.3], ["nz", 0.16, 1.9], ["cz", 0.06, 1.0]]:
		scout._springs[part[0]] = Vector2(sin(a - part[2]) * part[1] * k, 0.0)


func hands(_delta: float) -> bool:
	_twist()
	var S := scout
	var put := func(i: int, p: Vector3, w := 1.0, part := "chest") -> void:
		hand(i, body_point(p, part), w)
	var free := not _at_work() and stage != DRY
	if free and npc["held"] == "":
		S.hand_goal[0] = {}
		S.hand_goal[1] = {}
	# auffangen, was über den Vorhang geflogen kommt
	if prop != null and not _fly.is_empty() and not _fly["home"]:
		put.call(1, Vector3(0.2, 1.32, -0.26))
	if _reach:
		for i in 2:
			put.call(i, Vector3(-0.12 if i == 0 else 0.12, 0.95, -0.38))
	match stage:
		SOAP:
			var w := s * 7.5
			# erst Wangen und Hals, dann unter dem hochgestreckten Arm
			var lift := smoothstep(1.2, 1.4, s) * (1.0 - smoothstep(2.1, 2.3, s))
			var r := Vector3(0.15 + 0.055 * sin(w), 1.09 + 0.05 * cos(w), -0.33)
			put.call(1, r.lerp(Vector3(-0.13 + 0.02 * sin(w), 1.0 + 0.06 * sin(w), -0.24), lift))
			put.call(0, Vector3(-0.15 - 0.055 * sin(w + 2.0), 1.09 + 0.05 * cos(w + 2.0), -0.33).lerp(Vector3(-0.30, 1.33, -0.10), lift))
		SHAMPOO, KNEAD:
			if stage == SHAMPOO and s < 0.76:
				put.call(1, Vector3(0.25, 1.34, -0.12))
			else:
				_knead(put, 1.0)
		RINSE:
			if shower.water:
				# mit beiden Händen von oben nach unten übers Gesicht streichen
				var u := cos(s * 5.6)
				var fade := 1.0 - smoothstep(2.1, 2.6, s)
				for i in 2:
					var m := -1.0 if i == 0 else 1.0
					put.call(i, Vector3(m * (0.145 - 0.02 * u), 1.16 + 0.08 * u, -0.335), fade)
		DRY:
			if s < 1.46:
				var up := smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(1.2, 1.42, s))
				var rub := sin((s - 0.2) * 17.0) * smoothstep(0.24, 0.36, s) * (1.0 - smoothstep(1.05, 1.2, s))
				for i in 2:
					var m := -1.0 if i == 0 else 1.0
					put.call(i, Vector3(m * 0.12, 0.92, -0.36).lerp(Vector3(m * 0.3, 1.29 + m * rub * 0.03, -0.15 - m * rub * 0.045), up))
			elif s < 2.0 and _at_work():
				var pat := sin(s * 16.0) * 0.03
				for i in 2:
					put.call(i, Vector3((-0.1 if i == 0 else 0.1) + pat, 0.86, -0.34))
	if prop != null and _fly.is_empty() and prop_id != "petseta" and stage in [SOAP, SHAMPOO]:
		prop.global_transform = _grip()
	return true


func _knead(put: Callable, w: float) -> void:
	# (weiter hinten oder höher kippen die Armwinkel um, dann fuchteln die Arme)
	for i in 2:
		var m := -1.0 if i == 0 else 1.0
		var ph := s * 8.0 + (PI if i == 0 else 0.0)
		put.call(i, Vector3(m * (0.29 + 0.012 * sin(ph * 2.0)), 1.325 + 0.022 * sin(ph), -0.15 + 0.03 * cos(ph)), w)
