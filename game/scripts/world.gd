extends Node3D
## Der Raum: Wände, Möbel und alles, was sich öffnen lässt.
## Kollisionsebenen: 1 = fest (blockiert Spieler und Blick), 2 = Zutaten, 4 = Türen (anklickbar),
## 8 = blockiert nur den Spieler (offene Türen und Schubladen, Möbel als einfache Kästen),
## 16 = die eigene Figur, 32 = andere Figuren, 64 = genaue Flächen der Modelle (nur Blick und Ablegen:
## Sitzfläche, Regalböden, Kühlschrankfächer …; der Spieler stößt stattdessen an die Kästen auf 8).

const Items := preload("res://scripts/items.gd")
const UI := preload("res://scripts/ui_theme.gd")
const Ing := preload("res://scripts/ingredients.gd")
const Shapes := preload("res://scripts/shapes.gd")
const R := "res://assets/restaurant/"
const K := "res://assets/kenney/"
const F := "res://assets/furniture/"
const KF := "res://assets/kfurn/"
const KK := "res://assets/kaykit/"

const FRIDGE_POS := Vector3(-2.58, 0.0, -3.35)
const FRIDGE_SCALE := 0.9
const COUNTER_Y := 0.9
const BOARD_POS := Vector3(0.1, 0.94, -3.3)
const TABLE_POS := Vector3(0.0, 0.0, 0.5)
const TABLE_TOP_Y := 0.75
const BOWL_POS := Vector3(0.0, 0.8, 0.5)
## Obst- und Gemüsekisten an der rechten Wand (Mitte der Kiste, Höhe = Kistenboden)
const FRUIT_CRATE := Vector3(3.6, 0.81, -1.3)
const VEG_CRATE := Vector3(3.6, 0.81, -0.38)
const DOOR_LAYERS := 4 | 8
const L_SOLID := 1
const L_ITEM := 2
const L_DOOR := 4
const L_PLAYER := 8
const L_PEER := 32
const L_SURFACE := 64
## Was ein Blick- oder Ablege-Strahl sehen kann
const RAY_LOOK := L_SOLID | L_ITEM | L_DOOR | L_PEER | L_SURFACE
## Worauf etwas liegen bleiben kann
const RAY_REST := L_SOLID | L_ITEM | L_SURFACE
## So hoch darf sein, was in eine Schublade soll (sonst stößt es beim Schließen an die Arbeitsplatte)
const DRAWER_MAX_H := 0.21

const WHITE := Color(0.96, 0.95, 0.92)
const INSIDE := Color(0.78, 0.72, 0.62)
const ORANGE := Color(0.88, 0.45, 0.2)
const RED := Color(0.75, 0.1, 0.14)
const METAL := Color(0.55, 0.58, 0.62)

## {"type": "hinge"|"drawer"|"flap", "name": "το ντουλάπι", "acc": "το ντουλάπι",
##  "nodes": [{"node", "closed", "open"}], "show": [Node3D, die nur offen sichtbar sind], "is_open": bool}
var doors: Array[Dictionary] = []
## Himmel, Sonne und Wiese: gelten für alle Räume und bleiben sichtbar, wenn die Küche ausgeblendet ist
var common: Array[Node] = []
## Eine Tür, Schublade, Klappe oder der Wasserhahn bewegt sich (nicht beim sofortigen Setzen)
signal door_moved(index: int, open: bool)
## Ein letzter Tropfen aus dem Hahn trifft unten auf
signal dripped(at: Vector3)
## Vorderkante der Arbeitsplatte
const COUNTER_FRONT := -3.06
const TAP_POS := Vector3(1.1, COUNTER_Y, -3.85)
## Das Abtropfgestell mit den Tellern
const RACK_POS := Vector3(0.5, COUNTER_Y, -3.74)
const RACK_SCALE := 0.35
const RACK_PLATE := 0.78
## Die Spüle (KayKit-Modell): Mitte des Beckens auf Höhe der Arbeitsplatte, und sein Maßstab
const SINK_POS := Vector3(1.1, COUNTER_Y, -3.6)
const SINK_SCALE := 0.42
## Tiefe des Beckens (das Modell ist tiefer; es wird flacher gemacht, damit es in die Platte passt)
const SINK_DEPTH := 0.075
## Wo das Wasser aus dem Hahn kommt
const SPOUT_POS := Vector3(1.1, COUNTER_Y + 0.207, -3.638)
## Unter dem Wasserstrahl (dort wird gewaschen)
const WASH_POS := Vector3(1.1, COUNTER_Y + 0.06, -3.638)
const STOVE_POS := Vector3(3.32, 0.0, -3.54)
## Freie Kochplatten (auf der vierten steht der Eintopf): Oberseite, dort steht eine Pfanne
const BURNERS: Array[Vector3] = [Vector3(3.06, 0.934, -3.32), Vector3(3.58, 0.934, -3.32), Vector3(3.58, 0.934, -3.76)]
## Fester Platz der großen Ölflasche: vorn auf der Arbeitsplatte, gleich neben dem Herd
const OIL_POS := Vector3(2.42, COUNTER_Y, -3.36)
## Wo das Blech im Ofen steht
const OVEN_SPOT := Vector3(3.32, 0.092, -3.52)
## Schalter am Herd: "hob" (τα μάτια) und "oven" (ο φούρνος) -> Nummer in doors
var switches := {}
## Nummer der Ofenklappe in doors
var oven_flap := -1
var knife: Node3D
## Schubladen (Node3D, bewegt sich beim Öffnen mit), von links nach rechts
var drawers: Array[Node3D] = []
## Innenseite der unteren Kühlschranktür (Weltmaße, Ursprung am Scharnier, Tür nach +x, Fächer bei z -0.07).
## Was darin steht, fährt mit der Tür mit; die Küche stellt Milch, Saft, Ketchup und Eier hinein.
var door_bin: Node3D
## Höhe der Fachböden in der Tür (unten, Mitte), in den Maßen von door_bin
const DOOR_BIN_LOW := -0.5 * FRIDGE_SCALE + 0.008
const DOOR_BIN_MID := -0.05 * FRIDGE_SCALE + 0.008
var dishes := {}   # "bowl"/"plate" -> {"node": Node3D, "body": StaticBody3D}
## Die Teller im Abtropfgestell, von vorn nach hinten (kitchen.gd blendet sie aus, wenn sie genommen sind)
var rack_plates: Array[MeshInstance3D] = []
var dish_label: Label3D
## Schalter „Wasser läuft“ (sichtbar = an); das Aussehen des Strahls macht _animate_water
var _water: Node3D
var _time := 0.0
var _stream: MeshInstance3D
var _stream_mat: StandardMaterial3D
var _splash: CPUParticles3D
var _puddle: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _drip: MeshInstance3D
## Strahl: unteres und oberes Ende als Abstand von der Öffnung (beim Aufdrehen wächst er nach unten,
## beim Zudrehen reißt er oben ab und fällt)
var _head := 0.0
var _tail := 0.0
var _wet := 0.0
var _drip_t := -1.0
## Wie weit der Hahn offen ist (0–1, folgt dem Hebel): danach fließt es dünn oder voll
var _open := 0.0
var _ring_t := -1.0
const DRIPS := [0.3, 0.95, 1.9]
## Höhe, auf der der Strahl endet: Beckenboden oder das, was man gerade darunter hält (setzt kitchen.gd)
var stream_stop := COUNTER_Y - SINK_DEPTH


func _ready() -> void:
	get_tree().root.add_child.call_deferred(_make_auto_quality())
	_build_room()
	_build_fridge()
	_build_counter()
	_build_table()
	_build_market()


func _process(delta: float) -> void:
	_animate_water(delta)


## Der Wasserstrahl: wächst beim Aufdrehen aus dem Hahn nach unten, fließt (wandernde Streifen), spritzt dort,
## wo er auftrifft, und reißt beim Zudrehen oben ab. Danach tropft es noch kurz, und das Becken läuft leer.
func _animate_water(delta: float) -> void:
	if _stream == null:
		return
	var length := maxf(SPOUT_POS.y - stream_stop, 0.03)
	_time += delta
	# erst dreht sich der Hebel, dann kommt das Wasser; beim Zudrehen wird der Strahl dünn, bevor er abreißt
	_open = move_toward(_open, 1.0 if _water.visible else 0.0, delta * (3.2 if _water.visible else 4.5))
	var on := _open > 0.3
	if on:
		_tail = 0.0
		_head = minf(_head + delta * 2.2, length)
		_drip_t = 0.0
	else:
		_tail = minf(_tail + delta * 2.6, _head)
		if _tail >= _head:
			_head = 0.0
			_tail = 0.0
	_head = minf(_head, length)
	var shown := _head - _tail
	_stream.visible = shown > 0.004
	if _stream.visible:
		_stream.position = SPOUT_POS - Vector3(0, _tail, 0)
		var full := lerpf(0.35, 1.0, smoothstep(0.3, 1.0, _open))
		_stream.scale = Vector3(full * (1.0 + sin(_time * 37.0) * 0.1), shown, full * (1.0 + cos(_time * 29.0) * 0.1))
		_stream_mat.uv1_scale = Vector3(1.0, shown * 7.0, 1.0)
		_stream_mat.uv1_offset = Vector3(_time * 0.35, -_time * 3.4, 0.0)
	# Spritzer und Ringe, sobald das Wasser unten ankommt
	var landing := _stream.visible and _head >= length - 0.003
	var on_floor := stream_stop < COUNTER_Y - SINK_DEPTH + 0.01
	_splash.emitting = landing
	_splash.position = Vector3(SPOUT_POS.x, stream_stop + 0.006, SPOUT_POS.z)
	_wet = move_toward(_wet, 1.0 if landing else 0.0, delta * (1.6 if landing else 0.55))
	_puddle.visible = _wet > 0.01
	(_puddle.material_override as StandardMaterial3D).albedo_color.a = 0.42 * _wet
	for i in _rings.size():
		var ring := _rings[i]
		var phase := fposmod(_time * 1.5 + i * 0.5, 1.0)
		ring.visible = landing and on_floor
		ring.scale = Vector3.ONE * lerpf(0.25, 1.0, phase)
		(ring.material_override as StandardMaterial3D).albedo_color.a = 0.6 * (1.0 - phase)
	# Nachtropfen: drei Tropfen, immer langsamer. Jeder schwillt am Hahn an, fällt und macht unten einen Ring.
	_drip.visible = false
	if not on and _drip_t >= 0.0 and not _stream.visible:
		var before := _drip_t
		_drip_t += delta
		var deep := SPOUT_POS.y - (COUNTER_Y - SINK_DEPTH)
		var fall_s := sqrt(deep / 4.9)
		for at: float in DRIPS:
			var t := _drip_t - at
			if t > -0.28 and t < fall_s:
				var fall := 4.9 * t * t if t > 0.0 else 0.0
				var grown := maxf(smoothstep(-0.28, 0.0, t), 0.05)
				_drip.visible = true
				_drip.position = SPOUT_POS - Vector3(0, fall + 0.006 * grown, 0)
				_drip.scale = Vector3(grown, grown * (1.0 + clampf(t * 6.0, 0.0, 0.8)), grown)
			if before < at + fall_s and _drip_t >= at + fall_s:
				_ring_t = 0.0
				dripped.emit(SPOUT_POS - Vector3(0, deep, 0))
		if _drip_t > DRIPS[-1] + 0.5:
			_drip_t = -1.0
	if _ring_t >= 0.0 and not landing:
		_ring_t += delta * 2.2
		var ring := _rings[0]
		ring.visible = _ring_t < 1.0
		ring.scale = Vector3.ONE * lerpf(0.1, 0.75, minf(_ring_t, 1.0))
		(ring.material_override as StandardMaterial3D).albedo_color.a = 0.6 * maxf(1.0 - _ring_t, 0.0)
		if _ring_t >= 1.0:
			_ring_t = -1.0


func set_door(index: int, open: bool, instant := false) -> void:
	var d: Dictionary = doors[index]
	if d["is_open"] != open and not instant:
		door_moved.emit(index, open)
	d["is_open"] = open
	for node in d.get("show", []):
		node.visible = open
	for entry in d["nodes"]:
		var node: Node3D = entry["node"]
		var prop: String = {"hinge": "rotation:y", "drawer": "position:z", "flap": "rotation:x", "knob": "rotation:z"}[d["type"]]
		var value: float = entry["open"] if open else entry["closed"]
		# eine noch laufende Bewegung (z. B. Zuklappen beim Neustart) darf die neue nicht überschreiben
		var running = entry.get("tween")
		if running is Tween and (running as Tween).is_valid():
			(running as Tween).kill()
		if instant:
			node.set_indexed(prop, value)
		else:
			var tw := create_tween()
			# weich anfahren: so ist die Hand am Griff, bevor die Tür losschwingt
			tw.tween_property(node, prop, value, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			entry["tween"] = tw


## Läuft gerade Wasser?
func water_running() -> bool:
	return _water != null and _water.visible


## Kommt der Strahl gerade unten (oder auf dem Ding darunter) an?
func water_lands() -> bool:
	return _stream != null and _stream.visible and _tail <= 0.0 and _head > 0.02


## Satz, der beim Öffnen/Schließen erscheint, z. B. „Ανοίγω το ψυγείο“ (Schalter: „Ανάβω το μάτι“).
func phrase(index: int) -> String:
	var d: Dictionary = doors[index]
	var verbs: Array = d.get("verbs", ["Ανοίγω", "Κλείνω"])
	return str(verbs[0] if d["is_open"] else verbs[1]) + " " + str(d["acc"])


## Ist Herd ("hob") bzw. Ofen ("oven") an?
func is_on(key: String) -> bool:
	return switches.has(key) and doors[switches[key]]["is_open"]


## Ofen heizt nur bei geschlossener Klappe.
func oven_closed() -> bool:
	return oven_flap >= 0 and not doors[oven_flap]["is_open"]


## Steht etwas an diesem Punkt auf dem Kochfeld ("hob") oder im Ofen ("oven")? Sonst "".
static func station_at(pos: Vector3) -> String:
	var d := pos - STOVE_POS
	if absf(d.x) > 0.52 or absf(d.z) > 0.5:
		return ""
	if d.y > 0.88 and d.y < 1.0:
		return "hob"
	if d.y > 0.06 and d.y < 0.5 and d.z < 0.42:
		return "oven"
	return ""


## Wohin ein Kochgefäß rückt, das man dort abstellt: auf die nächste Kochplatte bzw. mitten in den Ofen.
static func station_spot(station: String, pos: Vector3) -> Vector3:
	if station == "oven":
		return OVEN_SPOT
	var best := BURNERS[0]
	for b in BURNERS:
		if Vector2(b.x - pos.x, b.z - pos.z).length() < Vector2(best.x - pos.x, best.z - pos.z).length():
			best = b
	return best


func _add_door(type: String, label: String, acc: String, entries: Array, show: Array = [], bodies: Array = []) -> int:
	var index := doors.size()
	doors.append({"type": type, "name": label, "acc": acc, "nodes": entries, "show": show, "is_open": false})
	for entry in entries:
		bodies.append_array((entry["node"] as Node3D).find_children("*", "StaticBody3D", true, false))
	for body in bodies:
		if body.get_meta("kind", "") == "door":
			body.set_meta("door", index)
			if not body.has_meta("label"):
				body.set_meta("label", label)
	for node in show:
		node.visible = false
	return index


func _build_room() -> void:
	_build_light()
	# Boden und Wände aus dem KayKit-Paket, umgefärbt: weißer Putz, ägäisblauer Sockel, Terrakotta-Fliesen
	var room_tex: Texture2D = load(R + "room_texture.png")
	solid(self, Vector3(8, 0.2, 8), Vector3(0, -0.1, 0))
	# (die vordere Wand mit der Tür ins Wohnzimmer gehört beiden Räumen: sie steht in house.gd)
	solid(self, Vector3(8, 4, 0.2), Vector3(0, 2, -4.1))
	for side in [-1.0, 1.0]:
		solid(self, Vector3(0.2, 4, 8), Vector3(side * 4.1, 2, 0))
	for x in [-2.0, 2.0]:
		for z in [-2.0, 2.0]:
			_retex(_model(R + "floor_kitchen.gltf", Vector3(x, -0.5, z)), room_tex)
		_retex(_model(R + "wall.gltf", Vector3(x, 0, -4.25)), room_tex)
		_retex(_model(R + ("wall_window_open.gltf" if x < 0 else "wall.gltf"), Vector3(-4.25, 0, x), PI / 2.0), room_tex)
		_retex(_model(R + ("wall_window_open.gltf" if x > 0 else "wall.gltf"), Vector3(4.25, 0, x), -PI / 2.0), room_tex)
	for x in [-4.25, 4.25]:
		for z in [-4.25, 4.25]:
			Items.box(self, Vector3(0.5, 4.0, 0.5), Vector3(x, 2.0, z), Color(0.98, 0.96, 0.91))
	_build_ceiling()
	_build_garden()
	_build_decor()


## Helles, warmes Sonnenlicht wie in „Fern“: Sonne durchs Fenster, viel warmes Umgebungslicht,
## kräftige Farben. Im Browser (Compatibility-Renderer) eigene Werte, weil er anders rechnet
## (GLOSSO_WEB_LOOK=1 zeigt diese Einstellung auch am Rechner, für Screenshots).
func _build_light() -> void:
	var web := is_web_look()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.52, 0.95)
	sky_mat.sky_horizon_color = Color(0.72, 0.86, 1.0)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.72, 0.86, 1.0)
	sky_mat.ground_bottom_color = Color(0.36, 0.55, 0.28)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(1.0, 0.94, 0.85)
	e.ambient_light_energy = 0.85
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.tonemap_exposure = 1.0
	e.glow_enabled = true
	e.glow_intensity = 0.3
	e.glow_strength = 0.8
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.glow_hdr_threshold = 0.9
	e.ssao_enabled = true
	e.ssao_radius = 0.5
	e.ssao_intensity = 1.0
	e.ssao_light_affect = 0.1
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.12
	e.adjustment_contrast = 1.02
	env.environment = e
	add_child(env)
	common.append(env)
	# warmes Licht aus der Hängelampe über dem Tisch
	var lamp := OmniLight3D.new()
	lamp.position = TABLE_POS + Vector3(0, 2.25, 0)
	lamp.omni_range = 7.0
	lamp.light_energy = 0.55
	lamp.light_color = Color(1.0, 0.86, 0.66)
	lamp.shadow_enabled = not web
	lamp.shadow_blur = 2.0
	add_child(lamp)
	# zwei weiche Aufheller ohne Schatten, damit keine Ecke düster wirkt
	for pos in [Vector3(-2.2, 2.4, -2.2), Vector3(2.2, 2.4, -2.0)]:
		var fill := OmniLight3D.new()
		fill.position = pos
		fill.omni_range = 5.5
		fill.light_energy = 0.35
		fill.light_color = Color(1.0, 0.95, 0.86)
		add_child(fill)
	# Sonne: kommt durchs rechte Fenster, warm, weiche Schatten
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, 62, 0)
	sun.light_energy = 1.6
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.light_angular_distance = 1.5
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)
	common.append(sun)
	if web:
		e.ambient_light_energy = 0.62
		lamp.light_energy = 0.35
		sun.light_energy = 1.25
		e.adjustment_saturation = 1.15


## Färbt ein KayKit-Modell mit einer anderen Farbtafel ein (gleiche Anordnung wie das Original).
func _retex(node: Node, tex: Texture2D) -> void:
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			var dup := (src.duplicate() if src else StandardMaterial3D.new()) as BaseMaterial3D
			dup.albedo_texture = tex
			mi.set_surface_override_material(i, dup)


## Decke (die Wände sind 4 m hoch, die Küche wirkt mit 3 m gemütlicher) mit Holzbalken,
## Abschlussleiste, Hängelampe und Wimpelketten. Die Sonne fällt nur durch die Fenster herein (helle Flecken am Boden).
const CEILING_Y := 3.0
const WOOD := Color(0.78, 0.55, 0.34)
func _build_ceiling() -> void:
	var ceiling := Items.box(self, Vector3(8.6, 0.08, 8.6), Vector3(0, CEILING_Y + 0.04, 0), Color(1.0, 0.98, 0.94))
	# bekommt nur Umgebungslicht: etwas Eigenleuchten, sonst wirkt sie grau
	var cm := ceiling.material_override as StandardMaterial3D
	cm.emission_enabled = true
	cm.emission = Color(1.0, 0.97, 0.92)
	cm.emission_energy_multiplier = 0.45
	for z in [-3.0, -1.5, 0.0, 1.5, 3.0]:
		var beam := Items.box(self, Vector3(8.0, 0.16, 0.16), Vector3(0, CEILING_Y - 0.08, z), WOOD)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [-1.0, 1.0]:
		for strip in [Items.box(self, Vector3(8.0, 0.1, 0.07), Vector3(0, CEILING_Y - 0.05, side * 3.965), WHITE),
				Items.box(self, Vector3(0.07, 0.1, 8.0), Vector3(side * 3.965, CEILING_Y - 0.05, 0), WHITE)]:
			strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Hängelampe: Kabel, Schirm (Kenney Furniture Kit), Schirm leuchtet warm
	var cord := Items.disc(self, 0.008, CEILING_Y - 2.55, TABLE_POS + Vector3(0, (CEILING_Y + 2.55) / 2.0, 0), Color(0.15, 0.15, 0.17))
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var holder := Node3D.new()
	holder.position = TABLE_POS + Vector3(0, 2.3, 0)
	add_child(holder)
	var shade := Items.fit(holder, KF + "lampSquareCeiling.glb", 0.5)
	for m in shade.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as BaseMaterial3D
			var mat := (src.duplicate() if src else StandardMaterial3D.new()) as BaseMaterial3D
			mat.albedo_color = Color(1.0, 0.93, 0.78)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.82, 0.55)
			mat.emission_energy_multiplier = 0.9
			mi.set_surface_override_material(i, mat)
	# Wimpelketten quer durch den Raum, in Griechenland-Blau und warmen Farben
	_bunting(Vector3(-3.9, 2.88, -3.9), Vector3(3.9, 2.88, 3.9), 0.32, 22)
	_bunting(Vector3(-3.9, 2.88, 3.9), Vector3(3.9, 2.88, -3.9), 0.32, 22)


## Wimpelkette zwischen a und b, hängt in der Mitte um sag durch. Schnur und Wimpel sind ein einziges Mesh.
func _bunting(a: Vector3, b: Vector3, sag: float, count: int) -> void:
	var colors := [Color("2f6db5"), Color(0.98, 0.97, 0.94), UI.SUN, UI.CORAL, Color("2f6db5"), Color(0.98, 0.97, 0.94), UI.LEAF, UI.ORANGE]
	var build := Shapes.Build.new()
	var at := func(t: float) -> Vector3: return a.lerp(b, t) - Vector3(0, sag * 4.0 * t * (1.0 - t), 0)
	build.tube(range(25).map(func(i): return at.call(i / 24.0)), 0.006, 0.006, Color(0.95, 0.93, 0.88), 5)
	# Wimpel: Dreiecke, von beiden Seiten zu sehen
	var along := (b - a).normalized() * 0.11
	for i in count:
		var p: Vector3 = at.call((i + 0.5) / count)
		var tip := p + Vector3(0, -0.22, 0)
		var c: Color = colors[i % colors.size()]
		for tri in [[p - along, p + along], [p + along, p - along]]:
			build.group += 1
			build.flat([tri[0], tri[1], tip, tip], c)
	var chain := MeshInstance3D.new()
	chain.mesh = build.done()
	chain.material_override = Shapes.material()
	chain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chain)


## Im Browser rechnet der Compatibility-Renderer das Licht anders (heller, flacher).
## GLOSSO_WEB_LOOK=1 zeigt diese Einstellung auch am Rechner, für Screenshots.
static func is_web_look() -> bool:
	return OS.has_feature("web") or OS.has_environment("GLOSSO_WEB_LOOK")


## Draußen: ein sonniger Garten, den man durch die Fenster sieht (Quaternius Stylized Nature MegaKit, CC0).
const N := "res://assets/nature/"
func _build_garden() -> void:
	# Im Browser steht der Garten in voller Sonne und wird fast weiß: Gras und Pflanzen dort dunkler
	var web := is_web_look()
	var grass := Items.box(self, Vector3(90, 0.1, 110), Vector3(0, -0.12, 8),
		Color(0.46, 0.7, 0.3) * (GRASS_WEB_TINT if web else 1.0))
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	common.append(grass)
	# unter dem Küchenboden: damit an den Wandfugen kein Gras durchschaut
	Items.box(self, Vector3(8.6, 0.05, 8.6), Vector3(0, -0.035, 0), Color(0.8, 0.45, 0.28)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Bäume im Kreis um das Haus
	var trees: Array = []
	for i in 22:
		var ang := TAU * i / 22.0 + rng.randf_range(-0.12, 0.12)
		var dist := rng.randf_range(10.0, 17.0)
		var spot := Vector3(cos(ang) * dist, -0.07, sin(ang) * dist)
		var yaw := rng.randf() * TAU
		var size := rng.randf_range(5.5, 8.5)
		if not _in_house(spot, 2.2):
			trees.append([spot, yaw, size * 0.8])
	_trees(trees)
	var leaf := PLANTS_WEB_TINT if web else 1.0
	var beds := {}   # Modell -> Orte
	# vor den Fenstern: Blumen, Büsche (der rote sieht aus wie Bougainvillea), Gras
	for w in [[Vector3(-1, 0, 0), -2.0], [Vector3(1, 0, 0), 2.0]]:
		var out: Vector3 = w[0]
		var wz: float = w[1]
		var plants := [["bush", 1.5], ["bush", 1.3], ["tulip", 0.55], ["daisy", 0.5],
				["grass", 0.6], ["leafy", 0.9], ["tulip", 0.6], ["bush", 1.2],
				["grass", 0.5], ["daisy", 0.55], ["fern", 1.0], ["tulip", 0.5], ["daisy", 0.45], ["bush", 1.7], ["tulip", 0.55], ["daisy", 0.5]]
		for j in plants.size():
			var d := rng.randf_range(6.2, 9.5)
			var z := wz + rng.randf_range(-3.8, 3.8)
			var yaw := rng.randf() * TAU
			var size: float = plants[j][1] * rng.randf_range(0.85, 1.15)
			if not _in_house(out * d + Vector3(0, 0, z), 0.8):
				beds.get_or_add(plants[j][0], []).append([out * d + Vector3(0, -0.07, z), yaw, size])
	# auch hinter den anderen Wänden etwas Grün (sieht man durch die offene Fensterseite schräg)
	for i in 16:
		# auf einem Quadrat statt einem Kreis: sonst wachsen die Pflanzen auf den Diagonalen durch die Hausecken
		var dir := Vector2(cos(TAU * i / 16.0), sin(TAU * i / 16.0))
		dir /= maxf(absf(dir.x), absf(dir.y))
		var d := rng.randf_range(5.5, 8.0)
		var yaw := rng.randf() * TAU
		var size := rng.randf_range(0.7, 1.4)
		if not _in_house(Vector3(dir.x * d, 0, dir.y * d), 0.8):
			beds.get_or_add(["grass", "bush", "daisy", "bush"][i % 4], []).append([Vector3(dir.x * d, -0.07, dir.y * d), yaw, size * (1.0 if i % 2 else 0.45)])
	# [BloxBits, Ersatz]
	var models := {"bush": ["rpg/bush", KK + "Bush_1_E_Color1.gltf"], "tulip": ["nature/flower_tulip_red", N + "Flower_3_Group.gltf"],
		"daisy": ["nature/flower_daisy_a", N + "Flower_4_Group.gltf"], "grass": ["nature/grass_tuft_a", KK + "Grass_1_C_Color1.gltf"],
		"leafy": ["nature/plant_leafy_a", N + "Plant_1_Big.gltf"], "fern": ["nature/fern_a", N + "Fern_1.gltf"]}
	for kind in beds:
		_many(Items.pick(models[kind][0], models[kind][1]), beds[kind], leaf)


## Viele gleiche Modelle in einem Rutsch (MultiMesh: ein Zeichenaufruf je Teil statt einem je Stück).
## spots: [[Ort der Unterseite, Drehung, Größe der längsten Seite], …]
func _many(path: String, spots: Array, tint := 1.0, shadow := true) -> void:
	var scene: Node = (load(path) as PackedScene).instantiate()
	var b := Items.bounds(scene, Transform3D())
	var foot := Transform3D(Basis(), -Vector3(b.get_center().x, b.position.y, b.get_center().z))
	var list: Array = scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		list.append(scene)
	for m in list:
		var mi := m as MeshInstance3D
		var own := mi.transform
		var up := mi.get_parent()
		while up is Node3D:
			own = (up as Node3D).transform * own
			up = up.get_parent()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mi.mesh
		mm.instance_count = spots.size()
		for i in spots.size():
			var s: Array = spots[i]
			var basis := Basis(Vector3.UP, s[1]).scaled(Vector3.ONE * (float(s[2]) / b.get_longest_axis_size()))
			mm.set_instance_transform(i, Transform3D(basis, s[0]) * foot * own)
		var node := MultiMeshInstance3D.new()
		if tint != 1.0:
			var dark := mi.mesh.duplicate() as Mesh
			for i in dark.get_surface_count():
				var src := mi.get_active_material(i) as BaseMaterial3D
				if src != null:
					var dup := src.duplicate() as BaseMaterial3D
					dup.albedo_color = Color(dup.albedo_color * tint, dup.albedo_color.a)
					dark.surface_set_material(i, dup)
			mm.mesh = dark
		node.multimesh = mm
		if not shadow:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	scene.free()


## Wie _many mit einem BloxBits-Modell; false, wenn die Dateien fehlen.
func _bb_many(model: String, spots: Array, tint := 1.0, shadow := true) -> bool:
	var path := Items.pick(model, "")
	if path != "":
		_many(path, spots, tint, shadow)
	return path != ""


## Bäume ums Haus: jeder dritte ein anderer
func _trees(spots: Array) -> void:
	var kinds := [Items.pick("rpg/tree_oak", KK + "Tree_1_A_Color1.gltf"), KK + "Tree_1_B_Color1.gltf"]
	for n in 2:
		_many(kinds[n], spots.filter(func(t): return (spots.find(t) % 3 == 2) == (n == 1)))


## Steht dort ein anderer Raum (oder der Garten)? Dann wächst dort nichts.
static func _in_house(p: Vector3, margin: float) -> bool:
	for r in [Rect2(-13, 4, 24, 9), Rect2(-8.3, 13, 16.6, 11.5)]:
		if (r as Rect2).grow(margin).has_point(Vector2(p.x, p.z)):
			return true
	return false


## Abdunkeln im Browser: Gras (große helle Fläche in der Sonne) stark, Pflanzen leicht, Bäume gar nicht
const GRASS_WEB_TINT := 0.62
const PLANTS_WEB_TINT := 0.82


## Alle Materialien unter node mit k abdunkeln (eigene Kopien, die Vorlagen bleiben unverändert).
func _tint(node: Node, k: float) -> void:
	var list := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		list.append(node)
	for m in list:
		var mi := m as MeshInstance3D
		if mi.material_override is BaseMaterial3D:
			var o := (mi.material_override as BaseMaterial3D).duplicate() as BaseMaterial3D
			o.albedo_color = Color(o.albedo_color * k, o.albedo_color.a)
			mi.material_override = o
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src == null:
				continue
			var dup := src.duplicate() as BaseMaterial3D
			dup.albedo_color = Color(dup.albedo_color * k, dup.albedo_color.a)
			mi.set_surface_override_material(i, dup)


## Modell an pos, um yaw gedreht, auf size (längste Seite) gebracht, mit der Unterseite auf pos.
func _deco(path: String, pos: Vector3, yaw: float, size: float) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	add_child(holder)
	Items.fit(holder, path, size)
	return holder


## Wie _deco, aber mit genauen Flächen für Blick und Ablegen.
func _prop(path: String, pos: Vector3, yaw: float, size: float) -> Node3D:
	var holder := _deco(path, pos, yaw, size)
	_surfaces(holder)
	return holder


## Genaue Flächen eines Modells (Ebene 64, nur für Blick und Ablegen): Man kann Dinge auf den Sitz,
## ins Regal oder auf die Kommode legen, und nichts steckt mehr in der Deko. Der Spieler stößt nicht daran.
## Die Dreiecke werden in Weltmaße umgerechnet (kein skalierter Körper); nur für Dinge, die sich nicht bewegen.
## deep = false: nur das Mesh selbst, ohne seine Kinder.
func _surfaces(node: Node3D, deep := true) -> void:
	var list: Array = node.find_children("*", "MeshInstance3D", true, false) if deep else []
	if node is MeshInstance3D:
		list.append(node)
	var faces := PackedVector3Array()
	for m in list:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := _to_world(mi)
		for v in mi.mesh.get_faces():
			faces.append(xf * v)
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.collision_layer = L_SURFACE
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


## Lage eines Knotens relativ zur Welt (dieser Knoten), auch bevor er im Baum ist.
func _to_world(node: Node3D) -> Transform3D:
	var xf := Transform3D()
	var n: Node = node
	while n != null and n != self:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Η πιατοθήκη: das Abtropfgestell auf der Arbeitsplatte. Das Modell ist ein Guss; hier wird es in Gestell und
## vier einzelne Teller zerlegt, damit man die Teller herausnehmen kann.
func _build_rack() -> void:
	var k := RACK_SCALE
	var holder := Node3D.new()
	holder.position = RACK_POS
	holder.scale = Vector3.ONE * k
	add_child(holder)
	var frame := Node3D.new()
	holder.add_child(frame)
	var plates: Array = []
	for part in Items.parts(R + "dishrack_plates.gltf"):
		var box: AABB = part["aabb"]
		if box.size.y > 0.9:
			plates.append(part)
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = part["mesh"]
		frame.add_child(mi)
	_surfaces(frame)
	plates.sort_custom(func(a, b): return a["aabb"].position.z > b["aabb"].position.z)
	var own := Items.blox("food/plate")
	for part in plates:
		var box: AABB = part["aabb"]
		# etwas kleiner, um den Fußpunkt herum: so groß wie die Teller, die man in der Hand hält
		var foot := Vector3(box.get_center().x, box.position.y, box.get_center().z)
		var mi := MeshInstance3D.new()
		mi.mesh = part["mesh"]
		mi.scale = Vector3.ONE * RACK_PLATE
		mi.position = foot * (1.0 - RACK_PLATE)
		mi.set_meta("centre", RACK_POS + (foot + Vector3(0, box.size.y * 0.5 * RACK_PLATE, 0)) * k)
		if own:
			# derselbe Teller wie auf dem Tisch und in der Hand: hochkant, etwas nach hinten gelehnt wie im Modell
			var stand := Items.model("plate", box.size.x * RACK_PLATE)
			Items.bake(stand, true)
			var flat := Items.bounds(stand, Transform3D())
			mi.mesh = (stand.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
			var lean := Basis(Vector3.RIGHT, PI / 2.0 - 0.16)
			mi.basis = lean
			mi.position = foot + Vector3(0, box.size.y * 0.5 * RACK_PLATE, 0) - lean * flat.get_center()
			stand.free()
		holder.add_child(mi)
		rack_plates.append(mi)


## Viel Liebe zum Detail: Regale mit Gläsern und Büchern, Dunstabzug, Abtropfgestell,
## Kommode mit Radio, Pflanzen, Teppich, Fußmatte. Alles nur zum Anschauen (keine Kollision außer bei Möbeln).
func _build_decor() -> void:
	# Fliesenspiegel hinter der Arbeitsplatte: weiße Fliesen mit blauem Muster
	var tiles := Items.box(self, Vector3(5.6, 0.62, 0.02), Vector3(1.0, COUNTER_Y + 0.31, -3.985), Color.WHITE)
	var tm := tiles.material_override as StandardMaterial3D
	tm.albedo_texture = _tile_texture()
	tm.uv1_scale = Vector3(18, 2, 1)
	tm.roughness = 0.35
	# Dunstabzug über dem Herd, Gewürzregal mit Küchenrolle über der Spüle
	# (alles mit genauen Flächen: was man dorthin legt, bleibt darauf liegen statt darin zu stecken)
	_prop(R + "extractorhood.gltf", Vector3(3.32, 1.62, -3.75), 0.0, 1.0)
	_prop(R + "shelf_papertowel_decorated.gltf", Vector3(1.1, 1.38, -3.86), 0.0, 0.95)
	# Regal links über der Arbeitsplatte: Gläser und Kochbücher
	_prop(F + "shelf_A_big.gltf", Vector3(-1.05, 1.62, -3.88), 0.0, 1.0)
	_prop(R + "jar_A_large.gltf", Vector3(-1.38, 1.82, -3.86), 0.2, 0.2)
	_prop(R + "jar_D_large.gltf", Vector3(-1.16, 1.82, -3.86), -0.3, 0.2)
	_prop(R + "jar_B_large.gltf", Vector3(-0.95, 1.82, -3.86), 0.5, 0.18)
	_prop(F + "book_set.gltf", Vector3(-0.66, 1.82, -3.86), 0.0, 0.36)
	# Abtropfgestell mit Tellern links neben der Spüle (rechts stehen Öl, Essig, Salz und Pfeffer frei),
	# Toaster und Küchenrolle auf der Arbeitsplatte
	_build_rack()
	_prop(KF + "toaster.glb", Vector3(-1.38, COUNTER_Y, -3.72), 0.25, 0.3)
	_prop(R + "papertowel.gltf", Vector3(-0.3, COUNTER_Y, -3.8), 0.0, 0.32)
	# Topf auf dem Herd mit Deckel daneben, Handtuch am Ofen

	# Kommode an der linken Wand mit Radio und Lampe, Pflanze in der Ecke
	# (der Spieler stößt an einfache Kästen, abgelegt wird auf den echten Flächen)
	var dresser := _prop(F + "cabinet_small_decorated.gltf", Vector3(-3.62, 0, 3.0), PI / 2.0, 0.95)
	solid(self, Vector3(0.65, 1.0, 0.65), Vector3(-3.62, 0.5, 3.0), "", L_PLAYER)
	_prop(KF + "radio.glb", Vector3(-3.7, 0.0, 3.0) + Vector3(0, dresser_top(dresser), 0.18), PI / 2.0, 0.34)
	_prop(Items.pick("office/plant_tall", KF + "pottedPlant.glb"), Vector3(-3.5, 0, 3.6), 0.6, 1.15)
	solid(self, Vector3(0.42, 1.0, 0.42), Vector3(-3.5, 0.5, 3.6), "", L_PLAYER)
	# Bank mit Kissen an der vorderen Wand, Bücherregal
	_prop(KF + "bookcaseOpen.glb", Vector3(-0.5, 0, 3.78), PI, 1.25)
	solid(self, Vector3(0.6, 1.3, 0.38), Vector3(-0.5, 0.65, 3.79), "", L_PLAYER)
	# Bücher stehen auf den Regalböden: im Modell liegen die bei 0,10 / 0,34 / 0,58 / 0,82 (von 0,88 Höhe)
	var shelf_k := 1.25 / 0.88
	var rows := [[-0.09, 0.3, 0.0], [0.09, 0.3, 0.0], [-0.08, 0.3, 0.0], [0.04, 0.24, 0.12]]
	for i in rows.size():
		_prop(KF + "books.glb", Vector3(-0.5 + rows[i][0], (0.1 + 0.24 * i) * shelf_k, 3.78), PI + rows[i][2], rows[i][1])
	# Fußmatte an der Haustür
	_prop(KF + "rugDoormat.glb", Vector3(2.0, 0.005, 3.5), 0.0, 1.1)
	# Töpfe auf den Fensterbänken: die Bank liegt in der Wandmitte (x = ±4.25) auf 1,20 m, ist 0,3 tief
	for w in [[Vector3(-4.25, 1.2, -2.0), PI / 2.0], [Vector3(4.25, 1.2, 2.0), -PI / 2.0]]:
		var base: Vector3 = w[0]
		for k in 3:
			var offs := Vector3(0, 0, (k - 1) * 0.42)
			_deco([Items.pick("school/plant_pot_small", F + "cactus_small_B.gltf"), F + "cactus_small_A.gltf", Items.pick("office/plant_tall", N + "Flower_4_Group.gltf")][k],
					base + offs, w[1] + k, [0.28, 0.24, 0.4][k])
	# Wanduhr (Zifferblatt zeigt im Modell nach +x) und Mülleimer neben den Kisten
	if Items.blox("school/staff_wall_clock"):
		Items.bake(_deco(Items.BB + "school/staff_wall_clock.scn", Vector3(-3.965, 1.95, 0.55), 0.0, 0.5))
	if Items.blox("school/chunky_trash_bin"):
		_prop(Items.BB + "school/chunky_trash_bin.scn", Vector3(3.66, 0, 0.5), 0.0, 0.5)
		solid(self, Vector3(0.46, 0.5, 0.46), Vector3(3.66, 0.25, 0.5), "", L_PLAYER)
	# Regal mit Tassen und einer Pflanze an der leeren linken Wand, daneben ein Bild
	_prop(F + "shelf_A_big.gltf", Vector3(-3.86, 1.5, 1.75), PI / 2.0, 0.95)
	for m in [["food/coffee_mug", R + "jar_B_medium.gltf", 0.0, 0.17, 0.5], ["office/mug", R + "jar_A_medium.gltf", 0.22, 0.17, 2.2],
			["school/plant_pot_small", F + "cactus_small_B.gltf", -0.26, 0.26, 1.0]]:
		_prop(Items.pick(m[0], m[1]), Vector3(-3.84, 1.5 + SHELF_TOP, 1.75 - m[2]), m[4], m[3])
	_deco(F + "pictureframe_large_B.gltf", Vector3(-2.35, 1.45, 3.945), PI, 1.15)
	var photo := QuadMesh.new()
	photo.size = Vector2(1.012, 0.54)
	var pic := Items.mesh(self, photo, Vector3(-2.35, 1.795, 3.912), Color.WHITE)
	pic.rotation.y = PI
	pic.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := pic.material_override as StandardMaterial3D
	pm.albedo_texture = load("res://assets/puzzle/meteora.jpg")
	var px := Vector2(pm.albedo_texture.get_size())
	# Ausschnitt in den Maßen des Rahmens
	var part := px.x * photo.size.y / photo.size.x / px.y
	pm.uv1_scale = Vector3(1.0, part, 1.0) if part < 1.0 else Vector3(1.0 / part, 1.0, 1.0)
	pm.uv1_offset = Vector3((1.0 - pm.uv1_scale.x) / 2.0, (1.0 - pm.uv1_scale.y) / 2.0, 0.0)
	# Teppich unter dem Tisch
	# (mit genauer Fläche: was herunterfällt, liegt auf dem Teppich und nicht darunter)
	# Das Modell ist 10 cm dick: flacher, sonst stehen alle bis zu den Knöcheln darin.
	var rug := _deco(F + "rug_rectangle_stripes_B.gltf", TABLE_POS + Vector3(0, 0.002, 0), PI / 2.0, 3.0)
	rug.scale.y *= 0.25
	_surfaces(rug)


## Höhe der Ablage von shelf_A_big über seiner Unterseite (bei Länge 0,95 m)
const SHELF_TOP := 0.19

## Höhe der Deckplatte der Kommode. Die Bounds reichen bis zur Spitze der Deko darauf (Bilderrahmen),
## die Platte selbst liegt bei 1,077 von 1,618 Modelleinheiten.
func dresser_top(holder: Node3D) -> float:
	return Items.bounds(holder, Transform3D()).size.y * 1.077 / 1.618


## Fliesen: weiß mit blauem Rand und kleiner Blume in der Mitte (64×64, wird wiederholt).
func _tile_texture() -> ImageTexture:
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	var blue := Color("2f6db5")
	var light := Color("8fb9e6")
	for y in 64:
		for x in 64:
			var c := Color(0.99, 0.98, 0.96)
			var edge := mini(mini(x, 63 - x), mini(y, 63 - y))
			if edge < 2:
				c = Color(0.86, 0.86, 0.84)   # Fuge
			elif edge < 5:
				c = blue
			var d := Vector2(x - 31.5, y - 31.5)
			var r := d.length()
			var ang := atan2(d.y, d.x)
			if r < 13.0 + 4.0 * cos(ang * 4.0):
				c = light if r > 5.0 else blue
			if r < 3.0:
				c = UI.SUN
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_fridge() -> void:
	var fridge := _model(R + "fridge_A.gltf", FRIDGE_POS, 0.0, Vector3.ONE * FRIDGE_SCALE)
	var fx := FRIDGE_POS.x
	var fz := FRIDGE_POS.z
	solid(self, Vector3(1.8, 2.25, 0.2), Vector3(fx, 1.12, fz - 0.8))
	for side in [-1.0, 1.0]:
		solid(self, Vector3(0.1, 2.25, 1.2), Vector3(fx + side * 0.85, 1.12, fz - 0.2))
	# Innenraum: der Spieler kann nicht hineinlaufen, auch wenn beide Türen offen sind
	solid(self, Vector3(1.6, 2.25, 1.2), Vector3(fx, 1.12, fz - 0.2), "", L_PLAYER)
	# Gehäuse mit genauen Flächen (ohne die Türen, die haben eigene Kästen)
	for m in fridge.find_children("*", "MeshInstance3D", true, false):
		if not str(m.name).contains("door"):
			_surfaces(m as MeshInstance3D, false)
	_build_fridge_inside()
	for door_mesh in fridge.find_children("*door*", "MeshInstance3D", true, false):
		# Im Modell hängt die Tür rechts. Gespiegelt an ein Scharnier links setzen: sie öffnet nach links.
		var mesh := door_mesh as MeshInstance3D
		var door := Node3D.new()
		door.name = str(mesh.name) + "_hinge"
		var t := mesh.transform
		door.transform = Transform3D(Basis(), Vector3(-t.origin.x, t.origin.y, t.origin.z))
		var parent := mesh.get_parent()
		parent.add_child(door)
		parent.remove_child(mesh)
		door.add_child(mesh)
		mesh.transform = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)) * t.basis, Vector3.ZERO)
		var aabb: AABB = mesh.get_aabb()
		var center := aabb.get_center()
		solid(door, aabb.size, Vector3(-center.x, center.y, center.z), "door", DOOR_LAYERS)
		var top := str(mesh.name).contains("top")
		# gedämpftes Innenlicht
		var light := OmniLight3D.new()
		light.position = _fridge_pt(Vector3(0, 2.05 if top else 1.3, 0.15))
		light.omni_range = 0.8 if top else 1.0
		light.light_energy = 0.12 if top else 0.16
		light.light_color = Color(0.92, 0.96, 1.0)
		add_child(light)
		_door_bins(door, top)
		_add_door("hinge", "το ψυγείο", "το ψυγείο", [{"node": door, "closed": 0.0, "open": -1.7}], [light])
	label(self, "το ψυγείο", Vector3(fx, 2.5, fz + 0.5), 0.003)


## Punkt im Kühlschrank: Modellkoordinaten von fridge_A (Innenraum x ±0.74, z -0.89…0.5,
## unteres Fach y 0.26…1.45, Gefrierfach y 1.55…2.24) → Welt.
func _fridge_pt(m: Vector3) -> Vector3:
	return FRIDGE_POS + m * FRIDGE_SCALE


## Kasten im Kühlschrank (Wand, Boden, Fach); auf Böden kann man etwas abstellen.
## through: man greift hindurch (Glas und die schmalen Chromleisten davor).
func _fridge_box(a: Vector3, b: Vector3, color: Color, through := false) -> MeshInstance3D:
	var body := solid(self, (b - a) * FRIDGE_SCALE, _fridge_pt((a + b) / 2.0), "", L_SURFACE)
	if through or color.a < 1.0:
		# Glas: man greift hindurch nach dem, was dahinter liegt (siehe player.look_hit)
		body.set_meta("glass", true)
	return Items.box(self, (b - a) * FRIDGE_SCALE, _fridge_pt((a + b) / 2.0), color)


## Innen: helle Wände (das Modell ist innen grau mit Gitter), Glasböden, Gemüsefach.
func _build_fridge_inside() -> void:
	# eher dunkel gewählt: im Kasten gibt es kaum Umgebungsverdeckung, sonst wirkt alles grell weiß
	var liner := Color(0.5, 0.58, 0.63)
	var frost := Color(0.46, 0.56, 0.64)
	for part in [[0.265, 1.445, liner], [1.555, 2.235, frost]]:
		var y0: float = part[0]
		var y1: float = part[1]
		var c: Color = part[2]
		_fridge_box(Vector3(-0.735, y0, -0.68), Vector3(0.735, y1, -0.665), c.darkened(0.15))   # Rückwand (davor liegt im Modell noch eine Fläche)
		_fridge_box(Vector3(-0.735, y0, -0.885), Vector3(-0.72, y1, 0.49), c)        # links
		_fridge_box(Vector3(0.72, y0, -0.885), Vector3(0.735, y1, 0.49), c)          # rechts
		# Boden: etwas dicker, damit die Stufen im Modell verschwinden
		_fridge_box(Vector3(-0.735, y0, -0.885), Vector3(0.735, y0 + (0.11 if y0 > 1.0 else 0.05), 0.49), c)
		_fridge_box(Vector3(-0.735, y1 - 0.012, -0.885), Vector3(0.735, y1, 0.49), c)  # Decke
	# Oberer Boden (deckt das Gitter des Modells ab) und ein Glasboden darunter, je mit Chromleiste
	var glass := Color(0.82, 0.93, 0.98, 0.45)
	var trim := METAL.lightened(0.2)
	_fridge_box(Vector3(-0.72, 0.895, -0.87), Vector3(0.72, 1.005, 0.32), Color(0.56, 0.64, 0.69))
	_fridge_box(Vector3(-0.72, 0.895, 0.32), Vector3(0.72, 1.005, 0.34), trim)
	_fridge_box(Vector3(-0.72, 0.585, -0.87), Vector3(0.72, 0.6, 0.32), glass)
	_fridge_box(Vector3(-0.72, 0.575, 0.32), Vector3(0.72, 0.605, 0.34), trim, true)
	# Gemüsefach unten rechts: durchsichtige Schublade mit Salat und Karotten
	var crisper := Color(0.78, 0.92, 0.85, 0.35)
	_fridge_box(Vector3(0.02, 0.315, -0.65), Vector3(0.7, 0.325, 0.3), crisper)
	_fridge_box(Vector3(0.02, 0.325, 0.28), Vector3(0.7, 0.53, 0.3), crisper)
	_fridge_box(Vector3(0.02, 0.325, -0.65), Vector3(0.035, 0.53, 0.3), crisper)
	_fridge_box(Vector3(0.02, 0.51, 0.27), Vector3(0.7, 0.53, 0.31), trim, true)
	_stock(R + "food_ingredient_lettuce.gltf", _fridge_pt(Vector3(0.38, 0.325, -0.3)), 0.2, "το μαρούλι")
	_stock(Items.pick("food/carrot", R + "food_ingredient_carrot.gltf"), _fridge_pt(Vector3(0.4, 0.325, 0.1)), 0.2, "το καρότο", Vector3(0, 1.9, 0))
	# Gefrierfach: Eis
	for i in 2:
		_stock("shape:ice_cream", _fridge_pt(Vector3(-0.35 + i * 0.3, 1.665, -0.05 + i * 0.12)), 0.17, "το παγωτό")


## Türfächer innen an der Kühlschranktür. Bewegen sich mit der Tür.
func _door_bins(door: Node3D, top: bool) -> void:
	# In Weltmaßen arbeiten: die Tür sitzt im mit 0.9 skalierten Modell, Ursprung am Scharnier (links),
	# die Tür reicht nach +x.
	var inner := Node3D.new()
	inner.scale = Vector3.ONE / FRIDGE_SCALE
	door.add_child(inner)
	var plastic := Color(0.6, 0.72, 0.8, 0.4)
	# Innenverkleidung der Tür
	var y0 := -0.3 if top else -0.66
	var y1 := 0.48 if top else 0.58
	Items.box(inner, Vector3(1.42, y1 - y0, 0.01), Vector3(0.78, (y0 + y1) / 2.0, -0.006), Color(0.52, 0.6, 0.65))
	var ys: Array = [-0.05] if top else [-0.5, -0.05, 0.38]
	for y in ys:
		var yw: float = y * FRIDGE_SCALE
		Items.box(inner, Vector3(1.36, 0.015, 0.13), Vector3(0.77, yw, -0.075), plastic)
		Items.box(inner, Vector3(1.36, 0.1, 0.012), Vector3(0.77, yw + 0.05, -0.14), plastic)
	if not top:
		door_bin = inner


func _build_counter() -> void:
	var z := -3.54
	# Unterschränke: Schublade oben, Tür unten
	for i in 4:
		var x := -1.1 + i * 1.1
		_carcass(Vector3(x, 0.0, z), Vector3(1.08, 0.82, 0.86))
		_drawer(Vector3(x, 0.66, z))
		_cupboard_door(Vector3(x, 0.27, z + 0.45), Vector2(1.04, 0.46), -1.0 if i % 2 == 0 else 1.0)
	# In den Unterschränken: Topf und Glas zum Anschauen; Pfanne und Blech (zum Kochen) legt kitchen.gd hinein
	_stock(Items.pick("food/pot", R + "pot_A.gltf"), Vector3(-1.1, 0.06, z), 0.42, "η κατσαρόλα", Vector3(0, PI / 2.0, 0) if Items.blox("food/pot") else Vector3.ZERO)
	_stock(R + "jar_B_medium.gltf", Vector3(1.1, 0.06, z), 0.3, "το βάζο")

	# Arbeitsplatte, mit Ausschnitt für das Spülbecken (vier Stücke um das Loch herum)
	var hole := Rect2(SINK_POS.x - 0.75 * SINK_SCALE, SINK_POS.z - 0.35 * SINK_SCALE, 1.5 * SINK_SCALE, 0.9 * SINK_SCALE)
	for r in [Rect2(-1.67, -4.02, hole.position.x + 1.67, 0.96), Rect2(hole.end.x, -4.02, 2.77 - hole.end.x, 0.96),
			Rect2(hole.position.x, -4.02, hole.size.x, hole.position.y + 4.02),
			Rect2(hole.position.x, hole.end.y, hole.size.x, -3.06 - hole.end.y)]:
		var size := Vector3(r.size.x, 0.08, r.size.y)
		var at := Vector3(r.get_center().x, COUNTER_Y - 0.04, r.get_center().y)
		Items.box(self, size, at, ORANGE)
		solid(self, size, at)
	Items.box(self, Vector3(4.44, 0.18, 0.08), Vector3(0.55, COUNTER_Y + 0.09, -3.96), ORANGE)
	# Unter der Platte: der Spieler bleibt draußen; in die offenen Schränke kann man aber hineinschauen
	# und etwas hineinstellen (Böden und Wände der Schränke sind eigene Flächen, siehe _carcass)
	solid(self, Vector3(4.44, 0.82, 0.86), Vector3(0.55, 0.41, z), "", L_PLAYER)
	_build_sink()

	_build_stove(STOVE_POS)

	# Oberschränke mit zwei Türen
	for x in [0.0, 2.2]:
		_carcass(Vector3(x, 1.55, -3.78), Vector3(1.08, 0.9, 0.42))
		for side in [-1.0, 1.0]:
			_cupboard_door(Vector3(x + side * 0.265, 2.0, -3.55), Vector2(0.51, 0.88), side)

	_surfaces(_model(R + "jar_C_large.gltf", Vector3(-1.05, COUNTER_Y, -3.7), 0.0, Vector3.ONE * 0.4))
	_prop(Items.pick("school/plant_pot_small", F + "cactus_small_B.gltf"), Vector3(-0.64, COUNTER_Y, -3.76), 0.4, 0.3)
	# Schneidebrett (Griff nach links) und Messer daneben, die Klinge zeigt nach hinten
	var board := Node3D.new()
	board.position = Vector3(BOARD_POS.x, COUNTER_Y, BOARD_POS.z)
	add_child(board)
	var own_board := Items.blox("food/cutting_board")
	var wood := Items.fit(board, Items.pick("food/cutting_board", R + "cuttingboard.gltf"), 0.63, Vector3(0, -PI / 2.0, 0) if own_board else Vector3.ZERO)
	wood.scale *= Vector3(1.0, 0.76, 1.12) if own_board else Vector3.ONE
	solid(board, Vector3(0.63, BOARD_POS.y - COUNTER_Y, 0.4), Vector3(0, (BOARD_POS.y - COUNTER_Y) / 2.0, 0), "cutboard").set_meta("label", "η σανίδα κοπής")
	knife = Node3D.new()
	knife.position = Vector3(0.5, COUNTER_Y + 0.025, -3.3)
	add_child(knife)
	if Items.blox("food/knife_chef"):
		Items.fit(knife, Items.BB + "food/knife_chef.scn", 0.3, Vector3(0, PI, 0)).position += Vector3(0, -0.024, -0.11)
	else:
		var blade: Node3D = (load(R + "knife.gltf") as PackedScene).instantiate()
		blade.scale = Vector3.ONE * 0.28
		blade.rotation.x = -PI / 2.0
		knife.add_child(blade)
	label(self, "η σανίδα κοπής", Vector3(BOARD_POS.x, COUNTER_Y + 0.42, -3.5), 0.002)


## Offener Korpus ohne Vorderseite. pos = Mitte der Unterkante.
func _carcass(pos: Vector3, size: Vector3) -> void:
	var t := 0.04
	for side in [-1.0, 1.0]:
		_panel(Vector3(t, size.y, size.z), pos + Vector3(side * (size.x - t) / 2.0, size.y / 2.0, 0), WHITE)
	_panel(Vector3(size.x, t, size.z), pos + Vector3(0, t / 2.0, 0), WHITE)
	_panel(Vector3(size.x, t, size.z), pos + Vector3(0, size.y - t / 2.0, 0), WHITE)
	_panel(Vector3(size.x - t, size.y - t, t), pos + Vector3(0, size.y / 2.0, -(size.z - t) / 2.0), INSIDE)


## Brett eines Schranks: sichtbar und als Fläche (man kann etwas daraufstellen, nichts fällt hindurch).
func _panel(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	solid(self, size, pos, "", L_SURFACE)
	return Items.box(self, size, pos, color)


## side: an welcher Kante das Scharnier sitzt (-1 links, 1 rechts). pos = Mitte der Tür.
func _cupboard_door(pos: Vector3, size: Vector2, side: float) -> void:
	var pivot := Node3D.new()
	pivot.position = pos + Vector3(side * size.x / 2.0, 0, 0)
	add_child(pivot)
	var center := Vector3(-side * size.x / 2.0, 0, 0)
	Items.box(pivot, Vector3(size.x, size.y, 0.04), center, WHITE)
	var knob := SphereMesh.new()
	knob.radius = 0.028
	knob.height = 0.056
	Items.mesh(pivot, knob, Vector3(-side * (size.x - 0.09), 0, 0.045), ORANGE)
	solid(pivot, Vector3(size.x, size.y, 0.05), center, "door", DOOR_LAYERS)
	_add_door("hinge", "το ντουλάπι", "το ντουλάπι", [{"node": pivot, "closed": 0.0, "open": side * (1.35 if size.x < 0.8 else 1.1)}])


func _drawer(pos: Vector3) -> void:
	var node := Node3D.new()
	node.position = Vector3(pos.x, pos.y, pos.z)
	add_child(node)
	Items.box(node, Vector3(1.04, 0.26, 0.04), Vector3(0, 0, 0.45), WHITE)
	Items.box(node, Vector3(0.24, 0.035, 0.04), Vector3(0, 0, 0.49), ORANGE)
	Items.box(node, Vector3(0.96, 0.02, 0.8), Vector3(0, -0.1, 0.04), INSIDE)
	for side in [-1.0, 1.0]:
		Items.box(node, Vector3(0.02, 0.14, 0.8), Vector3(side * 0.48, -0.04, 0.04), INSIDE)
	Items.box(node, Vector3(0.96, 0.14, 0.02), Vector3(0, -0.04, -0.36), INSIDE)
	solid(node, Vector3(1.04, 0.26, 0.06), Vector3(0, 0, 0.45), "door", DOOR_LAYERS)
	# Der Kasten selbst: nur für den Spieler fest, Blick und Klick gehen hindurch
	solid(node, Vector3(1.0, 0.24, 0.84), Vector3(0, -0.01, 0.03), "", L_PLAYER)
	# Boden und Wände: Was man in die offene Schublade legt, bleibt darin und fährt mit ihr mit (carrier)
	for part in [[Vector3(0.96, 0.02, 0.8), Vector3(0, -0.1, 0.04)], [Vector3(0.02, 0.14, 0.8), Vector3(-0.48, -0.04, 0.04)],
			[Vector3(0.02, 0.14, 0.8), Vector3(0.48, -0.04, 0.04)], [Vector3(0.96, 0.14, 0.02), Vector3(0, -0.04, -0.36)]]:
		var inner := solid(node, part[0], part[1], "", L_SURFACE)
		inner.set_meta("carrier", node)
		inner.set_meta("max_h", DRAWER_MAX_H)
	drawers.append(node)
	_add_door("drawer", "το συρτάρι", "το συρτάρι", [{"node": node, "closed": pos.z, "open": pos.z + 0.5}])


func _build_stove(pos: Vector3) -> void:
	_carcass_color(pos, Vector3(1.08, 0.86, 0.9), RED)
	Items.box(self, Vector3(1.08, 0.05, 0.96), pos + Vector3(0, 0.885, 0), METAL)
	# Kochfeld als Fläche; der Ofen darunter ist offen (man kann hineinschauen), nur der Spieler bleibt draußen
	var hob := solid(self, Vector3(1.08, 0.05, 0.96), pos + Vector3(0, 0.885, 0), "station")
	hob.set_meta("station", "hob")
	hob.set_meta("label", "το μάτι")
	solid(self, Vector3(1.08, 0.86, 0.9), pos + Vector3(0, 0.43, 0), "", L_PLAYER)
	# Ofenboden: hier steht das Blech
	var floor_in := solid(self, Vector3(0.96, 0.012, 0.78), pos + Vector3(0, 0.086, -0.02), "station", L_SURFACE)
	floor_in.set_meta("station", "oven")
	floor_in.set_meta("label", "ο φούρνος")
	var hot: Array = []
	for x in [-0.26, 0.26]:
		for z in [-0.22, 0.22]:
			Items.disc(self, 0.15, 0.02, pos + Vector3(x, 0.92, z), Color(0.15, 0.15, 0.17))
			Items.disc(self, 0.07, 0.024, pos + Vector3(x, 0.922, z), RED)
			# glüht, wenn der Herd an ist
			var ring := Items.disc(self, 0.125, 0.004, pos + Vector3(x, 0.9325, z), Color(1.0, 0.32, 0.1))
			_glow(ring, Color(1.0, 0.3, 0.08), 1.6)
			hot.append(ring)
	var flap := Node3D.new()
	flap.position = pos + Vector3(0, 0.08, 0.47)
	add_child(flap)
	Items.box(flap, Vector3(0.98, 0.6, 0.05), Vector3(0, 0.3, 0), RED.lightened(0.08))
	Items.box(flap, Vector3(0.6, 0.3, 0.02), Vector3(0, 0.3, 0.03), Color(0.12, 0.14, 0.2))
	# Griff der Klappe: die Handtuchstange (klappt mit auf)
	var rail := Node3D.new()
	rail.position = Vector3(0, 0.44, 0.035)
	flap.add_child(rail)
	Items.fit(rail, R + "towelrail.gltf", 0.62)
	solid(flap, Vector3(0.98, 0.6, 0.07), Vector3(0, 0.3, 0), "door", DOOR_LAYERS)
	var glow := OmniLight3D.new()
	glow.position = pos + Vector3(0, 0.35, 0.1)
	glow.omni_range = 0.8
	glow.light_energy = 1.2
	glow.light_color = Color(1.0, 0.6, 0.3)
	add_child(glow)
	oven_flap = _add_door("flap", "ο φούρνος", "τον φούρνο", [{"node": flap, "closed": 0.0, "open": 1.5}], [glow])
	# Heizstab oben im Ofen und leuchtendes Fenster: an, wenn der Ofen heizt
	var bar := Items.box(self, Vector3(0.8, 0.02, 0.5), pos + Vector3(0, 0.665, -0.02), Color(1.0, 0.35, 0.1))
	_glow(bar, Color(1.0, 0.3, 0.08), 2.0)
	var window := Items.box(flap, Vector3(0.6, 0.3, 0.004), Vector3(0, 0.3, 0.042), Color(1.0, 0.55, 0.2))
	_glow(window, Color(1.0, 0.45, 0.12), 1.3)
	# Zwei Schalter: links die Kochplatten, rechts der Ofen
	for sw in [["hob", -0.3, "το μάτι", hot], ["oven", 0.3, "τον φούρνο", [bar, window]]]:
		var knob := Node3D.new()
		knob.position = pos + Vector3(sw[1], 0.78, 0.47)
		add_child(knob)
		Items.disc(knob, 0.05, 0.05, Vector3.ZERO, METAL.darkened(0.4)).rotation.x = PI / 2.0
		Items.box(knob, Vector3(0.016, 0.07, 0.012), Vector3(0, 0.012, 0.028), WHITE)
		var lamp := Items.mesh(self, _ball(0.016), pos + Vector3(sw[1] + (0.1 if sw[1] < 0.0 else -0.1), 0.78, 0.455), Color(1.0, 0.3, 0.1))
		_glow(lamp, Color(1.0, 0.25, 0.05), 2.5)
		var body := solid(self, Vector3(0.17, 0.15, 0.08), pos + Vector3(sw[1], 0.78, 0.49), "door", L_DOOR)
		body.set_meta("label", "ο διακόπτης")
		var show: Array = (sw[3] as Array).duplicate()
		show.append(lamp)
		var index := _add_door("knob", "ο διακόπτης", sw[2], [{"node": knob, "closed": 0.0, "open": -1.3}], show, [body])
		doors[index]["verbs"] = ["Ανάβω", "Σβήνω"]
		doors[index]["switch"] = sw[0]
		switches[sw[0]] = index
	if Items.blox("food/pot"):
		var pot := Node3D.new()
		pot.position = pos + Vector3(-0.26, 0.93, -0.22)
		add_child(pot)
		Items.whole(pot, "pot", 0.42)
		var stew := Shapes.node("stew")
		stew.position.y = 0.115
		stew.scale = Vector3.ONE * 0.133
		pot.add_child(stew)
		_surfaces(Items.bake(pot))
	else:
		_surfaces(_model(R + "pot_A_stew.gltf", pos + Vector3(-0.26, 0.93, -0.22), 0.0, Vector3.ONE * 0.3))


## Leuchtet von selbst (heiße Platte, Heizstab, Lämpchen).
func _glow(m: MeshInstance3D, color: Color, energy: float) -> void:
	var sm := m.material_override as StandardMaterial3D
	sm.emission_enabled = true
	sm.emission = color
	sm.emission_energy_multiplier = energy
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _carcass_color(pos: Vector3, size: Vector3, color: Color) -> void:
	for side in [-1.0, 1.0]:
		_panel(Vector3(0.05, size.y, size.z), pos + Vector3(side * (size.x - 0.05) / 2.0, size.y / 2.0, 0), color)
	_panel(Vector3(size.x, 0.08, size.z), pos + Vector3(0, 0.04, 0), color)
	_panel(Vector3(size.x, 0.18, size.z), pos + Vector3(0, size.y - 0.09, 0), color)
	_panel(Vector3(size.x, size.y, 0.05), pos + Vector3(0, size.y / 2.0, -size.z / 2.0), color.darkened(0.5))


## Etwas im Schrank (nicht nehmbar, aber mit Wort beim Anschauen).
func _stock(path: String, pos: Vector3, size: float, word: String, rot := Vector3.ZERO) -> void:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)
	if path.begins_with("shape:"):
		Items.shape(holder, path.trim_prefix("shape:"), size)
	else:
		Items.fit(holder, path, size, rot)
	for m in holder.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var h := Items.bounds(holder.get_child(0), Transform3D()).size.y
	solid(holder, Vector3(size, maxf(h, 0.12), size * 0.8), Vector3(0, maxf(h, 0.12) / 2.0, 0), "thing", 2).set_meta("label", word)


func _build_table() -> void:
	_model(R + "table_round_B.gltf", TABLE_POS, 0.0, Vector3(0.55, TABLE_TOP_Y, 0.55))
	var top := StaticBody3D.new()
	top.position = TABLE_POS + Vector3(0, TABLE_TOP_Y / 2.0, 0)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.8
	cyl.height = TABLE_TOP_Y
	cs.shape = cyl
	top.add_child(cs)
	add_child(top)
	for side in [-1.0, 1.0]:
		var pos := TABLE_POS + Vector3(side * 1.05, 0, 0)
		_surfaces(_model(F + "chair_A_wood.gltf", pos, -side * PI / 2.0, Vector3.ONE * 0.7))
		solid(self, Vector3(0.58, 0.88, 0.52), pos + Vector3(side * 0.035, 0.44, 0), "", L_PLAYER)
		var deco := _dishware("plate", TABLE_POS + Vector3(side * 0.52, TABLE_TOP_Y, 0), 0.29)
		solid(deco, Vector3(0.285, 0.03, 0.285), Vector3(0, 0.015, 0))   # Dinge liegen auf dem Teller, nicht darin
	# Klickbereich so groß wie die Schüssel (abgelegte Dinge schweben sonst über ihr)
	for d in [["bowl", 0.36, 0.122, "το μπολ"], ["plate", 0.4, 0.056, "το πιάτο"]]:
		var ware := _dishware(d[0], TABLE_POS + Vector3(0, TABLE_TOP_Y, 0), d[1])
		var body := solid(ware, Vector3(d[1], d[2], d[1]), Vector3(0, d[2] / 2.0, 0), "bowl")
		body.set_meta("label", d[3])
		dishes[d[0]] = {"node": ware, "body": body}
	dish_label = label(self, "το μπολ", BOWL_POS + Vector3(0, 0.24, 0), 0.0016)
	set_dish("bowl")


## Geschirr auf dem Tisch (what = "bowl" oder "plate", size = Durchmesser)
func _dishware(what: String, pos: Vector3, size: float) -> Node3D:
	var holder := Node3D.new()
	holder.position = pos
	add_child(holder)
	if Items.blox("food/" + what):
		Items.whole(holder, what, size)
	else:
		Items.fit(holder, R + what + ".gltf", size)
	return holder


## Auf dem Tisch steht entweder το μπολ oder το πιάτο.
func set_dish(kind: String) -> void:
	for k in dishes:
		var on: bool = k == kind
		dishes[k]["node"].visible = on
		dishes[k]["body"].collision_layer = 1 if on else 0
	dish_label.text = dishes[kind]["body"].get_meta("label")
	dish_label.position.y = BOWL_POS.y + (0.24 if kind == "bowl" else 0.18)


## Ο νεροχύτης και η βρύση: Becken, Hahn und die beiden Hebel stammen aus dem KayKit-Modell der Spüle
## (ein Guss, hier in seine Teile zerlegt). Die Hebel drehen sich, das Wasser läuft (siehe _animate_water).
func _build_sink() -> void:
	var list := Items.parts(R + "kitchencounter_sink_backsplash.gltf")
	var k := SINK_SCALE
	# Becken: flacher als im Modell, hängt im Ausschnitt der Arbeitsplatte
	var basin := MeshInstance3D.new()
	basin.mesh = Items.part_at(list, Vector3(0, 0.89, 0.1))["mesh"]
	var ky := SINK_DEPTH / 0.3
	basin.scale = Vector3(k, ky, k)
	basin.position = SINK_POS - Vector3(0, ky, 0)
	add_child(basin)
	# zum Anklicken und Hineinlegen: die genaue Form des Beckens
	var faces := PackedVector3Array()
	for v in basin.mesh.get_faces():
		faces.append(basin.transform * v)
	var body := StaticBody3D.new()
	body.collision_layer = L_SURFACE
	body.collision_mask = 0
	body.set_meta("kind", "sink")
	body.add_to_group("aim")
	body.set_meta("label", "ο νεροχύτης")
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	# Hahn
	var spout := MeshInstance3D.new()
	spout.mesh = Items.part_at(list, Vector3(0, 1.4, -0.38))["mesh"]
	spout.scale = Vector3.ONE * k
	spout.position = SINK_POS - Vector3(0, k, 0)
	add_child(spout)
	# Hebel: drehen sich um ihren Fuß nach vorn
	var entries: Array = []
	for side in [-1.0, 1.0]:
		var foot := Vector3(side * 0.282, 1.0, -0.59)
		var pivot := Node3D.new()
		pivot.position = SINK_POS + Vector3(foot.x, 0, foot.z) * k
		pivot.scale = Vector3.ONE * k
		add_child(pivot)
		var lever := MeshInstance3D.new()
		lever.mesh = Items.part_at(list, Vector3(side * 0.371, 1.1, -0.59))["mesh"]
		lever.position = -foot
		pivot.add_child(lever)
		entries.append({"node": pivot, "closed": 0.0, "open": -side * (1.0 if side > 0.0 else 0.75)})

	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.55, 0.8, 1.0, 0.6)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.emission_enabled = true
	water_mat.emission = Color(0.3, 0.55, 0.8)
	water_mat.emission_energy_multiplier = 0.4
	# Strahl: Zylinder der Höhe 1, oben an der Öffnung aufgehängt; die Streifen der Textur wandern nach unten
	_stream_mat = StandardMaterial3D.new()
	_stream_mat.albedo_color = Color(0.72, 0.9, 1.0, 0.9)
	_stream_mat.albedo_texture = _flow_texture()
	_stream_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_stream_mat.texture_repeat = true
	_stream_mat.roughness = 0.15
	_stream_mat.emission_enabled = true
	_stream_mat.emission = Color(0.35, 0.6, 0.85)
	_stream_mat.emission_energy_multiplier = 0.35
	_stream_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var column := CylinderMesh.new()
	column.top_radius = 0.0085
	column.bottom_radius = 0.0125
	column.height = 1.0
	column.radial_segments = 12
	column.rings = 1
	column.cap_top = false
	column.cap_bottom = false
	# Ursprung an die Oberkante legen: so wächst der Strahl beim Skalieren nach unten
	var arrays := column.get_mesh_arrays()
	var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in pts.size():
		pts[i].y -= 0.5
	arrays[Mesh.ARRAY_VERTEX] = pts
	var hanging := ArrayMesh.new()
	hanging.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_stream = MeshInstance3D.new()
	_stream.mesh = hanging
	_stream.material_override = _stream_mat
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stream.visible = false
	add_child(_stream)
	# Spritzer dort, wo der Strahl auftrifft
	_splash = CPUParticles3D.new()
	var drop := SphereMesh.new()
	drop.radius = 0.006
	drop.height = 0.012
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = water_mat
	_splash.mesh = drop
	_splash.amount = 26
	_splash.lifetime = 0.32
	_splash.direction = Vector3.UP
	_splash.spread = 62.0
	_splash.initial_velocity_min = 0.35
	_splash.initial_velocity_max = 0.75
	_splash.gravity = Vector3(0, -7, 0)
	_splash.scale_amount_min = 0.5
	_splash.scale_amount_max = 1.2
	_splash.emitting = false
	add_child(_splash)
	# Wasser im Becken und Ringe um den Strahl
	var floor_y := COUNTER_Y - SINK_DEPTH
	_puddle = Items.box(self, Vector3(1.24 * k, 0.003, 0.64 * k), Vector3(SINK_POS.x, floor_y + 0.004, SINK_POS.z + 0.1 * k), Color(0.6, 0.85, 1.0, 0.0))
	(_puddle.material_override as StandardMaterial3D).roughness = 0.1
	_puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_puddle.visible = false
	for i in 2:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.05
		torus.outer_radius = 0.058
		torus.rings = 20
		torus.ring_segments = 4
		var ring := Items.mesh(self, torus, Vector3(SPOUT_POS.x, floor_y + 0.007, SPOUT_POS.z), Color(0.95, 0.99, 1.0, 0.6))
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		_rings.append(ring)
	_drip = Items.mesh(self, _ball(0.007), SPOUT_POS, Color(0.6, 0.85, 1.0, 0.85))
	_drip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drip.visible = false
	_water = Node3D.new()
	add_child(_water)
	# anklickbar: der Sockel mit den Hebeln und der Bogen des Hahns
	var base := solid(self, Vector3(0.52, 0.16, 0.14), SINK_POS + Vector3(0, 0.07, -0.59 * k), "door", L_DOOR)
	var arch := solid(self, Vector3(0.07, 0.3, 0.3), SINK_POS + Vector3(0, 0.2, -0.39 * k), "door", L_DOOR)
	_add_door("hinge", "η βρύση", "τη βρύση", entries, [_water], [base, arch])


## Kachelbare Textur für fließendes Wasser: helle und durchsichtigere Streifen, leicht schräg.
func _flow_texture() -> ImageTexture:
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var u := float(x) / w * TAU
			var v := float(y) / h * TAU
			var streak := 0.5 + 0.5 * sin(u * 3.0 + sin(v) * 1.3)
			var blob := 0.5 + 0.5 * sin(v * 2.0 + u * 2.0)
			var light := clampf(0.55 + 0.3 * streak + 0.25 * blob * blob, 0.0, 1.0)
			img.set_pixel(x, y, Color(light, light, 1.0, clampf(0.38 + 0.5 * streak * (0.6 + 0.4 * blob), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


## Φρούτα und Λαχανικά: niedriges Regal an der rechten Wand mit zwei Kisten.
func _build_market() -> void:
	var center := Vector3(3.62, 0.0, (FRUIT_CRATE.z + VEG_CRATE.z) / 2.0)
	var length := 1.95
	Items.box(self, Vector3(0.72, 0.72, length), center + Vector3(0, 0.36, 0), WHITE)
	Items.box(self, Vector3(0.78, 0.06, length + 0.06), center + Vector3(0, 0.75, 0), ORANGE)
	solid(self, Vector3(0.78, 0.78, length + 0.06), center + Vector3(0, 0.39, 0))
	for c in [[FRUIT_CRATE, "Φρούτα"], [VEG_CRATE, "Λαχανικά"]]:
		var p: Vector3 = c[0]
		var crate := Node3D.new()
		crate.position = Vector3(p.x, COUNTER_Y - 0.12, p.z)
		add_child(crate)
		if Items.blox("food/crate"):
			# im Modell schmaler als tief: auf ein Quadrat gezogen, der Boden bleibt auf der alten Höhe
			var wood := Items.fit(crate, Items.BB + "food/crate.scn", 0.855)
			wood.scale *= Vector3(1.32, 0.47, 1.0)
		else:
			Items.fit(crate, R + "crate.gltf", 0.86)
			crate.scale.y = 0.42   # flache Obstkiste, damit man hineinsieht
		_surfaces(crate)
		# Schild an der Wand
		Items.box(self, Vector3(0.03, 0.28, 0.8), Vector3(3.97, 1.42, p.z), Color(0.55, 0.36, 0.2))
		var sign_label := label(self, c[1], Vector3(3.94, 1.42, p.z), 0.0028)
		sign_label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		sign_label.rotation.y = -PI / 2.0


static func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	return m


func _model(path: String, pos: Vector3, yaw := 0.0, scl := Vector3.ONE) -> Node3D:
	var node: Node3D = (load(path) as PackedScene).instantiate()
	node.position = pos
	node.rotation.y = yaw
	node.scale = scl
	add_child(node)
	return node


static func solid(parent: Node, size: Vector3, pos: Vector3, kind := "", layer := 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = layer
	body.collision_mask = 0
	if kind != "":
		body.set_meta("kind", kind)
		# für die Steuerung ohne Maus (key_aim.gd)
		body.add_to_group("aim")
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)
	return body


static func label(parent: Node, text: String, pos: Vector3, px: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = pos
	l.pixel_size = px
	l.font = UI.display_font()
	l.font_size = 56
	l.outline_size = 18
	l.modulate = UI.CREAM
	l.outline_modulate = UI.INK
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(l)
	return l


## Automatische Grafikqualität: misst die Bildrate und schaltet bei Bedarf schrittweise herunter
## (Stufe 3 = volle Qualität, 0 = schlank). Wirkt nur nach unten, damit nichts hin- und herspringt.
func _make_auto_quality() -> Node:
	var n := Node.new()
	n.name = "AutoQuality"
	n.set_script(AutoQuality)
	n.set("env", get_node_or_null("WorldEnvironment"))
	return n

const AutoQuality := preload("res://scripts/auto_quality.gd")
