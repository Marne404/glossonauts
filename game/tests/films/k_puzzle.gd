extends RefCounted
## Das Puzzle am Wohnzimmertisch, aus den Augen des Spielers und mit echten Zeiger-, Finger- und Tasteneingaben (der Punkt ist der Zeiger).
## PART=play (öffnen, antippen, ziehen, lösen, nächstes Bild, schließen) | touch (dasselbe kurz mit Fingern) | keys (nur Tasten) |
## wild (wie ein unachtsames Kind) | peer (eine andere Figur puzzelt: Blick daneben, dann in der Nahansicht) | far (vom Fernseher aus öffnen)
const Rooms := preload("res://scripts/rooms.gd")
const Board := preload("res://scripts/puzzle_board.gd")

var f
var v
var board
var dot: Panel
var at := Vector2(640, 600)
var finger := false


func run(film) -> void:
	f = film
	v = f.k.books.puzzle
	board = f.h.rooms["living"].puzzle
	seed(4)
	dot = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 0.3, 0.2, 0.75)
	sb.set_corner_radius_all(12)
	dot.add_theme_stylebox_override("panel", sb)
	dot.size = Vector2(16, 16)
	dot.z_index = 5
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f._note.get_parent().add_child(dot)
	var part := OS.get_environment("PART") if OS.has_environment("PART") else "play"
	var c := Rooms.center("living")
	f.k.player.global_position = c + Vector3(-1.5, 0, -0.1)
	await f.wait(0.6)
	f.k.house.puzzle_pick(int(OS.get_environment("PIC")) if OS.has_environment("PIC") else 0)
	if part == "far":
		f.player(c + Vector3(-1.1, 0, -2.5), c + Vector3(-1.5, 0.5, -1.3))
	else:
		f.player(c + Vector3(-1.9, 0, -0.3), c + Vector3(-1.5, 0.5, -1.3))
	await f.wait(1.0)
	f.start()
	await call(part)


func order() -> Array:
	return f.h.puzzle["order"]


func open() -> void:
	f.mark("öffnen")
	f.k.books.open_puzzle(f.h.puzzle)
	f.k._free_mouse()
	await f.wait(1.1)


func on_screen(slot: int) -> Vector2:
	return v._cam.unproject_position(board.to_global(Board.slot_pos(slot) + Vector3(0, 0.008, 0)))


func send(e: InputEvent, pos: Vector2) -> void:
	if e is InputEventMouse:
		e.position = f.root.get_final_transform() * pos
		e.global_position = e.position
		f.root.push_input(e)
	else:
		e.position = f.root.get_final_transform() * pos
		f.root.push_input(e)


func go(to: Vector2, seconds: float) -> void:
	var from := at
	var n := maxi(int(seconds * 30.0), 1)
	for i in n:
		var u := smoothstep(0.0, 1.0, (i + 1.0) / n)
		at = from.lerp(to, u)
		dot.position = at - Vector2(8, 8)
		if finger:
			if dot.scale.x > 1.0:
				send(InputEventScreenDrag.new(), at)
		else:
			send(InputEventMouseMotion.new(), at)
		await f.process_frame


func press(down: bool) -> void:
	dot.scale = Vector2.ONE * (1.6 if down else 1.0)
	if finger:
		var t := InputEventScreenTouch.new()
		t.pressed = down
		send(t, at)
	else:
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.pressed = down
		send(m, at)
	await f.process_frame


func click(to: Vector2, travel := 0.25) -> void:
	await go(to, travel)
	await press(true)
	await f.wait(0.06)
	await press(false)


## Knopf mit dem Finger: Die Berührung selbst tut nichts, danach bildet der Browser einen Mausklick nach
func button(to: Vector2, travel := 0.3) -> void:
	await click(to, travel)
	if finger:
		finger = false
		await press(true)
		await press(false)
		finger = true


func drag(a: Vector2, b: Vector2, seconds := 0.6) -> void:
	await go(a, 0.25)
	await press(true)
	await go(b, seconds)
	await press(false)


func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		f.root.push_input(e)
	await f.wait(0.22)


func wrong() -> int:
	for i in 12:
		if order()[i] != i:
			return i
	return -1


func center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func solve(by_drag: bool, left := 0) -> void:
	while wrong() >= 0:
		var to := wrong()
		if range(12).filter(func(i): return order()[i] != i).size() <= left:
			return
		var from := order().find(to)
		if by_drag:
			await drag(on_screen(from), on_screen(to), 0.4)
		else:
			await click(on_screen(from), 0.2)
			await click(on_screen(to), 0.2)
		await f.wait(0.2)


func play() -> void:
	await f.wait(0.5)
	await open()
	f.mark("antippen, antippen (falsch)")
	var w := range(12).filter(func(i): return order()[i] != i)
	await click(on_screen(w[0]))
	await f.wait(0.5)
	var x: int = w.filter(func(i): return order()[i] != w[0] and order()[w[0]] != i and i != w[0])[0]
	await click(on_screen(x))
	await f.wait(0.6)
	f.mark("antippen, antippen (richtig)")
	await click(on_screen(order().find(wrong())))
	await f.wait(0.3)
	await click(on_screen(wrong()))
	await f.wait(0.7)
	f.mark("ziehen")
	await drag(on_screen(order().find(wrong())), on_screen(wrong()), 0.8)
	await f.wait(0.7)
	f.mark("weiter")
	await solve(true, 3)
	await f.wait(0.6)
	f.mark("die letzten")
	await solve(false)
	f.mark("gelöst")
	await f.wait(3.2)
	f.mark("nächstes Bild")
	await button(center(v._thumbs[v._next()]), 0.4)
	await f.wait(1.4)
	f.mark("schließen")
	await button(center(v._x), 0.4)
	await f.wait(1.2)


func touch() -> void:
	finger = true
	await f.wait(0.3)
	await open()
	f.mark("ziehen mit dem Finger")
	for i in 2:
		await drag(on_screen(order().find(wrong())), on_screen(wrong()), 0.8)
		await f.wait(0.6)
	f.mark("tippen")
	await solve(false)
	await f.wait(2.8)
	f.mark("nächstes Bild (Finger auf dem Knopf)")
	var was := int(f.h.puzzle["pic"])
	await button(center(v._thumbs[v._next()]), 0.3)
	await f.wait(1.3)
	print("FILM_X Finger auf Knopf wirkt: ", int(f.h.puzzle["pic"]) != was)
	f.k.books.close()
	await f.wait(1.0)


func keys() -> void:
	dot.visible = false
	f.k.player.key_mode = true
	await f.wait(0.3)
	await open()
	f.mark("nur Tasten")
	while wrong() >= 0:
		var to := wrong()
		await steer(order().find(to))
		await key(KEY_SPACE)
		await steer(to)
		await key(KEY_SPACE)
		await f.wait(0.15)
	f.mark("gelöst")
	await f.wait(2.8)
	f.mark("Leertaste: nächstes")
	await key(KEY_SPACE)
	await f.wait(1.2)
	f.mark("Esc")
	await key(KEY_ESCAPE)
	await f.wait(1.0)


func steer(slot: int) -> void:
	while v._cursor != slot:
		if v._cursor < 0:
			await key(KEY_RIGHT)
		elif v._cursor % 4 != slot % 4:
			await key(KEY_RIGHT if v._cursor % 4 < slot % 4 else KEY_LEFT)
		else:
			await key(KEY_DOWN if v._cursor < slot else KEY_UP)


func far() -> void:
	await f.wait(0.4)
	await open()
	await f.wait(0.4)
	f.mark("schließen")
	f.k.books.close()
	await f.wait(1.2)


func wild() -> void:
	f.mark("öffnen, sofort wild tippen")
	f.k._free_mouse()
	f.k.books.open_puzzle(f.h.puzzle)
	for i in 6:
		await click(Vector2(300 + i * 110, 300), 0.05)
	f.mark("neben das Brett ziehen")
	await drag(on_screen(wrong()), Vector2(60, 650), 0.4)
	await f.wait(0.5)
	f.mark("auf den Platz eines festen Teils")
	f.req("puzzle", [wrong(), order().find(wrong())])
	await f.wait(0.6)
	var good := range(12).filter(func(i): return order()[i] == i)
	await drag(on_screen(wrong()), on_screen(good[0]), 0.4)
	await click(on_screen(good[0]), 0.2)
	await f.wait(0.4)
	f.mark("ziehen, mittendrin anderes Bild")
	await go(on_screen(wrong()), 0.2)
	await press(true)
	await go(on_screen((wrong() + 5) % 12), 0.3)
	f.req("puzzle_pick", 2)
	await go(on_screen(3), 0.3)
	await press(false)
	await f.wait(0.2)
	f.mark("Bilder schnell durchklicken")
	for i in 5:
		await button(center(v._thumbs[i % 4]), 0.08)
	await f.wait(0.9)
	f.mark("schließen und sofort wieder öffnen, mit gehobenem Teil")
	await click(on_screen(wrong()), 0.2)
	f.k.books.close()
	await f.wait(0.2)
	f.k.books.open_puzzle(f.h.puzzle)
	await f.wait(0.8)
	f.k.books.close()
	await f.wait(0.9)
	f.mark("weggehen, alles von vorn")
	f.h.reset()
	f.player(Rooms.center("living") + Vector3(-2.6, 0, -0.2), Rooms.center("living") + Vector3(-1.5, 0.5, -1.3))
	await f.wait(1.2)


func peer() -> void:
	var c := Rooms.center("living")
	var k = f.k
	k._peer(7)
	k.peers[7]["pos"] = c + Vector3(-1.5, 0, -2.15)
	k.peers[7]["yaw"] = PI
	f.player(c + Vector3(-2.7, 0, -0.5), c + Vector3(-1.5, 0.75, -1.5))
	await f.wait(0.8)
	f.mark("daneben stehen")
	for i in 3:
		await other_turn()
	f.mark("selbst mitmachen")
	await open()
	var mine: int = order().find(range(12).filter(func(i): return order()[i] != i)[-1])
	await click(on_screen(mine), 0.2)
	for i in 2:
		await other_turn()
	f.mark("geht mittendrin")
	k.perform(7, "puzzle_hold", order()[wrong()])
	await f.wait(0.5)
	k._remove_peer(7)
	await f.wait(0.8)
	f.k.books.close()
	while wrong() >= 0:
		f.req("puzzle", [wrong(), order().find(wrong())])
		await f.wait(0.12)
	f.mark("gelöst, von daneben")
	await f.wait(2.4)


func other_turn() -> void:
	var to := wrong()
	var from := order().find(to)
	f.k.perform(7, "puzzle_hold", to)
	await f.wait(0.7)
	f.k.perform(7, "puzzle", [from, to, to])
	await f.wait(0.8)
