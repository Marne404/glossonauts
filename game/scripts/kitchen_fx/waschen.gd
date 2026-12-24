extends Node3D
## Waschen unter der βρύση, auf jedem Gerät selbst gerechnet (kitchen.gd schickt nur „wash“ mit wer|uid):
##  hin   – das Ding fährt auf der Hand von vorn unter den Strahl,
##  unter – die Hand dreht und wiegt es, das Wasser läuft darüber und teilt sich (shaders/wet.gdshader), links und rechts
##          fallen dünne Strahlen ins Becken,
##  aus   – zum Körper holen und dreimal abschütteln, die Tropfen fliegen.
## Danach glänzt es nass, tropft kurz und trocknet langsam; ein bisschen Glanz bleibt, solange es ganz ist.
## Der Host ruft am Ende k._wash_done. Die Hand folgt von selbst (holding.gd, it["below"] = von unten gehalten).

const World := preload("res://scripts/world.gd")
const Items := preload("res://scripts/items.gd")
const WET := preload("res://shaders/wet.gdshader")

const COME := 0.34
const TURN := 0.98
const SHAKE := 0.46
const SECONDS := COME + TURN + SHAKE
## Abstand zwischen Hahn und Ding: so viel Strahl bleibt sichtbar
const GAP := 0.08
## Abschütteln: so oft, ab dieser Zeit
const FLICKS := 3
const LIFT := 0.12
## Trocknen: Sekunden bis zum bleibenden Glanz
const DRY := 16.0
const KEEP := 0.34
## Wer so weit weggeht, nimmt das Ding gleich mit
const LEAVE := 0.8

var k: Node3D
## uid -> laufendes Waschen
var jobs := {}
var _strands := []
var _rings: Array[MeshInstance3D] = []
var _feet: CPUParticles3D
var _flying: Array[CPUParticles3D] = []
var _next := 0
var _dripper: CPUParticles3D
var _drip_uid := 0
var _drip_left := 0.0
var _warm: MeshInstance3D
var _warm_left := 4
var _time := 0.0


func setup(kitchen: Node3D) -> void:
	k = kitchen
	var tap = k.world.tap
	var drop := SphereMesh.new()
	drop.radius = 0.006
	drop.height = 0.013
	drop.radial_segments = 6
	drop.rings = 3
	var water := Items.mat(Color(0.7, 0.9, 1.0, 0.85))
	water.roughness = 0.1
	water.emission_enabled = true
	water.emission = Color(0.35, 0.6, 0.85)
	water.emission_energy_multiplier = 0.4
	drop.material = water
	for i in 3:
		var s := MeshInstance3D.new()
		s.mesh = tap._jet.mesh
		s.material_override = tap._jet_mat
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.visible = false
		add_child(s)
		_strands.append({"node": s, "head": 0.0, "tail": 0.0, "from": Vector3.ZERO})
	for i in 2:
		var ring: MeshInstance3D = tap._rings[i].duplicate()
		ring.material_override = tap._rings[i].material_override.duplicate()
		ring.visible = false
		add_child(ring)
		_rings.append(ring)
	_feet = _drops(drop, 12, 0.3, false)
	_feet.direction = Vector3.UP
	_feet.spread = 55.0
	_feet.initial_velocity_min = 0.25
	_feet.initial_velocity_max = 0.6
	_feet.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	for i in FLICKS:
		var p := _drops(drop, 12, 0.55, true)
		p.spread = 48.0
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 1.5
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_flying.append(p)
	_dripper = _drops(drop, 4, 0.5, false)
	_dripper.direction = Vector3.DOWN
	_dripper.spread = 4.0
	_dripper.initial_velocity_max = 0.05
	_dripper.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	# einmal unsichtbar klein zeichnen: so ist der Shader fertig, bevor das erste Ding nass wird
	_warm = MeshInstance3D.new()
	_warm.mesh = drop
	_warm.scale = Vector3.ONE * 0.01
	_warm.extra_cull_margin = 200.0
	_warm.material_override = _wet_material()
	add_child(_warm)


func _drops(mesh: Mesh, amount: int, life: float, once: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = once
	p.explosiveness = 0.9 if once else 0.0
	p.emitting = false
	p.local_coords = false
	p.gravity = Vector3(0, -7.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _wet_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = WET
	return m


# ---------------------------------------------------------------- von kitchen.gd gerufen

## Los geht's (bei allen). Das Ding beginnt genau dort, wo es gerade ist.
func start(who: int, uid: int) -> void:
	if not k.items.has(uid) or jobs.has(uid):
		return
	var it: Dictionary = k.items[uid]
	var node: Node3D = it["node"]
	var g: Dictionary = k.holding._grip(it)
	var eye: Vector3 = k._player_pos(who)
	var ahead := (World.SPOUT_POS - eye) * Vector3(1, 0, 1)
	ahead = ahead.normalized() if ahead.length() > 0.2 else Vector3.FORWARD
	var j := {"who": who, "grip": g, "near": 0.0, "wait": 0.0, "t": 0.0, "from": node.global_transform.orthonormalized(), "eye": eye, "flick": 0, "poured": 0,
		"frame": Basis.looking_at(ahead, Vector3.UP), "size": g["size"], "full": g["size"], "kind": g["kind"], "dir": g["dir"], "at": g["at"],
		"yaw": node.global_rotation.y, "side": 0.1 if not jobs.is_empty() else 0.0, "top": 0.0, "touch": -1.0}
	if j["side"] == 0.0:
		_feet.position = Vector3(World.SPOUT_POS.x, World.COUNTER_Y - World.SINK_DEPTH + 0.008, World.SPOUT_POS.z)
		_feet.emission_box_extents = Vector3(clampf(maxf(j["size"].x, j["size"].z) * 0.36, 0.016, 0.075), 0.0, 0.02)
	if who != k.my_id:
		# der kurze Arm der Figur reicht nur bis vor den Strahl: das Wasser trifft das Ding dann weiter hinten
		j["wait"] = 0.3
		j["near"] = clampf(minf(g["size"].x, g["size"].z) * 0.37, 0.02, 0.08)
	it["busy"] = true
	it["below"] = true
	if who == k.my_id:
		# in der eigenen Hand gut zu sehen: Kleines etwas größer, die Melone passt so unter den Hahn
		var s: Vector3 = g["size"]
		it["grow"] = clampf(0.13 / maxf(s.x, maxf(s.y, s.z)), 0.82, 1.3)
	it["wet"] = float(it.get("wet", 0.0))
	jobs[uid] = j
	_soak(it)


## Bewegt sich das Ding hier selbst? (Dann zählt der Ort aus dem Abgleich nicht.)
func moves(uid: int) -> bool:
	return jobs.has(uid)


## Höhe, auf der der Strahl endet, solange etwas gewaschen wird; sonst unverändert.
func stream_stop(other: float) -> float:
	for uid in jobs:
		var j: Dictionary = jobs[uid]
		if j["touch"] >= 0.0 and j["side"] == 0.0:
			other = maxf(other, j["top"])
	return other


## Nach jedem Neuaufbau des Aussehens (kitchen._restyle): Gewaschenes bleibt nass bzw. glänzend.
func dress(it: Dictionary) -> void:
	if not it["washed"] and not it.has("wet"):
		return
	if not it.has("wet"):
		it["wet"] = 0.0 if it["cut"] else KEEP
	_soak(it)


func _soak(it: Dictionary) -> void:
	if it["cut"] and float(it["wet"]) <= 0.0 and not it.has("below"):
		return
	if not it.has("wet_mat"):
		it["wet_mat"] = _wet_material()
	var m: ShaderMaterial = it["wet_mat"]
	var box: AABB = Items.bounds(it["visual"], Transform3D())
	var s := maxf((it["visual"] as Node3D).scale.x, 0.01)
	m.set_shader_parameter("shown", s)
	m.set_shader_parameter("mid", box.get_center() / s)
	m.set_shader_parameter("half_size", (box.size * 0.5 / s).max(Vector3.ONE * 0.012))
	m.set_shader_parameter("wet", it["wet"])
	m.set_shader_parameter("flow", 0.0)
	_overlay(it["visual"], m)


func _overlay(node: Node, m: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = m
	for c in node.get_children():
		_overlay(c, m)


## Jedes Bild, bevor die Hände gerechnet werden.
func tick(delta: float) -> void:
	_time = fmod(_time + delta, 600.0)
	if _warm != null:
		_warm_left -= 1
		if _warm_left <= 0:
			_warm.queue_free()
			_warm = null
	var under := {}
	for uid in jobs.keys():
		if not k.items.has(uid) or not k.items[uid]["busy"]:
			_end(uid)
			continue
		var j: Dictionary = jobs[uid]
		var it: Dictionary = k.items[uid]
		j["t"] += delta
		j["size"] = j["full"] * float(it.get("vs", 1.0))
		_move(it, j)
		var in_water: bool = j["t"] > COME * 0.8 and j["t"] < COME + TURN
		var running: bool = k.world.water_lands()
		if in_water:
			j["touch"] = maxf(j["touch"], 0.0) + delta
			if running and under.is_empty():
				under = j
		else:
			j["touch"] = -1.0
		_water(it, j, in_water and running, delta)
		_noises(it, j)
		if k.online_role == "client":
			# der Host sagt, wann es fertig ist
			if j["t"] > SECONDS + 1.0:
				_end(uid)
		elif j["t"] >= SECONDS or (j["t"] > COME and k._present(j["who"]) and k._player_pos(j["who"]).distance_to(j["eye"]) > LEAVE):
			_end(uid)
			k._wash_done(j["who"], uid)
	k.world.tap.parted = not jobs.is_empty()
	_fall(under, delta)
	for uid in k.items:
		if k.items[uid].has("wet_mat") and not jobs.has(uid):
			_dry(k.items[uid], delta)
	_drip_left -= delta
	var it2: Dictionary = k.items.get(_drip_uid, {})
	_dripper.emitting = _drip_left > 0.0 and not it2.is_empty() and (it2["node"] as Node3D).visible
	if _dripper.emitting:
		_dripper.global_position = (it2["node"] as Node3D).global_position


# ---------------------------------------------------------------- Bewegung

func _move(it: Dictionary, j: Dictionary) -> void:
	var t: float = j["t"]
	var goal := _pose(j, maxf(t - COME, 0.0))
	if t < COME:
		var from: Transform3D = j["from"]
		if j["who"] != k.my_id and k.peers.has(j["who"]):
			# die Figur geht noch einen Schritt heran: das Ding geht mit ihrer Hand mit
			from.origin = k.holding.hold_xf(j["who"], j["grip"]).origin
		var e := smoothstep(float(j["wait"]), 1.0, t / COME)
		# flach von vorn über den Beckenrand, erst zum Schluss hinein
		var at := from.origin.lerp(goal.origin, e) + Vector3(0, sin(e * PI) * 0.05, 0)
		goal = Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), smoothstep(0.2, 1.0, e))), at)
	(it["node"] as Node3D).global_transform = goal


## Lage des Dings, t Sekunden nachdem es unter dem Strahl angekommen ist
func _pose(j: Dictionary, t: float) -> Transform3D:
	var frame: Basis = j["frame"]
	var size: Vector3 = j["size"]
	var u := clampf(t / TURN, 0.0, 1.0)
	var out := maxf(t - TURN, 0.0)
	# drei Griffe: drehen, kurz halten, drehen …
	var step := u * 3.0
	var turned := floorf(step) + smoothstep(0.1, 0.9, step - floorf(step))
	var sway := sin(u * TAU * 1.5) * smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.85, 1.0, u))
	var nod := sin(u * TAU * 3.0) * smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.85, 1.0, u))
	# abschütteln: hochholen, dann aus dem Handgelenk
	var lift := smoothstep(0.0, LIFT, out)
	var s := clampf((out - LIFT * 0.6) / (SHAKE - LIFT * 0.6), 0.0, 1.0)
	var flick := sin(s * FLICKS * TAU) * (1.0 - s * 0.6) * (1.0 if out > 0.0 else 0.0)
	var basis: Basis
	var inner := Vector3(0, size.y * 0.5, 0)
	var dir: Vector3 = j["dir"]
	if j["kind"] == "fist" and dir != Vector3.UP:
		# Langes: am Ende gefasst, quer unter dem Strahl, um seine Achse gerollt und der Länge nach durchgezogen
		var along := frame * Vector3(-0.86, -0.12 + sway * 0.1 + flick * 0.25, -0.42).normalized()
		var flat := (along * Vector3(1, 0, 1)).normalized()
		basis = Basis(along, turned * TAU / 3.0) * Basis(Quaternion(flat, along)) * Basis(Quaternion(dir, flat))
		inner += dir * lerpf(0.0, minf(size.dot(dir.abs()) * 0.25, 0.05), 0.5 - 0.5 * cos(u * TAU))
	elif j["kind"] == "two":
		# Großes: zwischen beiden Händen gewiegt
		basis = frame * Basis.from_euler(Vector3(sway * 0.45 + 0.1, nod * 0.12, flick * 0.16)) * frame.inverse() * Basis(Vector3.UP, j["yaw"])
	else:
		# Rundes: auf der Hand, die es wiegt, während die Finger es weiterdrehen
		basis = frame * Basis.from_euler(Vector3(0.16 + nod * 0.12 - lift * 0.1, 0, sway * 0.42 + flick * 0.62)) * frame.inverse() \
			* Basis(Vector3.UP, float(j["yaw"]) + turned * TAU / 3.0)
	var high := maxf(World.SPOUT_POS.y - GAP - size.y * 0.5, World.COUNTER_Y - World.SINK_DEPTH + size.y * 0.5 + 0.02)
	var mid := Vector3(World.SPOUT_POS.x, high, World.SPOUT_POS.z)
	mid += frame * Vector3(sway * 0.014 - float(j["side"]), absf(nod) * 0.006, nod * 0.008 + float(j["near"]))
	mid += frame * Vector3(flick * 0.035, 0.05 * lift - absf(flick) * 0.035, 0.15 * lift)
	# so hoch trifft der Strahl: senkrecht über der Mitte
	var up := basis.inverse() * Vector3.UP / (size * 0.5).max(Vector3.ONE * 0.01)
	var off := float(j["near"]) / maxf(minf(size.x, size.z) * 0.5, 0.01)
	j["top"] = mid.y + 0.94 / up.length() * sqrt(maxf(1.0 - off * off, 0.05))
	return Transform3D(basis, mid - basis * inner)


# ---------------------------------------------------------------- Wasser am Ding

func _water(it: Dictionary, j: Dictionary, on: bool, delta: float) -> void:
	j["flow"] = move_toward(float(j.get("flow", 0.0)), 1.0 if on else 0.0, delta * (9.0 if on else 6.0))
	if on:
		j["reach"] = minf(float(j.get("reach", 0.0)) + delta * 0.9, 0.6)
		it["wet"] = minf(float(it["wet"]) + delta * 2.2, 1.0)
	var m: ShaderMaterial = it["wet_mat"]
	m.set_shader_parameter("wet", it["wet"])
	m.set_shader_parameter("flow", j["flow"])
	m.set_shader_parameter("shown", it.get("vs", 1.0))
	if j["flow"] > 0.0:
		m.set_shader_parameter("axis", Vector2(World.SPOUT_POS.x, World.SPOUT_POS.z))
		m.set_shader_parameter("top", j["top"])
		m.set_shader_parameter("reach", j.get("reach", 0.0))
		m.set_shader_parameter("time", _time)


## Rauschen je Drehung, beim Schütteln fliegen die Tropfen im Takt
func _noises(it: Dictionary, j: Dictionary) -> void:
	var t: float = j["t"]
	var node: Node3D = it["node"]
	if j["poured"] < 3 and t > COME * 0.9 + j["poured"] * TURN / 3.0:
		j["poured"] += 1
		k.sfx.play("pour", node.global_position, 0.15, -3.0)
	var out := t - COME - TURN - LIFT
	if j["flick"] < FLICKS and out > j["flick"] * (SHAKE - LIFT) / FLICKS:
		var size: Vector3 = j["size"]
		var p := _flying[_next]
		_next = (_next + 1) % _flying.size()
		var sd := 1.0 if j["flick"] % 2 == 0 else -1.0
		p.global_position = node.to_global(Vector3(0, size.y * 0.5, 0))
		p.emission_sphere_radius = clampf(maxf(size.x, size.z) * 0.4, 0.03, 0.1)
		p.direction = (j["frame"] as Basis) * Vector3(sd * 0.9, 0.55, -0.25)
		p.restart()
		p.emitting = true
		if j["flick"] == 0:
			k.sfx.play("throw", node.global_position, 0.1, -5.0)
		j["flick"] += 1


## Die dünnen Strahlen, die vom Ding ins Becken fallen
func _fall(j: Dictionary, delta: float) -> void:
	var floor_y := World.COUNTER_Y - World.SINK_DEPTH
	var landed := 0
	for i in 3:
		var s: Dictionary = _strands[i]
		var on: bool = not j.is_empty() and j["touch"] > 0.07 + i * 0.05
		if on:
			var size: Vector3 = j["size"]
			var r := clampf(maxf(size.x, size.z) * 0.36, 0.016, 0.1)
			var wave := sin(_time * (5.0 + i) + i * 2.0)
			var off: Vector3 = [Vector3(-r, 0, 0.012), Vector3(r * 0.9, 0, 0.0), Vector3(-r * 0.25, 0, minf(size.z * 0.4, 0.06))][i]
			var goal: Vector3 = Vector3(World.SPOUT_POS.x, float(j["top"]) - size.y * 0.72, World.SPOUT_POS.z) + (j["frame"] as Basis) * (off * (1.0 + wave * 0.12))
			goal.y = maxf(goal.y, floor_y + 0.03)
			s["from"] = goal if s["head"] <= 0.0 else (s["from"] as Vector3).lerp(goal, 1.0 - exp(-14.0 * delta))
			s["tail"] = 0.0
		var length: float = (s["from"] as Vector3).y - floor_y
		if on or s["head"] > 0.0:
			s["head"] = minf(float(s["head"]) + delta * 1.6, length)
		if not on and s["head"] > 0.0:
			s["tail"] = float(s["tail"]) + delta * 2.0
			if s["tail"] >= s["head"]:
				s["head"] = 0.0
				s["tail"] = 0.0
		var shown: float = s["head"] - s["tail"]
		var node: MeshInstance3D = s["node"]
		node.visible = shown > 0.004
		if node.visible:
			var thin: float = [0.3, 0.26, 0.22][i] * (1.0 + 0.18 * sin(_time * 23.0 + i))
			node.position = s["from"] - Vector3(0, s["tail"], 0)
			node.scale = Vector3(thin, shown, thin)
		var lands: bool = node.visible and s["head"] >= length - 0.003
		if lands:
			landed += 1
		if i < 2:
			var ring := _rings[i]
			ring.visible = lands
			if lands:
				var phase := fposmod(_time * 1.7 + i * 0.45, 1.0)
				ring.position = Vector3(s["from"].x, floor_y + 0.0075, s["from"].z)
				var r := lerpf(0.01, 0.045, phase)
				ring.scale = Vector3(r, 0.05, r)
				(ring.material_override as StandardMaterial3D).albedo_color.a = 0.55 * (1.0 - phase)
	_feet.emitting = landed > 0


func _dry(it: Dictionary, delta: float) -> void:
	var least := 0.0 if it["cut"] else KEEP
	if it["wet"] == least:
		return
	var m: ShaderMaterial = it["wet_mat"]
	m.set_shader_parameter("shown", it.get("vs", 1.0))
	it["wet"] = move_toward(float(it["wet"]), least, delta / DRY * (2.0 if it["cut"] else 1.0))
	m.set_shader_parameter("wet", it["wet"])
	if it["wet"] <= 0.0:
		_overlay(it["visual"], null)
		it.erase("wet_mat")


func _end(uid: int) -> void:
	jobs.erase(uid)
	if not k.items.has(uid):
		return
	var it: Dictionary = k.items[uid]
	it.erase("below")
	it.erase("grow")
	if it.has("wet_mat"):
		(it["wet_mat"] as ShaderMaterial).set_shader_parameter("flow", 0.0)
	_drip_uid = uid
	_drip_left = 1.5
	_dripper.emission_sphere_radius = clampf(float(it["w"]) * 0.25, 0.01, 0.05)
