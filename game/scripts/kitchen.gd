extends Node3D
## Glossonauts Kitchen. Ziel: gemeinsam eines von sechs griechischen Rezepten zubereiten.
## Alles, was man tut, erscheint als griechischer Satz („Ανοίγω το ψυγείο“, „Κόβω την ντομάτα.“).
##
## Mehrspieler: Der Host (Lehrkraft, oder man selbst beim Alleinspielen) entscheidet alles.
## Mitspielende schicken nur Wünsche (request) und bekommen den Zustand zurück (_snapshot).
##
## Bedienung:
##   Linksklick  – Türen/Schubladen/Wasserhahn auf und zu, Zutat nehmen, schneiden (Brett), in Schüssel/Teller
##   Rechtsklick – gehaltene Zutat ablegen
##   1–6 / Tab Rezept wählen (nur Host), F winken, R von vorn (nur Host), WASD / Maus, Esc

const Ing := preload("res://scripts/ingredients.gd")
const Items := preload("res://scripts/items.gd")
const Dish := preload("res://scripts/dish.gd")
const World := preload("res://scripts/world.gd")
const PlayerScript := preload("res://scripts/player.gd")
const Net := preload("res://scripts/net.gd")
const Hud := preload("res://scripts/hud.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const SYNC_INTERVAL := 0.1
const MAX_ITEMS := 40
## Hautfarbe der Figur je Spieler-Nummer (Index in Scout.SKIN_COLORS); Kochjacke immer OUTFIT_COLORS[2]
const SKINS := [10, 1, 9, 0, 5, 7, 3, 4]
const OUTFIT := 2
const NAMES := ["Σεφ", "Γάτα", "Δελφίνι", "Λιοντάρι", "Κουκουβάγια", "Χελώνα", "Αλεπού", "Πάντα"]

var world: Node3D
var player
var net: Node
var hud: CanvasLayer
var touch: CanvasLayer
var bowl_contents: Node3D
var hover_label: Label3D
var held_label: Label3D

## uid -> {"node": RigidBody3D, "id": String, "cut": bool, "holder": int, "busy": bool, "visual": Node3D}
var items := {}
var next_uid := 1
## id -> StaticBody3D der Quelle (dorthin kommen Flaschen und Streuer nach dem Benutzen zurück)
var sources := {}
var done := {}
var recipe_i := 0
var my_id := 1
var online_role := ""        # "", "host", "client"
var room_code := ""
## Mitspielende (ohne mich): id -> {"pos", "yaw", "scout", "reach", "reach_time"}
var peers := {}
var _sync_time := 0.0
var _ping_time := 0.0
var _last_sent := ""


func _ready() -> void:
	world = World.new()
	add_child(world)
	_build_sources()
	bowl_contents = Node3D.new()
	bowl_contents.position = World.BOWL_POS
	add_child(bowl_contents)
	hover_label = World.label(self, "", Vector3.ZERO, 0.0015)
	hover_label.no_depth_test = true
	held_label = World.label(self, "", Vector3.ZERO, 0.0009)
	held_label.no_depth_test = true

	player = PlayerScript.new()
	player.position = Vector3(0, 0, 2.2)
	add_child(player)

	net = Net.new()
	add_child(net)
	net.joined.connect(_on_joined)
	net.peer_left.connect(_on_peer_left)
	net.message.connect(_on_message)
	net.failed.connect(_on_net_failed)

	hud = Hud.new()
	add_child(hud)
	hud.play_solo.connect(_start_playing)
	hud.host_room.connect(host_online)
	hud.join_room.connect(join_online)
	hud.recipe_pick.connect(func(i: int): request("recipe", i))
	touch = TouchControls.new()
	add_child(touch)
	touch.blockers = hud.touch_blockers
	player.touch = touch
	touch.interact.connect(_touch_interact)
	touch.put_down.connect(_touch_put_down)
	touch.wave.connect(func(): request("wave"))
	touch.restart.connect(func(): if online_role != "client": reset())
	touch.set_restart_visible(true)
	touch.mode_changed.connect(_on_touch_mode)
	_set_recipe(0)
	if Net.relay_url() == "":
		hud.menu_status.text = "Το παιχνίδι με την τάξη δεν είναι ακόμα έτοιμο."
	if OS.has_feature("web"):
		var code = JavaScriptBridge.eval("new URLSearchParams(location.search).get('room')||''", true)
		hud.code_edit.text = str(code).to_upper().left(6)


## Wo alles liegt. Aus jeder Quelle kann man beliebig oft nehmen.
func _build_sources() -> void:
	# Kühlschrank: oben Joghurt und Feta, auf dem Glasboden Salami, Käse und Oliven, unten der Teig
	var fz := World.FRIDGE_POS.z + 0.08
	var fx := World.FRIDGE_POS.x
	_add_source("giaourti", Vector3(fx - 0.3, 0.905, fz), 1.35, self, 2)
	_add_source("feta", Vector3(fx + 0.3, 0.905, fz), 1.3)
	_add_source("salami", Vector3(fx - 0.38, 0.543, fz), 1.2, self, 1, 0.4)
	_add_source("tyri", Vector3(fx + 0.0, 0.543, fz), 1.25)
	_add_source("elies", Vector3(fx + 0.38, 0.543, fz), 1.25)
	_add_source("zymi", Vector3(fx - 0.3, 0.285, fz), 1.4)
	# Arbeitsplatte: Brot, Öl, Essig, Salz, Pfeffer
	_add_source("psomi", Vector3(-1.0, World.COUNTER_Y, -3.35), 1.0, self, 1, -0.3)
	var spices := ["ladi", "ksidi", "alati", "piperi"]
	for i in spices.size():
		_add_source(spices[i], Vector3(1.68 + i * 0.25, World.COUNTER_Y, -3.68), 1.0)
	# Oberschränke: Teller und Schüssel links, Tomatensoße und Oregano rechts
	_add_source("piato", Vector3(-0.22, 1.6, -3.74), 1.25, self, 3)
	_add_source("bol", Vector3(0.22, 1.6, -3.74), 1.3, self, 2)
	_add_source("saltsa", Vector3(1.98, 1.6, -3.74), 1.25)
	_add_source("rigani", Vector3(2.42, 1.6, -3.74), 1.25)
	# Schubladen: Besteck
	var tools := ["maxairi", "pirouni", "koutali"]
	for i in tools.size():
		_add_source(tools[i], Vector3(0, -0.085, 0.06), 1.35, world.drawers[i], 3)
	# Kisten: Obst und Gemüse als natürliche Haufen. Bereich in der Kiste (x: vorn −/hinten +, z), Größe in m, Anzahl.
	# Größen untereinander stimmig (Wassermelone groß, Kirschen klein). Vorn nebeneinander das Kleine, hinten das Große.
	var piles := [
		[World.FRUIT_CRATE, [
			["karpouzi", Rect2(0.0, -0.33, 0.33, 0.33), 0.27, 1],
			["banana", Rect2(0.0, 0.0, 0.33, 0.33), 0.19, 4],
			["milo", Rect2(-0.33, -0.33, 0.32, 0.165), 0.085, 6],
			["portokali", Rect2(-0.33, -0.165, 0.32, 0.165), 0.085, 6],
			["fraoula", Rect2(-0.33, 0.0, 0.32, 0.165), 0.045, 14],
			["kerasi", Rect2(-0.33, 0.165, 0.32, 0.165), 0.06, 9]]],
		[World.VEG_CRATE, [
			["angouri", Rect2(0.0, -0.33, 0.33, 0.33), 0.21, 6],
			["patata", Rect2(0.0, 0.0, 0.33, 0.33), 0.085, 9],
			["ntomata", Rect2(-0.33, -0.33, 0.32, 0.165), 0.08, 7],
			["piperia", Rect2(-0.33, -0.165, 0.32, 0.165), 0.095, 5],
			["kremmydi", Rect2(-0.33, 0.0, 0.32, 0.165), 0.08, 6],
			["skordo", Rect2(-0.33, 0.165, 0.32, 0.165), 0.06, 7]]]]
	for c in piles:
		for p in c[1]:
			_add_pile(p[0], c[0], p[1], p[2], p[3])


## Eine Quelle: `copies` gleiche Dinge nebeneinander, ein gemeinsamer Klickbereich.
## Ein Haufen in der Kiste: zufällig (aber bei allen gleich) verteilt, gedreht und leicht gekippt,
## ohne Überschneidungen; was unten keinen Platz mehr hat, liegt obendrauf.
func _add_pile(id: String, crate: Vector3, area: Rect2, size: float, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var holder := Node3D.new()
	holder.position = crate
	add_child(holder)
	var k := size / float(Ing.ITEMS[id]["size"])
	var placed: Array[Rect2] = []   # belegte Grundflächen
	# lange Sachen (Gurken, Bananen) liegen längs in z, runde brauchen einen Kreis
	var long := id in ["angouri", "banana"]
	var half := Vector2(size * 0.2, size * 0.5) if long else Vector2(size * 0.46, size * 0.46)
	for n in count:
		var visual := Items.visual(id, false)
		visual.scale = Vector3.ONE * k
		var pos := Vector3.INF
		for attempt in 60:
			var x := rng.randf_range(area.position.x + half.x, area.end.x - half.x)
			var z := rng.randf_range(area.position.y + half.y, area.end.y - half.y)
			if count == 1:
				x = area.get_center().x
				z = area.get_center().y
			var foot := Rect2(x - half.x, z - half.y, half.x * 2.0, half.y * 2.0)
			var ok := true
			for q in placed:
				if q.grow(-0.004).intersects(foot):
					ok = false
					break
			if ok:
				pos = Vector3(x, 0.0, z)
				placed.append(foot)
				break
		if pos == Vector3.INF:
			# kein Platz mehr unten: obendrauf, zwischen zwei unteren
			var a1: Rect2 = placed[rng.randi() % placed.size()]
			var a2: Rect2 = placed[rng.randi() % placed.size()]
			var c := (a1.get_center() + a2.get_center()) / 2.0
			pos = Vector3(c.x, size * (0.16 if long else 0.4), c.y)
		visual.position = pos
		var yaw := (rng.randf_range(-0.12, 0.12) + PI / 2.0 if id == "angouri" else rng.randf_range(-0.2, 0.2)) if long \
			else rng.randf_range(0.0, TAU)
		var tilt := 0.0 if count == 1 else rng.randf_range(-0.25, 0.25)
		visual.rotation = Vector3(tilt, yaw, 0.0 if long else rng.randf_range(-0.2, 0.2))
		holder.add_child(visual)
	var b := Items.bounds(holder, Transform3D())
	var body := World.solid(self, Vector3(area.size.x, maxf(b.size.y, 0.1), area.size.y),
		crate + Vector3(area.get_center().x, maxf(b.size.y, 0.1) / 2.0, area.get_center().y), "source", 2)
	sources[id] = body
	body.set_meta("id", id)
	body.set_meta("label", Ing.ITEMS[id]["gr"])


## fit: Grundfläche (x, z), in die alles passen muss (Fächer der Kisten); dann wird kleiner skaliert und mittig gesetzt.
func _add_source(id: String, pos: Vector3, scl: float, parent: Node3D = self, copies := 1, yaw := 0.0, fit := Vector2.ZERO) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.scale = Vector3.ONE * scl
	holder.rotation.y = yaw
	parent.add_child(holder)
	var step: float = Ing.ITEMS[id]["size"] * (0.8 if copies > 2 else 0.6)
	for i in copies:
		var visual := Items.visual(id, false)
		var off := (i - (copies - 1) / 2.0) * step
		if fit != Vector2.ZERO:
			# nebeneinander im Fach, leicht verdreht wie hineingelegt
			# 2 × 2 dicht nebeneinander, leicht verdreht wie hineingelegt
			var w := Items.bounds(visual, Transform3D()).size
			var d := maxf(w.x, w.z) * 0.95
			visual.position = Vector3(((i % 2) - 0.5) * d * 1.1 + (i / 2) * d * 0.12, 0, ((i / 2) - 0.5) * d) if copies > 1 else Vector3.ZERO
			visual.rotation.y = 0.5 + 1.3 * i
		elif id in ["piato", "bol"]:
			visual.position = Vector3(0, i * 0.022, 0)   # gestapelt
		elif copies > 2:
			visual.position = Vector3(off, 0, 0)
			visual.rotation.y = PI / 2.0
		else:
			visual.position = Vector3(off * 0.9, 0, -off * 0.5)
			visual.rotation.y = 0.6 * i
		holder.add_child(visual)
	if fit != Vector2.ZERO:
		var inner := Items.bounds(holder, holder.transform.affine_inverse())
		var k := minf(scl, minf(fit.x / inner.size.x, fit.y / inner.size.z))
		holder.scale = Vector3.ONE * k
		var c := inner.get_center()
		holder.position = pos - Vector3(c.x * k, inner.position.y * k, c.z * k)
	var b := Items.bounds(holder, Transform3D())
	var size := b.size.max(Vector3.ONE * 0.14)
	var body := World.solid(parent, size, b.get_center(), "source", 2)
	sources[id] = body
	body.set_meta("id", id)
	body.set_meta("label", Ing.ITEMS[id]["gr"])


# ---------------------------------------------------------------- Menü und Verbindung

func _start_playing() -> void:
	hud.menu.visible = false
	touch.set_restart_visible(online_role != "client")
	# Touch-Knöpfe nur, wenn zuletzt der Bildschirm berührt wurde. Geräte mit Touchscreen und
	# Tastatur (ROG Ally, Laptops) werden sonst wie ein Computer bedient.
	touch.enabled = TouchControls.is_touch_device()
	touch.shown = touch.enabled and touch.last_was_touch
	_on_touch_mode(touch.active())


## Wechsel zwischen Touch und Tastatur/Maus/Gamepad.
func _on_touch_mode(on: bool) -> void:
	hud.set_touch_mode(on)
	if on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not hud.menu.visible:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func host_online() -> void:
	room_code = ""
	for i in 6:
		room_code += CODE_CHARS[randi() % CODE_CHARS.length()]
	online_role = "host"
	hud.menu_status.text = "Σύνδεση…"
	net.open(room_code, true)


func join_online(code: String) -> void:
	if code.length() != 6:
		hud.menu_status.text = "Ο κωδικός έχει 6 χαρακτήρες."
		return
	room_code = code
	online_role = "client"
	hud.menu_status.text = "Σύνδεση…"
	net.open(code, false)


func _on_joined(id: int) -> void:
	my_id = id
	if online_role == "client":
		_clear_items()
		player.position = Vector3(-1.5 + 0.5 * (id % 7), 0, 2.4)
		net.send({"hello": true}, 1)
	player.set_look(Scout.SKIN_COLORS[SKINS[(id - 1) % SKINS.size()]], Scout.OUTFIT_COLORS[OUTFIT])
	hud.set_host(online_role != "client")
	hud.menu_status.text = ""
	hud.show_room(room_code, peers.size() + 1)
	_start_playing()


func _on_net_failed(reason: String) -> void:
	var text: String = {"no room": "Δεν υπάρχει τάξη με αυτόν τον κωδικό.", "full": "Η τάξη είναι γεμάτη.",
		"host left": "Ο εκπαιδευτικός έφυγε από την τάξη.",
		"no relay": "Το παιχνίδι με την τάξη δεν είναι ακόμα έτοιμο."}.get(reason, "Η σύνδεση χάθηκε.")
	for id in peers.keys():
		_remove_peer(id)
	if online_role == "client":
		_clear_items()
	online_role = ""
	my_id = 1
	hud.show_room("", 0)
	hud.set_host(true)
	hud.menu_status.text = text
	hud.menu.visible = true
	touch.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_peer_left(id: int) -> void:
	_drop_items_of(id)
	_remove_peer(id)
	hud.show_room(room_code, peers.size() + 1)


func _on_message(from: int, data: Dictionary) -> void:
	if online_role == "host":
		if data.has("hello"):
			_peer(from)
			_last_sent = ""
			hud.show_room(room_code, peers.size() + 1)
		elif data.has("pose") and peers.has(from):
			var p = data["pose"]
			if p is Array and p.size() == 4:
				var pos := Vector3(clampf(float(p[0]), -4, 4), clampf(float(p[1]), 0, 1), clampf(float(p[2]), -4, 4))
				peers[from]["pos"] = pos
				peers[from]["yaw"] = float(p[3])
		elif data.has("a") and peers.has(from):
			perform(from, str(data["a"]), data.get("v"))
	elif online_role == "client" and from == 1:
		if data.has("s"):
			_apply_snapshot(data["s"])
		elif data.has("say") and data["say"] is Array and data["say"].size() == 2:
			hud.say(str(data["say"][0]), str(data["say"][1]))
		elif data.has("reach"):
			_show_reach(int(data["reach"][0]), _vec(data["reach"], 1))
		elif data.has("party"):
			_confetti()
		elif data.has("fx") and data["fx"] is Array and data["fx"].size() == 4:
			_pour_fx(str(data["fx"][0]), _vec(data["fx"], 1))


# ---------------------------------------------------------------- Eingabe

func _unhandled_input(event: InputEvent) -> void:
	if hud.menu.visible:
		return
	var pad := event as InputEventJoypadButton
	if pad != null and pad.pressed:
		match pad.button_index:
			JOY_BUTTON_A:
				_touch_interact()
			JOY_BUTTON_B:
				_touch_put_down()
			JOY_BUTTON_X:
				request("wave")
			JOY_BUTTON_RIGHT_SHOULDER:
				request("recipe", (recipe_i + 1) % Ing.RECIPES.size())
			JOY_BUTTON_LEFT_SHOULDER:
				request("recipe", (recipe_i + Ing.RECIPES.size() - 1) % Ing.RECIPES.size())
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_R and online_role != "client":
			reset()
		elif key.physical_keycode == KEY_F:
			request("wave")
		elif key.physical_keycode == KEY_TAB:
			request("recipe", (recipe_i + 1) % Ing.RECIPES.size())
		elif key.physical_keycode >= KEY_1 and key.physical_keycode < KEY_1 + Ing.RECIPES.size():
			request("recipe", key.physical_keycode - KEY_1)
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	# Aus Berührungen nachgebildete Klicks erledigt die Touch-Steuerung
	if mb.device == InputEvent.DEVICE_ID_EMULATION or touch.active():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var hit: Dictionary = player.look_hit()
	if hit.is_empty():
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		_interact(hit)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		if str(hit.collider.get_meta("kind", "")) == "bowl":
			request("bowl")
		else:
			player.reach(hit.position)
			request("place", [hit.position.x, hit.position.y, hit.position.z])


## Touch: Tippen = Linksklick auf das, was in der Bildschirmmitte anvisiert ist.
func _touch_interact() -> void:
	if hud.menu.visible:
		return
	var hit: Dictionary = player.look_hit()
	if not hit.is_empty():
		_interact(hit)


func _touch_put_down() -> void:
	if hud.menu.visible:
		return
	var hit: Dictionary = player.look_hit()
	if hit.is_empty():
		return
	if str(hit.collider.get_meta("kind", "")) == "bowl":
		request("bowl")
	else:
		player.reach(hit.position)
		request("place", [hit.position.x, hit.position.y, hit.position.z])


func _interact(hit: Dictionary) -> void:
	var body: Object = hit.collider
	var kind := str(body.get_meta("kind", ""))
	if kind in ["door", "source", "loose", "cutboard", "bowl"]:
		player.reach(hit.position)
	match kind:
		"door":
			request("door", body.get_meta("door"))
		"source":
			request("take", body.get_meta("id"))
		"loose":
			request("pick", body.get_meta("uid"))
		"cutboard":
			request("cut")
		"bowl":
			request("bowl")


## Mein Wunsch: Als Mitspieler an den Host schicken, sonst selbst ausführen.
func request(action: String, value: Variant = null) -> void:
	if online_role == "client":
		net.send({"a": action, "v": value}, 1)
	else:
		perform(my_id, action, value)


# ---------------------------------------------------------------- Aktionen (nur Host)

func perform(who: int, action: String, value: Variant) -> void:
	var uid := held_by(who)
	match action:
		"door":
			if typeof(value) in [TYPE_INT, TYPE_FLOAT] and int(value) >= 0 and int(value) < world.doors.size():
				var i := int(value)
				world.set_door(i, not world.doors[i]["is_open"])
				var node: Node3D = world.doors[i]["nodes"][0]["node"]
				_reach_fx(who, node.global_position)
				_tell(who, world.phrase(i))
		"recipe":
			# Nur wer die Küche leitet (Host bzw. beim Alleinspielen man selbst), wählt das Rezept
			if who == my_id and typeof(value) in [TYPE_INT, TYPE_FLOAT] and int(value) >= 0 and int(value) < Ing.RECIPES.size():
				_set_recipe(int(value))
				_tell(0, recipe()["name"], "Νέα συνταγή!")
		"take":
			_take(who, str(value))
		"pick":
			var other := int(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else 0
			if uid:
				_tell(who, "Κρατάς ήδη κάτι.", "Άφησέ το πρώτα.")
			elif items.has(other) and items[other]["holder"] == 0 and not items[other]["busy"]:
				_reach_fx(who, items[other]["node"].global_position)
				_hold(who, other)
				_tell(who, "Παίρνω %s." % Ing.ITEMS[items[other]["id"]]["acc"])
		"place":
			if value is Array and value.size() == 3:
				_place(who, uid, _vec(value, 0))
		"cut":
			_cut(who, uid)
		"bowl":
			_to_bowl(who, uid)
		"wave":
			_reach_fx(who, _player_pos(who) + Vector3(0, 1.9, 0))


func recipe() -> Dictionary:
	return Ing.RECIPES[recipe_i]


func _set_recipe(i: int) -> void:
	recipe_i = i
	done.clear()
	world.set_dish(recipe()["dish"])
	hud.set_recipe(i, recipe())
	_refresh_bowl()


func held_by(who: int) -> int:
	for uid in items:
		if items[uid]["holder"] == who:
			return uid
	return 0


func _take(who: int, id: String) -> void:
	if not Ing.ITEMS.has(id):
		return
	if held_by(who):
		_tell(who, "Κρατάς ήδη κάτι.", "Άφησέ το πρώτα.")
		return
	if items.size() >= MAX_ITEMS:
		# ältestes liegengebliebenes Ding wegräumen
		for uid in items.keys():
			if items[uid]["holder"] == 0 and not items[uid]["busy"]:
				_remove_item(uid)
				break
	var uid := next_uid
	next_uid += 1
	_create_item(uid, id, false)
	items[uid]["node"].global_position = _hand_anchor(who)
	_hold(who, uid)
	_tell(who, "Παίρνω %s." % Ing.ITEMS[id]["acc"])


func _hold(who: int, uid: int) -> void:
	var it: Dictionary = items[uid]
	it["holder"] = who
	_set_loose(it, false)
	# was darauf lag, rutscht nach unten
	for other in items:
		if items[other].get("on", 0) == uid and items[other]["holder"] == 0 and not items[other]["busy"]:
			_settle(other, items[other]["node"].global_position)


func _place(who: int, uid: int, point: Vector3) -> void:
	if not uid:
		_tell(who, "Δεν κρατάς τίποτα.")
		return
	var it: Dictionary = items[uid]
	if it["busy"] or not point.is_finite() or absf(point.x) > 4.1 or absf(point.z) > 4.1 \
			or point.distance_to(_player_pos(who) + Vector3(0, 1.4, 0)) > 3.6:
		return
	var node: RigidBody3D = it["node"]
	node.global_position = _hand_anchor(who) - Vector3(0, it["h"] * 0.5, 0)
	it["busy"] = true
	_reach_fx(who, point)
	_tell(who, "Αφήνω %s." % Ing.ITEMS[it["id"]]["acc"])
	var rest := _rest_point(uid, _player_pos(who) + Vector3(0, 1.6, 0), point)
	_set_down(uid, rest, 0.4, 0.1)


## Wo ein Ding liegen bleibt, wenn man es bei `point` ablegt: auf der Fläche darunter, nicht in Wänden.
## Kein Physik-Fallen: das Ding wird sanft hingesetzt und liegt dann still (ruckelt nicht, fällt nirgends hinein).
func _rest_point(uid: int, eye: Vector3, point: Vector3) -> Dictionary:
	var it: Dictionary = items[uid]
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [(it["node"] as RigidBody3D).get_rid()]
	var half := maxf(it.get("w", 0.08), 0.04) * 0.5
	var start := point + Vector3(0, 0.03, 0)
	# Woran trifft der Blick? Senkrechte Flächen (Wand, Schrankseite): ein Stück davor absetzen
	var q := PhysicsRayQueryParameters3D.create(eye, point + (point - eye).normalized() * 0.05, 1 | 2 | 4 | 8, exclude)
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and hit.normal.y < 0.7:
		var n: Vector3 = hit.normal
		n.y = 0.0
		start = hit.position + n.normalized() * (half + 0.015) + Vector3(0, 0.03, 0)
	# senkrecht nach unten auf die nächste Fläche (Wände, Möbel, andere Dinge; keine Türen)
	q = PhysicsRayQueryParameters3D.create(start, start + Vector3(0, -4.0, 0), 1 | 2, exclude)
	q.hit_from_inside = true
	hit = space.intersect_ray(q)
	if not hit.is_empty() and hit.normal == Vector3.ZERO:
		# Start steckt in etwas: von oben auf dessen Oberseite
		q.from = start + Vector3(0, 1.2, 0)
		q.hit_from_inside = false
		hit = space.intersect_ray(q)
	var pos := Vector3(start.x, 0.0, start.z)
	var on := 0
	if not hit.is_empty():
		pos = hit.position
		on = int(hit.collider.get_meta("uid", 0)) if str(hit.collider.get_meta("kind", "")) == "loose" else 0
	pos.x = clampf(pos.x, -3.9, 3.9)
	pos.z = clampf(pos.z, -3.9, 3.9)
	return {"pos": pos, "on": on}


## Sanft absetzen (Bogen, am Ende ein kleines Nachfedern), danach liegt das Ding still.
func _set_down(uid: int, rest: Dictionary, seconds: float, height: float) -> void:
	var it: Dictionary = items[uid]
	var node: RigidBody3D = it["node"]
	it["busy"] = true
	it["on"] = rest["on"]
	var from := node.global_position
	var target: Vector3 = rest["pos"]
	var q0 := node.global_basis.get_rotation_quaternion()
	var q1 := Quaternion(Vector3.UP, node.global_rotation.y)
	var tw := node.create_tween()
	tw.tween_method(func(t: float):
		node.global_position = from.lerp(target, t) + Vector3(0, sin(t * PI) * height, 0)
		node.quaternion = q0.slerp(q1, t), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		node.global_position = target
		it["holder"] = 0
		it["busy"] = false
		_set_loose(it, true)
		_squash(it))


## Kleines Nachfedern beim Aufsetzen (nur das Aussehen, nicht der Klickbereich).
func _squash(it: Dictionary) -> void:
	var v: Node3D = it["visual"]
	if not is_instance_valid(v):
		return
	var tw := v.create_tween()
	tw.tween_property(v, "scale", Vector3(1.07, 0.9, 1.07), 0.07).set_trans(Tween.TRANS_SINE)
	tw.tween_property(v, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Nach unten nachrutschen, wenn das, worauf etwas lag, weggenommen wurde.
func _settle(uid: int, from: Vector3) -> void:
	var rest := _rest_point(uid, from + Vector3(0, 0.5, 0), from + Vector3(0, 0.02, 0))
	if absf(rest["pos"].y - from.y) > 0.005:
		_set_down(uid, rest, 0.25, 0.0)


func _cut(who: int, uid: int) -> void:
	if not uid:
		_tell(who, "Πρώτα πάρε ένα υλικό.")
		return
	var it: Dictionary = items[uid]
	var d: Dictionary = Ing.ITEMS[it["id"]]
	if it["busy"]:
		return
	if not Ing.needs_cut(it["id"]):
		_tell(who, "Αυτό δεν το κόβουμε.")
		return
	if it["cut"]:
		_tell(who, "Είναι ήδη %s!" % Ing.cut_word(it["id"]))
		return
	_tell(who, "Κόβω %s." % d["acc"])
	var node: RigidBody3D = it["node"]
	node.global_position = _hand_anchor(who)
	node.global_rotation = Vector3.ZERO
	it["busy"] = true
	_reach_fx(who, World.BOARD_POS)
	var tw := node.create_tween()
	_arc(tw, node, node.global_position, World.BOARD_POS, 0.35, 0.15)
	for i in 3:
		tw.tween_callback(_chop)
		tw.tween_callback(_reach_fx.bind(who, World.BOARD_POS + Vector3(0, 0.12, 0)))
		tw.tween_interval(0.3)
	tw.tween_callback(func():
		_set_cut(it, true)
		it["busy"] = false
		var dish: Dictionary = Ing.DISH[recipe()["dish"]]
		var wanted: bool = recipe()["items"].has(it["id"]) and not done.has(it["id"])
		_tell(who, "Μπράβο!", ("Βάλε %s %s." % [d["acc"], dish["in"]]) if wanted else ""))


func _chop() -> void:
	var knife: Node3D = world.knife
	var rest := Vector3(0.5, World.COUNTER_Y + 0.025, -3.3)
	var tw := knife.create_tween()
	tw.tween_property(knife, "position", World.BOARD_POS + Vector3(0.04, 0.2, 0), 0.12)
	tw.tween_property(knife, "position", World.BOARD_POS + Vector3(0.04, 0.03, 0), 0.08)
	tw.tween_property(knife, "position", rest, 0.1)


func _to_bowl(who: int, uid: int) -> void:
	if not uid:
		_tell(who, "Πρώτα πάρε ένα υλικό.")
		return
	var it: Dictionary = items[uid]
	if it["busy"]:
		return
	var id: String = it["id"]
	var d: Dictionary = Ing.ITEMS[id]
	var rec := recipe()
	var items_needed: Array = rec["items"]
	if not items_needed.has(id):
		_tell(who, "%s δεν είναι στη συνταγή." % _cap(d["gr"]), rec["name"])
		return
	if done.has(id) or _on_the_way(id):
		_tell(who, "Αυτό το έχουμε ήδη!")
		return
	if Ing.needs_cut(id) and not it["cut"]:
		_tell(who, "Πρώτα κόψε %s!" % d["acc"], "Πήγαινε στη σανίδα κοπής.")
		return
	_tell(who, "Βάζω %s %s." % [d["acc"], Ing.DISH[rec["dish"]]["in"]])
	var node: RigidBody3D = it["node"]
	node.global_position = _hand_anchor(who) - Vector3(0, it.get("h", 0.1) * 0.5, 0)
	it["busy"] = true
	it["to_bowl"] = true
	_reach_fx(who, World.BOWL_POS + Vector3(0, 0.2, 0))
	if Ing.style(id) != "":
		_pour(who, uid, id)
		return
	var tw := node.create_tween()
	_arc(tw, node, node.global_position, World.BOWL_POS + Vector3(0, 0.03, 0), 0.5, 0.3)
	# Im Gefäß wird das Ding zu den Stücken des Gerichts (dish.gd)
	tw.tween_callback(func():
		_remove_item(uid)
		_added(who, id))


## Flasche, Streuer oder Glas: über das Gefäß halten, kippen und gießen bzw. schütteln, dann zurückstellen.
func _pour(who: int, uid: int, id: String) -> void:
	var it: Dictionary = items[uid]
	var node: RigidBody3D = it["node"]
	var style := Ing.style(id)
	var h: float = it.get("h", 0.15)
	# Die Hand lässt los (man kann schon das Nächste nehmen), die Flasche erledigt den Rest.
	it["holder"] = 0
	var above := World.BOWL_POS + Vector3(0.08, 0.1 + h * 0.5, 0.0)
	var tilt: float = {"pour": 2.0, "shake": 2.7, "scoop": 2.3}[style]
	var tw := node.create_tween()
	_arc(tw, node, node.global_position, above, 0.45, 0.12)
	tw.tween_property(node, "rotation", Vector3(0, 0, tilt), 0.3).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func(): _pour_fx_all(id, node, h))
	if style == "pour":
		tw.tween_interval(0.9)
	else:
		for i in 4:
			tw.tween_property(node, "global_position:y", above.y + 0.05, 0.11)
			tw.tween_property(node, "global_position:y", above.y, 0.11)
	tw.tween_callback(func(): _added(who, id))
	tw.tween_property(node, "rotation", Vector3.ZERO, 0.25).set_trans(Tween.TRANS_SINE)
	var home: Vector3 = above
	if sources.has(id):
		home = (sources[id] as Node3D).global_position - Vector3(0, h * 0.5, 0)
	tw.tween_method(func(t: float):
		node.global_position = above.lerp(home, t) + Vector3(0, sin(t * PI) * 0.25, 0), 0.0, 1.0, 0.55) \
		.set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func():
		if items.has(uid):
			_remove_item(uid))


## Gießen/Streuen sichtbar machen – hier und bei allen Mitspielenden.
func _pour_fx_all(id: String, node: Node3D, h: float) -> void:
	var spout := node.global_transform * Vector3(0, h, 0)
	_pour_fx(id, spout)
	if online_role == "host":
		net.send({"fx": [id, spout.x, spout.y, spout.z]})


## Strahl bzw. Krümel aus der Öffnung nach unten.
func _pour_fx(id: String, at: Vector3) -> void:
	if not Ing.ITEMS.has(id):
		return
	var style := Ing.style(id)
	var color: Color = {"ladi": Color(0.92, 0.75, 0.15), "ksidi": Color(0.45, 0.08, 0.12), "saltsa": Color(0.72, 0.12, 0.07),
		"alati": Color(0.98, 0.98, 0.98), "piperi": Color(0.12, 0.1, 0.09), "rigani": Color(0.27, 0.45, 0.16),
		"giaourti": Color(0.98, 0.98, 0.96), "elies": Items.OLIVE}.get(id, Color.WHITE)
	var p := CPUParticles3D.new()
	var m: PrimitiveMesh
	if style == "shake":
		var b := BoxMesh.new()
		b.size = Vector3.ONE * 0.006
		m = b
		p.amount = 60
		p.spread = 14.0
		p.lifetime = 0.35
	else:
		var sp := SphereMesh.new()
		var big := id in ["elies", "giaourti"]
		sp.radius = 0.012 if big else 0.007
		sp.height = sp.radius * (2.6 if id == "elies" else 2.0)
		sp.radial_segments = 8
		sp.rings = 4
		m = sp
		p.amount = 8 if big else 70
		p.spread = 6.0 if big else 2.0
		p.lifetime = 0.3
	var mat := Items.mat(color)
	mat.roughness = 0.3 if style == "pour" else 0.8
	m.material = mat
	p.mesh = m
	p.direction = Vector3.DOWN
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.6
	p.gravity = Vector3(0, -9.0, 0)
	p.local_coords = false
	p.position = at
	add_child(p)
	p.emitting = true
	get_tree().create_timer(0.85).timeout.connect(func():
		if is_instance_valid(p):
			p.emitting = false
			get_tree().create_timer(0.6).timeout.connect(p.queue_free))


## Zutat ist im Gericht angekommen.
func _added(who: int, id: String) -> void:
	# Rezept könnte inzwischen gewechselt haben
	if not recipe()["items"].has(id) or done.has(id):
		return
	done[id] = true
	_refresh_bowl()
	var left: int = recipe()["items"].size() - done.size()
	if left == 0:
		_tell(0, recipe()["done"], "Καλή όρεξη!")
		_confetti()
		if online_role == "host":
			net.send({"party": true})
	else:
		_tell(who, "Μπράβο! %s" % _cap(Ing.ITEMS[id]["gr"]), ("Λείπει ακόμα 1." if left == 1 else "Λείπουν ακόμα %d." % left))


func _on_the_way(id: String) -> bool:
	for uid in items:
		if items[uid]["id"] == id and items[uid].get("to_bowl", false):
			return true
	return false


## Bewegung in einem Bogen, wie von einer Hand getragen.
func _arc(tw: Tween, node: Node3D, from: Vector3, to: Vector3, seconds: float, height: float) -> void:
	tw.tween_method(func(t: float):
		node.global_position = from.lerp(to, t) + Vector3(0, sin(t * PI) * height, 0), 0.0, 1.0, seconds) \
		.set_trans(Tween.TRANS_SINE)


func _cap(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


func reset() -> void:
	_clear_items()
	done.clear()
	_refresh_bowl()
	for i in world.doors.size():
		world.set_door(i, false)


func _drop_items_of(who: int) -> void:
	var uid := held_by(who)
	if uid:
		var it: Dictionary = items[uid]
		if not it["busy"]:
			var at: Vector3 = it["node"].global_position
			_set_down(uid, _rest_point(uid, at + Vector3(0, 0.5, 0), at), 0.35, 0.0)
		else:
			it["holder"] = 0


## Griechische Meldung unten auf dem Bildschirm: Hauptsatz und (kleiner) zweite Zeile. who = 0: an alle.
func _tell(who: int, text: String, sub := "") -> void:
	if who == my_id or who == 0:
		hud.say(text, sub)
	if online_role == "host" and who != my_id:
		net.send({"say": [text, sub]}, who)


func _reach_fx(who: int, point: Vector3) -> void:
	_show_reach(who, point)
	if online_role == "host":
		net.send({"reach": [who, point.x, point.y, point.z]})


func _show_reach(who: int, point: Vector3) -> void:
	if who == my_id:
		player.reach(point, 0.35)
	elif peers.has(who):
		peers[who]["reach"] = point
		peers[who]["reach_time"] = 0.5


# ---------------------------------------------------------------- Dinge

func _create_item(uid: int, id: String, cut: bool) -> void:
	var body := RigidBody3D.new()
	body.mass = 0.2
	body.collision_layer = 0
	body.collision_mask = 3
	body.continuous_cd = true
	body.linear_damp = 0.3
	body.angular_damp = 2.0
	body.freeze = true
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	var material := PhysicsMaterial.new()
	material.friction = 0.9
	material.bounce = 0.15
	body.physics_material_override = material
	body.set_meta("kind", "loose")
	body.set_meta("uid", uid)
	body.set_meta("label", Ing.ITEMS[id]["gr"])
	var visual := Items.visual(id, cut)
	body.add_child(visual)
	var size := Items.bounds(visual, Transform3D()).size.max(Vector3.ONE * 0.07)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position.y = size.y / 2.0
	body.add_child(cs)
	add_child(body)
	items[uid] = {"node": body, "id": id, "cut": cut, "holder": 0, "busy": false, "visual": visual, "h": size.y,
		"w": maxf(size.x, size.z), "on": 0, "grab": 1.0, "was_held": false}


func _set_cut(it: Dictionary, cut: bool) -> void:
	it["cut"] = cut
	it["visual"].queue_free()
	it["visual"] = Items.visual(it["id"], cut)
	it["node"].add_child(it["visual"])


## Liegt das Ding frei herum (anklickbar)? Es bleibt immer eingefroren: keine Physik, kein Zittern.
func _set_loose(it: Dictionary, loose: bool) -> void:
	var node: RigidBody3D = it["node"]
	node.freeze = true
	node.collision_layer = 2 if loose else 0


func _remove_item(uid: int) -> void:
	items[uid]["node"].queue_free()
	items.erase(uid)


func _clear_items() -> void:
	for uid in items.keys():
		_remove_item(uid)


func _refresh_bowl() -> void:
	for child in bowl_contents.get_children():
		bowl_contents.remove_child(child)
		child.queue_free()
	var rec := recipe()
	var on_plate: bool = rec["dish"] == "plate"
	bowl_contents.position = World.BOWL_POS + Vector3(0, -0.037 if on_plate else -0.03, 0)
	bowl_contents.add_child(Dish.build(rec, done, done.size() == rec["items"].size()))
	hud.refresh(done)


func _confetti() -> void:
	hud.celebrate(recipe()["done"], "Καλή όρεξη!", str(recipe().get("key", "")))
	for color in [Color(0.9, 0.2, 0.2), Color(0.1, 0.45, 0.85), Color(1.0, 0.8, 0.1), Color(0.2, 0.7, 0.3)]:
		var p := CPUParticles3D.new()
		var quad := BoxMesh.new()
		quad.size = Vector3(0.03, 0.03, 0.005)
		quad.material = Items.mat(color)
		p.mesh = quad
		p.amount = 40
		p.lifetime = 2.5
		p.one_shot = true
		p.explosiveness = 0.9
		p.direction = Vector3.UP
		p.spread = 45.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.0
		p.gravity = Vector3(0, -3.0, 0)
		p.position = World.BOWL_POS + Vector3(0, 0.2, 0)
		p.finished.connect(p.queue_free)
		add_child(p)
		p.emitting = true


# ---------------------------------------------------------------- Mitspielende

func _peer(id: int) -> Dictionary:
	if not peers.has(id):
		var i := (id - 1) % SKINS.size()
		var scout := Scout.new({"hat": 1, "outfit": OUTFIT, "pants": [1, 6, 4, 0][id % 4], "sash": 7 if id == 1 else (id * 5) % 12,
			"scarf": 2, "skin": SKINS[i], "extra": 1 if id == 1 else 0, "face": id % 3})
		add_child(scout)
		var name_tag := World.label(scout, NAMES[i], Vector3(0, 2.05, 0), 0.0022)
		name_tag.name = "NameTag"
		peers[id] = {"pos": Vector3(0, 0, 2.2), "yaw": 0.0, "scout": scout, "reach": Vector3.ZERO, "reach_time": 0.0}
		scout.position = peers[id]["pos"]
	return peers[id]


func _remove_peer(id: int) -> void:
	if peers.has(id):
		peers[id]["scout"].queue_free()
		peers.erase(id)


func _player_pos(who: int) -> Vector3:
	if who == my_id or not peers.has(who):
		return player.global_position
	return peers[who]["pos"]


## Wo die rechte Hand eines Spielers gerade ist.
func _hand_anchor(who: int) -> Vector3:
	if who == my_id or not peers.has(who):
		return player.grip_point()
	var scout: Scout = peers[who]["scout"]
	return (scout._arms[1][2] as Node3D).global_position + Vector3(0, -0.1, 0)


func _process(delta: float) -> void:
	player.controls_enabled = not hud.menu.visible
	for id in peers:
		var p: Dictionary = peers[id]
		var scout: Scout = p["scout"]
		var before := scout.position
		scout.position = before.lerp(p["pos"], 1.0 - exp(-10.0 * delta))
		scout.rotation.y = lerp_angle(scout.rotation.y, p["yaw"], 1.0 - exp(-10.0 * delta))
		scout.speed = before.distance_to(scout.position) / maxf(delta, 0.001)
		p["reach_time"] -= delta
		if p["reach_time"] > 0.0:
			scout.hand_goal[1] = {"pos": p["reach"], "w": 1.0}
		elif held_by(id):
			scout.hand_goal[1] = {"pos": scout.to_global(Vector3(0.2, 0.95, -0.4)), "w": 1.0}
		else:
			scout.hand_goal[1] = {}

	held_label.visible = false
	player.holding = held_by(my_id) != 0
	var my_held := ""
	for uid in items:
		var it: Dictionary = items[uid]
		var held: bool = it["holder"] != 0 and not it["busy"]
		if held and not it["was_held"]:
			# gerade aufgehoben: sanft in die Hand statt springen
			it["grab"] = 0.0
			it["grab_from"] = it["node"].global_transform
		it["was_held"] = held
		if held:
			var node: RigidBody3D = it["node"]
			# Mitte des Dings in der Hand, nicht seine Unterseite
			var goal := Transform3D(Basis(Vector3.UP, _yaw_of(it["holder"])),
				_hand_anchor(it["holder"]) - Vector3(0, it.get("h", 0.1) * 0.5, 0))
			if it["grab"] < 1.0:
				it["grab"] = minf(it["grab"] + delta / 0.22, 1.0)
				var from: Transform3D = it["grab_from"]
				var k := ease(it["grab"], -2.0)
				goal = Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), k)),
					from.origin.lerp(goal.origin, k) + Vector3(0, sin(k * PI) * 0.05, 0))
			node.global_transform = goal
			if it["holder"] == my_id:
				my_held = it["id"]

	hud.set_held(my_held, Ing.ITEMS[my_held]["gr"] if my_held != "" else "")
	_sync(delta)


func _yaw_of(who: int) -> float:
	return peers[who]["yaw"] if peers.has(who) and who != my_id else player.rotation.y


## Nur das angeschaute Ding zeigt sein Wort (nur Griechisch).
func _physics_process(_delta: float) -> void:
	var hit: Dictionary = player.look_hit()
	var word := ""
	# Schüssel/Teller haben schon ein festes Schild darüber
	if not hit.is_empty() and str(hit.collider.get_meta("kind", "")) != "bowl":
		word = str(hit.collider.get_meta("label", ""))
	hover_label.visible = word != ""
	hud.set_aim(not hit.is_empty() and str(hit.collider.get_meta("kind", "")) in ["door", "source", "loose", "cutboard", "bowl"])
	if word != "":
		hover_label.text = word
		hover_label.position = hit.position + Vector3(0, 0.14, 0)


# ---------------------------------------------------------------- Abgleich

func _sync(delta: float) -> void:
	if not net.online():
		return
	_ping_time += delta
	_sync_time += delta
	if _sync_time < SYNC_INTERVAL:
		return
	_sync_time = 0.0
	# Gesendet wird nur, wenn sich etwas geändert hat (schont das Gratis-Kontingent)
	var data: Dictionary
	if online_role == "host":
		data = {"s": _snapshot()}
	else:
		data = {"pose": [_r(player.position.x), _r(player.position.y), _r(player.position.z), _r(player.rotation.y)]}
	var text := JSON.stringify(data)
	if text != _last_sent or _ping_time > 25.0:
		if online_role == "client" or not peers.is_empty():
			net.send(data, 1 if online_role == "client" else 0)
			_last_sent = text
			_ping_time = 0.0


func _r(v: float) -> float:
	return snappedf(v, 0.01)


func _snapshot() -> Dictionary:
	var list := []
	for uid in items:
		var it: Dictionary = items[uid]
		var node: Node3D = it["node"]
		var held: bool = it["holder"] != 0 and not it["busy"]
		var pos := Vector3.ZERO if held else node.global_position
		var rot := Vector3.ZERO if held else node.global_rotation
		list.append([uid, it["id"], it["cut"], it["holder"], it["busy"], _r(pos.x), _r(pos.y), _r(pos.z), _r(rot.x), _r(rot.y), _r(rot.z)])
	var people := [[my_id, _r(player.position.x), _r(player.position.y), _r(player.position.z), _r(player.rotation.y)]]
	for id in peers:
		var p: Dictionary = peers[id]
		people.append([id, _r(p["pos"].x), _r(p["pos"].y), _r(p["pos"].z), _r(p["yaw"])])
	return {"d": world.doors.map(func(d): return d["is_open"]), "i": list, "done": done.keys(), "p": people, "r": recipe_i}


func _apply_snapshot(s: Dictionary) -> void:
	var r := int(s.get("r", 0))
	if r != recipe_i and r >= 0 and r < Ing.RECIPES.size():
		_set_recipe(r)
	for i in mini(s["d"].size(), world.doors.size()):
		if world.doors[i]["is_open"] != s["d"][i]:
			world.set_door(i, s["d"][i])
	var seen := {}
	for e in s["i"]:
		var uid := int(e[0])
		seen[uid] = true
		var is_new := not items.has(uid)
		if is_new:
			_create_item(uid, str(e[1]), bool(e[2]))
		var it: Dictionary = items[uid]
		if it["cut"] != bool(e[2]):
			_set_cut(it, bool(e[2]))
		it["holder"] = int(e[3])
		it["busy"] = bool(e[4])
		it["node"].collision_layer = 2 if it["holder"] == 0 and not it["busy"] else 0
		if it["holder"] == 0 or it["busy"]:
			var pos := _vec(e, 5)
			var rot := _vec(e, 8)
			var node: Node3D = it["node"]
			if is_new:
				node.global_position = pos
				node.global_rotation = rot
			else:
				var tw := node.create_tween().set_parallel()
				tw.tween_property(node, "global_position", pos, SYNC_INTERVAL)
				node.global_rotation = rot
	for uid in items.keys():
		if not seen.has(uid):
			_remove_item(uid)
	var present := {}
	for e in s["p"]:
		var id := int(e[0])
		if id != my_id:
			present[id] = true
			var p := _peer(id)
			p["pos"] = _vec(e, 1)
			p["yaw"] = float(e[4])
	for id in peers.keys():
		if not present.has(id):
			_remove_peer(id)
	hud.show_room(room_code, peers.size() + 1)
	if s["done"] != done.keys():
		done.clear()
		for id in s["done"]:
			if Ing.ITEMS.has(str(id)):
				done[str(id)] = true
		_refresh_bowl()


func _vec(a: Array, from: int) -> Vector3:
	return Vector3(float(a[from]), float(a[from + 1]), float(a[from + 2]))
