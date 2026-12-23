extends Node3D
## Umziehen wie im Trickfilm – für alle Aufträge, in denen Ελένη Kleidung bekommt (sleepy, dress, change).
##
## Was man sieht: Die Kleider fliegen der Figur entgegen und falten sich dabei auf, ein Wirbel aus demselben Stoff steigt um sie hoch
## (nur der Kopf schaut heraus, sie kneift die Augen zu und dreht sich einmal), darin wechselt die Kleidung unsichtbar. Dann zieht sich der
## Stoff um sie zusammen, Sternchen, sie schaut an sich herunter und freut sich. Die alten Kleider fliegen auf Wunsch gefaltet weg (old_to).
##
## Benutzen (in missions/bedroom_<auftrag>.gd):
##     const Outfit := preload("res://scripts/missions/bedroom_outfit.gd")
##     var outfit: Outfit
##     func begin():       outfit = Outfit.make(self)          # baut alles einmal; optional outfit.stars = false, outfit.old_to = Weltpunkt
##     func step_done(i, who, item):  outfit.ensure()          # beim Schritt „anziehen“ (falls der Flug nicht zu sehen war)
##     func tick(delta):   outfit.tick(delta)
##     func hands(delta):  return outfit.hands()               # true, solange der Wechsel die Hände führt
##     func end():         outfit.end()
## Den Anfang merkt es selbst: sobald ein Kleidungsstück (Rooms.WEAR) zur Figur fliegt. outfit.playing und outfit.t sagen, wo es gerade ist;
## das Signal changed kommt im Moment des Wechsels, done am Schluss. Nichts davon hält den Spieler auf.
##
## Der Trick dabei: house.gd zieht die Figur an, sobald der Schritt gilt (_dress). npc["worn"] steht dann schon auf dem neuen Wert, deshalb
## bleibt sie bis zum Wechsel im Wirbel in den alten Sachen. end() stellt immer den echten Stand her.

signal changed
signal done

const Items := preload("res://scripts/items.gd")
const Ing := preload("res://scripts/ingredients.gd")
const Rooms := preload("res://scripts/rooms.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")

## Zeiten (s ab dem Losfliegen)
const FLY := 0.52
const RISE := [0.34, 0.74]
const SWAP := 0.84
const WRAP := [0.98, 1.26]
const LOOK_END := 3.0
const TOTAL := 3.3

## Sternchen dazu (Schlafanzug); aus = nur Stoff
var stars := true
## Hierhin fliegen die alten Kleider und bleiben gefaltet liegen (Weltpunkt; INF = sie verschwinden im Wirbel)
var old_to := Vector3.INF

var playing := false
var t := 0.0

var _fx: Node3D            # der Auftrag (mission_fx.gd)
var _item := ""
var _v := 0
var _swapped := false
var _puffed := false
var _from := Vector3.ZERO
var _shirt: Node3D
var _wrap: Node3D
var _wrap_mat: ShaderMaterial
var _ribbon_mat: ShaderMaterial
var _old: Node3D
var _old_from := Vector3.ZERO
var _old_t := -1.0
var _star: Mesh
var _color := Color.WHITE


static func make(fx: Node3D) -> Node3D:
	var o: Node3D = (load("res://scripts/missions/bedroom_outfit.gd") as GDScript).new()
	o._fx = fx
	fx.add_child(o)
	o._build()
	return o


func _build() -> void:
	_wrap = Node3D.new()
	_wrap.visible = false
	add_child(_wrap)
	_wrap_mat = _cloth()
	_ribbon_mat = _cloth()
	var body := MeshInstance3D.new()
	body.mesh = _swirl_mesh()
	body.material_override = _wrap_mat
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wrap.add_child(body)
	# zwei hellere Bänder laufen als Schraube darum herum
	for i in 2:
		var pts := []
		var ups := []
		for j in 25:
			var u := j / 24.0
			var a := TAU * (u * 1.25 + i * 0.5)
			var out := Vector3(sin(a), 0, -cos(a))
			pts.append(out * (_radius(u) * 1.08 + 0.012) + Vector3(0, lerpf(0.1, 0.96, u), 0))
			ups.append(out)
		var band := MeshInstance3D.new()
		band.mesh = Mesh3.tube(pts, 0.045, 8, ups, 0.22)
		band.material_override = _ribbon_mat
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_wrap.add_child(band)
	_star = star_mesh(0.045)


static func _cloth() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/scout.gdshader")
	m.set_shader_parameter("cloth", 1.0)
	return m


## Kleiner gelber Stern, der immer zur Kamera zeigt (für burst: opts.mesh)
static func star_mesh(r: float, color := Color("ffd96b")) -> Mesh:
	var m := ScoutFaceFx.flat(ScoutFaceFx.star_pts(r, r * 0.45, 5), 0.0) as ArrayMesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0, mat)
	return m


## Umriss des Wirbels: unten weit wie ein Rock, oben eng am Hals (u = 0 Boden … 1 Hals)
static func _radius(u: float) -> float:
	return lerpf(0.43, 0.37, smoothstep(0.0, 0.5, u)) - 0.2 * smoothstep(0.84, 1.06, u)


static func _swirl_mesh() -> ArrayMesh:
	var rows := 15
	var cols := 65
	var at := func(u: float, a: float) -> Vector3:
		var r := _radius(u) * (1.0 + 0.075 * (1.0 - 0.6 * u) * sin(a * 8.0 + u * 5.0))
		return Vector3(sin(a) * r, u * 1.03 + 0.015, -cos(a) * r)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for i in rows:
		for j in cols:
			var u := i / float(rows - 1)
			var a := TAU * j / (cols - 1)
			verts.append(at.call(u, a))
			var du: Vector3 = at.call(u + 0.01, a) - at.call(u - 0.01, a)
			var da: Vector3 = at.call(u, a + 0.01) - at.call(u, a - 0.01)
			var n := du.cross(da).normalized()
			norms.append(n if n.dot(Vector3(sin(a), 0, -cos(a))) > 0.0 else -n)
	return Mesh3.grid(verts, norms, rows, cols)


# ---------------------------------------------------------------- Ablauf

func tick(delta: float) -> void:
	_old_tick(delta)
	if not playing:
		_watch()
		return
	t += delta
	var scout: Scout = _fx.scout
	var feet: Vector3 = (_fx.npc["node"] as Node3D).global_position
	# 1. die Kleider kommen geflogen und falten sich auf
	if _shirt != null:
		var u := clampf(t / FLY, 0.0, 1.0)
		var to := feet + Vector3(0, 0.82, 0)
		var w := u * u * (3.0 - 2.0 * u)
		_shirt.global_position = _from.lerp(to, w) + Vector3(0, sin(u * PI) * 0.42, 0)
		_shirt.rotation = Vector3(-1.15 * sin(minf(u * 1.3, 1.0) * PI * 0.5), u * TAU * 1.15, 0.25 * sin(u * 9.0))
		_shirt.scale = Vector3.ONE * lerpf(1.0, 1.45, sin(minf(u * 1.5, 1.0) * PI * 0.5)) * (1.0 - 0.45 * smoothstep(0.85, 1.0, u))
		if u >= 1.0:
			_shirt.queue_free()
			_shirt = null
	# 2. der Stoff wirbelt um sie hoch, 3. zieht sich um sie zusammen
	var up := smoothstep(RISE[0], RISE[1], t)
	var tight := smoothstep(WRAP[0], WRAP[1], t)
	_wrap.visible = t > RISE[0] and t < WRAP[1]
	if _wrap.visible:
		_wrap.global_position = feet + Vector3(0, 0.36 * tight, 0)
		_wrap.rotation.y = -t * 8.5
		var wide := lerpf(1.3, 1.0, up) * lerpf(1.0, 0.5, tight)
		_wrap.scale = Vector3(wide, maxf(up, 0.02) * lerpf(1.0, 0.62, tight), wide)
		# in der Hand ist der Stoff heller als an der Figur: im Wirbel geht das eine ins andere über
		_wrap_mat.set_shader_parameter("color", _color.lerp(_color.srgb_to_linear(), smoothstep(0.6, WRAP[1], t) * 0.8))
	# sie dreht sich einmal mit
	scout.rotation.y = -TAU * smoothstep(0.42, 1.24, t) if t < 1.24 else 0.0
	if t > SWAP and not _swapped:
		_swapped = true
		_throw_old()
		_wear(_v)
		changed.emit()
	if t > WRAP[0] + 0.12 and not _puffed:
		_puffed = true
		_fx.k.sfx.play("emote", feet)
		if stars:
			_fx.burst(feet + Vector3(0, 0.75, 0), Color.WHITE, {"mesh": _star, "amount": 14, "life": 1.0, "speed": 1.7, "spread": 180.0, "gravity": -1.6, "radius": 0.2})
	# die Mütze ploppt auf den Kopf
	var hat := scout._hat_pivot
	if _swapped and t < 1.7:
		var p := clampf((t - 1.02) / 0.3, 0.0, 1.0)
		hat.scale = Vector3.ONE * maxf(ScoutBubbles._ease_back(p), 0.01)
	elif _swapped:
		hat.scale = Vector3.ONE
	if t > WRAP[1] + 0.1 and _fx.npc["at"] != "stand":
		# es geht schon weiter (ins Bett): nicht länger bewundern
		t = TOTAL + 0.01
		hat.scale = Vector3.ONE
	_face()
	if t > TOTAL:
		playing = false
		done.emit()


## Augen zu im Wirbel, dann an sich herunterschauen (links, rechts) und sich freuen
func _face() -> void:
	var fx := _fx
	if t < 0.4:
		fx.face_for({"eyes": "wide", "mouth": "o", "lid": 0.0, "brow_r": 0.6}, 0.1)
		if _shirt != null:
			fx.look_to(_shirt.global_position, 0.1)
	elif t < 1.2:
		fx.face_for({"eyes": "squeeze", "mouth": "smile", "blush": 0.4}, 0.1)
	elif t < 2.25:
		fx.face_for({"eyes": "sclera", "mouth": "open", "open": 0.45, "lid": 0.1, "brow_r": 0.6, "brow_a": 0.0, "blush": 0.5}, 0.1)
		var side := -0.34 if t < 1.72 else 0.34
		fx.look_to(fx.at_scout(Vector3(side, 0.45, -0.5)), 0.1)
	elif t < LOOK_END:
		fx.face_for({"eyes": "happy", "mouth": "grin", "blush": 0.8, "brow_r": 0.5}, 0.1)


## Hände: den Kleidern entgegen, im Wirbel eng am Körper, danach den Stoff links und rechts zeigen
func hands() -> bool:
	if not playing:
		return false
	var scout: Scout = _fx.scout
	for i in 2:
		var m := -1.0 if i == 0 else 1.0
		var open := smoothstep(0.02, 0.2, t) * (1.0 - smoothstep(0.34, 0.5, t))
		var hug := smoothstep(0.34, 0.5, t) * (1.0 - smoothstep(1.06, 1.2, t))
		var show := smoothstep(1.12, 1.34, t) * (1.0 - smoothstep(LOOK_END - 0.35, TOTAL - 0.05, t))
		var w := maxf(open, maxf(hug, show))
		if w < 0.01:
			continue
		# beim Zeigen: der Arm der Seite, auf die sie schaut, geht etwas höher
		var lift := 0.09 * (smoothstep(1.25, 1.45, t) * (1.0 - smoothstep(1.65, 1.8, t)) if i == 0 else smoothstep(1.7, 1.9, t) * (1.0 - smoothstep(2.15, 2.3, t)))
		var p := Vector3(0.38 * m, 1.0, -0.2) * open + Vector3(0.07 * m, 0.84, -0.2) * hug + Vector3(0.4 * m, 0.72 + lift, -0.13) * show
		p /= open + hug + show
		scout.hand_goal[i] = {"pos": scout.body_point(p), "w": w, "open": show > 0.5}
	return true


## Fliegt gerade ein Kleidungsstück zur Figur?
func _watch() -> void:
	for uid in _fx.k.items:
		var it: Dictionary = _fx.k.items[uid]
		var v: int = Rooms.WEAR.find(it["id"])
		if v > 0 and it["busy"] and it["holder"] == 0:
			_from = (it["node"] as Node3D).global_position
			_start(it["id"], v)
			return


func _start(id: String, v: int) -> void:
	playing = true
	t = 0.0
	_item = id
	_v = v
	_swapped = false
	_puffed = false
	# ab jetzt zieht nur noch der Wirbel sie um (siehe oben)
	_fx.npc["worn"] = v
	_fx.house.fx_hides[id] = true
	_shirt = Items.visual(id, false)
	add_child(_shirt)
	_shirt.global_position = _from
	_color = Ing.ITEMS[id]["color"]
	_ribbon_mat.set_shader_parameter("color", _color.lightened(0.35))
	_fx.k.sfx.play("throw", _from)


## Der Schritt gilt, aber der Flug war nicht zu sehen (Aussetzer): trotzdem zeigen. Nicht beim späten Dazukommen.
func ensure() -> void:
	if playing or _fx.t < 0.3 or (_swapped and _v == int(_fx.house.state["bedroom"]["wear"])):
		return
	var v := int(_fx.house.state["bedroom"]["wear"])
	if v > 0:
		_from = _fx.at_scout(Vector3(0, 1.0, -0.8))
		_start(Rooms.WEAR[v], v)


func _wear(v: int) -> void:
	_fx.npc["worn"] = -1
	_fx.house._dress(v)
	_fx.house.fx_hides.erase(_item)


func _throw_old() -> void:
	if old_to == Vector3.INF:
		return
	if _old == null:
		_old = Items.visual("roucha_kokkina", false)
		add_child(_old)
	var was: Color = (_fx.scout as Scout)._mat("outfit").get_shader_parameter("color")
	Items.tint(_old, was, true)
	# hinter ihr hoch und über alle Köpfe hinweg, damit sie niemandem vors Gesicht fliegen
	_old_from = (_fx.npc["node"] as Node3D).to_global(Vector3(0, 0.95, 0.3))
	_old_t = 0.0


func _old_tick(delta: float) -> void:
	if _old_t < 0.0 or _old_t >= 1.0:
		return
	_old_t = minf(_old_t + delta / 1.05, 1.0)
	var u := _old_t
	_old.global_position = _old_from.lerp(old_to, smoothstep(0.08, 1.0, u)) + Vector3(0, sin(pow(u, 0.75) * PI) * 1.55, 0)
	_old.rotation = Vector3(0, u * TAU * 1.25 + 0.3, 0)
	_old.scale = Vector3.ONE * lerpf(0.5, 1.0, smoothstep(0.0, 0.3, u))
	if u >= 1.0:
		_fx.k.sfx.play("put", old_to)


## Alles weg und die Figur so angezogen, wie es wirklich gilt. Auch mitten im Wirbel.
func end() -> void:
	playing = false
	if _item != "":
		_fx.house.fx_hides.erase(_item)
	var scout: Scout = _fx.scout
	scout.rotation.y = 0.0
	scout._hat_pivot.scale = Vector3.ONE
	_wear(int(_fx.house.state["bedroom"]["wear"]))
	_wrap.visible = false
	if _shirt != null:
		_shirt.queue_free()
		_shirt = null
