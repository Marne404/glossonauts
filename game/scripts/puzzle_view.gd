extends CanvasLayer
## Nahansicht des Puzzles: Die Kamera fliegt vom Auge des Spielers über den Tisch, dort liegen die echten Teile (puzzle_board.gd).
## Antippen und noch eins antippen tauscht, Ziehen auch (Maus und Finger). Ohne Maus: Pfeile oder WASD, Leertaste, Tab = nächstes Bild,
## Esc schließt. Gamepad: Steuerkreuz, A, B, RB. Der Stand kommt aus house.gd; bis der Host antwortet, liegt das Teil schon da (_guess).

signal close_asked
signal swap(a: int, b: int, piece: int)
signal pick(i: int)
## Dieses Teil halte ich gerade (−1 = keins mehr): sehen die anderen
signal holding(piece: int)

const UI := preload("res://scripts/ui_theme.gd")
const Rooms := preload("res://scripts/rooms.gd")
const Board := preload("res://scripts/puzzle_board.gd")
const FOV := 36.0
## Neigung der Kamera gegen die Senkrechte: So sieht man die Dicke der Teile
const LEAN := deg_to_rad(13.0)
const FLY := 0.62
## So weit (Pixel) darf ein Tippen wackeln, bevor es ein Ziehen ist
const DRAG_FROM := 12.0
const HIGH := 0.042
const WAIT_HOST := 1.6
const THUMB := Vector2(132, 99)
const NOBODY := -99

var k: Node3D
var board: Board
var open := false

var _state := {}
var _guess := {}
var _cam: Camera3D
var _u := 0.0
var _fly := FLY
var _turn := 0.0               # Winkel, um den die Kamera um den Tisch muss (läuft weiter, springt nicht)
var _ui: Control
var _title: Label
var _task: PanelContainer
var _task_text: Label
var _banner: Label
var _place: PanelContainer
var _place_text: Label
var _credit: PanelContainer
var _credit_text: Label
var _x: Button
var _esc: Control
var _tab: Control
var _side: BoxContainer
var _thumbs: Array[Button] = []
var _checks: Array[Control] = []
var _again: Button
var _arrow: Control
var _rect := Rect2()
var _wide := true
var _done := {}
var _cheer := -1.0             # seit wann das Lob zu sehen ist

var _chosen: Board.Piece = null
var _drags := {}               # Finger (−1 = Maus) -> {piece, start, grab, moved, second, was, finger}
var _cursor := -1
var _hover: Board.Piece = null
var _told := -1
var _last_touch := -10000


func _ready() -> void:
	layer = 9
	visible = false
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_title = UI.sticker("Το παζλ", 42, UI.SUN)
	_ui.add_child(_title)
	_task_text = UI.label("Βάλε τα κομμάτια στη σωστή θέση.", 24, UI.INK, UI.title_font())
	_task = _slip(_task_text)
	_banner = UI.sticker("", 46, UI.SUN)
	_ui.add_child(_banner)
	_place_text = UI.label("", 28, UI.INK, UI.title_font())
	_place = _slip(_place_text)
	_credit_text = UI.label("", 15, UI.INK_SOFT)
	_credit = _slip(_credit_text, Vector4(14, 3, 14, 4), 12)
	_x = UI.button("Κλείνω", false, 22)
	_x.pressed.connect(func(): close_asked.emit())
	_ui.add_child(_x)
	_esc = UI.keycap("Esc", 14)
	_ui.add_child(_esc)
	_side = BoxContainer.new()
	_side.alignment = BoxContainer.ALIGNMENT_CENTER
	_side.add_theme_constant_override("separation", 12)
	_side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_side)
	for i in Rooms.PUZZLES.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = THUMB
		b.icon = Board.photo_of(i)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(_pick.bind(i))
		_thumbs.append(b)
		_side.add_child(b)
		var check := _badge(UI.LEAF, func(c: Control): c.draw_polyline(PackedVector2Array([Vector2(9, 18), Vector2(15, 24), Vector2(26, 11)]), Color.WHITE, 5.0, true))
		b.add_child(check)
		_checks.append(check)
	_again = UI.button("Ξανά!", false, 22)
	_again.pressed.connect(func(): _pick(int(_state.get("pic", 0))))
	_side.add_child(_again)
	_arrow = _badge(UI.SUN, func(c: Control): c.draw_colored_polygon(PackedVector2Array([Vector2(12, 8), Vector2(28, 17.5), Vector2(12, 27)]), UI.INK))
	_ui.add_child(_arrow)
	_tab = UI.keycap("Tab", 14)
	_ui.add_child(_tab)
	_cam = Camera3D.new()
	_cam.near = 0.03
	_cam.fov = FOV
	add_child(_cam)
	get_viewport().size_changed.connect(_layout)


func _slip(l: Label, margin := Vector4(20, 6, 20, 8), radius := 18) -> PanelContainer:
	var p := UI.panel(l, UI.inked(UI.PAPER, radius, 3, 2, margin))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(p)
	return p


## Runder Knopf-Aufkleber mit einem Zeichen (Haken, Pfeil)
func _badge(color: Color, sign_: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(35, 35)
	c.size = Vector2(35, 35)
	c.pivot_offset = Vector2(17.5, 17.5)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		c.draw_circle(Vector2(17.5, 17.5), 17.5, UI.INK, true, -1.0, true)
		c.draw_circle(Vector2(17.5, 17.5), 14.5, color, true, -1.0, true)
		sign_.call(c))
	return c


# ---------------------------------------------------------------- Auf und zu

func show_view() -> void:
	board = k.house.rooms["living"].puzzle
	var eye: Camera3D = k.player.camera
	if not visible:
		_u = 0.0
	open = true
	visible = true
	_hush(true)
	board.near = true
	_chosen = null
	_drags.clear()
	_cursor = -1
	_cheer = -1.0
	_told = -1
	_layout()
	_refresh()
	if _u == 0.0:
		_ui.modulate.a = 0.0
		_turn = _side_of(eye.global_position)
		_cam.global_transform = eye.global_transform
		_cam.fov = eye.fov
	# wer hinter dem Tisch steht, muss erst herum: etwas mehr Zeit
	_fly = FLY + 0.12 * maxf(absf(_turn) - 0.6, 0.0)
	_cam.current = true
	if k.player.key_mode and not k.touch.active():
		_cursor = _first_loose()
	_marks()


func hide_view() -> void:
	if not open:
		return
	open = false
	_hush(false)
	_let_go()
	_cursor = -1
	_marks()


## Karten und Knöpfe räumt hud.gd selbst weg (overlay); die Meldungen in der Mitte lägen hier mitten auf dem Bild,
## und das Lob steht schon oben.
func _hush(on: bool) -> void:
	k.hud.feedback_panel.visible = not on
	k.hud.celebrate_panel.visible = not on


func _finish_close() -> void:
	visible = false
	board.near = false
	if _cam.current:
		k.player.camera.current = true


## Wo die Kamera über dem Tisch steht, damit das Brett genau in _rect passt.
func _goal() -> Transform3D:
	var screen := get_viewport().get_visible_rect().size
	var b := board.global_basis.orthonormalized() * Basis(Vector3.RIGHT, LEAN - PI / 2.0)
	var need := Vector2(Board.SIZE.x + Board.BORDER * 2.0 + 0.015, (Board.SIZE.y + Board.BORDER * 2.0) * cos(LEAN) + 0.012)
	var px := minf(_rect.size.x / need.x, _rect.size.y / need.y)
	var far := screen.y / (2.0 * tan(deg_to_rad(FOV) / 2.0) * px)
	var off := (_rect.get_center() - screen / 2.0) / px
	return Transform3D(b, board.global_position + b.z * far - b.x * off.x + b.y * off.y)


## Von welcher Seite schaut man auf das Brett? 0 = von unten im Bild, ±π = von oben
func _side_of(at: Vector3) -> float:
	var d := board.global_transform.affine_inverse() * at
	return atan2(d.x, d.z)


## Weg vom Auge (e = 0) über den Tisch (e = 1): im Bogen um das Brett herum, den Blick immer darauf.
func _path(eye: Transform3D, e: float) -> Transform3D:
	var goal := _goal()
	if e >= 1.0:
		return goal
	_turn += angle_difference(_turn, _side_of(eye.origin))
	# Punkt auf dem Tisch, auf den die Kamera am Ende schaut
	var aim := goal.origin + goal.basis.z * ((board.global_position.y - goal.origin.y) / goal.basis.z.y)
	var a := eye.origin - aim
	var b := goal.origin - aim
	var side := _turn * (1.0 - e)
	var wide := lerpf(Vector2(a.x, a.z).length(), Vector2(b.x, b.z).length(), e)
	var at := aim + board.global_basis.orthonormalized() * Vector3(sin(side) * wide, 0, cos(side) * wide) + Vector3(0, lerpf(a.y, b.y, e), 0)
	var look := Basis.looking_at(aim - at, Vector3.UP)
	# am Anfang schaut man vielleicht nicht genau dorthin: Der Unterschied verliert sich unterwegs
	var first := Basis.looking_at(-a, Vector3.UP).inverse() * eye.basis.orthonormalized()
	return Transform3D(look * first.slerp(Basis.IDENTITY, smoothstep(0.0, 0.7, e)), at.lerp(eye.origin, 1.0 - smoothstep(0.0, 0.25, e)))


func _process(delta: float) -> void:
	if not visible:
		return
	if k.hud.menu.visible and open:
		close_asked.emit()
	_u = move_toward(_u, 1.0 if open else 0.0, delta / (_fly if open else _fly * 0.8))
	var e := _u * _u * (3.0 - 2.0 * _u)
	var eye: Camera3D = k.player.camera
	_cam.global_transform = _path(eye.global_transform, e)
	_cam.fov = lerpf(eye.fov, FOV, e)
	_ui.modulate.a = smoothstep(0.5, 0.95, _u)
	if not open and _u <= 0.0:
		_finish_close()
		return
	if not _guess.is_empty() and Time.get_ticks_msec() > int(_guess["until"]):
		_guess = {}
		board.show_state(_state)
	if _cheer < 0.0 and _state.get("solved", false) and board.is_framed():
		_cheer = 0.0
		_refresh()
		UI.pop(_banner, 1.12, 0.45)
		UI.pop(_place, 1.08, 0.5)
	elif _cheer >= 0.0:
		_cheer += delta
		_wink()


## Der Pfeil am nächsten Bild wippt.
func _wink() -> void:
	var b := _thumbs[_next()]
	var r := b.get_global_rect()
	var bob := sin(_cheer * 5.0) * 4.0
	if _wide:
		_arrow.position = Vector2(r.position.x - 40 + bob, r.get_center().y - 17.5)
		_arrow.rotation = 0.0
	else:
		# ragt oben ins Bild hinein: Darüber steht der Name der Fotografin oder des Fotografen
		_arrow.position = Vector2(r.get_center().x - 17.5, r.position.y - 12 + bob)
		_arrow.rotation = PI / 2.0
	b.pivot_offset = b.size / 2.0
	b.scale = Vector2.ONE * (1.03 + sin(_cheer * 5.0) * 0.03)


# ---------------------------------------------------------------- Oberfläche

func _layout() -> void:
	if board == null:
		return
	var v := get_viewport().get_visible_rect().size
	_wide = v.x / v.y > 1.5
	_side.vertical = _wide
	if _wide:
		_rect = Rect2(200, 118, v.x - 400, v.y - 118 - 50)
	else:
		_rect = Rect2(40, 128, v.x - 80, v.y - 128 - 176)
	_place_ui()


func _place_ui() -> void:
	var v := get_viewport().get_visible_rect().size
	_middle(_title, 4)
	_x.reset_size()
	_x.position = Vector2(v.x - _x.size.x - 24, 18)
	_esc.reset_size()
	_esc.position = Vector2(_x.position.x - _esc.size.x - 8, 30)
	_middle(_task, 68)
	_banner.reset_size()
	_middle(_banner, 2)
	_middle(_place, 66)
	# Der Name darf den Knopf rechts nicht berühren
	var room := v.x - 2.0 * (v.x - (_esc if _esc.visible else _x).position.x + 16.0)
	_banner.pivot_offset = _banner.size / 2.0
	_credit.reset_size()
	_middle(_credit, _rect.end.y + 12)
	if _banner.size.x > room:
		_banner.add_theme_font_size_override("font_size", int(46 * room / _banner.size.x))
		_banner.reset_size()
		_middle(_banner, 8)
	_side.reset_size()
	_side.size = _side.get_combined_minimum_size()
	if _wide:
		_side.position = Vector2(v.x - 24 - _side.size.x, _rect.get_center().y - _side.size.y / 2.0)
	else:
		_side.position = Vector2((v.x - _side.size.x) / 2.0, v.y - _side.size.y - 20)
	for c in _checks:
		c.position = THUMB - Vector2(29, 29)
	_put_tab.call_deferred()


func _put_tab() -> void:
	var r := _thumbs[_next()].get_global_rect()
	_tab.reset_size()
	_tab.position = Vector2(r.position.x + 4, r.end.y - 14)


func _middle(c: Control, y: float) -> void:
	c.reset_size()
	c.position = Vector2((get_viewport().get_visible_rect().size.x - c.size.x) / 2.0, y)


## Bild, das jetzt dran wäre: das nächste, das noch nicht fertig ist.
func _next() -> int:
	var now := int(_state.get("pic", 0))
	var n := Rooms.PUZZLES.size()
	for i in range(1, n):
		if not _done.has((now + i) % n):
			return (now + i) % n
	return (now + 1) % n


func _refresh() -> void:
	var p: Dictionary = Rooms.PUZZLES[_state["pic"]]
	var cheer := _cheer >= 0.0
	_title.visible = not cheer
	_task.visible = not cheer
	_banner.visible = cheer
	_place.visible = cheer
	_arrow.visible = cheer
	_banner.add_theme_font_size_override("font_size", 46)
	_banner.text = "Μπράβο! Είναι %s!" % p["gr"]
	_place_text.text = p["where"]
	_credit_text.text = "Φωτογραφία: %s (Wikimedia Commons)" % p["photo"]
	_again.visible = cheer
	for i in _thumbs.size():
		var on: bool = i == int(_state["pic"])
		var next: bool = cheer and i == _next()
		_thumbs[i].scale = Vector2.ONE
		_checks[i].visible = _done.has(i)
		for s in ["normal", "hover", "pressed"]:
			var color := UI.SUN if on or next else (UI.CREAM if s == "normal" else UI.SUN_LIGHT)
			_thumbs[i].add_theme_stylebox_override(s, UI.inked(color, 14, 4 if s != "pressed" else 1, 3, Vector4(7, 7, 7, 7)))
	_keycaps()
	_place_ui()


func _keycaps() -> void:
	var keys: bool = open and k.player.key_mode and not k.touch.active()
	_esc.visible = keys
	_tab.visible = keys


# ---------------------------------------------------------------- Stand

## Kommt bei jeder Änderung im Haus (auch wenn die Ansicht zu ist).
func show_state(s: Dictionary) -> void:
	board = k.house.rooms["living"].puzzle
	# neu gemischt: anderes Bild, noch einmal, oder „alles von vorn“ (dann liegt fast alles woanders)
	var new_pic: bool = _state.is_empty() or int(_state["pic"]) != int(s["pic"]) or (_state["solved"] and not s["solved"]) \
		or range(s["order"].size()).filter(func(i): return s["order"][i] != _state["order"][i]).size() > Board.MANY
	_state = {"pic": int(s["pic"]), "order": (s["order"] as Array).duplicate(), "solved": bool(s["solved"])}
	if new_pic:
		_guess = {}
	if _state["solved"]:
		_done[_state["pic"]] = true
	if new_pic or _state["solved"]:
		_let_go()
		_cheer = -1.0 if not _state["solved"] or visible and not board.is_framed() else _cheer
		if open and _cursor >= 0:
			_cursor = -1 if _state["solved"] else 0
	board.show_state(_with_guess(_state))
	if _chosen != null and board.fits(_chosen):
		_let_go()
	if visible:
		_carry()
		_marks()
		_refresh()


## Mein Tausch, den der Host noch nicht bestätigt hat, gilt hier schon.
func _with_guess(s: Dictionary) -> Dictionary:
	if _guess.is_empty():
		return s
	var order: Array = s["order"]
	var b := int(_guess["slot"])
	var a := order.find(int(_guess["piece"]))
	if a == b or order[b] == b or Time.get_ticks_msec() > int(_guess["until"]):
		_guess = {}
		return s
	order = order.duplicate()
	order[a] = order[b]
	order[b] = int(_guess["piece"])
	return {"pic": s["pic"], "order": order, "solved": s["solved"]}


func _swap(p: Board.Piece, slot: int) -> void:
	var a := p.slot
	_say(-1)
	swap.emit(a, slot, p.id)
	if p.slot != slot and not _state["solved"]:
		_guess = {"piece": p.id, "slot": slot, "until": Time.get_ticks_msec() + int(WAIT_HOST * 1000.0)}
		board.show_state(_with_guess(_state))


func _pick(i: int) -> void:
	_let_go()
	pick.emit(i)


func _say(piece: int) -> void:
	if piece != _told:
		_told = piece
		holding.emit(piece)


# ---------------------------------------------------------------- Heben, ziehen, ablegen

func _lift(p: Board.Piece) -> void:
	k.sfx.play("pick", board.global_position, 0.08, -2.0)
	_say(p.id)


## Alles Gehobene zurücklegen.
func _let_go() -> void:
	if _chosen != null:
		board.put_back(_chosen)
	for i in _drags:
		var d: Dictionary = _drags[i]
		if d["moved"] or not d["second"]:
			board.put_back(d["piece"])
	_chosen = null
	_drags.clear()
	_say(-1)


## Das gewählte Teil schwebt über seinem Platz (mit Tasten: über dem Zeiger).
func _carry() -> void:
	if _chosen == null:
		return
	var slot := _cursor if _cursor >= 0 else _chosen.slot
	var over := slot != _chosen.slot
	board.hold(_chosen, Board.slot_pos(slot) + Vector3(0.012 if over else 0.0, HIGH if over else 0.034, 0.02 if over else -0.004))


func _choose(p: Board.Piece) -> void:
	_chosen = p
	_carry()


## Drop auf diesen Platz: tauschen, wenn es geht, sonst zurück.
func _drop(p: Board.Piece, slot: int) -> void:
	if slot < 0 or slot == p.slot or board.fits(board.piece_in(slot)):
		board.put_back(p)
		_say(-1)
	else:
		_swap(p, slot)


## Punkt auf der Höhe y über dem Brett, den man an dieser Stelle des Bildschirms sieht (im Brett gemessen).
func _spot(at: Vector2, y: float) -> Vector3:
	return _through(_cam.project_ray_origin(at), _cam.project_ray_normal(at), y)


func _through(from: Vector3, dir: Vector3, y: float) -> Vector3:
	var inv := board.global_transform.affine_inverse()
	var a := inv * from
	var d := inv.basis * dir
	return a + d * ((y - a.y) / minf(d.y, -0.01))


## Über welchem Platz schwebt das Teil (so wie man es sieht)?
func _under(p: Board.Piece) -> int:
	var at := board.global_transform * p.goal
	return Board.slot_at(_through(_cam.global_position, (at - _cam.global_position).normalized(), Board.THICK), 0.035)


func _down(finger: int, at: Vector2) -> void:
	if not open or _u < 0.6 or _state["solved"] or _over_ui(at):
		return
	_cursor = -1
	var spot := _spot(at, Board.THICK)
	var slot := Board.slot_at(spot, 0.01)
	var p := board.piece_in(slot) if slot >= 0 else null
	if p == null:
		_let_go()
	elif board.fits(p):
		board.tap_fixed(p)
	elif not _drags.values().any(func(d): return d["piece"] == p):
		var second := _chosen != null and _chosen != p
		_drags[finger] = {"piece": p, "start": at, "grab": Vector3(p.at.x - spot.x, 0, p.at.z - spot.z), "moved": false,
			"second": second, "was": p == _chosen, "at": at}
		if not second and p != _chosen:
			_lift(p)
			board.hold(p, Board.slot_pos(p.slot) + Vector3(0, 0.026, -0.002))
	_marks()


func _move(finger: int, at: Vector2) -> void:
	if not _drags.has(finger):
		return
	var d: Dictionary = _drags[finger]
	var p: Board.Piece = d["piece"]
	if not d["moved"] and at.distance_to(d["start"]) > DRAG_FROM:
		d["moved"] = true
		if d["second"]:
			# doch kein zweites Antippen: dieses Teil wird gezogen, das gewählte geht zurück
			if _chosen != null:
				board.put_back(_chosen)
			_lift(p)
		_chosen = null
	if d["moved"]:
		var to: Vector3 = _spot(at, HIGH) + (d["grab"] as Vector3) * 0.8
		# Am Finger etwas höher im Bild, sonst sieht man es nicht
		to.z -= 0.022 if finger >= 0 else 0.0
		to.x = clampf(to.x, -Board.SIZE.x / 2.0 - 0.03, Board.SIZE.x / 2.0 + 0.03)
		to.z = clampf(to.z, -Board.SIZE.y / 2.0 - 0.03, Board.SIZE.y / 2.0 + 0.03)
		board.hold(p, to)
		_marks()


func _up(finger: int) -> void:
	if not _drags.has(finger):
		return
	var d: Dictionary = _drags[finger]
	var p: Board.Piece = d["piece"]
	_drags.erase(finger)
	if d["moved"]:
		_drop(p, _under(p))
	elif d["second"]:
		if _chosen != null:
			var c := _chosen
			_chosen = null
			_swap(c, p.slot)
	elif d["was"]:
		_chosen = null
		board.put_back(p)
		_say(-1)
	else:
		if _chosen != null and _chosen != p:
			board.put_back(_chosen)
		_choose(p)
	_marks()


func _hover_at(at: Vector2) -> void:
	var p: Board.Piece = null
	if open and _u > 0.9 and not _state["solved"] and not _over_ui(at):
		var slot := Board.slot_at(_spot(at, Board.THICK), 0.0)
		if slot >= 0 and not board.fits(board.piece_in(slot)):
			p = board.piece_in(slot)
	if p != _hover:
		_hover = p
		_marks()


## Ränder und Schweben: gewählt gelb, Ziel und Zeiger hell.
func _marks() -> void:
	if board == null:
		return
	var target: Board.Piece = null
	var mine: Array = []
	if _chosen != null:
		mine.append(_chosen)
		target = board.piece_in(_cursor) if _cursor >= 0 else _hover
	for i in _drags:
		var d: Dictionary = _drags[i]
		if d["moved"]:
			mine.append(d["piece"])
			var slot := _under(d["piece"])
			target = board.piece_in(slot) if slot >= 0 else null
		elif not d["second"]:
			mine.append(d["piece"])
	for p in board.pieces:
		if p in mine:
			board.rim(p, UI.SUN)
			board.hover(p, 0.0)
		elif p == target and not board.fits(p):
			board.rim(p, Color(1, 1, 1, 0.95))
			board.hover(p, 1.0)
		elif open and not _state.get("solved", false) and _chosen == null and _drags.is_empty() and (p.slot == _cursor or (p == _hover and _cursor < 0)):
			board.rim(p, Color(1, 1, 1, 0.95 if _cursor >= 0 else 0.6))
			board.hover(p, 1.0)
		else:
			board.rim(p, Color(1, 1, 1, 0))
			board.hover(p, 0.0)


# ---------------------------------------------------------------- Eingabe

func _over_ui(at: Vector2) -> bool:
	for c: Control in [_x, _again, _thumbs[0], _thumbs[1], _thumbs[2], _thumbs[3]]:
		if c.is_visible_in_tree() and c.get_global_rect().grow(6).has_point(at):
			return true
	return false


func _input(event: InputEvent) -> void:
	if not open:
		return
	if event is InputEventScreenTouch:
		_last_touch = Time.get_ticks_msec()
		if event.pressed:
			_down(event.index, event.position)
		else:
			_up(event.index)
	elif event is InputEventScreenDrag:
		_last_touch = Time.get_ticks_msec()
		_move(event.index, event.position)
	elif event is InputEventMouse:
		# aus Berührungen nachgebildete Maus zählt nicht
		if event.device == InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec() - _last_touch < 700:
			return
		if event is InputEventMouseMotion:
			_move(-1, event.position)
			if _drags.is_empty():
				_hover_at(event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_down(-1, event.position)
			else:
				_up(-1)
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_let_go()
			_marks()
	elif event is InputEventJoypadButton and event.pressed:
		var pad: Dictionary = {JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT, JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
			JOY_BUTTON_A: KEY_SPACE, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_RIGHT_SHOULDER: KEY_TAB}
		if pad.has(event.button_index):
			_key(pad[event.button_index], false)
			get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if open and key != null and key.pressed:
		_key(key.physical_keycode, key.echo)
		get_viewport().set_input_as_handled()


func _key(code: int, echo: bool) -> void:
	if code == KEY_ESCAPE:
		close_asked.emit()
		return
	if not k.player.key_mode:
		k.player.key_mode = true
		_keycaps()
	if code == KEY_TAB:
		if not echo:
			_pick(_next())
		return
	var step: Vector2i = {KEY_LEFT: Vector2i(-1, 0), KEY_A: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0), KEY_D: Vector2i(1, 0),
		KEY_UP: Vector2i(0, -1), KEY_W: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1), KEY_S: Vector2i(0, 1)}.get(code, Vector2i.ZERO)
	if _state["solved"]:
		# erst staunen, dann weiter
		if code in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and not echo and _cheer > 0.8:
			_pick(_next())
		return
	if step != Vector2i.ZERO:
		if _cursor < 0:
			_cursor = _chosen.slot if _chosen != null else _first_loose()
		else:
			_cursor = posmod(_cursor % Board.COLS + step.x, Board.COLS) + posmod(_cursor / Board.COLS + step.y, Board.ROWS) * Board.COLS
		_carry()
	elif code in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER] and not echo:
		if _cursor < 0:
			_cursor = _chosen.slot if _chosen != null else _first_loose()
		else:
			_press()
	_marks()


func _press() -> void:
	var there := board.piece_in(_cursor)
	if _chosen == null:
		if board.fits(there):
			board.tap_fixed(there)
		else:
			_lift(there)
			_choose(there)
	elif there == _chosen:
		_let_go()
	elif board.fits(there):
		board.tap_fixed(there)
	else:
		var c := _chosen
		_chosen = null
		_swap(c, _cursor)


func _first_loose() -> int:
	for i in board.pieces.size():
		if not board.fits(board.piece_in(i)):
			return i
	return 0
