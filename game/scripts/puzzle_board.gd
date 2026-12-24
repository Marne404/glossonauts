extends Node3D
## Das Puzzle auf dem Wohnzimmertisch: zwölf echte Teile auf einem Brett. Es zeigt nur den Stand aus house.gd (show_state) –
## auf jedem Gerät gleich, auch bei denen, die daneben stehen. Die Nahansicht (puzzle_view.gd) hebt Teile an und zieht sie.
## Richtig liegende Teile sitzen tief und bündig, ihre Fugen zueinander schließen sich fast; die anderen liegen lose und kleiner obenauf.
## Ursprung: Mitte des Bretts, Oberseite. x nach rechts, z nach unten im Bild.

const Rooms := preload("res://scripts/rooms.gd")
const Items := preload("res://scripts/items.gd")
const People := preload("res://scripts/people.gd")
const UI := preload("res://scripts/ui_theme.gd")
const SHADER := preload("res://shaders/puzzle_piece.gdshader")
const SHADOW := preload("res://shaders/puzzle_shadow.gdshader")
const FRAME := "res://assets/furniture/pictureframe_large_B.gltf"

const COLS := 4
const ROWS := 3
const CELL := 0.12
const SIZE := Vector2(COLS * CELL, ROWS * CELL)
## Dicke der Teile, gebrochene Kante, Breite des Rahmens
const THICK := 0.0105
const BEVEL := 0.0011
const BORDER := 0.036
## Lose Teile sind etwas kleiner: So sieht man das Brett dazwischen und sofort, was noch nicht sitzt
const LOOSE := 0.87
const MOVE := 0.4
const FLIP := 0.55
## Liegen mehr Teile als so viele woanders, wurde neu gemischt
const MANY := 5
## So lange gilt ein gehobenes Teil eines anderen höchstens als gehoben
const OTHER_HOLD := 12.0
## Schattenbild: Kantenlänge in Pixeln, halbe Breite in Metern
const SHADE_PX := 40
const SHADE_HALF := 0.115

class Piece:
	var id := 0
	var node: MeshInstance3D
	var mat: ShaderMaterial
	var shade: MeshInstance3D
	var shade_mat: ShaderMaterial
	var slot := -1
	# Lage jetzt: Ort (y = Unterseite), Drehung, Neigung (x, z), Wendung (0..1), Größe
	var at := Vector3.ZERO
	var yaw := 0.0
	var tilt := Vector2.ZERO
	var size := 1.0
	# Flug zum Platz
	var moving := false
	var t := 0.0
	var wait := 0.0
	var dur := MOVE
	var from := Vector3.ZERO
	var from_yaw := 0.0
	var from_tilt := Vector2.ZERO
	var from_size := 1.0
	var arc := 0.0
	var side := 0.0
	var flip := false
	var photo: Texture2D = null
	var land := ""                # Klang beim Ankommen: "", "loose", "fit"
	# gehalten: folgt goal
	var held := false
	var goal := Vector3.ZERO
	var other := 0                # wer (anderes) es gerade hält
	var other_t := 0.0
	var hover := 0.0
	var hover_goal := 0.0
	var nudge := 1.0              # kleiner Nachstoß, 0..1 läuft ab
	var glint := 1.0
	var join := Vector4.ZERO
	var join_goal := Vector4.ZERO
	var rim := Color(1, 1, 1, 0)
	var rim_goal := Color(1, 1, 1, 0)

## Küche (Klänge, Farben der Mitspielenden)
var k: Node3D
## Ist jemand auf diesem Gerät ganz nah dran? Dann weiche Schatten unter allen Teilen.
var near := false:
	set(v):
		near = v
		_wake()
var pieces: Array[Piece] = []

var _state := {}
var _root: Node3D
var _bars: Array[MeshInstance3D] = []
var _bar_out: Array[Vector3] = []
var _frame := 0.0
var _frame_goal := 0.0
var _framed := false
var _solve_t := -1.0
var _sweep := -1.0
var _paper: CPUParticles3D
var _clock := 0.0


func _ready() -> void:
	_root = Node3D.new()
	add_child(_root)
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * SHADE_HALF * 2.0
	for i in COLS * ROWS:
		var outline := _outline(i)
		var p := Piece.new()
		p.id = i
		p.mat = ShaderMaterial.new()
		p.mat.shader = SHADER
		p.node = MeshInstance3D.new()
		p.node.mesh = _piece_mesh(i, outline)
		p.node.material_override = p.mat
		p.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(p.node)
		p.shade_mat = ShaderMaterial.new()
		p.shade_mat.shader = SHADOW
		p.shade = MeshInstance3D.new()
		p.shade.mesh = quad
		p.shade_mat.set_shader_parameter("shape", _shade_image(outline))
		p.shade.material_override = p.shade_mat
		p.shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.shade.visible = false
		_root.add_child(p.shade)
		pieces.append(p)
	_build_frame()
	_build_paper()


# ---------------------------------------------------------------- Stand zeigen

static func slot_pos(i: int) -> Vector3:
	return Vector3((i % COLS + 0.5) * CELL - SIZE.x / 2.0, 0.0, (i / COLS + 0.5) * CELL - SIZE.y / 2.0)


## Platz unter diesem Punkt (am Brett), −1 = daneben. pad: so viel darf man daneben liegen.
static func slot_at(at: Vector3, pad := 0.0) -> int:
	var x := (at.x + SIZE.x / 2.0) / CELL
	var z := (at.z + SIZE.y / 2.0) / CELL
	var m := pad / CELL
	if x < -m or z < -m or x > COLS + m or z > ROWS + m:
		return -1
	return clampi(int(floor(z)), 0, ROWS - 1) * COLS + clampi(int(floor(x)), 0, COLS - 1)


func piece_in(slot: int) -> Piece:
	for p in pieces:
		if p.slot == slot:
			return p
	return null


func fits(p: Piece) -> bool:
	return p.slot == p.id


static func photo_of(i: int) -> Texture2D:
	var path := "res://assets/puzzle/%s.jpg" % Rooms.PUZZLES[i]["key"]
	return load(path) if ResourceLoader.exists(path) else null


## Fertig und der Rahmen ist zu?
func is_framed() -> bool:
	return _framed and _solve_t < 0.0


## Neuer Stand {pic, order, solved}: Was sich geändert hat, bewegt sich dorthin.
func show_state(s: Dictionary) -> void:
	var order: Array = s["order"]
	if order.size() != pieces.size():
		return
	var pic := int(s["pic"])
	var solved := bool(s["solved"])
	var first := _state.is_empty()
	var other_pic: bool = first or int(_state["pic"]) != pic
	var again: bool = other_pic or (bool(_state["solved"]) and not solved)
	var party: bool = not again and solved and not bool(_state["solved"])
	_state = {"pic": pic, "solved": solved}
	var moved: Array[Piece] = []
	for slot in order.size():
		var p := pieces[int(order[slot])]
		if p.slot != slot:
			p.slot = slot
			p.other = 0
			moved.append(p)
	if first or not is_visible_in_tree():
		_snap(pic, solved)
	elif again or moved.size() > MANY:
		_shuffle(photo_of(pic))
	else:
		# zwei Teile weichen einander aus: das eine hoch und rechts herum, das andere flach und links herum
		moved.sort_custom(func(a: Piece, b: Piece): return a.at.y > b.at.y)
		for i in moved.size():
			var p := moved[i]
			_go(p, MOVE + 0.05 * i, 0.05 if i % 2 == 0 else 0.024, 0.022 if p.at.y < 0.02 else 0.0)
			p.land = "fit" if fits(p) else "loose"
	if party:
		_solve_t = MOVE + 0.12
	elif not solved:
		_solve_t = -1.0
		_frame_goal = 0.0
	_joins()
	_wake()


func _snap(pic: int, solved: bool) -> void:
	for p in pieces:
		p.moving = false
		p.held = false
		p.at = _rest(p)
		p.yaw = _rest_yaw(p)
		p.tilt = Vector2.ZERO
		p.size = 1.0 if fits(p) else LOOSE
		p.mat.set_shader_parameter("photo", photo_of(pic))
	_solve_t = -1.0
	_frame = 1.0 if solved else 0.0
	_frame_goal = _frame
	_framed = solved


## Neues Bild oder noch einmal: alle Teile springen hoch, wenden sich und fallen auf ihren neuen Platz.
func _shuffle(tex: Texture2D) -> void:
	for p in pieces:
		p.held = false
		p.other = 0
		_go(p, FLIP, 0.075, 0.0)
		p.wait = 0.028 * (p.slot % COLS + p.slot / COLS) + (0.16 if _frame > 0.5 else 0.0)
		p.flip = true
		p.photo = tex
		p.land = "loose" if p.slot % 3 == 0 else ""
	k.sfx.play("shake", global_position, 0.05, -8.0)


func _go(p: Piece, dur: float, arc: float, side: float) -> void:
	if p.moving and p.flip and p.photo != null:
		# mitten im Wenden: Das neue Bild gilt sofort
		p.mat.set_shader_parameter("photo", p.photo)
	p.held = false
	p.moving = true
	p.t = 0.0
	p.wait = 0.0
	p.dur = dur
	p.from = p.at
	p.from_yaw = p.yaw
	p.from_tilt = p.tilt
	p.from_size = p.size
	p.arc = arc
	p.side = side
	p.flip = false
	p.photo = null
	p.hover_goal = 0.0


## Welche Kanten berühren ein Teil, das auch richtig liegt? (links, rechts, oben, unten)
func _joins() -> void:
	var done := bool(_state.get("solved", false)) and _solve_t < 0.0
	for p in pieces:
		if done:
			p.join_goal = Vector4.ONE
			continue
		p.join_goal = Vector4.ZERO
		if not fits(p) or p.moving:
			continue
		var c := p.id % COLS
		var r := p.id / COLS
		if c > 0 and _sits(p.id - 1): p.join_goal.x = 0.72
		if c < COLS - 1 and _sits(p.id + 1): p.join_goal.y = 0.72
		if r > 0 and _sits(p.id - COLS): p.join_goal.z = 0.72
		if r < ROWS - 1 and _sits(p.id + COLS): p.join_goal.w = 0.72


func _sits(i: int) -> bool:
	return fits(pieces[i]) and not pieces[i].moving


func _rest(p: Piece) -> Vector3:
	var at := slot_pos(p.slot)
	if not fits(p):
		at += Vector3(sin(p.id * 5.1 + p.slot) * 0.003, 0.0012 + 0.0009 * ((p.id * 5) % 6), cos(p.id * 3.7 + p.slot * 2.0) * 0.003)
	return at


func _rest_yaw(p: Piece) -> float:
	return 0.0 if fits(p) else sin(p.id * 7.3 + p.slot * 2.9) * 0.075


# ---------------------------------------------------------------- Anfassen (puzzle_view.gd)

## Teil hochheben und zu diesem Punkt führen (jedes Mal rufen, wenn er sich ändert).
func hold(p: Piece, goal: Vector3) -> void:
	if not p.held:
		p.held = true
		p.moving = false
		_joins()
	p.goal = goal
	_wake()


## Zurück auf seinen Platz.
func put_back(p: Piece) -> void:
	if p.held:
		_go(p, 0.26, 0.0, 0.0)
		p.land = "loose"
		_wake()


func rim(p: Piece, color: Color) -> void:
	if p.rim_goal != color:
		p.rim_goal = color
		_wake()


func hover(p: Piece, v: float) -> void:
	if p.hover_goal != v:
		p.hover_goal = v
		_wake()


## Ein festes Teil wurde angetippt: Es sitzt, ruckt nur kurz und glänzt.
func tap_fixed(p: Piece) -> void:
	p.nudge = 0.0
	p.glint = 0.0
	_wake()


## Jemand anderes hebt ein Teil an (−1 = legt es hin).
func other_holds(who: int, piece: int) -> void:
	for p in pieces:
		if p.other == who:
			p.other = 0
	if piece >= 0 and piece < pieces.size() and not bool(_state.get("solved", false)):
		pieces[piece].other = who
		pieces[piece].other_t = OTHER_HOLD
	_wake()


# ---------------------------------------------------------------- Bewegung

func _wake() -> void:
	set_process(true)


func _process(delta: float) -> void:
	_clock += delta
	var busy := near
	for p in pieces:
		if _step(p, delta):
			busy = true
	if _solve_t >= 0.0:
		busy = true
		_solve_t -= delta
		if _solve_t < 0.0:
			_party()
	if _sweep >= 0.0:
		busy = true
		_sweep += delta / 1.1
		if _sweep > 1.0:
			_sweep = -1.0
		for p in pieces:
			p.mat.set_shader_parameter("sweep", _sweep)
	if _frame != _frame_goal or _bars[0].visible != (_frame > 0.0):
		busy = true
		_frame = move_toward(_frame, _frame_goal, delta / (0.42 if _frame_goal > 0.0 else 0.22))
		_place_frame()
		if _frame == 1.0 and not _framed:
			_framed = true
			_frame_shut()
		elif _frame < 1.0:
			_framed = false
	if not busy:
		set_process(false)


## Ein Bild weiter; true = bewegt sich noch.
func _step(p: Piece, delta: float) -> bool:
	var busy := false
	var flip := 0.0
	if p.moving:
		busy = true
		if p.wait > 0.0:
			p.wait -= delta
		else:
			p.t = minf(p.t + delta / p.dur, 1.0)
		var u := p.t
		var e := u * u * (3.0 - 2.0 * u)
		var up := sin(u * PI)
		var to := _rest(p)
		var dir := Vector3(to.x - p.from.x, 0, to.z - p.from.z)
		p.at = p.from.lerp(to, e) + Vector3(0, p.arc * up, 0) + dir.cross(Vector3.UP).normalized() * p.side * up
		p.yaw = lerpf(p.from_yaw, _rest_yaw(p), e)
		# neigt sich beim Losfliegen nach vorn und richtet sich zum Ablegen wieder auf
		var lean := sin(u * TAU) * 1.6
		p.tilt = p.from_tilt * (1.0 - e) + Vector2(dir.z, -dir.x).limit_length(0.2) * lean
		p.size = lerpf(p.from_size, 1.0 if fits(p) else LOOSE, smoothstep(0.45, 1.0, u))
		if p.flip:
			flip = smoothstep(0.08, 0.86, u)
			if flip > 0.5 and p.photo != null:
				p.mat.set_shader_parameter("photo", p.photo)
				p.photo = null
			flip = flip if flip < 0.5 else flip - 1.0
			p.flip = u < 1.0
		if u >= 1.0:
			p.moving = false
			_landed(p)
	elif p.held:
		busy = true
		var w := 1.0 - exp(-20.0 * delta)
		var before := p.at
		p.at = p.at.lerp(p.goal, w)
		var v := (p.at - before) / maxf(delta, 0.001)
		var lean := Vector2(0.17, -0.09) + Vector2(sin(_clock * 2.1), cos(_clock * 1.7)) * 0.02 + Vector2(v.z, -v.x).limit_length(1.4) * 0.26
		p.tilt = p.tilt.lerp(lean, 1.0 - exp(-11.0 * delta))
		p.yaw = lerpf(p.yaw, 0.0, w)
		p.size = lerpf(p.size, 0.96, w)
	# kleine Zugaben: Schweben unter dem Zeiger, gehoben von anderen, Nachstoß
	if p.other != 0:
		busy = true
		p.other_t -= delta
		if p.other_t <= 0.0 or not k.peers.has(p.other):
			p.other = 0
	var lift := p.hover_goal * 0.005 + (0.022 + sin(_clock * 2.4) * 0.002 if p.other != 0 and not p.held and not p.moving else 0.0)
	if absf(p.hover - lift) > 0.00005:
		busy = true
		p.hover = lerpf(p.hover, lift, 1.0 - exp(-14.0 * delta))
	var push := 0.0
	if p.nudge < 1.0:
		busy = true
		p.nudge = minf(p.nudge + delta / 0.34, 1.0)
		push = sin(p.nudge * TAU) * (1.0 - p.nudge)
	if p.glint < 1.0:
		busy = true
		p.glint = minf(p.glint + delta / 0.6, 1.0)
		p.mat.set_shader_parameter("glint", p.glint)
	if not p.join.is_equal_approx(p.join_goal):
		busy = true
		p.join = p.join.lerp(p.join_goal, 1.0 - exp(-9.0 * delta))
		if (p.join - p.join_goal).length() < 0.01:
			p.join = p.join_goal
		p.mat.set_shader_parameter("join", p.join)
	var rim_to := p.rim_goal
	if p.other != 0 and rim_to.a < 0.1:
		rim_to = Color(People.color_of(k._look_of(p.other)), 0.95)
	if not p.rim.is_equal_approx(rim_to):
		busy = true
		if p.rim.a < 0.02:
			p.rim = Color(rim_to, p.rim.a)
		p.rim = p.rim.lerp(rim_to, 1.0 - exp(-16.0 * delta))
		if absf(p.rim.a - rim_to.a) < 0.01:
			p.rim = rim_to
		p.mat.set_shader_parameter("rim", p.rim)
	var high := p.at.y + p.hover
	var b := (Basis(Vector3.UP, p.yaw) * Basis(Vector3.RIGHT, p.tilt.x + p.hover * 6.0) * Basis(Vector3.BACK, p.tilt.y + flip * PI)).scaled(Vector3.ONE * p.size * (1.0 + push * 0.025))
	p.node.transform = Transform3D(b, Vector3(p.at.x, high + THICK / 2.0 + push * 0.0015, p.at.z))
	# Schatten: unter ruhenden Teilen schmal auf dem Brett, unter gehobenen weich über den anderen
	p.shade.visible = near or high > 0.012
	if p.shade.visible:
		var up2 := smoothstep(0.006, 0.02, high)
		p.shade.transform = Transform3D(Basis(Vector3.UP, p.yaw).scaled(Vector3(p.size * absf(cos(flip * PI)), 1.0, p.size)),
			Vector3(p.at.x + high * 0.28 + 0.001, lerpf(0.0007, THICK + 0.0068, up2), p.at.z + high * 0.34 + 0.0015))
		p.shade_mat.set_shader_parameter("spread", (0.0035 + high * 0.3) / (SHADE_HALF * 2.0))
		p.shade_mat.set_shader_parameter("strength", lerpf(0.62, 0.5, up2) / (1.0 + high * 3.0))
	return busy


func _landed(p: Piece) -> void:
	p.at = _rest(p)
	p.yaw = _rest_yaw(p)
	p.tilt = Vector2.ZERO
	p.nudge = 0.0
	if p.land == "fit":
		p.glint = 0.0
		k.sfx.play("put", global_position, 0.05, -2.0)
		k.sfx.play("good", global_position, 0.08, -3.0)
		# die festen Nachbarn spüren den Stoß
		for d: int in [-1, 1, -COLS, COLS]:
			var n := p.id + d
			if n >= 0 and n < pieces.size() and (absi(d) != 1 or n / COLS == p.id / COLS) and _sits(n):
				pieces[n].nudge = 0.25
	elif p.land == "loose":
		k.sfx.play("put", global_position, 0.12, -8.0)
	p.land = ""
	_joins()


# ---------------------------------------------------------------- Geschafft

## Die Fugen schließen sich, ein Glanz läuft über das Foto, der Rahmen fährt zusammen.
func _party() -> void:
	_solve_t = -1.0
	_joins()
	_sweep = 0.0
	_frame_goal = 1.0
	k.sfx.play("done", Vector3.INF, 0.0)


func _frame_shut() -> void:
	if not is_visible_in_tree() or _clock < 0.5:
		return
	k.sfx.play("drawer_close", global_position, 0.05, -4.0)
	_paper.restart()
	var tw := create_tween()
	tw.tween_property(_root, "scale", Vector3.ONE * 1.035, 0.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_root, "scale", Vector3.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _place_frame() -> void:
	var e := 1.0 - pow(1.0 - _frame, 3.0)
	for i in _bars.size():
		_bars[i].visible = _frame > 0.0
		_bars[i].position = _bar_out[i] * (1.0 - e) * 0.16 + Vector3(0, sin(_frame * PI) * 0.03 + 0.05 * (1.0 - e), 0)
		_bars[i].scale = Vector3.ONE * lerpf(0.55, 1.0, minf(e * 1.6, 1.0))


## Der Bilderrahmen aus dem Möbelpaket (der gleiche, der an den Wänden hängt), in seine vier Leisten zerlegt.
func _build_frame() -> void:
	var model := (load(FRAME) as PackedScene).instantiate()
	var src := (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	var arr := src.surface_get_arrays(0)
	# heller als das Modell, sonst verschwindet er auf dem rotbraunen Tisch
	var mat := Items.mat(Color(0.93, 0.68, 0.26))
	mat.roughness = 0.45
	model.free()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	# Innenkante im Modell 0,88 × 0,48 bei 12 cm Leiste -> hier um das Foto
	var kk := BORDER / 0.12
	for side: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for t in range(0, idx.size(), 3):
			var mid := (v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0
			var off := Vector2(absf(mid.x) - 0.88, absf(mid.y) - 0.48)
			if off.x < 0.0 and off.y < 0.0:
				continue          # Rückwand und Leinwand
			var here := Vector2(signf(mid.x), 0) if off.x > off.y else Vector2(0, -signf(mid.y))
			if here != side:
				continue
			for j in 3:
				var q := v[idx[t + j]]
				var m := n[idx[t + j]]
				st.set_normal(Vector3(m.x, m.z, -m.y))
				st.set_uv(uv[idx[t + j]])
				st.add_vertex(Vector3(signf(q.x) * (SIZE.x / 2.0 - 0.002 + (absf(q.x) - 0.88) * kk), q.z * 0.11 - 0.002,
					-signf(q.y) * (SIZE.y / 2.0 - 0.002 + (absf(q.y) - 0.48) * kk)))
		var bar := MeshInstance3D.new()
		bar.mesh = st.commit()
		bar.material_override = mat
		bar.visible = false
		_root.add_child(bar)
		_bars.append(bar)
		_bar_out.append(Vector3(side.x, 0, side.y))


## Ein paar Papierschnipsel rund um den Rahmen.
func _build_paper() -> void:
	_paper = CPUParticles3D.new()
	var q := BoxMesh.new()
	q.size = Vector3(0.011, 0.001, 0.008)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	q.material = m
	_paper.mesh = q
	_paper.emitting = false
	_paper.amount = 44
	_paper.lifetime = 1.5
	_paper.one_shot = true
	_paper.explosiveness = 0.94
	_paper.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_paper.emission_ring_axis = Vector3.UP
	_paper.emission_ring_radius = 0.33
	_paper.emission_ring_inner_radius = 0.24
	_paper.emission_ring_height = 0.0
	_paper.direction = Vector3.UP
	_paper.spread = 38.0
	_paper.initial_velocity_min = 0.45
	_paper.initial_velocity_max = 1.0
	_paper.gravity = Vector3(0, -1.6, 0)
	_paper.damping_min = 0.2
	_paper.damping_max = 0.5
	_paper.particle_flag_rotate_y = true
	_paper.angle_max = 360.0
	_paper.angular_velocity_min = -260.0
	_paper.angular_velocity_max = 260.0
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	g.colors = PackedColorArray([UI.SUN, UI.CORAL, UI.SKY, UI.LEAF, UI.CREAM])
	_paper.color_initial_ramp = g
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(0.75, 1))
	c.add_point(Vector2(1, 0))
	_paper.scale_amount_curve = c
	_paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paper.position.y = 0.01
	add_child(_paper)


# ---------------------------------------------------------------- Formen (einmal beim Start)

## Eine Innenkante mit Nase, von (0,0) nach (1,0); +y = Nase. s: Zufallszahl der Kante, beide Nachbarn bekommen dieselbe.
static func _edge(s: int) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + s * 131
	var t := 0.082
	var b := rng.randf_range(-0.05, 0.05)
	var a := rng.randf_range(-0.03, 0.03)
	var d := rng.randf_range(-0.025, 0.025)
	var e := rng.randf_range(-0.03, 0.03)
	var flip := 1.0 if rng.randf() < 0.5 else -1.0
	var c := [Vector2(0, 0), Vector2(0.2, a), Vector2(0.5 + b + d, -t), Vector2(0.5 - t + b, t),
		Vector2(0.5 - 2.0 * t + b - d, 3.0 * t), Vector2(0.5 + 2.0 * t + b - d, 3.0 * t), Vector2(0.5 + t + b, t),
		Vector2(0.5 + b + d, -t), Vector2(0.8, e), Vector2(1, 0)]
	var out := PackedVector2Array()
	for seg in 3:
		var n: int = [6, 9, 6][seg]
		for i in n:
			var q: Vector2 = (c[seg * 3] as Vector2).bezier_interpolate(c[seg * 3 + 1], c[seg * 3 + 2], c[seg * 3 + 3], i / float(n))
			out.append(Vector2(q.x, q.y * flip))
	out.append(Vector2(1, 0))
	return out


## Umriss von Teil i um seine Mitte (x, z), im Uhrzeigersinn von oben gesehen: oben, rechts, unten, links.
## Ergebnis: [[Punkt, Seite 0..3 (links, rechts, oben, unten)], …]
static func _outline(i: int) -> Array:
	var c := i % COLS
	var r := i / COLS
	var h := CELL / 2.0
	var out := []
	for side: Array in [[r > 0, 100 + (r - 1) * COLS + c, Vector2(-h, -h), Vector2(1, 0), false, 2],
			[c < COLS - 1, r * COLS + c, Vector2(h, -h), Vector2(0, 1), false, 1],
			[r < ROWS - 1, 100 + r * COLS + c, Vector2(h, h), Vector2(-1, 0), true, 3],
			[c > 0, r * COLS + c - 1, Vector2(-h, h), Vector2(0, -1), true, 0]]:
		var pts := _edge(side[1]) if side[0] else PackedVector2Array([Vector2(0, 0), Vector2(0.5, 0), Vector2(1, 0)])
		var along: Vector2 = side[3]
		# Die Nase zeigt bei beiden Nachbarn in dieselbe Richtung der Welt: waagerechte Kanten nach unten, senkrechte nach links
		var out_dir := Vector2(-along.y, along.x)
		for j in pts.size() - 1:
			var q := pts[j]
			if side[4]:
				q = pts[pts.size() - 1 - j]
				q = Vector2(1.0 - q.x, -q.y)
			out.append([(side[2] as Vector2) + (along * q.x + out_dir * q.y) * CELL, side[5]])
	return out


## Normalen des Umrisses (nach außen)
static func _normals(outline: Array) -> PackedVector2Array:
	var n := PackedVector2Array()
	for i in outline.size():
		var a: Vector2 = outline[posmod(i - 1, outline.size())][0]
		var b: Vector2 = outline[i][0]
		var c: Vector2 = outline[(i + 1) % outline.size()][0]
		var d := (b - a).normalized()
		var e := (c - b).normalized()
		var m := (Vector2(d.y, -d.x) + Vector2(e.y, -e.x)).normalized()
		n.append(m / maxf(m.dot(Vector2(d.y, -d.x)), 0.6))
	return n


## UV = Ort im Foto, UV2 = (0 innen … 1 Rand, 2 = Pappe | so weit hebt sich der Punkt, wenn die Fuge zugeht), COLOR = Seite
static func _piece_mesh(i: int, outline: Array) -> ArrayMesh:
	var n := outline.size()
	var nor := _normals(outline)
	var mid := slot_pos(i)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side_color := [Color(1, 0, 0, 0), Color(0, 1, 0, 0), Color(0, 0, 1, 0), Color(0, 0, 0, 1)]
	# Ringe: [Einzug, Höhe, Normale nach außen, Normale nach oben, UV2]
	var top := THICK / 2.0
	var rings := [[0.0042, top, 0.0, 1.0, Vector2(0, 0)], [BEVEL, top, 0.0, 1.0, Vector2(1, 0)],
		[BEVEL, top, 0.7, 0.7, Vector2(1, 0)], [0.0, top - BEVEL, 0.7, 0.7, Vector2(1, BEVEL)],
		[0.0, top - BEVEL, 1.0, 0.0, Vector2(2, 0)], [0.0, -top, 1.0, 0.0, Vector2(2, 0)],
		[0.0, -top, 0.0, -1.0, Vector2(2, 0)]]
	var inner := PackedVector2Array()
	for ring in rings:
		for j in n:
			var q: Vector2 = (outline[j][0] as Vector2) - nor[j] * float(ring[0])
			if ring == rings[0]:
				inner.append(q)
			st.set_normal(Vector3(nor[j].x * ring[2], ring[3], nor[j].y * ring[2]).normalized())
			st.set_uv(Vector2((q.x + mid.x) / SIZE.x + 0.5, (q.y + mid.z) / SIZE.y + 0.5))
			st.set_uv2(ring[4])
			st.set_color(side_color[int(outline[j][1])])
			st.add_vertex(Vector3(q.x, ring[1], q.y))
	for pair: int in [0, 2, 4]:
		for j in n:
			var a := pair * n + j
			var b := pair * n + (j + 1) % n
			for x: int in [a, b + n, b, a, a + n, b + n]:
				st.add_index(x)
	var tri := Geometry2D.triangulate_polygon(inner)
	for t in range(0, tri.size(), 3):
		_add_flat(st, inner, tri[t], tri[t + 1], tri[t + 2], 0, true)
	var flat := PackedVector2Array()
	for o in outline:
		flat.append(o[0])
	tri = Geometry2D.triangulate_polygon(flat)
	for t in range(0, tri.size(), 3):
		_add_flat(st, flat, tri[t], tri[t + 1], tri[t + 2], 6 * n, false)
	return st.commit()


## Dreieck so herum, dass es von oben (oder unten) zu sehen ist
static func _add_flat(st: SurfaceTool, p: PackedVector2Array, a: int, b: int, c: int, base: int, up: bool) -> void:
	if ((p[b] - p[a]).cross(p[c] - p[a]) > 0.0) != up:
		var x := b
		b = c
		c = x
	for i: int in [a, b, c]:
		st.add_index(base + i)


## Umriss als kleines Bild (weiß = Teil, ±SHADE_HALF m um die Mitte); weich macht ihn der Shader, je höher das Teil schwebt.
static func _shade_image(outline: Array) -> ImageTexture:
	var flat := PackedVector2Array()
	for o in outline:
		flat.append(o[0])
	var data := PackedByteArray()
	data.resize(SHADE_PX * SHADE_PX)
	for y in SHADE_PX:
		for x in SHADE_PX:
			var at := (Vector2(x + 0.5, y + 0.5) / SHADE_PX * 2.0 - Vector2.ONE) * SHADE_HALF
			if maxf(absf(at.x), absf(at.y)) < 0.093 and Geometry2D.is_point_in_polygon(at, flat):
				data[y * SHADE_PX + x] = 255
	return ImageTexture.create_from_image(Image.create_from_data(SHADE_PX, SHADE_PX, false, Image.FORMAT_L8, data))
