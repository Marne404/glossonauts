extends SceneTree
## Das Puzzle: Tippen, Ziehen, Finger, Tasten, Abbrechen mittendrin, Mitspielende und langsame Leitung.
## Aufruf: tools/test.sh puzzle_test

const Board := preload("res://scripts/puzzle_board.gd")

var k: Node3D
var v
var board
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func wait(s: float) -> void:
	await create_timer(s).timeout


func order() -> Array:
	return k.house.puzzle["order"]


func spot(slot: int) -> Vector2:
	return v._cam.unproject_position(board.to_global(Board.slot_pos(slot) + Vector3(0, 0.008, 0)))


func mouse(at: Vector2, down: bool) -> void:
	var m := InputEventMouseButton.new()
	m.button_index = MOUSE_BUTTON_LEFT
	m.pressed = down
	m.position = at
	v._input(m)


func motion(at: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	v._input(m)


func finger(i: int, at: Vector2, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = at
	t.pressed = down
	v._input(t)


func finger_move(i: int, at: Vector2) -> void:
	var t := InputEventScreenDrag.new()
	t.index = i
	t.position = at
	v._input(t)


func tap(slot: int) -> void:
	mouse(spot(slot), true)
	mouse(spot(slot), false)


func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	v._unhandled_key_input(e)


func wrong() -> Array:
	return range(12).filter(func(i): return order()[i] != i)


## Liegt jedes Teil da, wo es nach dem Stand hingehört?
func tidy() -> bool:
	for slot in 12:
		var p = board.pieces[int(order()[slot])]
		if p.slot != slot or p.held or p.moving or p.at.distance_to(board._rest(p)) > 0.001:
			return false
	return true


func _init() -> void:
	k = load("res://scenes/kitchen.tscn").instantiate()
	k.no_save = true
	root.add_child(k)
	await process_frame
	k.house.open_all = true
	for r in ["kitchen", "living"]:
		k.house.unlocked[r] = true
	k._start_playing()
	k.player.global_position = k.house.rooms["living"].global_position + Vector3(-1.9, 0, -0.3)
	v = k.books.puzzle
	board = k.house.rooms["living"].puzzle
	await wait(0.4)
	k.request("puzzle_pick", 1)
	k.books.open_puzzle(k.house.puzzle)
	await wait(1.6)
	check("Kamera über dem Tisch", v._cam.current and v._cam.global_position.distance_to(board.global_position) < 1.2)
	check("Karte und Meldungen aus, solange man puzzelt", not k.hud.recipe_card.visible and not k.hud.feedback_panel.visible)
	check("Alle Teile liegen richtig", tidy())

	# --- antippen
	var w := wrong()
	var a: int = order()[w[0]]
	var b: int = order()[w[1]]
	tap(w[0])
	check("Angetippt: gehoben", v._chosen == board.pieces[a] and board.pieces[a].held)
	tap(w[0])
	check("Noch einmal: wieder hin", v._chosen == null and not board.pieces[a].held)
	tap(w[0])
	tap(w[1])
	check("Zwei antippen tauscht", order()[w[0]] == b and order()[w[1]] == a)
	await wait(0.8)
	check("… und beide liegen da", tidy())

	# --- ziehen
	w = wrong()
	var from: int = order().find(w[0])
	mouse(spot(from), true)
	motion(spot(from).lerp(spot(w[0]), 0.5))
	await wait(0.1)
	motion(spot(w[0]))
	mouse(spot(w[0]), false)
	check("Ziehen legt richtig ab", order()[w[0]] == w[0])
	await wait(0.8)
	var fix: int = w[0]
	w = wrong()
	var o := order().duplicate()
	mouse(spot(w[0]), true)
	motion(spot(fix))
	mouse(spot(fix), false)
	check("Ein festes Teil bleibt liegen", order() == o)
	mouse(spot(w[0]), true)
	motion(Vector2(-300, 900))
	mouse(Vector2(-300, 900), false)
	tap(fix)
	await wait(0.6)
	check("Daneben abgelegt: zurück", order() == o and tidy())

	# --- zwei Finger zugleich, dann nachgebildete Maus
	w = wrong()
	var one: int = order().find(w[0])
	var two: int = order().find(w[1])
	if one == w[1]:
		two = order().find(w[2])
	finger(0, spot(one), true)
	finger(1, spot(two), true)
	finger_move(0, spot(one) + Vector2(40, 0))
	finger_move(1, spot(two) + Vector2(40, 0))
	check("Zwei Finger halten zwei Teile", board.pieces.filter(func(p): return p.held).size() == (1 if one == two else 2))
	mouse(spot(5), true)
	mouse(spot(5), false)
	check("Nachgebildete Maus zählt nicht", v._chosen == null)
	finger(0, Vector2(-100, -100), false)
	finger(1, Vector2(-100, -100), false)
	await wait(0.7)
	check("Losgelassen: alles liegt", tidy())

	# --- mittendrin ändert sich etwas
	mouse(spot(w[0]), true)
	motion(spot(w[0]) + Vector2(30, 30))
	k.request("puzzle_pick", 2)
	motion(spot(3))
	mouse(spot(3), false)
	await wait(1.2)
	check("Neues Bild beim Ziehen", int(k.house.puzzle["pic"]) == 2 and tidy())
	tap(wrong()[0])
	k.house.reset()
	await wait(1.2)
	check("Von vorn mit gehobenem Teil", v._chosen == null and tidy())
	tap(wrong()[0])
	k.books.close()
	check("Schließen gibt sofort frei", not k._blocked())
	await wait(0.2)
	k.books.open_puzzle(k.house.puzzle)
	await wait(0.2)
	k.books.close()
	await wait(1.2)
	check("Zurück in den Augen", k.player.camera.current and k.hud.recipe_card.visible and k.hud.feedback_panel.visible and not v.visible and tidy())
	check("In Ruhe rechnet nichts", not board.is_processing())

	# --- nur Tasten bis zum Ende
	k.player.key_mode = true
	k.books.open_puzzle(k.house.puzzle)
	await wait(1.0)
	check("Tasten: Zeiger ist gleich da", v._cursor >= 0)
	while not wrong().is_empty():
		var to: int = wrong()[0]
		for goal: int in [order().find(to), to]:
			while v._cursor != goal:
				key(KEY_RIGHT if v._cursor % 4 != goal % 4 else KEY_DOWN)
			key(KEY_SPACE)
	check("Mit Tasten gelöst", k.house.puzzle["solved"])
	key(KEY_SPACE)
	check("Leertaste überspringt den Jubel nicht", k.house.puzzle["solved"])
	await wait(1.6)
	check("Rahmen zu, Lob da", board.is_framed() and v._banner.visible and v._banner.text.contains("Μετέωρα"))
	await wait(1.0)
	key(KEY_SPACE)
	check("Leertaste: nächstes Bild", not k.house.puzzle["solved"] and int(k.house.puzzle["pic"]) == 3)
	await wait(1.3)
	check("Rahmen wieder weg", board._frame == 0.0 and tidy())

	# --- andere Figur
	k._peer(7)
	var hers: int = order()[wrong()[0]]
	k.perform(7, "puzzle_hold", hers)
	await wait(0.2)
	check("Andere hebt ein Teil", board.pieces[hers].other == 7 and board.pieces[hers].hover > 0.01)
	k._remove_peer(7)
	await wait(0.5)
	check("Sie geht: Teil liegt wieder", board.pieces[hers].other == 0 and tidy())
	k.perform(7, "puzzle_hold", 99)
	k.perform(7, "puzzle", [0, 40, 3])
	k.perform(7, "puzzle", [-3, 2])

	# --- wie bei Mitspielenden: die Antwort kommt später oder gar nicht
	k.online_role = "client"
	var late: Dictionary = k.house.puzzle.duplicate(true)
	w = wrong()
	from = order().find(w[0])
	tap(from)
	tap(w[0])
	check("Langsame Leitung: Teil liegt sofort", board.pieces[w[0]].slot == w[0])
	k.books.show_puzzle(late)
	check("Alter Stand wirft es nicht zurück", board.pieces[w[0]].slot == w[0])
	await wait(2.2)
	check("Keine Antwort: es kehrt zurück", tidy())
	k.online_role = ""

	# --- Verbindung weg, während man puzzelt
	k._on_net_failed("host left")
	await wait(1.4)
	check("Verbindung weg: Puzzle zu, Menü da", not k.books.is_open and not v.visible and k.hud.menu.visible)
	print("FERTIG ", failed)
	quit(1 if failed else 0)
