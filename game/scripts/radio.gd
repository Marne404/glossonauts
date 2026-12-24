extends Node3D
## Das Radio im Wohnzimmer: Solange es an ist, wippt es im Takt der Musik, die Lautsprecher pumpen, die Skala leuchtet und Noten
## steigen auf. Dazu die Uhr der Musik: beat = Schläge seit dem Einschalten, an die Stelle in der Datei angeglichen
## (Aufträge tanzen danach). Ist der Ton aus, läuft die Uhr im selben Tempo weiter. Vorn = +z, Ursprung = Standfläche.

const Items := preload("res://scripts/items.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")
const UI := preload("res://scripts/ui_theme.gd")

## radio_loop.ogg: 8 Takte zu 4 Schlägen, der erste Schlag liegt am Anfang der Datei
const BPM := 112.0
const BEAT := 60.0 / BPM
const LOOP := 32.0
const NOTES := 8
const WIDE := 0.23          # halbe Breite des Gehäuses

var sfx: Node
var on := false
var beat := 0.0
var body := Node3D.new()

var _w := 0.0               # wie sehr es gerade spielt (blendet weich)
var _fresh := 0.0           # gleich nach dem Einschalten: Uhr sofort stellen
var _heard := -1.0
var _stuck := 0.0
var _late := 0.0            # Verzögerung der Tonausgabe
var _pop := 0.0             # Feder: Zusammensacken und Aufspringen beim Schalten
var _pop_v := 0.0
var _cones: Array[Node3D] = []
var _antenna := Node3D.new()
var _ant := 0.0
var _ant_v := 0.0
var _needle: Node3D
var _needle_x := -0.085
var _dial: StandardMaterial3D
var _notes: Array[Dictionary] = []
var _last_beat := -1
var _side := 1.0


func _init() -> void:
	add_child(body)
	Items.fit(body, "res://assets/kfurn/radio.glb", 0.46)
	# Skala: Glas mit Strichen und Zeiger
	var glass := Items.box(body, Vector3(0.196, 0.044, 0.006), Vector3(0, 0.181, 0.051), Color(0.55, 0.5, 0.4))
	_dial = glass.material_override
	_dial.emission = Color(1.0, 0.66, 0.22)
	var marks := Node3D.new()
	body.add_child(marks)
	for i in 9:
		var tall := 0.02 if i % 2 == 0 else 0.011
		Items.box(marks, Vector3(0.0035, tall, 0.002), Vector3(-0.084 + i * 0.021, 0.163 + tall * 0.5, 0.0548), Color(0.36, 0.22, 0.12))
	Items.bake(marks)
	_needle = Items.box(body, Vector3(0.006, 0.04, 0.004), Vector3(_needle_x, 0.181, 0.057), UI.CORAL)
	# zwei Lautsprecher: fester Ring, die Membran geht vor und zurück
	for side in [-1.0, 1.0]:
		var at := Vector3(side * 0.118, 0.079, 0.07)
		var ring := Items.mesh(body, Mesh3.lathe([Vector2(0.046, 0.0), Vector2(0.046, 0.006), Vector2(0.042, 0.009), Vector2(0.037, 0.006), Vector2(0.035, 0.0)], 24),
			at, Color(0.97, 0.9, 0.78))
		ring.rotation.x = PI / 2.0
		var cone := Items.mesh(body, Mesh3.lathe([Vector2(0.037, 0.003), Vector2(0.018, -0.001), Vector2(0.016, 0.003), Vector2(0.009, 0.008), Vector2(0.0, 0.0095)], 20),
			at, Color(0.27, 0.33, 0.35))
		cone.rotation.x = PI / 2.0
		_cones.append(cone)
	# Antenne: schwingt mit
	_antenna.position = Vector3(0.18, 0.255, -0.05)
	body.add_child(_antenna)
	var rod := Node3D.new()
	_antenna.add_child(rod)
	Items.mesh(rod, Mesh3.tube([Vector3.ZERO, Vector3(0, 0.1, 0), Vector3(0, 0.27, 0)], [0.0055, 0.0045, 0.003], 8), Vector3.ZERO, Color(0.74, 0.8, 0.82))
	var tip := SphereMesh.new()
	tip.radius = 0.011
	tip.height = 0.022
	tip.radial_segments = 12
	tip.rings = 6
	Items.mesh(rod, tip, Vector3(0, 0.275, 0), UI.CORAL)
	Items.bake(rod)
	_make_notes()


func switch(v: bool, instant := false) -> void:
	if v == on:
		return
	on = v
	_pop_v = 0.0 if instant else (-1.5 if v else -0.8)
	if v:
		beat = 0.0
		_last_beat = -1
		_fresh = 0.6
		_heard = -1.0
		_late = AudioServer.get_output_latency()


func _process(delta: float) -> void:
	if on:
		_clock(delta)
	if is_visible_in_tree():
		_move(minf(delta, 0.05))


## Gleichmäßig zählen und dabei sanft zur gehörten Stelle ziehen. Steht die Stelle still (manche Browser), zählt nur die Zeit.
func _clock(delta: float) -> void:
	beat += delta / BEAT
	_fresh -= delta
	var p: float = sfx.radio_pos() if sfx != null else -1.0
	_stuck = _stuck + delta if p == _heard else 0.0
	_heard = p
	if p <= 0.0 or _stuck > 0.25:
		return
	var off := fposmod((p + AudioServer.get_time_since_last_mix() - _late) / BEAT - beat + LOOP * 0.5, LOOP) - LOOP * 0.5
	beat += off if _fresh > 0.0 or absf(off) > 0.6 else off * (1.0 - exp(-3.0 * delta))
	# schnell aus und wieder an: die Musik läuft mitten im Stück weiter, die Zählung bleibt trotzdem vorn
	if beat < -1.0:
		beat += LOOP
	beat = maxf(beat, 0.0)


func _move(delta: float) -> void:
	_w = move_toward(_w, 1.0 if on else 0.0, delta * (3.5 if on else 2.2))
	_pop_v += (-_pop * 260.0 - _pop_v * 11.0) * delta
	_pop += _pop_v * delta
	var f := fposmod(beat, 1.0)
	var hit := exp(-5.0 * f) * _w
	# auf den Schlag zusammengedrückt, dazwischen gestreckt; dabei von einer Kante auf die andere
	var big := 1.25 if int(beat) % 4 == 0 else 1.0
	var s := 1.0 - 0.05 * cos(TAU * f) * _w * big + _pop
	var lean := 0.042 * cos(PI * beat) * _w
	body.scale = Vector3(1.0 / sqrt(s), s, 1.0 / sqrt(s))
	body.rotation.z = lean
	body.position.y = absf(sin(lean)) * WIDE
	for c in _cones:
		c.scale = Vector3(1.0, 1.0 + 1.3 * hit, 1.0)
	_ant_v += ((-lean * 3.0 - _ant) * 90.0 - _ant_v * 4.0) * delta
	_ant += _ant_v * delta
	_antenna.rotation.z = -0.38 + _ant - _pop * 2.0
	# Zeiger: sucht beim Einschalten den Sender
	var station := (0.03 + 0.004 * sin(beat * 0.7)) if on else -0.085
	_needle_x = lerpf(_needle_x, station, 1.0 - exp(-(5.0 if on else 3.0) * delta))
	_needle.position.x = _needle_x
	var lit := _w > 0.001
	if _dial.emission_enabled != lit:
		_dial.emission_enabled = lit
	if lit:
		_dial.emission_energy_multiplier = _w * (0.75 + 0.45 * hit)
	_fly(delta)


# ---------------------------------------------------------------- Noten

## Formen einmal anlegen; jede Note ist ein Zeichenaufruf mit dunklem Rand, wie die Zeichen über den Köpfen.
func _make_notes() -> void:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = UI.INK
	var fills := []
	for c in [UI.SUN, UI.CORAL, UI.SKY, Color("7cc05f")]:
		var m := ink.duplicate() as StandardMaterial3D
		m.albedo_color = c
		fills.append(m)
	var shapes := [note_mesh(false), note_mesh(true)]
	for i in NOTES:
		var mi := MeshInstance3D.new()
		mi.mesh = shapes[i % 2]
		mi.set_surface_override_material(0, ink)
		mi.set_surface_override_material(1, fills[(i * 3 + i / 4) % 4])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		_notes.append({"node": mi, "t": -1.0})


## ♪ oder ♫, flach, etwa 13 cm hoch, Vorderseite +z: Fläche 0 = Rand, 1 = Farbe
static func note_mesh(pair: bool) -> ArrayMesh:
	var heads := [-0.032, 0.036] if pair else [-0.012]
	var shape := PackedVector2Array()
	for x: float in heads:
		var y := -0.05 + (0.012 if pair and x > 0.0 else 0.0)
		var head := PackedVector2Array()
		for j in 18:
			head.append(Vector2(cos(TAU * j / 18.0) * 0.024, sin(TAU * j / 18.0) * 0.0175).rotated(0.4) + Vector2(x, y))
		var top := 0.055 + (0.012 if pair and x > 0.0 else 0.0)
		var stem := PackedVector2Array([Vector2(x + 0.012, y), Vector2(x + 0.023, y), Vector2(x + 0.023, top), Vector2(x + 0.012, top)])
		var one: PackedVector2Array = Geometry2D.merge_polygons(head, stem)[0]
		shape = one if shape.is_empty() else shape
		if pair and x > 0.0:
			var beam := PackedVector2Array([Vector2(-0.02, 0.032), Vector2(0.059, 0.044), Vector2(0.059, 0.068), Vector2(-0.02, 0.056)])
			shape = Geometry2D.merge_polygons(Geometry2D.merge_polygons(shape, beam)[0], one)[0]
		elif not pair:
			var flag := PackedVector2Array([Vector2(0.001, 0.056), Vector2(0.012, 0.056), Vector2(0.02, 0.04), Vector2(0.038, 0.024), Vector2(0.044, 0.004), Vector2(0.036, -0.014),
				Vector2(0.034, 0.004), Vector2(0.024, 0.016), Vector2(0.001, 0.024)])
			shape = Geometry2D.merge_polygons(shape, flag)[0]
	var mesh := ArrayMesh.new()
	for layer in [[Geometry2D.offset_polygon(shape, 0.0085, Geometry2D.JOIN_ROUND)[0], -0.003], [shape, 0.003]]:
		var pts: PackedVector2Array = layer[0]
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		for p in pts:
			verts.append(Vector3(p.x, p.y, layer[1]))
			norms.append(Vector3(0, 0, 1))
		var idx := Geometry2D.triangulate_polygon(pts)
		for j in range(0, idx.size(), 3):
			# Vorderseite: im Uhrzeigersinn
			if (pts[idx[j + 1]] - pts[idx[j]]).cross(pts[idx[j + 2]] - pts[idx[j]]) > 0.0:
				var q := idx[j + 1]
				idx[j + 1] = idx[j + 2]
				idx[j + 2] = q
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## Auf den Schlag eine Note, mal auch auf den halben Takt keine; jede fliegt etwas anders.
func _fly(delta: float) -> void:
	var b := int(beat)
	if on and b != _last_beat:
		_last_beat = b
		if b % 4 != 3 and (b % 4 == 0 or randf() < 0.85):
			_emit_note()
	var cam := get_viewport().get_camera_3d()
	for n in _notes:
		if n["t"] < 0.0:
			continue
		n["t"] += delta
		var u: float = n["t"] / n["life"]
		var mi := n["node"] as MeshInstance3D
		if u >= 1.0:
			n["t"] = -1.0
			mi.visible = false
			continue
		mi.visible = true
		# erst aus dem Lautsprecher heraus, dann in einem Bogen nach oben, zuletzt fast stehend
		var up := 1.0 - (1.0 - u) * (1.0 - u)
		var sway := sin(n["t"] * n["speed"] + n["phase"]) - sin(n["phase"])
		mi.position = (n["from"] as Vector3) + (n["to"] as Vector3) * Vector3(up, lerpf(u, up, 0.5), 1.0 - pow(1.0 - u, 3.0)) + Vector3(sway * n["wide"] * smoothstep(0.0, 0.4, u), 0, 0)
		var x := clampf(n["t"] / 0.32, 0.0, 1.0) - 1.0
		var size: float = n["size"] * (1.0 + 3.0 * x * x * x + 2.0 * x * x) * (1.0 - smoothstep(0.72, 1.0, u))
		if cam != null:
			var tilt: float = n["tilt"] + cos(n["t"] * n["speed"] + n["phase"]) * 0.28
			mi.global_basis = cam.global_basis.orthonormalized() * Basis(Vector3.BACK, tilt) * Basis.from_scale(Vector3.ONE * maxf(size, 0.01))


func _emit_note() -> void:
	for n in _notes:
		if n["t"] >= 0.0:
			continue
		_side = -_side
		n["t"] = 0.0
		n["life"] = randf_range(2.3, 3.3)
		n["from"] = Vector3(_side * randf_range(0.06, 0.15), randf_range(0.1, 0.22), 0.1)
		n["to"] = Vector3(_side * randf_range(0.08, 0.42), randf_range(0.6, 0.95), randf_range(0.12, 0.45))
		n["wide"] = randf_range(0.04, 0.1)
		n["speed"] = randf_range(2.0, 3.4)
		n["phase"] = randf() * TAU
		n["tilt"] = randf_range(-0.2, 0.2)
		n["size"] = randf_range(0.7, 1.1)
		return
