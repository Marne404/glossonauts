extends Node3D
## Der Apfelbaum im Garten und die Äpfel im Korb, egal welcher Auftrag gerade läuft (gepflückt werden kann immer).
## Ein Apfel: Der Ast biegt sich zum Korb hin, der Apfel gibt mit einem kleinen Ruck nach, ein paar Blätter fallen, er fliegt
## im Bogen in den Korb, wo immer der gerade ist, und bleibt dort liegen. Bei schnellen Klicks landen die Äpfel nacheinander (GAP),
## damit man mitzählen kann.
##
## Läuft auf jedem Gerät allein aus dem Stand (state["garden"]["apples"]); nur das Rascheln ohne Korb kommt als Ereignis (shake).
## Der Schritt zählt erst, wenn der letzte Apfel im Korb liegt: house.gd fragt busy().

const Items := preload("res://scripts/items.gd")
const Rooms := preload("res://scripts/rooms.gd")
const World := preload("res://scripts/world.gd")

const TUG := 0.24        # ziehen, bis der Stiel nachgibt
const FLY := 0.6         # Flug
const GAP := 0.42        # mindestens so weit auseinander landen zwei Äpfel
const PULL := 0.24       # so weit gibt der Ast nach (m)
const REACH := 0.55      # so weit um den Apfel herum biegt er sich mit (m)
const SMALL := 0.125     # Apfel im Korb (house.decorate)
const GRIP := Vector3(0, 0.36, 0)   # Henkel des Korbs: darum schwingt er
const LEAVES := 18

const CROWN := """
shader_type spatial;
render_mode world_vertex_coords;
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 spot[3];
uniform vec3 pull[3];
uniform vec2 sway;
uniform float reach = 0.55;
void vertex() {
	vec3 off = vec3(sway.x, 0.0, sway.y) * smoothstep(1.0, 3.2, VERTEX.y);
	for (int i = 0; i < 3; i++) {
		vec3 d = VERTEX - spot[i];
		off += pull[i] * exp(-dot(d, d) / (reach * reach)) * smoothstep(1.2, 1.7, VERTEX.y);
	}
	VERTEX += off;
}
void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
}
"""

var house: Node3D
var k: Node3D
var room: Node3D
## So viele Äpfel liegen sichtbar im Korb
var count := 0

var _seen := 0                   # so viele Äpfel des Stands sind schon unterwegs oder im Korb
var _t := 0.0
var _last_land := -9.0
var _apples: Array = []          # alle Äpfel am Baum
var _rest: Array[Transform3D] = []
var _picks: Array = []           # die drei, die gepflückt werden
var _fly: Array = []             # je Apfel {} oder {"click", "go", "from", "loose"}
var _flyers: Array[Node3D] = []
var _big := 2.0                  # Größe am Baum im Verhältnis zum Korb
var _mat: ShaderMaterial
var _pull: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _pull_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _spots: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _sway := Vector2.ZERO
var _sway_v := Vector2.ZERO
var _grow := 99.0                # Zeit, seit neue Äpfel nachwachsen
var _calm := true                # Baum steht still
var _dip := 0.0                  # Korb gibt nach
var _dip_v := 0.0
var _tip := 0.0                  # und schwingt am Henkel
var _tip_v := 0.0
var _hop: Array[float] = [0.0, 0.0, 0.0]
var _hop_v: Array[float] = [0.0, 0.0, 0.0]
var _basket_calm := true
var _spring := 0.0               # der leere Korb am Boden hüpft („nimm mich“)
var _word: Label3D
var _word_t := 9.0
var _word_from := Vector3.ZERO
var _leaves: MultiMesh
var _leaf: Array = []            # je Blatt {} oder {"p", "v", "t", "a", "s"}
var _leaf_next := 0
var _leaf_on := false
var _rng := RandomNumberGenerator.new()


func setup(house_in: Node3D) -> void:
	house = house_in
	k = house.k
	room = house.rooms["garden"]
	# nach kitchen.gd: dann ist der Korb schon an der Hand
	process_priority = 10
	_apples = room._parts["apples"]
	_picks = _apples.slice(3, 6)
	for a: Node3D in _apples:
		_rest.append(a.global_transform)
	for i in 3:
		_fly.append({})
		var f := Node3D.new()
		f.top_level = true
		f.visible = false
		add_child(f)
		Items.fit(f, Items.pick("food/apple", "res://assets/kenney/apple.glb"), SMALL)
		_flyers.append(f)
		_spots[i] = _middle(i)
	_big = _size_of(_picks[0]) / SMALL
	var body := (_picks[0] as Node).get_parent().find_child("Body", false, false) as MeshInstance3D
	if body != null:
		var old := body.get_active_material(0) as BaseMaterial3D
		var sh := Shader.new()
		sh.code = CROWN
		_mat = ShaderMaterial.new()
		_mat.shader = sh
		_mat.set_shader_parameter("tex", old.albedo_texture)
		_mat.set_shader_parameter("reach", REACH)
		_mat.set_shader_parameter("spot", PackedVector3Array(_spots))
		_show_crown()
		body.material_override = _mat
	_word = World.label(self, "", Vector3.ZERO, 0.003)
	_word.top_level = true
	_word.no_depth_test = true
	_word.render_priority = 4
	_word.outline_render_priority = 3
	_word.visible = false
	_make_leaves()
	_seen = int(house.state["garden"]["apples"])
	count = _seen
	for i in 3:
		_picks[i].visible = i >= _seen


# ---------------------------------------------------------------- für house.gd und Sofia

## Ist noch ein Apfel unterwegs?
func busy() -> bool:
	return _seen != int(house.state["garden"]["apples"]) or count != _seen


## Liegt Apfel i schon im Korb (sonst zeigt ihn decorate() noch nicht)?
func landed(i: int) -> bool:
	return i < count


## Jemand rüttelt am Baum, ohne dass etwas zu pflücken ist. why = "basket": kein Korb in der Hand, "full": Korb voll
func shake(why: String) -> void:
	if not room.visible:
		return
	_calm = false
	var a := _rng.randf() * TAU
	_sway_v += Vector2(cos(a), sin(a)) * 1.5
	for i in 3:
		_pull_v[i] += Vector3(_rng.randf_range(-0.7, 0.7), -1.3, _rng.randf_range(-0.7, 0.7))
	_drop_leaves(_middle(1) + Vector3(0, 0.1, 0), 3, 0.5)
	k.sfx.play("throw", _middle(1), 0.12, -3.0)
	if why == "full":
		for i in 3:
			_hop_v[i] = 0.55 + 0.12 * i
		_basket_calm = false
	elif _spring <= 0.0:
		_spring = 0.9
	var f: Node3D = house.fx.get("garden")
	if f != null and f.has_method("shaken"):
		f.shaken(why)


## Apfel i im Korb hüpft kurz, sein Zahlwort erscheint (Sofia zählt noch einmal nach)
func tell(i: int) -> void:
	if i >= count or _basket() == null:
		return
	_hop_v[i] = 0.75
	_basket_calm = false
	_say(i)


## Mitte des Apfels, der als Nächstes dran ist (oder gerade fliegt)
func target() -> Vector3:
	for i in 3:
		if not (_fly[i] as Dictionary).is_empty():
			return _flyers[i].global_position if _flyers[i].visible else _middle(i)
	return _middle(mini(_seen, 2))


func basket_place() -> Vector3:
	var b := _basket()
	if b != null:
		return b.global_position + Vector3(0, 0.12, 0)
	var home := k.source_looks.get("kalathi") as Node3D
	return home.global_position + Vector3(0, 0.12, 0) if home != null else _middle(0)


# ---------------------------------------------------------------- jedes Bild

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_t += delta
	var n := int(house.state["garden"]["apples"])
	if n < _seen:
		_regrow(n)
	while _seen < n:
		_start(_seen)
		_seen += 1
	if not room.visible:
		# niemand sieht hin: alles ist schon fertig
		if count != _seen:
			for i in range(count, _seen):
				_land(i, false)
		_word.visible = false
		return
	for i in 3:
		if not (_fly[i] as Dictionary).is_empty():
			_move(i)
	_move_tree(delta)
	_move_basket(delta)
	_move_word(delta)
	_move_leaves(delta)


func _start(i: int) -> void:
	_last_land = maxf(_t + TUG + FLY, _last_land + GAP)
	_fly[i] = {"click": _t, "go": _last_land - FLY, "loose": false}
	var f := _flyers[i]
	f.global_transform = _at_tree(i)
	f.visible = true
	_picks[i].visible = false
	_calm = false
	if room.visible:
		k.sfx.play("throw", _middle(i), 0.12, -4.0)


## Ein Apfel: am Ast (zieht), dann im Flug
func _move(i: int) -> void:
	var fly: Dictionary = _fly[i]
	var f := _flyers[i]
	var b := _basket()
	if _t < float(fly["go"]):
		# zwei kleine Rucke, das Zurückfedern übernimmt _move_tree
		f.global_transform = _at_tree(i)
		return
	if not fly["loose"]:
		fly["loose"] = true
		fly["from"] = f.global_transform
		var to := _towards(i)
		_pull_v[i] = -to * 2.6
		_sway_v += Vector2(-to.x, -to.z) * 0.55
		_drop_leaves(_middle(i), 6, 0.8)
		k.sfx.play("plop", _middle(i))
	var u := clampf((_t - float(fly["go"])) / FLY, 0.0, 1.0)
	var from: Transform3D = fly["from"]
	if b == null or _slot(b, i) == null:
		# der Korb ist weg (anderer Auftrag, wer ihn hatte, ist gegangen)
		_land(i, false)
		return
	var slot := _slot(b, i)
	var end := slot.global_transform
	var s0 := from.basis.get_scale().x
	var s1 := end.basis.get_scale().x
	var up := Vector3.UP
	var c0 := from.origin + from.basis.y.normalized() * SMALL * 0.5 * s0
	var c1 := end.origin + end.basis.y.normalized() * SMALL * 0.5 * s1
	var flat := (c0 - c1) * Vector3(1, 0, 1)
	var side := flat.normalized() if flat.length() > 0.05 else Vector3.ZERO
	# Anfang: kleiner Hüpfer weg vom Ast; Ende: von vorn über den Rand, in der eigenen Hand links am Arm vorbei
	var p1 := c0 - side * flat.length() * 0.22 + up * 0.42
	var p2 := c1 + side * 0.17 * s1 + up * 0.36 * s1
	if k.items[_basket_uid()]["holder"] == k.my_id:
		p2 = c1 + side * 0.12 + up * 0.3 - k.player.camera.global_basis.x * 0.3
	var w := lerpf(u, u * u, 0.45)
	var c := c0.bezier_interpolate(p1, p2, c1, w)
	var spin := side.cross(up) if side != Vector3.ZERO else Vector3.RIGHT
	var q := Quaternion(spin.normalized(), (1.0 - w) * -5.2) * end.basis.get_rotation_quaternion()
	q = from.basis.get_rotation_quaternion().slerp(q, smoothstep(0.0, 0.3, u))
	var s := lerpf(s0, s1, smoothstep(0.05, 0.95, u))
	var basis := Basis(q).scaled(Vector3.ONE * s)
	f.global_transform = Transform3D(basis, c - basis.y.normalized() * SMALL * 0.5 * s)
	if u >= 1.0:
		_land(i, true)


func _land(i: int, seen: bool) -> void:
	_fly[i] = {}
	_flyers[i].visible = false
	count = maxi(count, i + 1)
	var b := _basket()
	if b == null:
		return
	var slot := _slot(b, i)
	if slot != null:
		slot.visible = true
	if not seen:
		return
	# Gewicht: Der Korb sackt weg und schwingt am Henkel aus, die anderen Äpfel ruckeln mit
	_basket_calm = false
	_dip_v = -0.62
	_tip_v = 1.5 * (1.0 if i != 1 else -1.0)
	_hop_v[i] = 0.42
	for j in i:
		_hop_v[j] = 0.24
	var uid := _basket_uid()
	if k.items[uid]["holder"] == k.my_id and k.player.has_method("kick"):
		k.player.kick(Vector3(0, -0.5, 0.06))
	k.sfx.play("put", b.global_position, 0.05, -3.0)
	_say(i)


## Neuer Auftrag oder von vorn: die Äpfel wachsen nach.
func _regrow(n: int) -> void:
	_seen = n
	count = n
	_last_land = -9.0
	for i in 3:
		_fly[i] = {}
		_flyers[i].visible = false
		_picks[i].visible = i >= n
	_word.visible = false
	_word_t = 9.0
	_grow = 0.0 if room.visible else 99.0
	_calm = false


# ---------------------------------------------------------------- Baum

func _middle(i: int) -> Vector3:
	return _rest[3 + i] * (_picks[i] as MeshInstance3D).get_aabb().get_center() if _picks[i] is MeshInstance3D else _rest[3 + i].origin + Vector3(0, 0.08, 0)


func _size_of(a: Node3D) -> float:
	if a is MeshInstance3D:
		return ((a.global_transform * (a as MeshInstance3D).get_aabb()) as AABB).size.x * 1.02
	return 0.17


## Der Flieger sitzt genau dort, wo der Apfel am (gebogenen) Ast hängt
func _at_tree(i: int) -> Transform3D:
	var shiver := 0.0
	if not (_fly[i] as Dictionary).is_empty():
		var x: float = _t - float(_fly[i]["click"])
		shiver = sin(x * 42.0) * 0.1 * smoothstep(0.02, 0.16, x)
	var basis := Basis(Vector3(0.6, 0, 0.8), shiver).scaled(Vector3.ONE * _big)
	return Transform3D(basis, _middle(i) + _offset(_middle(i)) - basis.y.normalized() * SMALL * 0.5 * _big)


## Verschiebung der Krone an einem Punkt (dieselbe Rechnung wie im Shader)
func _offset(p: Vector3) -> Vector3:
	var off := Vector3(_sway.x, 0, _sway.y) * smoothstep(1.0, 3.2, p.y)
	for i in 3:
		off += _pull[i] * exp(-p.distance_squared_to(_spots[i]) / (REACH * REACH))
	return off


## Richtung, in die der Apfel gezogen wird: zum Korb hin und nach unten
func _towards(i: int) -> Vector3:
	var to := (basket_place() - _middle(i)) * Vector3(1, 0, 1)
	return (to.normalized() * 0.8 + Vector3(0, -0.6, 0)).normalized()


func _move_tree(delta: float) -> void:
	if _calm:
		return
	_grow += delta
	var still := _grow > 0.8
	for i in 3:
		var goal := Vector3.ZERO
		if not (_fly[i] as Dictionary).is_empty() and not _fly[i]["loose"]:
			var x: float = _t - float(_fly[i]["click"])
			# erst halb, dann mit dem zweiten Ruck ganz
			goal = _towards(i) * PULL * (0.55 * smoothstep(0.0, 0.07, x) + 0.45 * smoothstep(0.13, 0.2, x))
			_pull_v[i] = (goal - _pull[i]) * 26.0
			still = false
		else:
			_pull_v[i] += (-_pull[i] * 420.0 - _pull_v[i] * 8.5) * delta
		_pull[i] += _pull_v[i] * delta
		still = still and _pull[i].length() < 0.001 and _pull_v[i].length() < 0.02
	_sway_v += (-_sway * 150.0 - _sway_v * 4.2) * delta
	_sway += _sway_v * delta
	still = still and _sway.length() < 0.001 and _sway_v.length() < 0.02
	if still:
		_calm = true
		_sway = Vector2.ZERO
		_sway_v = Vector2.ZERO
		for i in 3:
			_pull[i] = Vector3.ZERO
			_pull_v[i] = Vector3.ZERO
	_show_crown()
	for i in _apples.size():
		var a := _apples[i] as Node3D
		if not a.visible:
			continue
		var x := _rest[i]
		var off := _offset(x.origin)
		var tilt := Basis(Vector3(off.z, 0, -off.x).normalized(), off.length() * 2.2) if Vector2(off.x, off.z).length() > 0.0005 else Basis()
		var s := 1.0
		if i >= 3 and i < 6 and _grow < 0.8:
			var g := clampf((_grow - 0.1 * (i - 3)) / 0.5, 0.001, 1.0) - 1.0
			s = maxf(1.0 + 2.7 * g * g * g + 1.7 * g * g, 0.01)
		a.global_transform = Transform3D(tilt * x.basis * s, x.origin + off)


func _show_crown() -> void:
	if _mat != null:
		_mat.set_shader_parameter("pull", PackedVector3Array(_pull))
		_mat.set_shader_parameter("sway", _sway)


# ---------------------------------------------------------------- Korb

func _basket_uid() -> int:
	for uid in k.items:
		if k.items[uid]["id"] == "kalathi":
			return uid
	return 0


func _basket() -> Node3D:
	var uid := _basket_uid()
	if uid == 0 or not is_instance_valid(k.items[uid]["visual"]):
		return null
	return k.items[uid]["visual"]


func _slot(b: Node3D, i: int) -> Node3D:
	return b.get_node_or_null("Milo%d" % i)


func _move_basket(delta: float) -> void:
	if _spring > 0.0:
		_spring = maxf(_spring - delta, 0.0)
		var home := k.source_looks.get("kalathi") as Node3D
		if home != null:
			# zwei kleine Hüpfer an seinem Platz, der zweite niedriger
			var x := 0.9 - _spring
			if not home.has_meta("y"):
				home.set_meta("y", home.position.y)
			home.position.y = float(home.get_meta("y")) + (absf(sin(x / 0.45 * PI)) * (0.16 if x < 0.45 else 0.07) if _spring > 0.0 else 0.0)
	if _basket_calm:
		return
	_dip_v += (-_dip * 260.0 - _dip_v * 15.0) * delta
	_dip += _dip_v * delta
	_tip_v += (-_tip * 90.0 - _tip_v * 5.0) * delta
	_tip += _tip_v * delta
	var still := absf(_dip) + absf(_tip) < 0.002 and absf(_dip_v) + absf(_tip_v) < 0.02
	for i in 3:
		# hüpft und bleibt liegen
		_hop_v[i] -= 7.5 * delta
		_hop[i] += _hop_v[i] * delta
		if _hop[i] <= 0.0:
			_hop[i] = 0.0
			_hop_v[i] = -_hop_v[i] * 0.35 if _hop_v[i] < -0.25 else 0.0
		still = still and _hop[i] == 0.0
	if still:
		_basket_calm = true
		_dip = 0.0
		_tip = 0.0
	var b := _basket()
	if b == null:
		return
	var turn := Basis(Vector3.RIGHT, _tip)
	var s := b.scale.x
	b.transform = Transform3D(turn.scaled(Vector3.ONE * s), (GRIP - turn * GRIP) * s + Vector3(0, _dip, 0))
	for i in 3:
		var slot := _slot(b, i)
		if slot != null:
			slot.position = (slot.get_meta("rest") as Vector3) + Vector3(0, _hop[i], 0)


# ---------------------------------------------------------------- Zahlwort

func _say(i: int) -> void:
	_word.text = str(Rooms.APPLES[i + 1]).split(" ")[0]
	_word_t = 0.0


func _move_word(delta: float) -> void:
	if _word_t > 1.0:
		_word.visible = false
		return
	_word_t += delta
	var b := _basket()
	var cam := get_viewport().get_camera_3d()
	if b == null or cam == null:
		_word.visible = false
		return
	var who: int = k.items[_basket_uid()]["holder"]
	var g := clampf(_word_t / 0.25, 0.0, 1.0) - 1.0
	var pop := maxf(1.0 + 2.7 * g * g * g + 1.7 * g * g, 0.02)
	var up := smoothstep(0.0, 0.5, _word_t)
	if who == k.my_id:
		# fest im Blick, links neben der Hand: So verdeckt es weder Meldung noch den nächsten Apfel
		_word.pixel_size = 0.0012 * pop
		_word.global_position = cam.global_transform * Vector3(0.15, -0.15 + 0.05 * up, -0.7)
	else:
		# springt aus dem Korb; bei anderen neben der Figur, nicht vor ihrem Gesicht
		var far := cam.global_position.distance_to(b.global_position)
		var out: Vector3 = (b.global_position - k._player_pos(who)) * Vector3(1, 0, 1) if who != 0 else Vector3.ZERO
		_word.pixel_size = far * 0.0013 * pop
		_word.global_position = b.global_position + Vector3(0, (0.2 if who != 0 else 0.42) + 0.1 * minf(far, 1.5) * up, 0) + out.normalized() * 0.42
	var a := 1.0 - smoothstep(0.75, 1.0, _word_t)
	_word.modulate.a = a
	_word.outline_modulate.a = a
	_word.visible = true


# ---------------------------------------------------------------- Blätter

func _make_leaves() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# ein gewölbtes, spitzes Blatt
	var mid := [Vector3(0, 0, -0.075), Vector3(0, 0.012, 0.0), Vector3(0, 0, 0.065)]
	for sd in [-1.0, 1.0]:
		var edge := [Vector3(0.034 * sd, 0.022, -0.02), Vector3(0.028 * sd, 0.02, 0.03)]
		for tri in [[mid[0], edge[0], mid[1]], [mid[1], edge[0], edge[1]], [mid[1], edge[1], mid[2]]]:
			for v in tri:
				st.set_normal(Vector3(-0.35 * sd, 1, 0).normalized())
				st.add_vertex(v)
	_leaves = MultiMesh.new()
	_leaves.transform_format = MultiMesh.TRANSFORM_3D
	_leaves.use_colors = true
	_leaves.mesh = st.commit()
	_leaves.instance_count = LEAVES
	var m := Items.mat(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _leaves
	mi.material_override = m
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-8, -1, 13), Vector3(16, 6, 12))
	add_child(mi)
	for i in LEAVES:
		_leaf.append({})
		_leaves.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -5, 0)))
		_leaves.set_instance_color(i, Color(0.16, 0.5, 0.12).lerp(Color(0.5, 0.74, 0.2), _rng.randf()))


func _drop_leaves(at: Vector3, n: int, speed: float) -> void:
	for i in n:
		var a := _rng.randf() * TAU
		_leaf[_leaf_next] = {"p": at + Vector3(cos(a), 0.4, sin(a)) * 0.14, "v": Vector3(cos(a) * speed, _rng.randf_range(0.2, 0.9), sin(a) * speed),
			"t": 0.0, "a": _rng.randf() * TAU, "s": _rng.randf_range(0.75, 1.25), "g": 0.0}
		_leaf_next = (_leaf_next + 1) % LEAVES
	_leaf_on = true


## Blätter segeln: bremsen schnell ab, pendeln hin und her und bleiben kurz im Gras liegen
func _move_leaves(delta: float) -> void:
	if not _leaf_on:
		return
	_leaf_on = false
	for i in LEAVES:
		var l: Dictionary = _leaf[i]
		if l.is_empty():
			continue
		_leaf_on = true
		l["t"] += delta
		var x: float = l["t"] * 4.6 + float(l["a"])
		var v: Vector3 = l["v"]
		var size: float = l["s"]
		var turn := Basis()
		if l["g"] == 0.0:
			v = v.lerp(Vector3(0, -0.85, 0), 1.0 - exp(-3.2 * delta))
			l["v"] = v
			var swing := Vector3(cos(l["a"]), 0, sin(l["a"]))
			l["p"] += (v + swing * cos(x) * 0.75 * smoothstep(0.1, 0.6, l["t"])) * delta
			turn = Basis(swing.cross(Vector3.UP), -cos(x) * 0.7) * Basis(Vector3.UP, float(l["a"]) + l["t"] * 1.4)
			if l["p"].y < 0.025:
				l["p"].y = 0.025
				l["g"] = l["t"]
				l["rest"] = float(l["a"]) + l["t"] * 1.4
		else:
			turn = Basis(Vector3.UP, l["rest"])
			size *= 1.0 - smoothstep(2.6, 3.2, l["t"] - l["g"])
			if size < 0.01:
				_leaf[i] = {}
				size = 0.0001
		_leaves.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * size), l["p"]))
