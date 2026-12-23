extends "res://scripts/missions/mission_fx.gd"
## Zähne putzen. Die Tube kommt in die linke Hand des Spielers, klappt auf und legt eine Wurst Zahnpasta auf die Borsten.
## Giannis dreht sich dem Spieler zu, nimmt die Bürste, putzt vorn, links, rechts, auf und ab (die Borsten liegen an den
## Zähnen, der Griff in der Hand), spuckt ins Becken und zeigt dann seine sauberen Zähne.
##
## Alles, was an einer Hand oder am Kopf hängt, wird erst in _process gesetzt (nach Figur und Spieler, siehe process_priority):
## dann stimmt der Kontakt in jedem Bild.

const FaceFx := preload("res://scripts/scout/scout_face_fx.gd")

const BRUSH := "odontovourtsa"
const PASTE := "odontokrema"
## Bürste (eigene Koordinaten: Kopf bei −z, Borsten nach +y): Borstenspitzen, Griffmitte, Anfang und Länge der Zahnpasta
const TIPS := Vector3(0, 0.033, -0.075)
const GRIP := Vector3(0, 0.0066, 0.048)
const WORM_AT := Vector3(0, 0.038, -0.1)
const WORM_LEN := 0.05
## In Giannis' Hand etwas größer, sonst verschwindet sie im Fäustling
const BIG := 1.2

## Zeiten der Tube (s seit dem Klick)
const T_THERE := 0.34
const T_PRESS := 0.46
const T_OFF := 1.02
const T_BACK := 1.12
const T_HOME := 1.52
## Zeiten beim Putzen (s seit dem Handgriff „brush“, der 3 s dauert; bei −0.45 fliegt die Bürste los)
const T_BRUSH := 0.1
const T_TURN := 1.95
const T_SPIT := 2.5
const T_UP := 2.78
const STROKE := 3.1

var _who := 0
var _sq := INF             # Beginn der Tube (Zeit t)
var _sq_from := Transform3D()
var _tube: Node3D
var _lid: Node3D
var _nozzle: Node3D
var _aborted := false
var _pasted := false       # Zahnpasta liegt schon ganz auf der Bürste
var _worm_mesh: ArrayMesh
var _worm_mat: StandardMaterial3D
var _hand_w := 0.0         # linke Hand im Bild
var _raise := 0.0          # rechte Hand hebt die Bürste vor die Augen
var _raised := Vector3.INF

var _give := INF           # Beginn der Übergabe
var _act := INF            # Beginn des Putzens
var _fin := INF
var _from := Transform3D()
var _flew_from := Vector3.INF
var _home_from := Transform3D()
var _homing := false
var _yaw_v := 0.0
var _turned := false
var _side := 0.0
var _faces := 0.0
var _contact := Vector3.ZERO
var _into := Vector3.FORWARD
var _foam: MultiMeshInstance3D
var _foam_w := 0.0
var _cheek: Array[MeshInstance3D] = []
var _bubbles: CPUParticles3D
var _spit: MeshInstance3D
var _puddle: MeshInstance3D
var _stars: Array[MeshInstance3D] = []
var _once := {}
var _head: Node3D

## Schaum um den Mund: [Winkel zur Seite, Höhe, Halbmesser, ab wann (0..1)]
const FOAM := [[0.0, -0.44, 0.024, 0.1], [0.12, -0.43, 0.022, 0.25], [-0.12, -0.43, 0.023, 0.2], [0.22, -0.36, 0.021, 0.35],
	[-0.22, -0.36, 0.02, 0.4], [0.06, -0.48, 0.018, 0.5], [-0.07, -0.5, 0.02, 0.6], [0.27, -0.27, 0.015, 0.7], [-0.27, -0.27, 0.016, 0.75],
	[0.17, -0.47, 0.015, 0.8], [-0.19, -0.45, 0.014, 0.65], [0.01, -0.55, 0.014, 0.85]]


func begin() -> void:
	process_priority = 100
	_head = scout.neck.get_child(0)
	_make_worm()
	_make_tube()
	_make_face()


# ---------------------------------------------------------------- Bauteile

## Wurst Zahnpasta mit roten und türkisen Streifen, vorn eine kleine Spitze. Beginnt bei 0 und läuft nach +z.
func _make_worm() -> void:
	var pts := []
	var radii := []
	var n := 30
	for i in n + 1:
		var u := float(i) / n
		var wave := absf(sin(u * PI * 3.0))
		pts.append(Vector3(sin(u * PI * 3.0) * 0.003, wave * 0.0035, u * WORM_LEN))
		radii.append(0.0092 + 0.0028 * wave)
	# die Spitze: dreht sich nach oben ein
	for i in 8:
		var a := (i + 1) / 8.0
		pts.append(Vector3(0, 0.002 + a * 0.017, WORM_LEN + 0.005 * sin(a * PI) - 0.006 * a))
		radii.append(lerpf(0.009, 0.0014, a))
	var plain := Mesh3.tube(pts, radii, 12)
	var arr := plain.surface_get_arrays(0)
	var colors := PackedColorArray()
	for i in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
		var j := posmod(i % 13 + i / 13 / 3, 12)
		colors.append(Color(0.93, 0.3, 0.34) if j in [0, 1] else (Color(0.3, 0.78, 0.74) if j in [6, 7] else Color(0.98, 0.98, 0.97)))
	arr[Mesh.ARRAY_COLOR] = colors
	_worm_mesh = ArrayMesh.new()
	_worm_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_worm_mat = Items.mat(Color.WHITE)
	_worm_mat.vertex_color_use_as_albedo = true
	_worm_mat.vertex_color_is_srgb = true
	_worm_mat.roughness = 0.4


## Eine zweite Tube (die echte wird solange versteckt) mit Klappdeckel und Tülle.
func _make_tube() -> void:
	_tube = Items.visual(PASTE, false)
	add_child(_tube)
	_nozzle = Node3D.new()
	_tube.add_child(_nozzle)
	Items.mesh(_nozzle, Mesh3.capsule(0.0085, 0.006, 0.014, 12), Vector3.ZERO, Color(0.97, 0.97, 0.98))
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.0, -0.017)
	_tube.add_child(_lid)
	Items.mesh(_lid, Mesh3.blob(Vector3(0.018, 0.0035, 0.018), 3.0, 6, 18), Vector3(0, -0.001, 0.017), Color(0.3, 0.75, 0.72))
	_tube.visible = false


func _make_face() -> void:
	var white := Items.mat(Color(0.99, 1.0, 1.0))
	white.emission_enabled = true
	white.emission = Color(0.9, 0.95, 1.0)
	white.emission_energy_multiplier = 0.32
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 14
	ball.rings = 7
	ball.material = white
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = FOAM.size()
	_foam = MultiMeshInstance3D.new()
	_foam.multimesh = mm
	_foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_foam.visible = false
	_head.add_child(_foam)
	# Farbe wie Scout._recolor (dort steckt sie in den Eckpunkten)
	var arr := Mesh3.blob(Vector3(0.048, 0.03, 0.01), 2.0, 6, 12).surface_get_arrays(0)
	var tones := PackedColorArray()
	tones.resize((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	tones.fill(((scout._mat("cheek") as ShaderMaterial).get_shader_parameter("color") as Color).srgb_to_linear())
	arr[Mesh.ARRAY_COLOR] = tones
	var cheek := ArrayMesh.new()
	cheek.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	# Wangen: Hautkissen, die von innen herausgedrückt werden
	for side: float in [-1.0, 1.0]:
		var c := MeshInstance3D.new()
		c.mesh = Mesh3.blob(Vector3(0.075, 0.062, 0.05), 2.0, 10, 18)
		c.material_override = scout._mat("skin")
		c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var p: Array = Scout.head_point(-0.25, 0.56 * side, -0.055)
		c.transform = Scout._frame(p[0], p[1])
		c.set_meta("rest", c.transform)
		# der Wangenfleck liegt obenauf, sonst verschwände er unter dem Kissen
		var spot := MeshInstance3D.new()
		spot.mesh = cheek
		spot.material_override = scout._baked_mat
		spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spot.position = Vector3(0, 0.008, 0.045)
		c.add_child(spot)
		c.visible = false
		_head.add_child(c)
		_cheek.append(c)
	# Bläschen am Mund
	_bubbles = CPUParticles3D.new()
	var small := SphereMesh.new()
	small.radius = 0.012
	small.height = 0.024
	small.radial_segments = 8
	small.rings = 4
	small.material = white
	_bubbles.mesh = small
	_bubbles.amount = 12
	_bubbles.lifetime = 0.8
	_bubbles.emitting = false
	_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_bubbles.emission_sphere_radius = 0.03
	_bubbles.direction = Vector3.UP
	_bubbles.spread = 80.0
	_bubbles.initial_velocity_min = 0.08
	_bubbles.initial_velocity_max = 0.22
	_bubbles.gravity = Vector3(0, -0.35, 0)
	_bubbles.scale_amount_min = 0.4
	_bubbles.scale_amount_max = 1.2
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0.2)); fade.add_point(Vector2(0.2, 1)); fade.add_point(Vector2(0.75, 0.9)); fade.add_point(Vector2(1, 0))
	_bubbles.scale_amount_curve = fade
	_bubbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bubbles)
	# der Schaum, den er ausspuckt, und was davon kurz im Becken liegt
	_spit = MeshInstance3D.new()
	_spit.mesh = ball
	_spit.visible = false
	add_child(_spit)
	_puddle = MeshInstance3D.new()
	_puddle.mesh = ball
	_puddle.visible = false
	add_child(_puddle)
	# Funkeln auf den Zähnen
	var shine := StandardMaterial3D.new()
	shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shine.albedo_color = Color(1.0, 0.99, 0.9)
	shine.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 2:
		var s := MeshInstance3D.new()
		s.mesh = FaceFx.flat(FaceFx.star_pts(0.068 - i * 0.026, 0.015 - i * 0.005, 4))
		s.material_override = shine
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.visible = false
		var p: Array = Scout.head_point(-0.24 - i * 0.1, [0.17, -0.12][i], 0.035)
		s.transform = Scout._frame(p[0], p[1])
		s.set_meta("rest", s.transform)
		_head.add_child(s)
		_stars.append(s)


# ---------------------------------------------------------------- Einstiege

func step_done(i: int, who: int, _item: String) -> void:
	if i != 1:
		return
	_who = who
	if t <= 0.0:
		# schon vorher passiert (später dazugekommen)
		_pasted = true
		return
	_sq = t
	_sq_from = _source(PASTE)


func act(what: String, _seconds: float) -> bool:
	if what != "brush":
		return false
	_act = t
	if _give == INF and room.visible:
		_take_over()
	return true


func finish() -> void:
	quiet()
	_fin = t if t > 0.0 else -100.0


func end() -> void:
	_show_source(PASTE, true)
	for n in [_foam, _bubbles] + _cheek + _stars:
		if is_instance_valid(n):
			(n as Node).queue_free()
	if not is_instance_valid(scout):
		return
	for f in ["teeth", "grin"]:
		(scout._face[f] as Node3D).scale = Vector3.ONE
	(scout._face["grin"].get_child(1) as Node3D).scale = Vector3.ONE
	if k.peers.has(_who):
		(k.peers[_who]["scout"] as Scout).hand_goal[0] = {}
	var it := _brush_item()
	if not it.is_empty():
		(it["visual"] as Node3D).transform = Transform3D()
	_turn_back()


# ---------------------------------------------------------------- Werkzeug

func _source(id: String) -> Transform3D:
	return (k.source_looks[id] as Node3D).global_transform


## Das Ding auf seinem Platz zeigen oder verstecken (seine Teile: über das Ganze bestimmt kitchen.gd)
func _show_source(id: String, on: bool) -> void:
	for c in (k.source_looks[id] as Node3D).get_children():
		if c is Node3D:
			(c as Node3D).visible = on


func _brush_item() -> Dictionary:
	for uid in k.items:
		if k.items[uid]["id"] == BRUSH:
			return k.items[uid]
	return {}


## Die Zahnpasta auf einer Bürste: aus dem Klecks (house.decorate) wird die Wurst, g = wie viel davon schon da ist
func _style_paste(visual: Node3D, g: float) -> void:
	for c in visual.get_children():
		if c is MeshInstance3D:
			var m := c as MeshInstance3D
			if m.mesh != _worm_mesh:
				m.mesh = _worm_mesh
				m.material_override = _worm_mat
				m.position = WORM_AT
			m.visible = g > 0.01
			m.scale = Vector3(minf(g * 5.0, 1.0), minf(g * 5.0, 1.0) * lerpf(0.75, 1.0, g), maxf(g, 0.02))


func _first(what: String, on: bool) -> bool:
	if not on or _once.has(what):
		return false
	_once[what] = true
	return true


## Zeit im Putzen; vor dem Beginn negativ (Übergabe)
func _bt() -> float:
	if _act != INF:
		return t - _act
	return minf(t - _give - 0.45, 0.0)


# ---------------------------------------------------------------- vor Figur und Spieler

func tick(delta: float) -> void:
	var it := _brush_item()
	if not it.is_empty() and not (it["node"] as Node).child_entered_tree.is_connected(_new_look):
		(it["node"] as Node).child_entered_tree.connect(_new_look)
	_tick_tube(it)
	if _give == INF and _pasted and _fin == INF and _comes_to_me(it):
		_take_over()
	if _give != INF and _act == INF and t - _give > 1.3:
		# doch nicht für ihn (geworfen)
		_give = INF
		drop_prop()
	_tick_body(delta)


## Die Bürste hat ein neues Aussehen bekommen (house.decorate): die Zahnpasta noch im selben Bild anpassen
func _new_look(_node: Node) -> void:
	_paste_look.call_deferred()


func _paste_look() -> void:
	var it := _brush_item()
	if not it.is_empty():
		_style_paste(it["visual"], 1.0 if _pasted else (smoothstep(T_PRESS, T_OFF - 0.06, t - _sq) if _sq != INF else 0.0))


func _tick_tube(it: Dictionary) -> void:
	_paste_look()
	if _sq == INF:
		return
	var s := t - _sq
	# Bürste weg oder die Tube selbst genommen: gleich zurück damit
	if not _aborted and s < T_BACK and (it.is_empty() or int(it["holder"]) != _who):
		_aborted = true
		_sq = t - T_BACK
		_sq_from = _tube.global_transform
		s = T_BACK
	if s >= T_OFF or _aborted:
		_pasted = true
	var at := _tube.global_position
	if _first("press", s > T_PRESS):
		k.sfx.play("plop", at, 0.1, -3.0)
	if _first("tip", s > T_OFF):
		k.sfx.play("plop", at, 0.2, -6.0)
	if s > T_HOME + 0.02:
		_sq = INF
		_tube.visible = false
		_show_source(PASTE, true)
		k.sfx.play("put", at, 0.1, -8.0)
		if k.peers.has(_who):
			(k.peers[_who]["scout"] as Scout).hand_goal[0] = {}
		if not it.is_empty():
			(it["visual"] as Node3D).transform = Transform3D()
		return
	_tube.visible = true
	_show_source(PASTE, false)
	# die Bürste dreht sich in der Hand: Borsten zum Betrachter, quer ins Bild
	if not it.is_empty() and int(it["holder"]) == _who:
		var w := smoothstep(0.05, T_THERE, s) * (1.0 - smoothstep(T_BACK, T_HOME, s))
		var pivot := Vector3(0, 0.017, 0.03)
		(it["visual"] as Node3D).transform = Transform3D(Basis(), pivot) \
			* Transform3D(Basis.from_euler(Vector3(0.3, 0.75, 0.12) * w), Vector3.ZERO) * Transform3D(Basis(), -pivot)


## Fliegt die Bürste gerade zu ihm? (Geworfen fliegt sie auch von allein, aber woandershin.)
func _comes_to_me(it: Dictionary) -> bool:
	if it.is_empty() or not it["busy"] or int(it["holder"]) != 0:
		_flew_from = Vector3.INF
		return false
	var at: Vector3 = (it["node"] as Node3D).global_position
	if _flew_from == Vector3.INF:
		_flew_from = at
		return false
	var way := (at - _flew_from) * Vector3(1, 0, 1)
	var to := ((npc["node"] as Node3D).global_position - _flew_from) * Vector3(1, 0, 1)
	return way.length() > 0.004 and way.normalized().dot(to.normalized()) > 0.985


## Er nimmt die Bürste: das fliegende Original verschwindet, die eigene übernimmt genau an seiner Stelle.
func _take_over() -> void:
	_give = t if _act == INF else t - 0.45
	var it := _brush_item()
	if it.is_empty():
		return
	_from = (it["node"] as Node3D).global_transform * (it["visual"] as Node3D).transform
	prop_auto = false
	take_prop(BRUSH)
	prop.global_transform = _from
	_style_paste(prop, 1.0)


# ---------------------------------------------------------------- Giannis

## Wohin er sich dreht: zum Spieler, etwas daran vorbei (der ist dann links von ihm und sieht Mund, Bürste und Hand)
func _yaw_to_player() -> float:
	var who := _who if k._present(_who) else int(k.my_id)
	var to: Vector3 = k._player_pos(who) - (npc["node"] as Node3D).global_position
	return atan2(-to.x, -to.z) - 0.3


func _tick_body(delta: float) -> void:
	var node := npc["node"] as Node3D
	var ready: bool = settled() and posture() == "stand" and npc["at"] == "sink"
	var b := _bt() if _give != INF else -INF
	var f := t - _fin if _fin != INF else -INF
	if not ready or (_give == INF and not _waiting()) or f > 6.0:
		if _turned:
			_turn_back()
		return
	_turned = true
	quiet()
	# ---- drehen
	var goal := _yaw_to_player()
	if b > T_TURN and b < T_UP and f < 0.0:
		# nicht ganz zum Becken: so sieht der Spieler ihn beim Spucken von der Seite
		_side = signf(angle_difference(0.0, goal))
		goal = 0.4 * _side
	var diff := angle_difference(node.rotation.y, goal)
	var fast := 7.5 if b > T_TURN else 5.0
	npc["motion"]._stand_yaw = goal
	_yaw_v = move_toward(_yaw_v, clampf(diff * 9.0, -fast, fast), delta * 70.0)
	node.rotation.y += _yaw_v * delta
	scout.turn_rate = _yaw_v
	# ---- Blick
	var eyes: Vector3 = k._player_pos(_who if k._present(_who) else int(k.my_id)) + Vector3(0, 1.45, 0)
	if b > T_TURN and b < T_UP and f < 0.0:
		look_to(_basin(), 0.3, 1.0)
	else:
		look_to(eyes, 0.3, 0.6)
	# ---- Gesicht
	if f >= 0.0:
		_smile(f)
	elif _give == INF:
		# die Bürste ist fertig: er zeigt schon einmal die Zähne
		face_for({"eyes": "sclera", "mouth": "teeth", "brow_r": 0.6, "lid": 0.0}, 0.3)
		_grit(1.15)
	else:
		_brushing(b, delta)


## Die Zahnpasta ist drauf, die Bürste noch beim Spieler, und der ist in der Nähe
func _waiting() -> bool:
	if not _pasted or house.finished[key]:
		return false
	var it := _brush_item()
	return not it.is_empty() and int(it["holder"]) != 0 \
		and k._player_pos(int(it["holder"])).distance_to((npc["node"] as Node3D).global_position) < 2.8


func _grit(s: float) -> void:
	(scout._face["teeth"] as Node3D).scale = Vector3(s, s, 1.6)


## Weich wieder zum Becken (dreht npc_motion.gd zu Ende)
func _turn_back() -> void:
	_turned = false
	_yaw_v = 0.0
	scout.turn_rate = 0.0
	quiet(false)
	var mo = npc["motion"]
	if mo.move == "" and mo.posture == "stand" and npc["at"] == "sink":
		mo._stand_yaw = (npc["node"] as Node3D).rotation.y if house.finished[key] else 0.0


## Wo am Kopf die Borsten gerade putzen: [Winkel zur Seite (+ = seine rechte), Höhe]
func _stroke(b: float) -> Vector2:
	var s := sin((b - T_BRUSH) * TAU * STROKE)
	var left := smoothstep(0.62, 0.72, b) * (1.0 - smoothstep(1.02, 1.14, b))
	var right := smoothstep(1.02, 1.14, b) * (1.0 - smoothstep(1.44, 1.54, b))
	var up := smoothstep(1.44, 1.54, b)
	var az := lerpf(0.11, 0.075, left + right) * (1.0 - up) * s - 0.26 * left + 0.22 * right
	return Vector2(az, -0.3 + up * 0.075 * s + (left + right) * 0.02 * cos((b - T_BRUSH) * TAU * STROKE))


func _brushing(b: float, delta: float) -> void:
	var on := smoothstep(0.0, T_BRUSH, b) * (1.0 - smoothstep(T_TURN - 0.08, T_TURN + 0.05, b))
	var st := _stroke(maxf(b, 0.0))
	# Gesicht: Zähne zeigen, dann volle Backen, dann spucken
	if b < T_TURN:
		face_for({"eyes": "sclera" if b < 0.6 else "happy", "mouth": "teeth", "brow_r": 0.5, "lid": 0.0, "blush": 0.0}, 0.3)
		_grit(lerpf(1.15, 1.5, on))
	elif b < T_SPIT - 0.05:
		face_for({"eyes": "closed", "mouth": "pout", "brow_r": 0.4}, 0.3)
	else:
		face_for({"eyes": "closed", "mouth": "o" if b < T_UP else "smile", "brow_r": 0.2}, 0.3)
	# Kopf geht mit den Strichen mit
	if on > 0.5 and _first("n%d" % int(b * STROKE * 2.0), true):
		scout._kick("nz", 0.5 * (1.0 if int(b * STROKE * 2.0) % 2 == 0 else -1.0))
	# Backen: beim Putzen drückt die Bürste von innen, beim Spülen beide abwechselnd
	var rinse := smoothstep(T_TURN, T_TURN + 0.12, b) * (1.0 - smoothstep(T_SPIT - 0.05, T_SPIT + 0.05, b))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var press := on * smoothstep(0.08, 0.3, st.x * side) + rinse * (0.75 + 0.25 * side * sin(b * 24.0))
		_puff(i, press)
	# Schaum wächst, beim Spucken ist er weg
	_foam_w = smoothstep(0.2, 1.8, b) * (1.0 - smoothstep(T_SPIT - 0.04, T_SPIT + 0.14, b))
	_set_foam(b)
	_bubbles.emitting = on > 0.5 and b > 0.3
	for n in 4:
		if _first("shake%d" % n, b > 0.12 + n * 0.45):
			k.sfx.play("shake", _contact, 0.12, -5.0)
	# über das Becken beugen
	var lean := smoothstep(T_TURN + 0.15, T_SPIT - 0.05, b) * (1.0 - smoothstep(T_UP - 0.08, T_UP + 0.12, b))
	_lean("cx", -0.42 * lean)
	_lean("hx", -0.22 * lean)
	if prop != null:
		_style_paste(prop, 1.0 - smoothstep(0.1, 0.8, b))
		(prop.get_child(prop.get_child_count() - 1) as Node3D).visible = b < 0.8
	_spitting(b - T_SPIT)


## Oberkörper weiter beugen, als die Haltung es tut: die Feder dorthin stellen, zurück schwingt sie von selbst
func _lean(spring: String, x: float) -> void:
	if x < -0.001:
		var s: Vector2 = scout._springs.get(spring, Vector2.ZERO)
		if s.x > x:
			scout._springs[spring] = Vector2(x, 0.0)


func _puff(i: int, w: float) -> void:
	var c := _cheek[i]
	c.visible = w > 0.02
	c.transform = (c.get_meta("rest") as Transform3D).translated_local(Vector3(0, 0, 0.036 * w))


func _set_foam(b: float) -> void:
	_foam.visible = _foam_w > 0.01
	if not _foam.visible:
		return
	for i in FOAM.size():
		var d: Array = FOAM[i]
		var g := smoothstep(float(d[3]) * 0.8, float(d[3]) * 0.8 + 0.25, _foam_w) * (1.0 + 0.1 * sin(b * 9.0 + i * 1.7))
		var p: Array = Scout.head_point(d[1], d[0], 0.004)
		_foam.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * maxf(float(d[2]) * 1.35 * g, 0.0001)), p[0]))


## u = Zeit seit dem Spucken: ein Klecks fliegt ins Becken, bleibt kurz liegen und läuft ab
func _spitting(u: float) -> void:
	const FALL := 0.2
	var drain := _basin()
	if _first("spit", u >= 0.0):
		_spit.set_meta("from", _mouth(Vector2(0, -0.32), 0.03).origin)
		k.sfx.play("plop", drain, 0.1, 2.0)
	_spit.visible = u >= 0.0 and u < FALL
	if _spit.visible:
		var a := u / FALL
		_spit.global_position = (_spit.get_meta("from") as Vector3).lerp(drain, a) + Vector3(0, 0.05 * sin(a * PI), 0)
		_spit.scale = Vector3(0.022, 0.03, 0.022) * lerpf(0.8, 1.1, a)
	if _first("splash", u >= FALL):
		k._drops(drain + Vector3(0, 0.03, 0), 12, 0.9)
		k.sfx.play("pour", drain, 0.1, -4.0)


## Dort landet der Schaum im Becken
func _basin() -> Vector3:
	return room.to_global(Vector3(-0.13 * _side, 0.8, -2.64))


func _tick_puddle() -> void:
	var u := t - _act - T_SPIT - 0.2 if _act != INF else -1.0
	_puddle.visible = u >= 0.0 and u < 1.4
	if _puddle.visible:
		var r := smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.5, 1.4, u))
		_puddle.global_position = _basin() - Vector3(0, 0.005, 0)
		_puddle.scale = Vector3(0.075 * r, 0.012 * r, 0.06 * r) + Vector3.ONE * 0.0005


## Saubere Zähne: breites Lächeln, zwei kleine Funken, dann der Jubel; das Lächeln bleibt
func _smile(f: float) -> void:
	_foam_w = 0.0
	_foam.visible = false
	_bubbles.emitting = false
	for i in 2:
		_puff(i, 0.0)
	var wide := smoothstep(0.05, 0.3, f)
	var face := {"mouth": "grin", "blush": 0.5}
	if f < 1.7 or f > 3.8:
		face["eyes"] = "happy"
	face_for(face, 0.3)
	(scout._face["grin"] as Node3D).scale = Vector3(1, 1, 1) * (lerpf(0.8, 1.3, wide) + 0.12 * sin(f * 14.0) * exp(-f * 5.0))
	# die obere Zahnreihe größer als sonst: die sieht man blitzen
	(scout._face["grin"].get_child(1) as Node3D).scale = Vector3(1.04, lerpf(1.0, 1.9, wide), 1)
	if _first("cheer", f > 1.7):
		scout.play_emote("cheer")
	if _first("ting", f > 0.4):
		k.sfx.play("good", _head.global_position, 0.0, -4.0)


func _tick_stars() -> void:
	var f := t - _fin if _fin != INF else -1.0
	for i in 2:
		var s := _stars[i]
		# zweimal kurz nacheinander, später ab und zu wieder
		var u := (f - 0.35 - i * 0.28) if f < 3.6 else fmod(f - 3.6 - i * 0.3, 3.2)
		var w := sin(clampf(u / 0.75, 0.0, 1.0) * PI) if f > 0.0 and _turned else 0.0
		s.visible = w > 0.02
		if s.visible:
			s.transform = (s.get_meta("rest") as Transform3D).rotated_local(Vector3(0, 0, 1), u * 1.1).scaled_local(Vector3.ONE * w)


# ---------------------------------------------------------------- Hände der Figur

## Punkt auf dem Gesicht (Weltkoordinaten), Blickrichtung +z nach außen
func _mouth(at: Vector2, off := 0.0) -> Transform3D:
	var p: Array = Scout.head_point(at.y, at.x, off)
	return _head.global_transform * Scout._frame(p[0], p[1])


## 1 = die Bürste ist am Mund
func _at_mouth(b: float) -> float:
	return smoothstep(-0.12, T_BRUSH + 0.04, b) * (1.0 - smoothstep(T_TURN - 0.02, T_TURN + 0.3, b))


func hands(_delta: float) -> bool:
	if not _turned:
		return false
	var ready := at_scout(Vector3(0.2, 0.96, -0.36))
	if _give == INF:
		# Hand auf: gib mir die Bürste
		hand(1, at_scout(Vector3(0.17, 0.93 + 0.012 * sin(t * 4.0), -0.38)), 1.0, true)
		return true
	if _fin != INF:
		return false
	var b := _bt()
	var mw := _at_mouth(b)
	var m := _mouth(_stroke(clampf(b, 0.0, T_TURN)))
	var grip := m.origin + m.basis * Vector3(-0.13, -0.06, 0.05)
	hand(1, ready.lerp(grip, mw))
	# beim Spucken hält er sich am Becken fest
	var rim := smoothstep(T_TURN + 0.1, T_TURN + 0.35, b) * (1.0 - smoothstep(T_UP - 0.1, T_UP + 0.1, b))
	if rim > 0.0:
		hand(0, room.to_global(Vector3(-0.22, 0.95, -2.44)), rim)
	return true


# ---------------------------------------------------------------- nach Figur und Spieler: was in Händen liegt

func _process(delta: float) -> void:
	if not room.visible:
		if prop != null and _fin != INF and t - _fin > 0.7:
			drop_prop()
		return
	_place_brush()
	_place_tube(delta)
	_tick_puddle()
	_tick_stars()


func _place_brush() -> void:
	if prop == null:
		return
	var hc := hand_xf(1) * Vector3(0, -0.052, 0)
	if _fin != INF:
		# zurück an ihren Platz
		if not _homing:
			_homing = true
			_home_from = prop.global_transform
		var u := (t - _fin) / 0.6
		var home := _source(BRUSH)
		prop.global_transform = _fly(_home_from, home, smoothstep(0.0, 1.0, u), 0.25)
		if (k.source_looks[BRUSH] as Node3D).visible or u > 1.6:
			drop_prop()
		return
	var b := _bt()
	# in der Hand vor der Brust: Kopf nach oben, Borsten zu ihm
	var sb := scout.global_basis.orthonormalized()
	var held := Transform3D((sb * Basis(Vector3(1, 0, 0), Vector3(0, -0.25, 1).normalized(), Vector3(0, -1, -0.25).normalized())).orthonormalized(), Vector3.ZERO)
	held.basis = held.basis.scaled(Vector3.ONE * BIG)
	held.origin = hc - held.basis * GRIP
	# am Mund: Borsten auf den Zähnen, der Griff läuft durch die Hand
	var m := _mouth(_stroke(clampf(b, 0.0, T_TURN)), 0.012)
	_contact = m.origin
	_into = -m.basis.z
	var y := _into.normalized()
	var along := hc - m.origin - y * (GRIP.y - TIPS.y) * BIG
	var z := (along - y * along.dot(y)).normalized()
	var bas := Basis(y.cross(z), y, z).scaled(Vector3.ONE * BIG)
	var mouth := Transform3D(bas, m.origin - bas * TIPS)
	var xf := _mix(held, mouth, _at_mouth(b))
	var fl := (t - _give) / 0.42
	if fl < 1.0:
		xf = _fly(_from, xf, smoothstep(0.0, 1.0, fl), 0.14)
	prop.global_transform = xf
	_bubbles.global_position = m.origin


static func _mix(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	var s := lerpf(a.basis.get_scale().x, b.basis.get_scale().x, w)
	return Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), w)).scaled(Vector3.ONE * s), a.origin.lerp(b.origin, w))


static func _fly(a: Transform3D, b: Transform3D, w: float, high: float) -> Transform3D:
	var xf := _mix(a, b, w)
	xf.origin.y += sin(w * PI) * high
	return xf


## Tube über den Borsten, von der linken Hand gehalten und gedrückt
func _place_tube(delta: float) -> void:
	var mine: bool = _who == k.my_id
	var s := t - _sq if _sq != INF else INF
	var it := _brush_item()
	var up := 0.0
	if s < T_HOME and not _aborted:
		up = smoothstep(0.0, T_THERE, s) * (1.0 - smoothstep(T_BACK, T_HOME, s))
	_raise = up
	# die Hand wartet schon dort, wo die Tube hinfliegt
	var middle := Vector3.INF
	if s < T_HOME:
		var look := Basis(Vector3.UP, k._yaw_of(_who))
		if mine:
			look = (k.player.camera as Camera3D).global_basis
		if not it.is_empty() and s < T_BACK and not _aborted:
			var bx: Transform3D = (it["node"] as Node3D).global_transform * (it["visual"] as Node3D).transform
			var g := smoothstep(T_PRESS, T_OFF - 0.06, s)
			var tip := bx * (WORM_AT + Vector3(0, 0.012 + 0.03 * (1.0 - smoothstep(T_THERE - 0.05, T_PRESS, s)) + 0.05 * smoothstep(T_OFF - 0.05, T_BACK, s), WORM_LEN * g))
			var y := (look * Vector3(-0.84, 0.52, 0.12)).normalized()
			var z := look * Vector3(0.1, 0.1, 1.0)
			z = (z - y * z.dot(y)).normalized()
			var bas := Basis(y.cross(z), y, z)
			var goal := Transform3D(bas, tip + y * 0.014)
			_tube.global_transform = _fly(_sq_from, goal, smoothstep(0.0, T_THERE, s), 0.08)
			middle = goal * Vector3(0, 0.125, 0)
			_home_tube = _tube.global_transform
			# drücken: flacher und breiter, zweimal nachfassen
			var press := smoothstep(T_PRESS - 0.05, T_PRESS + 0.1, s) * (1.0 - smoothstep(T_OFF, T_BACK, s))
			press *= 0.8 + 0.2 * sin((s - T_PRESS) * 22.0)
			_tube.global_basis = _tube.global_basis * Basis.from_scale(Vector3(1.0 + 0.12 * press, 1.0, 1.0 - 0.35 * press))
		else:
			if _aborted:
				_home_tube = _sq_from
			_tube.global_transform = _fly(_home_tube, _source(PASTE), smoothstep(T_BACK, T_HOME, s), 0.12)
		var open := smoothstep(T_THERE - 0.12, T_THERE + 0.06, s) * (1.0 - smoothstep(T_BACK, T_BACK + 0.15, s))
		_lid.rotation.x = 2.1 * open
		_nozzle.scale = Vector3.ONE * maxf(open, 0.01)
	var hold := s < T_BACK and not _aborted
	_hand_w = move_toward(_hand_w, 1.0 if hold and s > 0.06 else 0.0, delta * (4.5 if hold else 3.5))
	if mine:
		_own_hands(delta, middle)
	elif k.peers.has(_who) and hold:
		(k.peers[_who]["scout"] as Scout).hand_goal[0] = {"pos": middle, "w": 1.0}
	elif k.peers.has(_who) and s < T_HOME:
		(k.peers[_who]["scout"] as Scout).hand_goal[0] = {}


var _home_tube := Transform3D()
var _left_at := Vector3.ZERO

## Eigene Hände: player.gd hat sie gerade gesetzt; hier kommt die linke dazu, und die rechte hebt die Bürste etwas an.
func _own_hands(delta: float, middle: Vector3) -> void:
	var p: Node = k.player
	var cam := p.camera as Camera3D
	if _hand_w > 0.0:
		var hand0 := p.hands[0] as Node3D
		var part: Dictionary = p._hand_parts[0]
		var pivot := part["pivot"] as Node3D
		pivot.quaternion = Quaternion.from_euler(p.pose_hold)
		p._apply_curl(part, 0.75)
		if middle != Vector3.INF:
			var off: Vector3 = cam.to_local((part["grip"] as Node3D).global_position) - cam.to_local(hand0.global_position)
			_left_at = cam.to_local(middle) - off
		var w := smoothstep(0.0, 1.0, _hand_w)
		hand0.position = _left_at + Vector3(-0.12, -0.36, 0.08) * (1.0 - w)
		hand0.visible = true
	# rechte Hand: player.gd zieht sie weich zu ihrem Platz; daraus den Platz zurückrechnen und den Hub daraufsetzen
	if _raise > 0.0 and p.holding and p.hand_time <= 0.0 and _raised != Vector3.INF:
		var h := p.hands[1] as Node3D
		var a := 1.0 - exp(-14.0 * delta)
		var rest: Vector3 = _raised + (h.position - _raised) / maxf(a, 0.02)
		h.position = rest + Vector3(-0.08, 0.06, 0.06) * _raise
		_raised = h.position
	else:
		_raised = (p.hands[1] as Node3D).position
