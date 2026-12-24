extends Node3D
## Die Gießkanne in den Garten-Aufträgen: füllen am Hahn und gießen über einem Beet. Nur fürs Auge, bei allen gleich.
##
## Im Auftrag (missions/garden_*.gd):
##   var can: Node3D
##   func begin():  can = GardenCan.new(); can.setup(self)
##   func act(name, seconds):  return can.act(name, seconds, "flowers")     # Beet: "flowers" oder "soil" (Kennwort aus room.spots)
##   func end():    can.release()                                          # räumt sich selbst weg
##   can.reached(ort)   true, sobald das Wasser dort angekommen ist (Weltpunkt über dem Beet)
##   can.pouring()      true, solange Wasser läuft oder fällt;  can.spot = wo es gerade auftrifft
##
## Die Kanne bleibt in der Hand: hier wird nur sie geführt (house.fx_pose), die Hand am Henkel macht holding.gd. Reicht der Arm nicht bis zum Hahn, steht sie so lange auf dem
## Gitter darunter. Alles wird einmal angelegt: ein MultiMesh für das Wasser aus der Brause, ein Strahl, ein Teilchensystem, eine Erde.

const Items := preload("res://scripts/items.gd")
const SOIL_SHADER := preload("res://shaders/wet_soil.gdshader")

const ITEM := "potistiri"
const WATER := Color(0.36, 0.7, 0.96)
## Öffnung des Hahns, vom Punkt spots["hose"] aus; Gitter am Boden
const MOUTH := Vector3(0.0, 0.2, -0.02)
const GRATE_Y := 0.04
## In der Kanne (Tülle nach +x, Fuß im Ursprung): Mitte der Brause und ihre Richtung, wo der Strahl neben dem Henkel hineinfällt
const ROSE := Vector3(0.178, 0.206, 0.0)
const ROSE_DIR := Vector3(0.64, 0.77, 0.0)
const INTO := Vector3(-0.045, 0.175, 0.026)
## So weit reicht der Arm (Schulter bis Griff)
const REACH := 1.6
const HOLES := 7
const DROPS := 105
const GRAVITY := 8.0
const BED := Vector2(1.0, 0.3)   # halbe Länge und Breite, die gegossen wird

var house: Node3D
var k: Node3D
var room: Node3D
var spot := Vector3.ZERO

var _mode := ""             # "" | "fill" | "water"
var _t := 0.0
var _for := 1.4
var _w := 0.0               # wie weit die Kanne aus der Ruhehaltung heraus ist
var _dying := -1.0
var _level := 0.0
var _poured_from := 0.0
var _shown := -1.0
var _visual: Node3D
var _surface: MeshInstance3D
var _surface_at := Vector3.ZERO
var _far := false
var _away := false          # die Kanne steht gerade nicht in der Hand
var _bed := ""
var _dir := 1.0             # in welcher Richtung die Reihe entlang gegossen wird
var _front := -1.0          # bis hier (0..1) ist Wasser angekommen
var _u := 0.0
var _emit := 0.0
var _next := 0
var _hole := 0
var _p0 := PackedVector3Array()
var _v0 := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _at_u := PackedFloat32Array()
var _alive := 0
var _mm: MultiMesh
var _rain: MultiMeshInstance3D
var _stream: MeshInstance3D
var _splash: CPUParticles3D
var _blue: StandardMaterial3D
var _soil: ShaderMaterial
var _tiles: Array = []
var _wet := 0.0
var _wheel: Node3D
var _spill := false
var _kicked := false
var _pose_call: Callable
var _before: Node3D


func setup(fx: Node3D) -> void:
	house = fx.house
	k = fx.k
	room = fx.room
	name = "Kanne"
	room.add_child(self)
	# war gerade noch ein anderer Auftrag mit der Kanne dran, geht sie erst von dort in die Hand zurück
	if house.fx_pose.has(ITEM):
		_before = (house.fx_pose[ITEM] as Callable).get_object() as Node3D
	_pose_call = _pose
	house.fx_pose[ITEM] = _pose_call
	_wheel = room._parts.get("hose_wheel")
	_level = float(house.state["garden"]["can"])
	_blue = Items.mat(WATER)
	_blue.roughness = 0.12
	_blue.metallic_specular = 0.8
	_blue.emission_enabled = true
	_blue.emission = Color(0.12, 0.42, 0.75)
	_blue.emission_energy_multiplier = 0.3
	# Tropfen aus der Brause: gestreckte Kügelchen, in Flugrichtung gedreht
	var drop := SphereMesh.new()
	drop.radius = 0.5
	drop.height = 1.0
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = _blue
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = drop
	_mm.instance_count = DROPS
	_rain = MultiMeshInstance3D.new()
	_rain.multimesh = _mm
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.custom_aabb = AABB(Vector3(-9, -1, -7), Vector3(18, 5, 14))
	add_child(_rain)
	for a in [_p0, _v0, _age, _life, _at_u]:
		a.resize(DROPS)
	# ein Tropfen liegt versteckt in der Erde: so ist der Shader schon übersetzt, wenn es losgeht
	_mm.visible_instance_count = 1
	_mm.set_instance_transform(0, Transform3D(Basis().scaled(Vector3.ONE * 0.004), room.spots["flowers"] - Vector3(0, 0.42, 0)))
	var tube := CylinderMesh.new()
	tube.top_radius = 0.018
	tube.bottom_radius = 0.013
	tube.height = 1.0
	tube.radial_segments = 10
	tube.rings = 1
	tube.material = _blue
	_stream = MeshInstance3D.new()
	_stream.mesh = tube
	_stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stream.visible = false
	add_child(_stream)
	_splash = CPUParticles3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.01
	ball.height = 0.02
	ball.radial_segments = 6
	ball.rings = 3
	ball.material = _blue
	_splash.mesh = ball
	_splash.amount = 18
	_splash.lifetime = 0.34
	_splash.local_coords = false
	_splash.direction = Vector3.UP
	_splash.spread = 50.0
	_splash.initial_velocity_min = 0.5
	_splash.initial_velocity_max = 1.1
	_splash.gravity = Vector3(0, -7, 0)
	_splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_splash.scale_amount_min = 0.5
	_splash.scale_amount_max = 1.2
	_splash.emitting = false
	add_child(_splash)
	_soil = ShaderMaterial.new()
	_soil.shader = SOIL_SHADER
	var warm := Items.mesh(self, BoxMesh.new(), room.spots["flowers"] - Vector3(0, 0.42, 0), Color.WHITE)
	warm.scale = Vector3.ONE * 0.004
	warm.material_override = _soil


## Handgriff beginnen; true = wird hier gezeigt.
func act(what: String, seconds: float, bed: String) -> bool:
	match what:
		"fill":
			_mode = "fill"
			_poured_from = _level
			_spill = false
			_far = not _in_reach()
			k.sfx.play("tap", room.to_global(room.spots["hose"]))
			get_tree().create_timer(0.22).timeout.connect(_sound.bind("pour", room.spots["hose"]))
		"water", "water_flowers", "water_soil":
			_mode = "water"
			if what != "water":
				bed = what.trim_prefix("water_")
			_level = 1.0
			_soil_on(bed)
			_front = -1.0
			_u = 0.0
			_emit = 0.0
			var who := _who()
			_dir = 1.0 if Basis(Vector3.UP, _yaw(who)).x.x >= 0.0 else -1.0
			get_tree().create_timer(0.24).timeout.connect(_sound.bind("pour", room.spots[bed]))
		_:
			return false
	_t = 0.0
	_for = seconds
	_kicked = false
	set_process(true)
	return true


func pouring() -> bool:
	return _mode == "water" or _alive > 0


## Ist das Wasser schon bei diesem Punkt der Reihe angekommen?
func reached(p: Vector3) -> bool:
	return _bed != "" and _front >= 0.0 and _along(p) <= _front + 0.02


## Der Auftrag ist vorbei: Kanne zurück in die Hand, Tropfen ausfallen lassen, dann alles weg.
func release() -> void:
	if _dying < 0.0:
		_dying = 0.0


func _exit_tree() -> void:
	if house.fx_pose.get(ITEM) == _pose_call:
		house.fx_pose.erase(ITEM)
	_soil_off()
	if is_instance_valid(_wheel):
		_wheel.rotation.z = 0.0
	if _away and is_instance_valid(_visual):
		_visual.transform = Transform3D(Basis().scaled(Vector3.ONE * _visual.scale.x), Vector3.ZERO)


func _sound(what: String, at: Vector3) -> void:
	if room.visible and _dying < 0.0:
		k.sfx.play(what, room.to_global(at))


func _uid() -> int:
	for uid in k.items:
		if k.items[uid]["id"] == ITEM and int(k.items[uid]["holder"]) != 0:
			return uid
	return 0


func _who() -> int:
	var uid := _uid()
	return int(k.items[uid]["holder"]) if uid else 0


func _yaw(who: int) -> float:
	return k.player.rotation.y if _own(who) else float(k.peers[who]["yaw"])


func _own(who: int) -> bool:
	return who == k.my_id or not k.peers.has(who)


## Kommt der Arm bis zum Hahn? Dann bleibt die Kanne auch dort in der Hand.
func _in_reach() -> bool:
	var who := _who()
	if who == 0 or not _own(who):
		return false
	var mouth: Vector3 = room.to_global(room.spots["hose"] + MOUTH)
	return k.player.shoulder(1).distance_to(mouth - Vector3(0, 0.3, 0)) < REACH


# ---------------------------------------------------------------- Kanne führen

## Von kitchen.gd: xf = wie die Kanne einfach in der Hand liegt.
func _pose(xf: Transform3D, it: Dictionary) -> Transform3D:
	if _mode == "" and is_instance_valid(_before):
		return _before._pose(xf, it)
	var visual := it["visual"] as Node3D
	_level_look(visual)
	var size: float = visual.scale.x
	if _away:
		_away = false
		visual.transform = Transform3D(Basis().scaled(Vector3.ONE * size), Vector3.ZERO)
	var who: int = it["holder"]
	var own := _own(who)
	var view: Basis = k.player.camera.global_basis if own else Basis(Vector3.UP, _yaw(who))
	# voll wiegt sie mehr: hängt etwas tiefer und schwankt träge
	if _level > 0.02:
		var now := Time.get_ticks_msec() * 0.001
		xf.origin += Vector3(0, (-0.028 + 0.004 * sin(now * 1.6)) * _level, 0)
		xf.basis = xf.basis * Basis(Vector3.RIGHT, 0.035 * sin(now * 1.3) * _level)
	if _w < 0.001 or _mode == "":
		return xf
	var grip: Vector3 = (k.holding._grip(it)["at"] as Vector3) * size
	var hand := xf * grip
	if _mode == "fill":
		var mouth: Vector3 = room.to_global(room.spots["hose"] + MOUTH)
		var eye: Vector3 = k._player_pos(who)
		var ahead := ((mouth - eye) * Vector3(1, 0, 1)).normalized()
		if _far:
			# unter dem Hahn abgestellt, Tülle zur Seite; die Hand geht so lange aus dem Bild
			var b := _face(ahead.cross(Vector3.UP))
			var at := Vector3(mouth.x, room.global_position.y + GRATE_Y, mouth.z) - b * (INTO * Vector3(1, 0, 1)) * size
			var go := _mix(xf, Transform3D(b, at), Vector3.ZERO, _w)
			go.origin.y += sin(_w * PI) * 0.16
			_away = true
			var down := smoothstep(0.0, 0.7, _w) * 0.5
			var out := Transform3D(xf.basis, xf.origin - view.y * down)
			visual.transform = out.affine_inverse() * Transform3D(go.basis.scaled(Vector3.ONE * size), go.origin)
			return out
		var turned := _face(ahead.rotated(Vector3.UP, 0.75))
		var sink := 0.012 * sin(clampf(_level, 0.0, 1.0) * PI)
		return _mix(xf, Transform3D(turned, Vector3(mouth.x, mouth.y - 0.34 * size / 0.75 - sink - 0.03, mouth.z)
			- turned * (INTO * Vector3(1, 0, 1)) * size), grip, _w)
	# Gießen: anheben, zur Reihe drehen und kippen, bis die Brause dorthin zeigt, wo das Wasser hinfliegt
	var to := _target(_u)
	var at := hand + view * (Vector3(-0.09, 0.17, 0.03) if own else Vector3(-0.04, 0.12, -0.05))
	var flat := (to - at) * Vector3(1, 0, 1)
	var v := _throw(at + flat.normalized() * 0.2, to)
	var rise := atan2(v.y, Vector2(v.x, v.z).length())
	var tip := clampf(atan2(ROSE_DIR.y, ROSE_DIR.x) - rise, 0.6, 1.25) + 0.05 * sin(_t * 9.0) * _w
	var b := _face(flat.normalized()) * Basis(Vector3.BACK, -tip)
	return _mix(xf, Transform3D(b, at - b * grip), grip, _w)


## Lage mit der Tülle (+x) nach dir
static func _face(dir: Vector3) -> Basis:
	return Basis(dir, Vector3.UP, dir.cross(Vector3.UP))


## Zwischen zwei Lagen; der Griffpunkt läuft dabei gerade
static func _mix(a: Transform3D, b: Transform3D, grip: Vector3, w: float) -> Transform3D:
	var q := Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), w))
	return Transform3D(q, (a * grip).lerp(b * grip, w) - q * grip)


## Wasserspiegel in der Kanne
func _level_look(visual: Node3D) -> void:
	if visual != _visual:
		_visual = visual
		_surface = visual.find_child("Water", true, false) as MeshInstance3D
		_shown = -1.0
		if _surface != null:
			_surface_at = _surface.position
	if _surface == null or absf(_shown - _level) < 0.004 and _shown >= 0.0:
		return
	_shown = _level
	if _level < 0.03:
		_surface.position = _surface_at
		Items.water_look(visual, false)
		return
	_surface.material_override = _blue
	var up := (_surface.get_parent() as Node3D).global_basis.inverse() * (visual.global_basis * Vector3(0, lerpf(-0.06, 0.016, _level), 0))
	_surface.position = _surface_at + up


# ---------------------------------------------------------------- jedes Bild

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_t += delta
	if _dying >= 0.0:
		_dying += delta
		_w = move_toward(_w, 0.0, delta * 5.0)
		_wet = move_toward(_wet, 0.0, delta * 2.5)
		if _dying > 0.5 and _alive == 0 or _dying > 1.4 or not room.visible:
			queue_free()
			set_process(false)
			return
	var held := _uid() != 0
	if _away and not held and is_instance_valid(_visual):
		# beim Füllen hingestellt: das Aussehen steht noch unter dem Hahn
		_away = false
		_visual.transform = Transform3D(Basis.from_scale(_visual.scale), Vector3.ZERO)
	match _mode:
		"fill":
			_fill_tick(delta, held)
		"water":
			_water_tick(delta, held)
		_:
			_level = float(house.state["garden"]["can"])
	if _dying < 0.0 and _mode != "" and _t >= _for:
		_level = 1.0 if _mode == "fill" else 0.0
		# der Stand „voll/leer“ kommt beim Gast etwas später an
		if _t >= _for + 0.4 and _alive == 0 and not _stream.visible:
			_mode = ""
		_w = 0.0
	_fly(delta)
	_soil_tick(delta)


func _fill_tick(_delta: float, held: bool) -> void:
	var on := 0.2
	var off := _for - 0.6
	if _dying < 0.0:
		_w = smoothstep(0.0, 0.26, _t) * (1.0 - smoothstep(_for - 0.32, _for - 0.01, _t)) if held else 0.0
		_level = lerpf(_poured_from, 1.0, smoothstep(on + 0.12, off + 0.08, _t))
	if _wheel != null:
		_wheel.rotation.z = -3.6 * (smoothstep(0.04, 0.34, _t) - smoothstep(off - 0.14, off + 0.14, _t))
	# der Strahl fällt aus dem Hahn und reißt oben ab
	var mouth: Vector3 = room.spots["hose"] + MOUTH
	var stop := GRATE_Y
	if held and is_instance_valid(_visual) and _w > 0.6:
		stop = maxf(room.to_local(_visual.global_transform * INTO).y + 0.012 * _level, GRATE_Y)
	var a := maxf(_t - on, 0.0)
	var b := maxf(_t - off, 0.0)
	if _dying >= 0.0:
		b = maxf(b, _dying)
	var head := maxf(mouth.y - 1.6 * a - 4.9 * a * a, stop)
	var tail := maxf(mouth.y - 1.2 * b - 4.9 * b * b, stop)
	_stream.visible = a > 0.0 and tail - head > 0.004
	if _stream.visible:
		var thin := 1.0 + 0.07 * sin(_t * 41.0)
		_stream.position = Vector3(mouth.x, (head + tail) * 0.5, mouth.z)
		_stream.scale = Vector3(thin, tail - head, thin)
	_splash.emitting = _stream.visible and head <= stop + 0.001
	_splash.position = Vector3(mouth.x, stop + 0.02, mouth.z)
	_splash.emission_box_extents = Vector3(0.012, 0.002, 0.012)
	# das Gewicht kommt an
	if not _kicked and _t > off + 0.32 and _dying < 0.0:
		_kicked = true
		if _own(_who()):
			k.player.kick(Vector3(0.0, -0.3, 0.0))
	if not _spill and _t > off:
		_spill = true
		k.sfx.play("tap", room.to_global(mouth), 0.06, -4.0)


func _water_tick(delta: float, held: bool) -> void:
	var on := 0.22
	var off := _for - 0.36
	if _dying < 0.0:
		_w = smoothstep(0.0, 0.3, _t) * (1.0 - smoothstep(_for - 0.32, _for - 0.01, _t)) if held else 0.0
	_u = clampf((_t - on) / (off - on), 0.0, 1.0)
	if _dying < 0.0:
		_level = 1.0 - smoothstep(on, off, _t)
	var flowing := _t > on and _t < off and held and _dying < 0.0 and is_instance_valid(_visual)
	if flowing:
		var rose := _visual.global_transform * ROSE
		var side := _visual.global_basis.z.normalized()
		var over := _visual.global_basis.y.normalized().cross(side).normalized()
		var size := _visual.global_basis.x.length()
		var life := _flight(rose, _target(_u))
		_emit += delta * minf(30.0, DROPS / float(HOLES) / (life + 0.03)) * HOLES
		var count := int(_emit)
		for i in count:
			_emit -= 1.0
			var a := TAU * _hole / float(HOLES - 1)
			var r := 0.0 if _hole == HOLES - 1 else 1.0
			_hole = (_hole + 1) % HOLES
			var off2 := Vector2(cos(a), sin(a)) * r
			var from := rose + (side * off2.x + over * off2.y) * 0.032 * size
			# jedes Loch zielt auf seinen Platz im Beet: quer verteilt, längs ein Stück auseinander
			var goal := _target(_u) + room.global_basis * Vector3(off2.y * 0.1, 0, off2.x * BED.y)
			_p0[_next] = from
			_v0[_next] = _throw(from, goal)
			_life[_next] = _flight(from, goal)
			# was zwischen zwei Bildern herauskam, ist schon unterwegs
			_age[_next] = delta * (1.0 - (i + 0.5) / count) + 0.0001
			_at_u[_next] = _u
			_next = (_next + 1) % DROPS
	elif _t > _for + 0.1 or _dying >= 0.0:
		_splash.emitting = false


## Ziel in der Reihe, u = 0..1 (Welt)
func _target(u: float) -> Vector3:
	var c: Vector3 = room.spots[_bed]
	return room.to_global(Vector3(c.x + _dir * lerpf(-BED.x, BED.x, u), 0.2, c.z + 0.02))


func _along(p: Vector3) -> float:
	var c: Vector3 = room.spots[_bed]
	return inverse_lerp(-BED.x, BED.x, _dir * (room.to_local(p).x - c.x))


static func _flight(from: Vector3, to: Vector3) -> float:
	return clampf(0.26 + 0.13 * from.distance_to(to), 0.36, 0.8)


static func _throw(from: Vector3, to: Vector3) -> Vector3:
	var s := _flight(from, to)
	return (to - from) / s + Vector3(0, 0.5 * GRAVITY * s, 0)


## Tropfen auf ihren Bögen
func _fly(delta: float) -> void:
	if _alive == 0 and _mode != "water":
		return
	_alive = 0
	var hit := Vector3.ZERO
	var hits := 0
	var inv := global_transform.affine_inverse()
	for i in DROPS:
		if _age[i] <= 0.0:
			_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -0.3, 0)))
			continue
		_age[i] += delta
		var a := _age[i]
		if a >= _life[i]:
			_age[i] = 0.0
			_front = maxf(_front, _at_u[i])
			hit += _p0[i] + _v0[i] * _life[i] - Vector3(0, 0.5 * GRAVITY * _life[i] * _life[i], 0)
			hits += 1
			_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -0.3, 0)))
			continue
		_alive += 1
		var p := _p0[i] + _v0[i] * a - Vector3(0, 0.5 * GRAVITY * a * a, 0)
		var v := _v0[i] - Vector3(0, GRAVITY * a, 0)
		# oben dünne Fäden, unten zerfallen sie zu Tropfen
		var f := a / _life[i]
		var y := v.normalized()
		var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		var thick := lerpf(0.009, 0.016, f)
		var long := minf(v.length() * lerpf(0.062, 0.022, f), a * v.length() * 2.0 + 0.004)
		_mm.set_instance_transform(i, inv * Transform3D(Basis(x * thick, y * long, x.cross(y) * thick), p))
	_mm.visible_instance_count = DROPS if _alive > 0 else 1
	if hits > 0:
		spot = hit / hits
		_splash.global_position = spot + Vector3(0, 0.03, 0)
		_splash.emission_box_extents = Vector3(0.1, 0.01, BED.y)
		_splash.emitting = true
	if _alive == 0:
		_splash.emitting = false


# ---------------------------------------------------------------- Erde

## Ab jetzt zeigt eine eigene Erde, wo es schon nass ist; danach übernimmt wieder room.gd (Stand „gegossen“).
func _soil_on(bed: String) -> void:
	_soil_off()
	_bed = bed
	var own := room._parts.get(bed + "_earth") as BaseMaterial3D
	if own == null:
		return
	for m in room.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0 and mi.get_active_material(0) == own:
			_tiles.append([mi, mi.material_override])
			mi.material_override = _soil
	_soil.set_shader_parameter("tex", own.albedo_texture)
	_soil.set_shader_parameter("dry", own.albedo_color)
	# dieselbe Farbe wie in room._soil_look
	_soil.set_shader_parameter("wet", Color(0.5, 0.48, 0.5) if own.albedo_texture != null else room.SOIL.darkened(0.35))
	_soil.set_shader_parameter("amount", 0.0)
	_wet = 0.0


func _soil_off() -> void:
	for t in _tiles:
		if is_instance_valid(t[0]):
			(t[0] as MeshInstance3D).material_override = t[1]
	_tiles.clear()


func _soil_tick(delta: float) -> void:
	if _tiles.is_empty():
		return
	if _dying < 0.0 and _front >= 0.0:
		_wet = move_toward(_wet, 1.0, delta * 5.0)
	if _dying < 0.0 and _t > _for:
		# Kanne mittendrin weggelegt: der Rest wird trotzdem nass
		_front = move_toward(maxf(_front, 0.0), 1.0, delta * 1.5)
	var c: Vector3 = room.to_global(room.spots[_bed])
	var end := _front if _front < 0.97 else 1.3
	var a := c.x + _dir * -(BED.x + 0.4)
	var b := c.x + _dir * lerpf(-BED.x, BED.x, end)
	_soil.set_shader_parameter("from_x", minf(a, b))
	_soil.set_shader_parameter("to_x", maxf(a, b))
	_soil.set_shader_parameter("amount", _wet)
	if _t > _for + 1.3 and _dying < 0.0:
		# room.gd hat inzwischen dieselbe Farbe
		_soil_off()
