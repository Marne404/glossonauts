extends Node3D
## Der Backofen: schwere Klappe mit großem Fenster, Licht und Glut, die Küchenuhr am Herd, das Blech, das auf den Rost
## gleitet, und die Pizza, der man beim Backen zusieht (ofen_pizza.gd). Alles folgt auf jedem Gerät aus dem Zustand
## (Schalter, Klappe, it["cook"], it["cooked"]); der Host schickt nur das Geräusch beim Hineinschieben.
##
## kitchen.gd ruft: tick() jedes Bild, door_moved() bei Türen, slide_in() beim Hineinstellen. holding.gd: pull() beim
## Herausnehmen. world.gd: build() und swing().

const Items := preload("res://scripts/items.gd")
const Shapes := preload("res://scripts/shapes.gd")
const Pizza := preload("res://scripts/kitchen_fx/ofen_pizza.gd")

const RED := Color(0.75, 0.1, 0.14)
const ENAMEL := Color(0.2, 0.2, 0.25)
## Fenster in der Klappe (Maße der Klappe: Ursprung unten in der Mitte, 0,98 breit, 0,6 hoch)
const WINDOW := Rect2(-0.37, 0.09, 0.74, 0.385)
const RAIL_Y := 0.52
## Was im Ofen steht, bekommt sein Licht; der Rest der Küche nicht (sonst scheint es durch die Wände)
const LAYER := 1 << 9
## Hineinschieben und Herausziehen (Sekunden)
const IN := 0.6
const OUT := 0.48
## Klappe: so lange fällt bzw. steigt sie, danach federt sie kurz nach
const FALL := 0.48
const REBOUND := 0.24

var k: Node3D
var light := 0.0       # wie hell es innen ist (0 … 1)
var heat := 0.0        # wie heiß der Ofen ist: danach richtet sich der Dampf beim Öffnen
const CookClock := preload("res://scripts/kitchen_fx/garuhr.gd")
## Mitte des Rings, vom Fuß des Herds aus
const RING_AT := Vector3(0, 1.13, 0.46)

var bake := 0.0        # gezeigter Garzustand (gleitet zum gemeldeten)
var hot := 0.0         # die Pizza selbst: blubbert und dampft noch eine Weile
var _t := 0.0
var _uid := 0
var _seen := 0         # Aussehen des Blechs, das schon Ofenlicht bekommt
var _inside := false
var _was_cooked := false
var _glow := 0.0
var _shown := [-1.0, -1.0, -1.0]
var _hand: Node3D      # Zeiger der Uhr
var _clock: Node3D
var _big: CookClock     # großer Ring mit den Sekunden, wie am Herd
var _ring := 9.0
var _second := 0
var _puff: CPUParticles3D
var _wisps: CPUParticles3D


# ---------------------------------------------------------------- Bauen

## Klappe, Innenraum, Rost, Heizstab und Licht. Ergebnis: world.oven
static func build(world: Node3D, flap: Node3D, pos: Vector3) -> Dictionary:
	# Klappe: Rahmen um das Fenster
	var red := RED.lightened(0.08)
	var top := WINDOW.end.y
	var side := (0.98 - WINDOW.size.x) / 2.0
	var frame := Node3D.new()
	flap.add_child(frame)
	Items.box(frame, Vector3(0.98, WINDOW.position.y, 0.05), Vector3(0, WINDOW.position.y / 2.0, 0), red)
	Items.box(frame, Vector3(0.98, 0.6 - top, 0.05), Vector3(0, (0.6 + top) / 2.0, 0), red)
	for s in [-1.0, 1.0]:
		Items.box(frame, Vector3(side, WINDOW.size.y, 0.05), Vector3(s * (0.49 - side / 2.0), WINDOW.get_center().y, 0), red)
		# dunkle Dichtung rund um die Scheibe
		Items.box(frame, Vector3(0.018, WINDOW.size.y, 0.056), Vector3(s * (WINDOW.size.x / 2.0 - 0.009), WINDOW.get_center().y, 0), ENAMEL)
		Items.box(frame, Vector3(WINDOW.size.x, 0.018, 0.056), Vector3(0, WINDOW.get_center().y + s * (WINDOW.size.y / 2.0 - 0.009), 0), ENAMEL)
	# Griff der Klappe: die Handtuchstange (klappt mit auf)
	var rail := Node3D.new()
	rail.position = Vector3(0, RAIL_Y, 0.035)
	frame.add_child(rail)
	Items.fit(rail, "res://assets/restaurant/towelrail.gltf", 0.62)
	Items.bake(frame)
	var glass := Items.box(flap, Vector3(WINDOW.size.x - 0.03, WINDOW.size.y - 0.03, 0.008), Vector3(0, WINDOW.get_center().y, 0.008), Color(0.1, 0.12, 0.18, 0.6))
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(glass.material_override as StandardMaterial3D).roughness = 0.12
	# Innen dunkel emailliert: davor sieht man das Blech gut. Der Rost liegt knapp über dem Boden.
	var room := Node3D.new()
	room.position = pos
	world.add_child(room)
	for s in [-1.0, 1.0]:
		Items.box(room, Vector3(0.008, 0.6, 0.86), Vector3(s * 0.486, 0.38, 0.01), ENAMEL)
		for y in [0.24, 0.4]:
			Items.box(room, Vector3(0.016, 0.014, 0.78), Vector3(s * 0.476, y, -0.01), ENAMEL.lightened(0.18))
	Items.box(room, Vector3(0.97, 0.004, 0.86), Vector3(0, 0.081, 0.01), ENAMEL.darkened(0.15))
	Items.box(room, Vector3(0.97, 0.008, 0.86), Vector3(0, 0.677, 0.01), ENAMEL)
	Items.box(room, Vector3(0.97, 0.6, 0.008), Vector3(0, 0.38, -0.42), ENAMEL)
	var wires := Shapes.Build.new()
	var steel := Color("9aa1ad")
	for i in 13:
		var x := (i - 6) * 0.07
		wires.tube([Vector3(x, 0.0885, -0.38), Vector3(x, 0.0885, 0.39)], 0.0035, 0.0035, steel, 5)
	for z in [-0.38, 0.0, 0.39]:
		wires.tube([Vector3(-0.46, 0.0865, z), Vector3(0.46, 0.0865, z)], 0.005, 0.005, steel, 5)
	var grid := MeshInstance3D.new()
	grid.mesh = wires.done()
	grid.material_override = Shapes.material(0.38)
	room.add_child(grid)
	Items.bake(room)
	# Heizstäbe oben
	var rods := Shapes.Build.new()
	for z in [-0.28, -0.12, 0.04, 0.2]:
		rods.tube([Vector3(-0.42, 0.655, z), Vector3(0.42, 0.655, z)], 0.009, 0.009, Color.WHITE, 6)
	var bar := Items.mesh(world, rods.done(), pos, Color(0.3, 0.28, 0.3))
	var bm := bar.material_override as StandardMaterial3D
	bm.emission_enabled = true
	bm.emission = Color(1.0, 0.3, 0.08)
	bm.emission_energy_multiplier = 0.0
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lamp := OmniLight3D.new()
	lamp.position = pos + Vector3(0, 0.5, 0.12)
	lamp.omni_range = 1.1
	lamp.omni_attenuation = 0.8
	lamp.light_color = Color(1.0, 0.74, 0.45)
	lamp.light_cull_mask = LAYER
	lamp.light_specular = 0.15
	lamp.visible = false
	world.add_child(lamp)
	for m in room.find_children("*", "MeshInstance3D", true, false) + frame.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).layers = 1 | LAYER
	for m in room.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return {"glass": glass.material_override, "bar": bm, "lamp": lamp, "wait": 0.0}


func _ready() -> void:
	var pos: Vector3 = k.World.STOVE_POS
	# Küchenuhr zwischen den Schaltern: läuft beim Backen ab und klingelt
	_big = CookClock.new()
	_big.radius = 0.125
	add_child(_big)
	_clock = Node3D.new()
	_clock.position = pos + Vector3(0, 0.79, 0.452)
	_clock.rotation.x = PI / 2.0
	add_child(_clock)
	var b := Shapes.Build.new()
	b.lathe([[0.066, 0.0, Color("8d939e")], [0.066, 0.016, Color("c9ced6")], [0.06, 0.022, Color("dfe3e8")], [0.055, 0.02, Color("fff6e2")], [0.0, 0.021, Color("fff6e2")]], 28)
	for i in 8:
		var a := TAU * i / 8.0
		b.blob(Vector3(sin(a) * 0.046, 0.0215, -cos(a) * 0.046), Vector3(0.0045, 0.0015, 0.0045) * (1.5 if i == 0 else 1.0), Color("d8372a") if i == 0 else Color("4a4f5a"), 8, 4)
	var face := MeshInstance3D.new()
	face.mesh = b.done()
	face.material_override = Shapes.material()
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_clock.add_child(face)
	var h := Shapes.Build.new()
	h.blob(Vector3(0, 0.026, 0), Vector3(0.015, 0.009, 0.015), Color("d8372a"), 12, 6)
	h.blob(Vector3(0, 0.026, -0.02), Vector3(0.0065, 0.006, 0.024), Color("d8372a"), 10, 6)
	_hand = Node3D.new()
	_clock.add_child(_hand)
	var hm := MeshInstance3D.new()
	hm.mesh = h.done()
	hm.material_override = Shapes.material()
	hm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hand.add_child(hm)
	# Dampf: ein Schwall beim Öffnen, feine Schwaden über der heißen Pizza
	var cloud := _cloud()
	_puff = _steam(cloud, 16, 1.6, 0.46)
	_puff.one_shot = true
	_puff.explosiveness = 0.75
	_puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_puff.emission_box_extents = Vector3(0.36, 0.05, 0.03)
	_puff.direction = Vector3(0, 0.75, 1.0)
	_puff.spread = 22.0
	_puff.initial_velocity_min = 0.25
	_puff.initial_velocity_max = 0.55
	_puff.damping_min = 0.35
	_puff.damping_max = 0.5
	_puff.gravity = Vector3(0, 0.55, 0)
	_puff.position = pos + Vector3(0, 0.5, 0.42)
	_wisps = _steam(cloud, 11, 1.4, 0.2)
	_wisps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_wisps.emission_sphere_radius = 0.075
	_wisps.direction = Vector3.UP
	_wisps.spread = 12.0
	_wisps.initial_velocity_min = 0.06
	_wisps.initial_velocity_max = 0.13
	_wisps.gravity = Vector3(0, 0.06, 0)


func _steam(cloud: Material, amount: int, seconds: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = cloud
	p.mesh = quad
	p.amount = amount
	p.lifetime = seconds
	p.lifetime_randomness = 0.3
	p.emitting = false
	p.local_coords = false
	p.angle_max = 360.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.25, Color(1, 1, 1, 1.0))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## Weiche Wolke (runder Verlauf), unbeleuchtet
static func _cloud() -> StandardMaterial3D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.9))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.45, Color(1, 1, 1, 0.42))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	return m


# ---------------------------------------------------------------- Klappe

## Die Klappe hat Gewicht: sie kippt langsam an, fällt auf und wippt kurz nach; beim Schließen drückt man sie hoch,
## und sie schnappt zu. Steht gerade ein Blech in der Öffnung, wartet sie, bis es durch ist.
static func swing(tw: Tween, flap: Node3D, open: bool, goal: float, oven: Dictionary) -> void:
	var from := flap.rotation.x
	if not open and float(oven.get("wait", 0.0)) > 0.0:
		# (war sie noch nicht ganz offen, fällt sie erst auf)
		from = 1.5
		tw.tween_property(flap, "rotation:x", from, 0.14).set_trans(Tween.TRANS_SINE)
		tw.tween_interval(float(oven["wait"]) - 0.14)
	tw.tween_method(func(t: float):
		var w: float
		if t < FALL:
			var u := t / FALL
			w = lerpf(u * u * (3.0 - 2.0 * u), u * u * (0.4 + 0.6 * u), 0.55 if open else 0.35)
		else:
			var u := (t - FALL) / REBOUND
			w = 1.0 - absf(sin(u * PI * 2.0)) * (1.0 - u) * (0.05 if open else 0.022)
		flap.rotation.x = lerpf(from, goal, w), 0.0, FALL + REBOUND, FALL + REBOUND)


## Geräusche und Dampf der Klappe. Ergebnis: War es die Ofenklappe?
func door_moved(i: int, open: bool) -> bool:
	if i != k.world.oven_flap:
		return false
	var at: Vector3 = k.World.STOVE_POS + Vector3(0, 0.3, 0.5)
	if open:
		k.sfx.play("door_open", at)
		_later(FALL, "put", at, -2.0)
		if heat > 0.12:
			# heiß: ein weicher Schwall; nur noch warm: ein Hauch
			var steamy := bake > 0.3 and _inside
			_puff.color = Color(1.0, 0.98, 0.95, (0.62 if steamy else 0.24) * smoothstep(0.1, 0.7, heat))
			_puff.restart()
	else:
		_later(FALL + float(k.world.oven["wait"]) - 0.03, "door_close", at, 0.0)
	return true


func _later(seconds: float, sound: String, at: Vector3, gain: float) -> void:
	get_tree().create_timer(seconds).timeout.connect(k.sfx.play.bind(sound, at, 0.06, gain))


# ---------------------------------------------------------------- Blech hinein und heraus

## Weg zwischen Ofen (t = 0) und Händen (t = 1): waagerecht durch die Öffnung, dann erst hoch.
static func _way(spot: Vector3, hand: Vector3, t: float) -> Vector3:
	return spot.bezier_interpolate(spot + Vector3(0, 0.012, 0.66), spot + Vector3(0, 0.16, 0.82), hand, t)


## Host: Das Blech gleitet mit beiden Händen auf den Rost (statt _set_down).
func slide_in(who: int, uid: int, spot: Vector3) -> void:
	var it: Dictionary = k.items[uid]
	var node: RigidBody3D = it["node"]
	it["holder"] = 0
	it["busy"] = true
	it["on"] = 0
	it["carrier"] = null
	k.guide_all(who, uid, IN * 0.9)
	var from := node.global_position
	var q0 := node.global_basis.get_rotation_quaternion()
	var q1 := Quaternion(Vector3.UP, node.global_rotation.y)
	var tw := node.create_tween()
	tw.tween_method(func(t: float):
		var e := t * t * (3.0 - 2.0 * t)
		# hinten stößt es ganz leicht an und kommt ein Stück zurück
		node.global_position = _way(spot, from, 1.0 - e) - Vector3(0, 0, sin(smoothstep(0.78, 1.0, t) * PI) * 0.014)
		node.quaternion = q0.slerp(q1, smoothstep(0.0, 0.5, t)), 0.0, 1.0, IN)
	tw.parallel().tween_callback(k._event_all.bind("oven", spot)).set_delay(IN * 0.45)
	tw.tween_callback(func():
		node.global_position = spot
		it["busy"] = false
		k._set_loose(it, true))


## Das Blech schleift über den Rost (Ereignis, bei allen)
func slide_sound(at: Vector3) -> void:
	k.sfx.play("drawer_open", at, 0.1, -7.0)


## holding.gd: Steht dieses Ding im Ofen? Dann holt es die Hand über pull() heraus.
func holds(node: Node3D) -> bool:
	return k.World.station_at(node.global_position) == "oven"


func pull(from: Transform3D, goal: Transform3D, t: float) -> Transform3D:
	var e := t * t * (3.0 - 2.0 * t)
	return Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), smoothstep(0.4, 1.0, t))),
		_way(from.origin, goal.origin, e))


# ---------------------------------------------------------------- jedes Bild

func tick(delta: float) -> void:
	_t += delta
	var w: Node3D = k.world
	var on: bool = w.is_on("oven")
	var closed: bool = w.oven_closed()
	heat = move_toward(heat, 1.0 if on else 0.0, delta * (0.4 if on else (0.05 if closed else 0.12)))
	_tray(delta, on, closed)
	_lights(delta, on, closed)
	_timer(delta)


func _lights(delta: float, on: bool, closed: bool) -> void:
	var goal := 1.0 if on else (0.0 if closed else 0.42)
	light = move_toward(light, goal, delta * 1.9)
	var glowing: float = k.world.oven["bar"].emission_energy_multiplier
	var ember := move_toward(glowing, 2.2 if on else 0.0, delta * (2.6 if on else 1.4))
	if light == _shown[0] and ember == glowing and not on:
		return
	_shown[0] = light
	var lamp: OmniLight3D = k.world.oven["lamp"]
	lamp.visible = light > 0.01
	# die Glut atmet ein wenig
	lamp.light_energy = light * (1.05 + (0.09 * sin(_t * 2.3) + 0.05 * sin(_t * 5.1) if on else 0.0))
	var bar: StandardMaterial3D = k.world.oven["bar"]
	bar.emission_energy_multiplier = ember
	bar.albedo_color = Color(0.3, 0.28, 0.3).lerp(Color(1.0, 0.4, 0.12), ember / 2.2)
	(k.world.oven["glass"] as StandardMaterial3D).albedo_color = Color(0.1, 0.12, 0.18, 0.6).lerp(Color(1.0, 0.62, 0.28, 0.13), clampf(light, 0.0, 1.0))


## Das Blech: Garzustand, Blubbern, Dampf, und ob es gerade durch die Öffnung fährt
func _tray(delta: float, on: bool, closed: bool) -> void:
	if not k.items.has(_uid) or k.items[_uid]["id"] != "tapsi":
		_uid = 0
		for uid in k.items:
			if k.items[uid]["id"] == "tapsi":
				_uid = uid
		bake = 0.0
		hot = 0.0
		_was_cooked = _uid != 0 and k.items[_uid]["cooked"]
	k.world.oven["wait"] = 0.0
	if _uid == 0:
		_big.show_at(delta, Vector3.ZERO, 0.0, 0, false)
		_wisps.emitting = false
		_inside = false
		return
	var it: Dictionary = k.items[_uid]
	var node: Node3D = it["node"]
	var at := node.global_position
	var station: bool = k.World.station_at(at) == "oven"
	var there: bool = station and it["holder"] == 0 and not it["busy"]
	if _inside and it["holder"] != 0:
		slide_sound(at)
	_inside = there
	if it["busy"] and it["holder"] == 0 and Vector2(at.x - k.World.OVEN_SPOT.x, at.z - k.World.OVEN_SPOT.z).length() < 1.3:
		k.world.oven["wait"] = 0.3
	elif it["holder"] != 0 and it.get("oven", false) and float(it.get("grab", 1.0)) < 0.7:
		k.world.oven["wait"] = 0.3
	if _seen != (it["visual"] as Node).get_instance_id():
		# Ofenlicht auch für Blech und Pizza (nur wenn das Aussehen neu gebaut wurde)
		_seen = (it["visual"] as Node).get_instance_id()
		for m in (it["visual"] as Node).find_children("*", "GeometryInstance3D", true, false):
			(m as GeometryInstance3D).layers = 1 | LAYER
	# Garzustand: Mitspielende bekommen ihn in Zehnteln, gezeigt wird er stufenlos
	var goal := 1.0 if it["cooked"] else float(it["cook"])
	if goal < bake - 0.15 or goal > bake + 0.3 or (it["in"] as Dictionary).is_empty():
		# von vorn, oder man ist eben erst dazugekommen
		bake = goal
	else:
		bake = move_toward(bake, goal, delta * 1.6 / float(k.cook_seconds["oven"]))
	if there and on and closed:
		hot = move_toward(hot, 1.0, delta * 0.5)
	else:
		hot = move_toward(hot, 0.0, delta / (30.0 if station else 14.0))
	_glow = move_toward(_glow, light * 0.3 if station else 0.0, delta * 1.2)
	var mat: ShaderMaterial = Pizza.live()
	# (Blech leer: die Pizza rutscht vielleicht gerade noch auf den Teller, sie bleibt gebacken)
	if not (it["in"] as Dictionary).is_empty() and (bake != _shown[1] or _seen != it.get("oven_seen", 0)):
		it["oven_seen"] = _seen
		_shown[1] = bake
		mat.set_shader_parameter("bake", bake)
	mat.set_shader_parameter("simmer", smoothstep(0.1, 0.6, hot))
	mat.set_shader_parameter("glow", _glow)
	# der Ring steht über der Klappe, damit man die Pizza hinter der Scheibe sieht
	var full: bool = not (it["in"] as Dictionary).is_empty()
	_big.show_at(delta, k.World.STOVE_POS + RING_AT, bake, ceili((1.0 - bake) * float(k.cook_seconds["oven"])),
		there and full and (bool(it["cooking"]) or bool(it["cooked"])), bool(it["cooked"]))
	if it["cooked"] and not _was_cooked:
		_ring = 0.0
		_big.pop()
		k.sfx.play("ring", _clock.global_position, 0.0, 3.0)
	_was_cooked = it["cooked"]
	var steaming: bool = hot > 0.08 and bake > 0.35 and not (it["in"] as Dictionary).is_empty() and node.visible and not (there and closed) and not k.serving.leads(_uid)
	_wisps.emitting = steaming
	if steaming:
		_wisps.global_position = at + Vector3(0, 0.045, 0)
		_wisps.color = Color(1, 1, 1, 0.5 * smoothstep(0.0, 0.5, hot))


## Die Uhr läuft mit dem Backen ab, tickt leise und wackelt beim Klingeln.
func _timer(delta: float) -> void:
	var cooking: bool = _uid != 0 and k.items[_uid]["cooking"]
	var left := (1.0 - float(k.items[_uid]["cook"])) if cooking else 0.0
	_hand.rotation.y = move_toward(_hand.rotation.y, -left * TAU * 0.875, delta * 14.0)
	var second := ceili(left * 8.0)
	if cooking and second != _second:
		k.sfx.play("tap", _clock.global_position, 0.03, -11.0)
	_second = second
	if _ring < 1.3:
		_ring += delta
		var fade := 1.0 - clampf(_ring / 1.3, 0.0, 1.0)
		_clock.rotation.y = sin(_ring * 46.0) * 0.32 * fade
		_clock.scale = Vector3.ONE * (1.0 + 0.45 * sin(minf(_ring / 0.22, 1.0) * PI * 0.5) * fade)
		if _ring >= 1.3:
			_clock.rotation.y = 0.0
			_clock.scale = Vector3.ONE
