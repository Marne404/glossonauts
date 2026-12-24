extends CanvasLayer
## Das Wort zu dem, was man gerade ansieht, und ein sanfter Schein darauf.
## Ruhig: kurze Aussetzer (Kante, Lücke) überbrückt es, Wechsel blenden über, nichts springt oder hüpft.
## Lesbar von überall: immer gleich groß auf dem Bildschirm und über dem Ding, nie auf dem Punkt, den man ansieht.

const UI := preload("res://scripts/ui_theme.gd")

## So lange muss ein neues Ding im Blick sein, bis das Wort wechselt; so lange bleibt es nach dem Wegsehen stehen
const SWITCH := 0.07
const HOLD := 0.16
const FADE := 9.0            # je Sekunde
const SIZE := 34
## Mindestabstand zum angeschauten Punkt und zum Rand (Bildschirmpunkte)
const CLEAR := 62.0
const EDGE := 26.0

var k: Node3D
## Zwei Schilder zum Überblenden: {"label", "body", "a", "goal", "at", "slip"}
var _tags: Array[Dictionary] = []
var _now := 0
var _body: Object = null       # was gerade gezeigt wird
var _word := ""
var _next: Object = null       # was gerade anvisiert ist
var _next_word := ""
var _next_t := 0.0
var _point := Vector3.ZERO     # angeschauter Punkt
var _glows: Array[Dictionary] = []   # {"mat", "nodes", "a", "goal", "full"}
var _signs := {}               # Wort -> feste Schilder im Raum (blenden aus, solange dasselbe Wort am Fadenkreuz steht)


func _ready() -> void:
	layer = 0
	process_priority = 2
	for l in k.world.find_children("*", "Label3D", true, false):
		if l != k.world.dish_label:
			_signs[(l as Label3D).text] = l
	for n in 2:
		var l := Label.new()
		l.add_theme_font_override("font", UI.display_font())
		l.add_theme_font_size_override("font_size", SIZE)
		l.add_theme_color_override("font_color", UI.CREAM)
		l.add_theme_color_override("font_outline_color", UI.INK)
		l.add_theme_constant_override("outline_size", 11)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.visible = false
		add_child(l)
		_tags.append({"label": l, "body": null, "a": 0.0, "goal": 0.0, "at": Vector2.ZERO, "slip": Vector2.ZERO, "spot": Vector2.ZERO, "fresh": false, "low": false})
	for n in 3:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(1.0, 0.9, 0.62, 0.0)
		_glows.append({"mat": m, "nodes": [], "a": 0.0, "goal": 0.0, "full": 0.2})


## Jedes Physikbild: worauf der Blick zeigt (word = "": auf nichts mit einem Wort)
func aim(word: String, hit: Dictionary) -> void:
	var body: Object = hit.collider if word != "" else null
	if body != null:
		_point = hit.position
	if body != _next or word != _next_word:
		_next = body
		_next_word = word
		_next_t = 0.0


func _process(delta: float) -> void:
	_next_t += delta
	if _next != null and not is_instance_valid(_next):
		_next = null
		_next_word = ""
	if _body != null and not is_instance_valid(_body):
		_body = null
	if _next != _body or _next_word != _word:
		var wait := HOLD if _next == null else (SWITCH if _body != null else 0.0)
		if _next_t >= wait:
			_show_next()
	for tag in _tags:
		_draw_tag(tag, delta)
	for word in _signs:
		var s: Label3D = _signs[word]
		var there := 0.0 if word == _word else 1.0
		if s.modulate.a != there:
			s.modulate.a = move_toward(s.modulate.a, there, delta * 6.0)
			s.outline_modulate.a = s.modulate.a
	for g in _glows:
		if g["a"] == 0.0 and g["goal"] == 0.0:
			continue
		g["a"] = move_toward(g["a"], g["goal"], delta * (6.0 if g["goal"] > 0.0 else 4.5))
		(g["mat"] as StandardMaterial3D).albedo_color.a = smoothstep(0.0, 1.0, g["a"]) * float(g["full"])
		if g["a"] == 0.0:
			_clear(g)


func _show_next() -> void:
	var same := _next_word == _word and _next != null and _body != null
	_body = _next
	_word = _next_word
	if same:
		# gleiches Wort, anderes Ding: dasselbe Schild gleitet hinüber
		_tags[_now]["body"] = _body
		_tags[_now]["slip"] = Vector2.INF
	else:
		_tags[_now]["goal"] = 0.0
		if _body != null:
			_now = 1 - _now
			var tag := _tags[_now]
			(tag["label"] as Label).text = _word
			(tag["label"] as Label).reset_size()
			tag["body"] = _body
			tag["goal"] = 1.0
			tag["a"] = 0.0
			tag["slip"] = Vector2.ZERO
			tag["fresh"] = true
			tag["low"] = false
	for g in _glows:
		g["goal"] = 0.0
	if _body != null:
		_glow(_body)


func _draw_tag(tag: Dictionary, delta: float) -> void:
	var l: Label = tag["label"]
	tag["a"] = move_toward(tag["a"], tag["goal"], delta * FADE)
	if tag["a"] <= 0.0:
		if l.visible:
			l.visible = false
			tag["body"] = null
		return
	if tag["body"] != null and is_instance_valid(tag["body"]) and tag["goal"] > 0.0:
		var at := _off_faces(tag, _spot(tag["body"], l.size), l.size)
		var last: Vector2 = tag["at"]
		if tag["fresh"]:
			tag["fresh"] = false
		elif tag["slip"] == Vector2.INF:
			tag["slip"] = last - at
		elif (at - (tag["spot"] as Vector2)).length() > 40.0:
			# anderer Platz am selben Ding (z. B. Schublade fährt heraus): hinübergleiten statt springen
			tag["slip"] = last - at
		tag["spot"] = at
		tag["slip"] = (tag["slip"] as Vector2) * exp(-11.0 * delta)
		tag["at"] = at + (tag["slip"] as Vector2)
	var e := smoothstep(0.0, 1.0, tag["a"])
	l.visible = true
	l.modulate.a = e
	# kommt mit einer winzigen Bewegung nach oben an
	l.position = ((tag["at"] as Vector2) + Vector2(0, (1.0 - e) * 5.0 if tag["goal"] > 0.0 else 0.0)).round()


## Läge das Wort auf einem Gesicht (Figur unter der Dusche, neben dem Bett …) oder auf der Garuhr, steht es unter dem angeschauten Punkt, zur Not daneben.
## Erst wenn oben mit etwas Abstand wieder frei ist, geht es zurück.
func _off_faces(tag: Dictionary, at: Vector2, size: Vector2) -> Vector2:
	var faces: Array = k.feier.faces(k.house.here)
	for clock in [k.herd.clock, k.ofen.big]:
		var r: Rect2 = clock.area(k.get_viewport().get_camera_3d())
		if r.size != Vector2.ZERO:
			faces.append(r)
	var free := func(p: Vector2, gap: float) -> bool:
		var box := Rect2(p, size).grow(gap)
		return not faces.any(func(f: Rect2): return f.intersects(box))
	if free.call(at, 26.0 if tag["low"] else 0.0):
		tag["low"] = false
		return at
	tag["low"] = true
	var view := get_viewport().get_visible_rect().size
	var low := Vector2(at.x, minf(maxf(at.y + size.y, view.y * 0.5) + CLEAR, view.y - EDGE - size.y))
	if free.call(low, 0.0):
		return low
	for f: Rect2 in faces:
		for x in [f.end.x + 10.0, f.position.x - size.x - 10.0]:
			var side := Vector2(x, at.y)
			if x > EDGE and x + size.x < view.x - EDGE and free.call(side, 0.0):
				return side
	return low


## Platz des Worts: mittig über dem Ding; bei großen Dingen (Bett, Beet) über ihrem oberen Rand, bei noch größeren
## (Türen, ganz nah) über dem angeschauten Punkt.
func _spot(body: Object, size: Vector2) -> Vector2:
	var cam: Camera3D = k.get_viewport().get_camera_3d()
	var view := get_viewport().get_visible_rect().size
	var eye := view * 0.5
	if k.player.aim_point.is_finite() and not cam.is_position_behind(k.player.aim_point):
		eye = cam.unproject_position(k.player.aim_point)
	var out := Vector2(eye.x, eye.y - CLEAR)
	var node := body as Node3D
	if node.has_meta("label_at"):
		var p := node.to_global(node.get_meta("label_at"))
		if not cam.is_position_behind(p):
			out = cam.unproject_position(p)
	else:
		var r := _rect(node, cam)
		if r.size != Vector2.ZERO and r.position.y > eye.y - view.y * 0.3:
			out = Vector2(r.get_center().x if r.size.x < view.x * 0.32 else eye.x, r.position.y - 8.0)
	out.y = minf(out.y, eye.y - CLEAR + size.y * 0.5)
	out.x = clampf(out.x, EDGE + size.x * 0.5, view.x - EDGE - size.x * 0.5)
	out.y = clampf(out.y, EDGE + size.y, view.y - EDGE)
	return out - Vector2(size.x * 0.5, size.y)


## Umriss des Klickkastens auf dem Bildschirm (leer, wenn er teils hinter der Kamera liegt)
func _rect(body: Node3D, cam: Camera3D) -> Rect2:
	for c in body.get_children():
		var cs := c as CollisionShape3D
		if cs == null or not cs.shape is BoxShape3D:
			continue
		var h: Vector3 = (cs.shape as BoxShape3D).size * 0.5
		var r := Rect2()
		for n in 8:
			var p := cs.global_transform * Vector3(h.x if n & 1 else -h.x, h.y if n & 2 else -h.y, h.z if n & 4 else -h.z)
			if cam.is_position_behind(p):
				return Rect2()
			var s := cam.unproject_position(p)
			r = Rect2(s, Vector2.ZERO) if n == 0 else r.expand(s)
		return r
	return Rect2()


# ---------------------------------------------------------------- Schein

func _glow(body: Object) -> void:
	var list: Array = []
	var full := 0.13
	match str(body.get_meta("kind", "")):
		"door":
			var got: Array = k.doors_fx.shine(int(body.get_meta("door", -1)))
			if got.is_empty():
				return
			list = got[0]
			full = got[1]
		"source":
			var id := str(body.get_meta("id", ""))
			if k.source_looks.has(id) and not body.has_meta("rack"):
				list = _meshes(k.source_looks[id])
		"loose":
			var uid := int(body.get_meta("uid", 0))
			if k.items.has(uid) and is_instance_valid(k.items[uid]["visual"]):
				list = _meshes(k.items[uid]["visual"])
	if list.is_empty():
		return
	var best: Dictionary = _glows[0]
	for g in _glows:
		if g["a"] < best["a"]:
			best = g
	_clear(best)
	for m: GeometryInstance3D in list:
		if m.material_overlay == null or _ours(m.material_overlay):
			m.material_overlay = best["mat"]
			best["nodes"].append(m)
	best["a"] = 0.0
	best["goal"] = 1.0
	best["full"] = full


## Das angeschaute Ding wurde neu gebaut (kitchen.gd _restyle): der Schein geht ohne Sprung auf das neue Aussehen über.
## Was in Pfanne oder Blech liegt, bleibt ohne.
func rebuilt(from: Node, to: Node) -> void:
	for g in _glows:
		if not g["nodes"].any(func(n): return is_instance_valid(n) and from.is_ancestor_of(n)):
			continue
		var food := to.get_node_or_null("inside")
		for m: GeometryInstance3D in _meshes(to):
			if m.material_overlay == null and (food == null or not food.is_ancestor_of(m)):
				m.material_overlay = g["mat"]
				g["nodes"].append(m)


func _meshes(node: Node) -> Array:
	var out: Array = node.find_children("*", "GeometryInstance3D", true, false)
	if node is GeometryInstance3D:
		out.append(node)
	return out.filter(func(n): return not n is Label3D and not n is CPUParticles3D)


func _ours(m: Material) -> bool:
	return _glows.any(func(g): return g["mat"] == m)


func _clear(g: Dictionary) -> void:
	for n in g["nodes"]:
		if is_instance_valid(n) and (n as GeometryInstance3D).material_overlay == g["mat"]:
			(n as GeometryInstance3D).material_overlay = null
	(g["nodes"] as Array).clear()
	g["a"] = 0.0
