extends Control
## Das Grammatikbuch als richtiges Buch: Es kommt aus dem Regal hoch, der Einband klappt auf, die Blätter biegen sich beim
## Umblättern. Je Verb eine Doppelseite: links Person und Form, rechts der Beispielsatz auf derselben Zeile.
## Blättern: Knöpfe außen, Reiter oben, Pfeiltasten, wischen (das Blatt hängt am Finger) oder auf den Seitenrand tippen.
##
## Ruhende Seiten sind direkt gezeichnet (gestochen scharf). Nur das bewegte Blatt ist ein Netz (page.gdshader) mit zwei
## Texturen, die einmal je Umblättern entstehen und mit dem Schließen wieder frei werden.

signal gone                       # ganz zugeklappt und verschwunden
signal close_pressed
signal sound(id: String, gain: float)

const UI := preload("res://scripts/ui_theme.gd")
const Motion := preload("res://scripts/ui_motion.gd")
const Paper := preload("res://scripts/book_page.gd")
const Rooms := preload("res://scripts/rooms.gd")
const PAGE := Paper.PAGE
const EDGE := Paper.EDGE
const HALF := Paper.HALF
const OPEN_TIME := 0.62
const CLOSE_TIME := 0.4

var spread := 0
var _on := false
var _in := 0.0                    # 0 = weg, 1 = da
var _cover := 0.0                 # 0 = zu, 1 = aufgeklappt
var _leaf := -1                   # Blatt zwischen Doppelseite _leaf und _leaf + 1 (-1 = keins unterwegs)
var _p := 0.0                     # 0 = liegt rechts, 1 = liegt links
var _from := 0.0
var _to := 0.0
var _time := 0.0
var _dur := 0.0
var _soft_start := true
var _way := 1.0                   # Richtung der Bewegung (1 = vorwärts), geglättet
var _want := 0
var _nudge := 0.0
var _nudge_v := 0.0
# Finger/Maus
var _held := false
var _x0 := 0.0
var _x := 0.0
var _e0 := 1.0
var _speed := 0.0
var _press_time := 0.0
var _far := 0.0

var _hold: Control
var _boards: Array[Paper] = []
var _pages: Array[Paper] = []
var _shadow: ColorRect
var _mesh: MeshInstance2D
var _mat: ShaderMaterial
var _shadow_mat: ShaderMaterial
var _vps: Array[SubViewport] = []
var _vp_page: Array[Paper] = []
var _vp_board: Paper
var _vp_cover: Paper
var _tabs: Array[Button] = []
var _tab_up: Array[float] = []
var _arrows: Array[Button] = []
var _close: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_hold = Control.new()
	_hold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hold)
	# Reiter: stecken hinter der rechten Buchhälfte
	var n: int = Rooms.GRAMMAR.size()
	var w := minf(150.0, (PAGE.x - 170.0) / n - 8.0)
	for i in n:
		var b := UI.button(Rooms.GRAMMAR[i]["title"], true, 22)
		b.size = Vector2(w, 66)
		b.position.x = 36.0 + i * (w + 8.0)
		b.pressed.connect(show_spread.bind(i))
		_tabs.append(b)
		_tab_up.append(0.0)
		_hold.add_child(b)
	for side in [-1, 1]:
		var b := Paper.new("board", side)
		_boards.append(b)
		_hold.add_child(b)
	for side in [-1, 1]:
		var p := Paper.new("page", side)
		p.position = Vector2(-PAGE.x if side < 0 else 0.0, -PAGE.y / 2.0)
		_pages.append(p)
		_hold.add_child(p)
	_shadow = ColorRect.new()
	_shadow.size = Vector2(PAGE.x * 2.0, PAGE.y)
	_shadow.position = -_shadow.size / 2.0
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = preload("res://shaders/page_shadow.gdshader")
	_shadow_mat.set_shader_parameter("size", _shadow.size)
	_shadow.material = _shadow_mat
	_hold.add_child(_shadow)
	_mesh = MeshInstance2D.new()
	_mesh.mesh = _grid()
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/page.gdshader")
	_mat.set_shader_parameter("size", HALF)
	_mesh.material = _mat
	_hold.add_child(_mesh)
	for i in 2:
		var vp := SubViewport.new()
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.size = Vector2i(2, 2)
		vp.size_2d_override = Vector2i(HALF)
		vp.size_2d_override_stretch = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		_vps.append(vp)
	_vp_board = Paper.new("board", -1)
	_vp_board.flat = true
	_vp_board.position = Vector2(HALF.x, HALF.y / 2.0)
	_vps[1].add_child(_vp_board)
	for i in 2:
		var p := Paper.new("page", 1 if i == 0 else -1)
		p.position = Vector2(0.0 if i == 0 else EDGE, EDGE)
		_vps[i].add_child(p)
		_vp_page.append(p)
	_vp_cover = Paper.new("cover", 1)
	_vps[0].add_child(_vp_cover)
	_mat.set_shader_parameter("front", _vps[0].get_texture())
	_mat.set_shader_parameter("back", _vps[1].get_texture())
	# Fläche zum Wischen
	var pad := Control.new()
	pad.size = Vector2(HALF.x * 2.0, HALF.y)
	pad.position = -pad.size / 2.0
	pad.mouse_filter = Control.MOUSE_FILTER_STOP
	pad.gui_input.connect(_on_pad)
	_hold.add_child(pad)
	for side in [-1, 1]:
		var b := UI.button("‹" if side < 0 else "›", true, 34)
		for s in ["normal", "hover", "pressed", "focus"]:
			var sb := (b.get_theme_stylebox(s) as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.set_corner_radius_all(27)
			sb.content_margin_left = 0
			sb.content_margin_right = 0
			sb.content_margin_top = 4 if s == "pressed" else 0
			sb.content_margin_bottom = 0 if s == "pressed" else 6
			b.add_theme_stylebox_override(s, sb)
		b.size = Vector2(54, 54)
		b.position = Vector2(side * (HALF.x + 38.0) - 27.0, -27.0)
		b.pressed.connect(turn.bind(side))
		b.visible = false
		_arrows.append(b)
		_hold.add_child(b)
	_close = UI.button("Κλείνω", false, 19)
	_close.anchor_left = 1.0
	_close.anchor_right = 1.0
	_close.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_close.offset_right = -18.0
	_close.offset_top = 12.0
	_close.visible = false
	_close.pressed.connect(func(): close_pressed.emit())
	add_child(_close)


# ---------------------------------------------------------------- Von außen

func open() -> void:
	var fresh := not visible
	visible = true
	_on = true
	_held = false
	if fresh:
		_in = 0.0
		_cover = 0.0
		_leaf = -1
		_want = spread
		_nudge = 0.0
		_nudge_v = 0.0
		_fill(spread, spread)
		for a in _arrows:
			a.visible = false
	_draw_cover()
	Motion.arrive(_close, Vector2(0, -50), 0.25)
	sound.emit("throw", -5.0)
	_pose()


## Zuklappen und wegstecken (gone, sobald es weg ist). Ein Blatt, das gerade unterwegs ist, fliegt dabei zu Ende.
func close() -> void:
	if not _on:
		return
	_on = false
	_held = false
	if _leaf < 0:
		_draw_cover()
		sound.emit("put", -8.0)
	elif _dur <= 0.0:
		_settle(1.0 if _p > 0.5 else 0.0, false)
	for a in _arrows:
		a.visible = false
	Motion.leave(_close, Vector2(0, -40))


## Sofort weg (ein anderes Fenster kommt)
func hide_now() -> void:
	_on = false
	_end()


## Zur Doppelseite i blättern (nacheinander, wenn mehrere Blätter dazwischen liegen)
func show_spread(i: int) -> void:
	_want = clampi(i, 0, Rooms.GRAMMAR.size() - 1)


## Ein Blatt weiter (1) oder zurück (−1); am Ende ruckt das Buch nur ein wenig.
func turn(step: int) -> void:
	var to := _want + step
	if to < 0 or to >= Rooms.GRAMMAR.size():
		_nudge_v -= step * 170.0
	else:
		_want = to


func key(code: Key) -> void:
	match code:
		KEY_LEFT, KEY_PAGEUP:
			turn(-1)
		KEY_RIGHT, KEY_PAGEDOWN:
			turn(1)
		KEY_SPACE, KEY_TAB:
			show_spread(posmod(_want + 1, Rooms.GRAMMAR.size()))


# ---------------------------------------------------------------- Bewegung

func _process(delta: float) -> void:
	if not visible:
		return
	delta = minf(delta, 0.05)
	_press_time += delta
	_nudge_v += (-_nudge * 260.0 - _nudge_v * 22.0) * delta
	_nudge += _nudge_v * delta
	if _on:
		_in = minf(_in + delta / 0.42, 1.0)
		# erst hochkommen, dann aufklappen
		if _in > 0.3:
			_cover = minf(_cover + delta / (OPEN_TIME - 0.12), 1.0)
		if _cover >= 1.0 and _leaf < 0 and not _held and _want != spread:
			_start(spread if _want > spread else spread - 1)
			_settle(1.0 if _want > spread else 0.0, true)
	else:
		if _leaf < 0:
			_cover = maxf(_cover - delta / (CLOSE_TIME - 0.08), 0.0)
		if _cover < 0.55 or _leaf >= 0:
			_in = maxf(_in - delta / 0.26, 0.0)
		if _in <= 0.0:
			_end()
			return
	if _leaf >= 0:
		_step_leaf(delta)
	_pose()


func _step_leaf(delta: float) -> void:
	var was := _p
	if _held:
		_speed = lerpf(_speed, 0.0, 1.0 - exp(-6.0 * delta))
		var e := _e0 + (_x - _x0) / maxf(absf(_x0), PAGE.x * 0.5)
		_p = lerpf(_p, acos(clampf(e, -1.0, 1.0)) / PI, 1.0 - exp(-24.0 * delta))
	elif _dur > 0.0:
		_time += delta * (1.0 if absi(_want - spread) < 2 else 1.7)
		var t := clampf(_time / _dur, 0.0, 1.0)
		var e := (t * t * (3.0 - 2.0 * t)) if _soft_start else 1.0 - pow(1.0 - t, 2.4)
		_p = lerpf(_from, _to, e)
		if t >= 1.0:
			_land()
			return
	if absf(_p - was) > 0.0005:
		_way = lerpf(_way, signf(_p - was), 1.0 - exp(-9.0 * delta))


## Blatt i vom Stapel lösen
func _start(i: int) -> void:
	_leaf = i
	_p = 0.0 if i == spread else 1.0
	_way = 1.0 if i == spread else -1.0
	_dur = 0.0
	_vp_cover.visible = false
	_vp_board.visible = false
	_vp_page[0].fill(i)
	_vp_page[1].fill(i + 1)
	_shoot()
	_fill(i, i + 1)
	sound.emit("throw", -7.0)


func _settle(goal: float, soft_start: bool) -> void:
	_from = _p
	_to = goal
	_time = 0.0
	_soft_start = soft_start
	_dur = 0.2 + 0.42 * absf(goal - _p)


func _land() -> void:
	var before := spread
	spread = _leaf + 1 if _to > 0.5 else _leaf
	# vom Finger umgeblättert: das ist jetzt auch das Ziel
	if _want == before or _want == spread:
		_want = spread
	_leaf = -1
	_dur = 0.0
	_fill(spread, spread)


func _end() -> void:
	visible = false
	_leaf = -1
	_in = 0.0
	_cover = 0.0
	_close.visible = false
	for vp in _vps:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.size = Vector2i(2, 2)
	gone.emit()


func _fill(left: int, right: int) -> void:
	_pages[0].fill(left)
	_pages[1].fill(right)


## Einband (außen) und linke Hälfte (innen) für das Auf- und Zuklappen
func _draw_cover() -> void:
	_vp_cover.visible = true
	_vp_board.visible = true
	_vp_page[0].fill(-1)
	_vp_page[1].fill(spread)
	_shoot()


## Beide Seiten des bewegten Blatts einmal aufnehmen, so fein wie der Bildschirm
func _shoot() -> void:
	var px := clampf(get_viewport().get_final_transform().get_scale().x, 1.0, 2.5)
	for vp in _vps:
		var want := Vector2i(HALF * px)
		if vp.size != want:
			vp.size = want
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _pose() -> void:
	var up := 1.0 - pow(1.0 - _in, 3.0)
	var c := _cover * _cover * (3.0 - 2.0 * _cover)
	# zugeklappt liegt das Buch rechts vom Rücken: dann steht es trotzdem in der Mitte
	var mid := size / 2.0 + Vector2(-HALF.x * 0.5 * (1.0 - c) + _nudge, 23.0 + (1.0 - up) * (size.y / 2.0 + HALF.y * 0.6))
	_hold.position = mid
	_hold.rotation = (1.0 - up) * -0.16
	_hold.scale = Vector2.ONE * lerpf(0.86, 1.0, up)
	# was gerade zu sehen ist
	var lid := _cover < 1.0
	_boards[0].visible = not lid
	_pages[0].visible = not lid
	_mesh.visible = lid or _leaf >= 0
	var angle := 0.0
	var bend := 0.0
	var wide := PAGE.x
	if lid:
		angle = PI * c
		bend = sin(angle) * 0.16 * (1.0 if _on else -1.0)
		wide = HALF.x
	elif _leaf >= 0:
		angle = PI * _p
		var ahead := sin(angle) * (1.7 - 2.0 * _p)
		var back := -sin(angle) * (1.7 - 2.0 * (1.0 - _p))
		bend = lerpf(back, ahead, (_way + 1.0) / 2.0)
	if _mesh.visible:
		var base := clampf(angle - bend / 2.0, 0.0, PI)
		_mat.set_shader_parameter("base", base)
		_mat.set_shader_parameter("bend", bend)
		_mat.set_shader_parameter("gloss", 1.0 if lid else 0.0)
		_shadow_mat.set_shader_parameter("edge", wide * cos(angle) * _chord(bend))
		_shadow_mat.set_shader_parameter("high", wide * sin(angle) * _chord(bend))
	_shadow.visible = _mesh.visible
	# auf der linken Seite liegt beim Aufklappen noch nichts, worauf Schatten fallen könnte
	_shadow.size.x = PAGE.x if lid else PAGE.x * 2.0
	_shadow.position.x = 0.0 if lid else -PAGE.x
	_shadow_mat.set_shader_parameter("size", _shadow.size)
	_shadow_mat.set_shader_parameter("shift", PAGE.x / 2.0 if lid else 0.0)
	# Reiter schieben sich hinter dem Buch hervor, der offene steht höher
	var now := spread if _leaf < 0 else (_leaf + 1 if _p > 0.5 else _leaf)
	for i in _tabs.size():
		var goal := (1.0 if i == now else 0.92) * smoothstep(0.45, 1.0, _cover)
		_tab_up[i] = lerpf(_tab_up[i], goal, 0.22)
		_tabs[i].position.y = -HALF.y / 2.0 + 6.0 - 60.0 * _tab_up[i]
		_tabs[i].self_modulate = Color.WHITE if i == now else Color(0.93, 0.89, 0.8)
	if _on and _cover >= 1.0:
		for i in 2:
			var can := _want > 0 if i == 0 else _want < Rooms.GRAMMAR.size() - 1
			if can != _arrows[i].visible or (can and _arrows[i].mouse_behavior_recursive == Control.MOUSE_BEHAVIOR_DISABLED):
				if can:
					Motion.arrive(_arrows[i], Vector2(-24.0 if i == 1 else 24.0, 0), 0.0, 0.7)
				elif _arrows[i].mouse_behavior_recursive != Control.MOUSE_BEHAVIOR_DISABLED:
					Motion.leave(_arrows[i], Vector2(-24.0 if i == 1 else 24.0, 0))


## Sehne eines gebogenen Blatts im Verhältnis zu seiner Länge
func _chord(bend: float) -> float:
	return 1.0 if absf(bend) < 0.01 else sin(bend / 2.0) / (bend / 2.0)


static func _grid() -> ArrayMesh:
	const NX := 32
	const NY := 8
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for x in NX + 1:
		for y in NY + 1:
			var u := Vector2(float(x) / NX, float(y) / NY)
			uv.append(u)
			v.append((u - Vector2(0, 0.5)) * HALF)
	# von innen nach außen: das Äußere liegt immer oben
	for x in NX:
		for y in NY:
			var a := x * (NY + 1) + y
			var b := a + NY + 1
			idx.append_array([a, b, a + 1, b, b + 1, a + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# ---------------------------------------------------------------- Finger und Maus

func _on_pad(e: InputEvent) -> void:
	if not _on or _cover < 1.0:
		return
	var mid := HALF.x
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_grab(e.position.x - mid, e.pressed)
	elif e is InputEventScreenTouch and e.index == 0:
		_grab(e.position.x - mid, e.pressed)
	elif (e is InputEventMouseMotion and _held) or (e is InputEventScreenDrag and e.index == 0 and _held):
		_drag(e.position.x - mid)


func _grab(x: float, down: bool) -> void:
	if down:
		_held = true
		_x0 = x
		_x = x
		_speed = 0.0
		_far = 0.0
		_press_time = 0.0
		_e0 = cos(PI * _p)
		return
	if not _held:
		return
	_held = false
	if _leaf >= 0:
		var goal := 1.0 if _p > 0.5 else 0.0
		if absf(_speed) > 350.0:
			goal = 1.0 if _speed < 0.0 else 0.0
		_want = _leaf + int(goal)
		_settle(goal, false)
	elif _far < 12.0 and _press_time < 0.4 and absf(x) > PAGE.x * 0.7:
		turn(1 if x > 0.0 else -1)


func _drag(x: float) -> void:
	_speed = lerpf(_speed, (x - _x) / maxf(get_process_delta_time(), 0.008), 0.4)
	_x = x
	var d := x - _x0
	_far = maxf(_far, absf(d))
	if _leaf < 0 and absf(d) > 10.0:
		if d < 0.0 and spread < Rooms.GRAMMAR.size() - 1:
			_start(spread)
		elif d > 0.0 and spread > 0:
			_start(spread - 1)
		else:
			# kein Blatt mehr: das Buch gibt nur ein wenig nach
			_nudge = lerpf(_nudge, clampf(d * 0.08, -16.0, 16.0), 0.5)
			_nudge_v = 0.0
			return
		_x0 = x
		_e0 = cos(PI * _p)
