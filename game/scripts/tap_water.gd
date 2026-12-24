extends Node3D
## Wasser aus einem Hahn (Waschbecken im Bad, Spüle in der Küche): Strahl, Spritzer, Ringe und Wasser im Becken, am Ende der letzte Tropfen.
## Ursprung = Öffnung des Hahns. room.gd bzw. world.gd legt es an und schaltet `on`; alles andere läuft hier von selbst.
##
## Aufträge: Wer etwas unter den Strahl hält, ruft jedes Bild hit(höhe) mit der Oberkante in Weltkoordinaten auf. Dort endet dann
## der Strahl, es spritzt, und darunter läuft das Wasser breiter weiter. Ohne hit() fällt er wieder bis zum Becken.

const Items := preload("res://scripts/items.gd")
const Mesh3 := preload("res://scripts/scout/mesh3.gd")
const WATER := Color(0.4, 0.75, 1.0)

var on := false
## Fallhöhe bis zum Beckenboden und Größe der Wasserfläche dort
var depth := 0.165
var pool := Vector2(0.258, 0.15)
## Mitte der Wasserfläche (vom Hahn aus)
var pool_at := Vector3.ZERO
var sfx: Node
## Wie voll der Strahl ist (Küche: folgt dem Hebel)
var full := 1.0
## Das Ding verteilt das Wasser selbst (Küche, kitchen_fx/waschen.gd): darunter kein breiter Strahl
var parted := false

var _flow_tex: ImageTexture
var _t := 0.0
var _head := 0.0        # unteres und oberes Ende des Strahls, Abstand von der Öffnung
var _tail := 0.0
var _wet := 0.0
var _hit := INF
var _hit_for := 0.0
var _drip_t := -1.0
var _splat_t := -1.0
var _ran := false
var _jet: MeshInstance3D
var _run: MeshInstance3D
var _jet_mat: StandardMaterial3D
var _run_mat: StandardMaterial3D
var _splash: CPUParticles3D
var _pool: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _drop: MeshInstance3D


func _ready() -> void:
	_jet_mat = _water_mat(0.96)
	_run_mat = _water_mat(0.62)
	var tube := _tube(0.016, 0.021)
	_jet = _add(tube, _jet_mat)
	_run = _add(_tube(0.034, 0.02), _run_mat)
	var small := SphereMesh.new()
	small.radius = 0.0095
	small.height = 0.019
	small.radial_segments = 8
	small.rings = 4
	small.material = Items.mat(Color(0.8, 0.94, 1.0, 0.95))
	_splash = CPUParticles3D.new()
	_splash.mesh = small
	_splash.amount = 22
	_splash.lifetime = 0.34
	_splash.direction = Vector3.UP
	_splash.spread = 60.0
	_splash.initial_velocity_min = 0.45
	_splash.initial_velocity_max = 1.0
	_splash.gravity = Vector3(0, -7.0, 0)
	_splash.scale_amount_min = 0.45
	_splash.scale_amount_max = 1.15
	_splash.emitting = false
	add_child(_splash)
	# fast eckig wie das Becken
	var flat := Mesh3.blob(Vector3(1.0, 0.003, 1.0), 5.0, 6, 40)
	_pool = _add(flat, Items.mat(Color(0.5, 0.8, 1.0, 0.5)))
	(_pool.material_override as StandardMaterial3D).roughness = 0.1
	for i in 3:
		var torus := TorusMesh.new()
		torus.inner_radius = 0.84
		torus.outer_radius = 1.0
		torus.rings = 28
		torus.ring_segments = 4
		_rings.append(_add(torus, Items.mat(Color(0.96, 1.0, 1.0, 0.7))))
	var big := SphereMesh.new()
	big.radius = 0.011
	big.height = 0.022
	big.radial_segments = 12
	big.rings = 6
	_drop = _add(big, Items.mat(Color(0.5, 0.8, 1.0, 0.95)))


## Etwas liegt unter dem Strahl: y = seine Oberkante (Welt). Jedes Bild aufrufen, solange es dort ist.
func hit(y: float) -> void:
	_hit = clampf(global_position.y - y, 0.008, depth)
	_hit_for = 0.12


func running() -> bool:
	return on or _head > 0.0


## Ohne Übergang (Aufbau, Beitritt)
func snap(v: bool) -> void:
	on = v
	_ran = v
	_head = depth if v else 0.0
	_tail = 0.0
	_wet = 1.0 if v else 0.0
	_drip_t = -1.0
	_splat_t = -1.0


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	_hit_for -= delta
	if _hit_for <= 0.0:
		_hit = INF
	var fall := minf(depth, _hit)
	if on:
		_ran = true
		_tail = 0.0
		_drip_t = -1.0
		_head = fall if _head > fall else minf(_head + delta * 1.5, fall)
	elif _head > 0.0:
		_tail += delta * 1.5
		_head = minf(_head + delta * 1.5, fall)
		if _tail >= _head:
			_head = 0.0
			_tail = 0.0
	if not on and _ran and _head <= 0.0:
		_ran = false
		_drip_t = 0.0
	var shown := _head - _tail
	_jet.visible = shown > 0.004
	if _jet.visible:
		_jet.position = Vector3(0, -_tail, 0)
		_jet.scale = Vector3(full * (1.0 + sin(_t * 31.0) * 0.07), shown, full * (1.0 + cos(_t * 27.0) * 0.07))
		_jet_mat.uv1_scale = Vector3(1.0, shown * 6.0, 1.0)
		_jet_mat.uv1_offset = Vector3(_t * 0.3, -_t * 2.6, 0.0)
	var landing := _jet.visible and _head >= fall - 0.003
	var on_thing := landing and fall < depth - 0.02
	# unter dem Ding läuft es breiter und langsamer weiter
	_run.visible = on_thing and not parted
	if _run.visible:
		var from := minf(fall + 0.06, depth - 0.01)
		_run.position = Vector3(0, -from, 0)
		_run.scale = Vector3(1.0 + sin(_t * 19.0) * 0.12, depth - from, 1.0 + cos(_t * 23.0) * 0.12)
		_run_mat.uv1_scale = Vector3(2.0, (depth - from) * 6.0, 1.0)
		_run_mat.uv1_offset = Vector3(-_t * 0.4, -_t * 1.9, 0.0)
	_splash.emitting = landing
	_splash.position = Vector3(0, -fall + 0.006, 0)
	# Wasser im Becken: steigt etwas an und läuft nach dem Zudrehen ab
	_wet = move_toward(_wet, 1.0 if landing else 0.0, delta * (1.8 if landing else 0.5))
	_pool.visible = _wet > 0.01
	if _pool.visible:
		var r := smoothstep(0.0, 1.0, _wet)
		_pool.position = Vector3(pool_at.x * r, -depth + 0.002 + 0.008 * r, pool_at.z * r)
		_pool.scale = Vector3(pool.x * (0.25 + 0.75 * r), 1.0, pool.y * (0.3 + 0.7 * r))
		(_pool.material_override as StandardMaterial3D).albedo_color.a = 0.55 * minf(r * 2.0, 1.0)
	if _drip_t >= 0.0:
		_dripping(delta)
	else:
		_drop.visible = false
	if _splat_t >= 0.0:
		_splat_t += delta
		if _splat_t > 0.55:
			_splat_t = -1.0
	for i in _rings.size():
		var ring := _rings[i]
		var phase := fposmod(_t * 1.25 + i / 3.0, 1.0)
		var show_it := landing
		if not landing and _splat_t >= 0.0:
			phase = clampf(_splat_t / 0.55 - i * 0.18, 0.0, 1.0)
			show_it = phase > 0.0
		ring.visible = show_it and phase < 0.99
		if ring.visible:
			ring.position = Vector3(0, -depth + 0.013, 0)
			ring.scale = Vector3(lerpf(0.02, 0.085, phase), 0.05, lerpf(0.02, 0.085, phase))
			(ring.material_override as StandardMaterial3D).albedo_color.a = 0.75 * (1.0 - phase)


## Nach dem Zudrehen: zwei schnelle Tropfen, dann schwillt ein letzter an der Öffnung an, fällt und zieht einen Ring.
func _dripping(delta: float) -> void:
	var before := _drip_t
	_drip_t += delta
	_drop.visible = false
	for d in [[0.12, 0.1, 0.6], [0.5, 0.2, 0.75], [1.05, 0.65, 1.15]]:
		var swell: float = (_drip_t - d[0]) / d[1]
		var t: float = _drip_t - d[0] - d[1]
		var down := 4.9 * maxf(t, 0.0) * maxf(t, 0.0)
		if swell > 0.0 and down < depth:
			_drop.visible = true
			var s: float = d[2] * smoothstep(0.0, 1.0, minf(swell, 1.0))
			_drop.position = Vector3(0, -down - 0.008 * s, 0)
			_drop.scale = Vector3(s, s * (1.25 + minf(maxf(t, 0.0) * 4.0, 0.5)), s)
		var lands: float = d[0] + d[1] + sqrt(depth / 4.9)
		if before < lands and _drip_t >= lands:
			_splat_t = 0.0
			if sfx != null and d[2] > 1.0:
				sfx.play("plop", global_position, 0.1, -4.0)
	if _drip_t > 2.4:
		_drip_t = -1.0


func _add(mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func _water_mat(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, alpha)
	m.albedo_texture = _flow()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## Schlauch der Höhe 1, oben aufgehängt: wächst beim Skalieren nach unten
func _tube(top: float, bottom: float) -> ArrayMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = 1.0
	c.radial_segments = 14
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	var arrays := c.get_mesh_arrays()
	var pts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in pts.size():
		pts[i].y -= 0.5
	arrays[Mesh.ARRAY_VERTEX] = pts
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Fließendes Wasser, nahtlos in beide Richtungen: blaue und weiße Streifen, leicht verschlungen
func _flow() -> ImageTexture:
	if _flow_tex != null:
		return _flow_tex
	var img := Image.create(32, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 32:
			var u := x / 32.0 * TAU
			var v := y / 64.0 * TAU
			var streak := 0.5 + 0.5 * sin(u * 2.0 + sin(v) * 1.4)
			var knot := 0.5 + 0.5 * sin(v * 2.0 + u)
			var white := smoothstep(0.62, 0.98, streak * (0.7 + 0.3 * knot))
			img.set_pixel(x, y, Color(WATER.lerp(Color.WHITE, 0.12 + 0.8 * white), 0.72 + 0.26 * white))
	img.generate_mipmaps()
	_flow_tex = ImageTexture.create_from_image(img)
	return _flow_tex
