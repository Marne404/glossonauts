extends Node3D
## Der Fernseher im Wohnzimmer: stellt Uhren und Übergänge von tv.gdshader, lässt die Namen der Filme auf ihren Karten
## erscheinen, wirft den Schein des Bildes ins Zimmer und drückt den Knopf der Fernbedienung (auf jedem Gerät, egal wer sie hält).
## Was läuft, steht nur in room.shown ("tv", "console"); hier wird nichts entschieden. Der Auftrag living_movie.gd fragt
## film, story und die Funktionen unten, damit Νίκος zu dem passt, was gerade zu sehen ist.

const Items := preload("res://scripts/items.gd")
## Länge der Geschichten (s), danach beginnt sie von vorn: Zeichentrick, Komödie, Abenteuer
const LOOPS := {2: 9.6, 3: 10.0, 4: 11.0}
## Dauer der Übergänge (s)
const OPEN := 0.8
const CLOSE := 0.5
const CHOOSE := 0.75
const CUT := 0.4
## Schein: [Farbe, zweite Farbe, Stärke]
const GLOW := {1: [Color(0.75, 0.7, 1.0), Color(1.0, 0.85, 0.65), 0.7], 2: [Color(0.62, 0.86, 1.0), Color(0.85, 1.0, 0.7), 1.1],
	3: [Color(1.0, 0.74, 0.36), Color(1.0, 0.9, 0.6), 1.2], 4: [Color(1.0, 0.62, 0.42), Color(0.6, 0.74, 1.0), 1.2], 5: [Color(0.62, 0.86, 1.0), Color(0.85, 1.0, 0.7), 0.6]}
const PRESS := 0.34
## Geräusche zum Film, leise und nur in den ersten Runden: [Sekunde, Klang, dB]
const NOISES := {2: [[4.2, "throw", -4.0], [5.68, "plop", -3.0]], 3: [[2.9, "throw", -2.0], [3.22, "plop", 0.0], [5.5, "plop", -7.0]],
	4: [[4.8, "pour", -9.0]]}

var film := 0                # was zu sehen ist (wie im Shader)
var story := 0.0             # Sekunde in der Geschichte
var t := 0.0
var age := 99.0              # Sekunden seit dem letzten Umschalten

var _room: Node3D
var _mat: ShaderMaterial
var _names: Array = []
var _before := 0
var _dur := 1.0
var _story_old := 0.0
var _round := 0
var _hot := Vector3.ZERO
var _light: SpotLight3D
var _press := INF
var _lamp: MeshInstance3D    # der rote Knopf leuchtet beim Drücken
var _seen := false


func setup(room: Node3D, mat: ShaderMaterial, names: Array, at: Vector3) -> void:
	_room = room
	_mat = mat
	_names = names
	position = at
	for i in 3:
		# auf dem dunklen unteren Rand der Karten
		(names[i] as Label3D).position.y = at.y - (0.255 if i == 0 else 0.268)
		(names[i] as Label3D).pixel_size = 0.00108
		(names[i] as Label3D).line_spacing = -14.0
	# das Wort beim Zielen steht über dem Gerät, nicht mitten im Bild
	for id in ["tv", "movie1", "movie2", "movie3"]:
		(room.things[id] as Node3D).set_meta("label_at", Vector3(0, 0.52, 0.02))
	# ein einziges Licht ohne Schatten: scheint vom Bild ins Zimmer bis zum Sofa, nicht auf die Wand dahinter
	_light = SpotLight3D.new()
	_light.position = Vector3(0, 0.05, 0.05)
	_light.rotation = Vector3(-0.1, PI, 0)
	_light.spot_range = 7.0
	_light.spot_angle = 62.0
	_light.spot_angle_attenuation = 0.8
	_light.spot_attenuation = 0.35
	_light.light_specular = 0.25
	_light.light_energy = 0.0
	_light.visible = false
	add_child(_light)
	var dot := SphereMesh.new()
	dot.radius = 0.011
	dot.height = 0.012
	dot.radial_segments = 10
	dot.rings = 5
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(1.0, 0.32, 0.22)
	_lamp = MeshInstance3D.new()
	_lamp.mesh = dot
	_lamp.material_override = red
	_lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lamp.visible = false
	add_child(_lamp)


func _process(delta: float) -> void:
	var on := _room.is_visible_in_tree()
	var want := int(_room.shown.get("tv", 0))
	if want == 0 and int(_room.shown.get("console", 0)) == 1:
		want = 5
	if want != film:
		_switch(want, on and _seen)
	_seen = on
	if on:
		_press_tick(delta)
	if not on or film == 0 and age > _dur and not _light.visible:
		return
	t = fmod(t + delta, 1200.0)
	age += delta
	if LOOPS.has(film) and age > _dur * 0.5:
		var last := story
		story += delta
		if story >= LOOPS[film]:
			story -= LOOPS[film]
			_round += 1
			last = -1.0
		if _round < 2:
			for n in NOISES[film]:
				if last < n[0] and story >= n[0]:
					_room.k.sfx.play(n[1], global_position, 0.05, n[2])
	_story_old += delta
	_mat.set_shader_parameter("t", t)
	_mat.set_shader_parameter("story", story)
	_mat.set_shader_parameter("story_old", _story_old)
	_mat.set_shader_parameter("go", clampf(age / _dur, 0.0, 1.0))
	if film == 1:
		_menu_tick(delta)
	_glow(delta)


## Umschalten: smooth = mit Übergang
func _switch(to: int, smooth: bool) -> void:
	# schnell aus- und wieder eingeschaltet: dort weitermachen, wo das Bild gerade ist
	var g := clampf(age / _dur, 0.0, 1.0)
	var turned: bool = g < 1.0 and (to == 0 and _before == 0 or film == 0)
	_before = film
	_story_old = story
	film = to
	story = 0.0
	age = 0.0
	_round = 0
	_dur = CLOSE if to == 0 else (OPEN if _before == 0 else (CHOOSE if _before == 1 and to < 5 else CUT))
	if turned:
		age = (1.0 - g) * _dur
	if to == 1:
		_hot = Vector3.ZERO
	if not smooth:
		age = 99.0
	elif to != 5 and _before != 5:
		_press = 0.0
		if _before == 1 and to > 1:
			_room.k.sfx.play("ui", global_position)
	# das Spiel der Konsole (5) hat sein eigenes Bild davor (room.gd _show_game); dahinter bleibt es dunkel
	_mat.set_shader_parameter("now", film if film < 5 else 0)
	_mat.set_shader_parameter("before", _before if _before < 5 else 0)
	_mat.set_shader_parameter("go", clampf(age / _dur, 0.0, 1.0))
	_mat.set_shader_parameter("story", 0.0)
	_mat.set_shader_parameter("story_old", _story_old)
	_mat.set_shader_parameter("menu", age if to == 1 else 9.0)


## Die Namen kommen mit ihren Karten; worauf man zeigt, das hebt sich ein wenig.
func _menu_tick(delta: float) -> void:
	_mat.set_shader_parameter("menu", age)
	var aim := -1
	var obj = _room.k._hover_obj
	if is_instance_valid(obj) and str(obj.get_meta("id", "")).begins_with("movie"):
		aim = int(str(obj.get_meta("id")).right(1)) - 1
	for i in 3:
		_hot[i] = move_toward(_hot[i], 1.0 if i == aim else 0.0, delta * 6.0)
		var l := _names[i] as Label3D
		var k := smoothstep(0.38 + 0.1 * i, 0.62 + 0.1 * i, age)
		l.modulate.a = k
		l.outline_modulate.a = k
		l.scale = Vector3.ONE * (lerpf(0.8, 1.0, k) + 0.07 * _hot[i])
	_mat.set_shader_parameter("hot", _hot)


## Schein für ein paar Bilder anmachen (house.gd _warm_up übersetzt so die Shader dafür); geht von selbst wieder aus
func shine_once() -> void:
	if film == 0:
		_light.light_energy = 1.0
		_light.visible = true


func _glow(delta: float) -> void:
	var goal := 0.0
	if GLOW.has(film):
		var g: Array = GLOW[film]
		# weiches Atmen, dazu passend zur Geschichte
		var mix := 0.5 + 0.5 * sin(t * 0.9)
		goal = g[2] * (0.88 + 0.12 * sin(t * 2.1 + sin(t * 1.3)))
		match film:
			3: goal *= 1.0 + 0.3 * smoothstep(3.2, 3.4, story) * (1.0 - smoothstep(4.6, 5.6, story))
			4:
				mix = smoothstep(2.3, 3.6, story) * (1.0 - smoothstep(5.0, 6.2, story))
				goal *= 1.0 - 0.25 * mix
		var c := (g[0] as Color).lerp(g[1], mix)
		_light.light_color = _light.light_color.lerp(c, 1.0 - exp(-7.0 * delta)) if _light.visible else c
	_light.light_energy = move_toward(_light.light_energy, goal, delta * (1.8 if film != 0 else 3.2))
	_light.visible = _light.light_energy > 0.004


## Die Fernbedienung nickt kurz zum Fernseher, der rote Knopf leuchtet.
func _press_tick(delta: float) -> void:
	if _press > PRESS:
		return
	_press += delta
	var v := _remote()
	if v == null:
		_lamp.visible = false
		return
	var k := smoothstep(0.0, 0.09, _press) * (1.0 - smoothstep(0.14, PRESS, _press))
	if _press > PRESS:
		k = 0.0
	v.rotation = Vector3(-0.12 * k, 0, 0)
	v.position = Vector3(0, -0.008 * k, 0)
	_lamp.visible = k > 0.15
	if _lamp.visible:
		var box: AABB = v.get_meta("box", AABB())
		if box.size == Vector3.ZERO:
			box = Items.bounds(v, v.transform.affine_inverse())
			v.set_meta("box", box)
		_lamp.global_transform = v.global_transform * Transform3D(Basis(), Vector3(box.get_center().x + box.size.x * 0.24, box.end.y, box.position.z + box.size.z * 0.075))
		_lamp.scale = Vector3.ONE * (0.6 + 0.6 * k)


## Das Modell der Fernbedienung, die jemand hält (null: liegt am Platz)
func _remote() -> Node3D:
	for uid in _room.k.items:
		var it: Dictionary = _room.k.items[uid]
		if it["id"] == "tilekontrol" and is_instance_valid(it["visual"]):
			return it["visual"] as Node3D
	return null


# ---------------------------------------------------------------- für den Auftrag

## Neigung des Schiffs (wie im Shader): + = Bug (rechts) hoch
func tilt() -> float:
	return atan((_sea(0.07) - _sea(-0.13)) / 0.2) * 0.75


func _sea(x: float) -> float:
	var d := x - lerpf(1.7, -1.9, clampf((story - 2.2) / 4.2, 0.0, 1.0))
	return 0.022 * sin(x * 5.0 + t * 1.9) + 0.012 * sin(x * 9.0 - t * 1.3) + 0.36 * exp(-d * d * 7.0)
