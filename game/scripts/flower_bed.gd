extends Node
## Die Blumen im Beet: jede kann für sich welken (Kopf hängt, Blätter sinken, braun) und sich federnd wieder aufrichten.
## room.gd: show_all(frisch, sofort) nach dem Stand; ein Auftrag kann einzelne vorher wecken: perk(i). Rechnet nur, solange sich etwas bewegt.

const SHADER := preload("res://shaders/flower.gdshader")
const WILT := Color(0.62, 0.47, 0.31)

var plants: Array = []
## je Blume: frisch 0..1 (schwingt etwas über), Tempo, Ziel, Verzögerung (s)
var _w := PackedFloat32Array()
var _v := PackedFloat32Array()
var _goal := PackedFloat32Array()
var _delay := PackedFloat32Array()
var _mats: Array = []
var _stem := PackedFloat32Array()
var _fresh := Color.WHITE
var _nod: Array = []        # [Ziel, jetzt, Richtung] : sich zu jemandem neigen


func setup(plants_in: Array, fresh: Color) -> void:
	plants = plants_in
	_fresh = fresh
	var n := plants.size()
	for a in [_w, _v, _goal, _delay, _stem]:
		a.resize(n)
	for i in n:
		var plant := plants[i] as Node3D
		var inv := plant.global_transform.affine_inverse()
		var list: Array = []
		var top := 0.0
		for m in plant.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var xf := inv * mi.global_transform
			top = maxf(top, (xf * mi.mesh.get_aabb()).end.y)
			for s in mi.mesh.get_surface_count():
				var src := mi.get_active_material(s) as BaseMaterial3D
				var sm := ShaderMaterial.new()
				sm.shader = SHADER
				if src != null:
					sm.set_shader_parameter("tex", src.albedo_texture)
				sm.set_shader_parameter("to_plant", Projection(xf))
				sm.set_shader_parameter("from_plant", Projection(xf.affine_inverse()))
				sm.set_shader_parameter("phase", i * 1.9)
				mi.set_surface_override_material(s, sm)
				list.append(sm)
			mi.extra_cull_margin = 0.3
		for sm in list:
			(sm as ShaderMaterial).set_shader_parameter("stem", top * 0.62)
		_stem[i] = top
		_mats.append(list)
		_nod.append([0.0, 0.0, 0.0])


## Alle frisch oder alle welk
func show_all(on: bool, instant := false) -> void:
	for i in plants.size():
		var to := 1.0 if on else 0.0
		if instant:
			_goal[i] = to
			_w[i] = to
			_v[i] = 0.0
			_delay[i] = 0.0
			_put(i)
		elif _goal[i] != to:
			_goal[i] = to
			_delay[i] = i * 0.09
		if not on:
			_nod[i][0] = 0.0
	set_process(true)


## Blume i richtet sich auf
func perk(i: int) -> void:
	if _goal[i] < 1.0:
		_goal[i] = 1.0
		_delay[i] = 0.0
		_v[i] = maxf(_v[i], 0.0) + 1.0
		set_process(true)


## Kleiner Schubs (Tropfen, Schmetterling, Hand)
func nudge(i: int, v: float) -> void:
	_v[i] += v
	set_process(true)


## Die Blüte streckt und neigt sich zu einem Weltpunkt (amount in rad, 0 = wieder gerade)
func nod(i: int, to: Vector3, amount: float) -> void:
	if amount > 0.0:
		var d := (plants[i] as Node3D).to_local(to)
		_nod[i][2] = atan2(d.x, d.z)
	_nod[i][0] = amount
	set_process(true)


## Mitte der Blüte (Welt), wenn sie frisch ist und sich gerade nicht neigt
func head(i: int) -> Vector3:
	return (plants[i] as Node3D).to_global(Vector3(0, _stem[i] * 0.82, 0))


func foot(i: int) -> Vector3:
	return (plants[i] as Node3D).global_position


func _process(delta: float) -> void:
	var dt := minf(delta, 0.033)
	var moving := false
	for i in plants.size():
		_nod[i][1] = lerpf(_nod[i][1], _nod[i][0], 1.0 - exp(-5.0 * dt))
		if _delay[i] > 0.0:
			_delay[i] -= dt
			moving = true
			continue
		# aufrichten: federnd; welken: langsam und ohne Schwung
		var up := _goal[i] > 0.5
		_v[i] += ((_goal[i] - _w[i]) * (85.0 if up else 9.0) - _v[i] * (7.5 if up else 6.0)) * dt
		_w[i] += _v[i] * dt
		if absf(_goal[i] - _w[i]) > 0.002 or absf(_v[i]) > 0.01 or absf(_nod[i][0] - _nod[i][1]) > 0.002:
			moving = true
		else:
			_w[i] = _goal[i]
			_v[i] = 0.0
			_nod[i][1] = _nod[i][0]
		_put(i)
	if not moving:
		set_process(false)


func _put(i: int) -> void:
	var w := _w[i]
	var ill := 1.0 - w
	var c := WILT.lerp(_fresh, smoothstep(0.1, 0.95, w))
	# welk hängt der Kopf über, jede etwas anders; beim Überschwingen biegt sich der Stiel leicht zurück
	var bend: float = ill * (2.15 + 0.25 * sin(i * 2.4)) if ill > 0.0 else ill * 0.9
	var turn := (0.5 if i % 2 else 0.1) + 0.8 * sin(i * 1.7) if _nod[i][1] < 0.02 else float(_nod[i][2])
	for m in _mats[i]:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("tint", c)
		sm.set_shader_parameter("bend", bend + float(_nod[i][1]))
		sm.set_shader_parameter("turn", turn)
		sm.set_shader_parameter("droop", clampf(ill, -0.3, 1.0))
		sm.set_shader_parameter("tall", clampf(1.0 - 0.22 * maxf(ill, 0.0) + (w - 1.0) * 0.9 * float(w > 1.0) + _v[i] * 0.012 + float(_nod[i][1]) * 0.7, 0.6, 1.5))
		sm.set_shader_parameter("sway", 0.05 * clampf(w, 0.0, 1.0))
