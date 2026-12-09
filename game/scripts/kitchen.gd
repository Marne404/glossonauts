extends Node3D
## Glossonauts Kitchen. Ziel: gemeinsam den griechischen Bauernsalat (Χωριάτικη σαλάτα) zubereiten.
##
## Mehrspieler: Der Host (Lehrkraft, oder man selbst beim Alleinspielen) entscheidet alles.
## Mitspielende schicken nur Wünsche (request) und bekommen den Zustand zurück (_snapshot).
##
## Bedienung:
##   Linksklick  – Türen/Schubladen auf und zu, Zutat nehmen, schneiden (Brett), in die Schüssel
##   Rechtsklick – gehaltene Zutat ablegen
##   F winken, R von vorn (nur Host), WASD / Maus, Esc

const Ing := preload("res://scripts/ingredients.gd")
const Items := preload("res://scripts/items.gd")
const World := preload("res://scripts/world.gd")
const PlayerScript := preload("res://scripts/player.gd")
const Net := preload("res://scripts/net.gd")
const Hud := preload("res://scripts/hud.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")

## Zutaten für den Salat (Reihenfolge ist frei, nur die Auswahl zählt).
var RECIPE: Array = Ing.RECIPES[0]["ids"]
const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const SYNC_INTERVAL := 0.1
const MAX_ITEMS := 40
const SKINS := ["f1c9a0", "c98e63", "8d5a3c", "f5c518", "4aa3e8", "4cc25a", "f07ab8", "8f6ad8"]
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
var done := {}
var recipe_index := 0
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
	world.kitchen_owner = self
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
	hud.recipe = RECIPE
	hud.recipes = Ing.RECIPES
	add_child(hud)
	hud.play_solo.connect(_start_playing)
	hud.recipe_selected.connect(_select_recipe)
	hud.host_room.connect(host_online)
	hud.join_room.connect(join_online)
	touch = TouchControls.new()
	add_child(touch)
	player.touch = touch
	touch.interact.connect(_touch_interact)
	touch.put_down.connect(_touch_put_down)
	touch.wave.connect(func(): request("wave"))
	touch.restart.connect(func(): if online_role != "client": reset())
	touch.set_restart_visible(true)
	hud.refresh(done)
	if Net.relay_url() == "":
		hud.menu_status.text = "Η σύνδεση δεν είναι διαθέσιμη."
	if OS.has_feature("web"):
		var code = JavaScriptBridge.eval("new URLSearchParams(location.search).get('room')||''", true)
		hud.code_edit.text = str(code).to_upper().left(6)


func _build_sources() -> void:
	var fx := World.FRIDGE_POS.x
	var fz := World.FRIDGE_POS.z
	var shelf_ys: Array[float] = [0.24, 0.90, 1.52]
	var layout := [["tomate", "gurke", "zwiebel", "paprika"], ["karotte", "salat", "milch", "ei"], ["huhn", "feta", "oliven"]]
	for shelf in layout.size():
		for col in layout[shelf].size():
			_add_source(layout[shelf][col], Vector3(fx - 0.48 + col * 0.32, shelf_ys[shelf], fz + 0.27), 1.35)
	_add_source("olivenoel", Vector3(1.9, World.COUNTER_Y, -3.3), 1.0)
	_add_source("oregano", Vector3(2.4, World.COUNTER_Y, -3.3), 1.0)
	# Everyday utensils and pantry goods are arranged on the table within reach.
	var essentials := ["bread", "vinegar", "salt", "pepper", "knife", "spoon", "fork", "plate", "bowl"]
	for i in essentials.size():
		var pos := Vector3(-2.8 + float(i % 5) * 1.35, 0.76, -0.35 + float(i / 5) * 0.65)
		if essentials[i] == "vinegar":
			pos = Vector3(3.25, 0.76, -0.8)
		elif essentials[i] == "fork":
			pos = Vector3(3.25, 0.76, -0.15)
		_add_source(essentials[i], pos, 0.72)
	var extra := []
	for id in Ing.ITEMS:
		if not layout[0].has(id) and not layout[1].has(id) and not layout[2].has(id) and not essentials.has(id) and id not in ["olivenoel", "oregano"]:
			extra.append(id)
	for i in extra.size():
		var row := i / 7
		var col := i % 7
		var pos := Vector3(-3.4 + col * 1.05 + (0.4 if row % 2 else 0.0), 0.76, -1.0 + row * 0.3)
		if extra[i] == "strawberry":
			pos = Vector3(3.25, 0.76, 0.5)
		elif extra[i] == "cheese":
			pos = Vector3(3.25, 0.76, 1.15)
		_add_source(extra[i], pos, 0.72)


func _add_source(id: String, pos: Vector3, scl: float) -> void:
	var visual := Items.visual(id, false)
	visual.position = pos
	visual.scale = Vector3.ONE * scl
	add_child(visual)
	var size := (Items.bounds(visual, Transform3D()).size).max(Vector3.ONE * 0.14)
	var body := World.solid(self, size, pos + Vector3(0, size.y / 2.0, 0), "source", 2)
	body.set_meta("id", id)
	body.set_meta("label", Ing.ITEMS[id]["gr"])


# ---------------------------------------------------------------- Menü und Verbindung

func _start_playing() -> void:
	hud.menu.visible = false
	if TouchControls.is_touch_device():
		touch.enabled = true
		touch.set_restart_visible(online_role != "client")
		hud.set_touch_mode(true)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func host_online() -> void:
	room_code = ""
	for i in 6:
		room_code += CODE_CHARS[randi() % CODE_CHARS.length()]
	online_role = "host"
	hud.menu_status.text = "Γίνεται σύνδεση…"
	net.open(room_code, true)


func join_online(code: String) -> void:
	if code.length() != 6:
		hud.menu_status.text = "Ο κωδικός έχει 6 χαρακτήρες."
		return
	room_code = code
	online_role = "client"
	hud.menu_status.text = "Γίνεται σύνδεση…"
	net.open(code, false)


func _on_joined(id: int) -> void:
	my_id = id
	if online_role == "client":
		_clear_items()
		player.position = Vector3(-1.5 + 0.5 * (id % 7), 0, 2.4)
		net.send({"hello": true}, 1)
	player.set_skin(Color(SKINS[(id - 1) % SKINS.size()]))
	hud.menu_status.text = ""
	hud.show_room(room_code, peers.size() + 1)
	_start_playing()


func _on_net_failed(reason: String) -> void:
	var text: String = {"no room": "Δεν υπάρχει δωμάτιο με αυτόν τον κωδικό.", "full": "Το δωμάτιο είναι γεμάτο.", "host left": "Ο δάσκαλος αποσυνδέθηκε.",
		"no relay": "Η σύνδεση δεν είναι διαθέσιμη."}.get(reason, "Η σύνδεση διακόπηκε.")
	for id in peers.keys():
		_remove_peer(id)
	if online_role == "client":
		_clear_items()
	online_role = ""
	my_id = 1
	hud.show_room("", 0)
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
		elif data.has("say"):
			hud.say(str(data["say"][0]), str(data["say"][1]))
		elif data.has("reach"):
			_show_reach(int(data["reach"][0]), _vec(data["reach"], 1))
		elif data.has("party"):
			_confetti()


# ---------------------------------------------------------------- Eingabe

func _unhandled_input(event: InputEvent) -> void:
	if hud.menu.visible:
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		if key.physical_keycode == KEY_R and online_role != "client":
			reset()
		elif key.physical_keycode == KEY_F:
			request("wave")
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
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
	if kind in ["door", "source", "loose", "cutboard", "bowl", "fixture"]:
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
		"fixture":
			request("fixture", body.get_meta("fixture"))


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
		"fixture":
			world.toggle_fixture(str(value), who)
		"door":
			if typeof(value) in [TYPE_INT, TYPE_FLOAT] and int(value) >= 0 and int(value) < world.doors.size():
				var i := int(value)
				var node: Node3D = world.doors[i]["nodes"][0]["node"]
				world.toggle_door(i, who)
				_reach_fx(who, node.global_position)
		"take":
			_take(who, str(value))
		"pick":
			var other := int(value) if typeof(value) in [TYPE_INT, TYPE_FLOAT] else 0
			if uid:
				_tell(who, "Κρατάς ήδη κάτι. Άφησε πρώτα αυτό που κρατάς.", "")
			elif items.has(other) and items[other]["holder"] == 0 and not items[other]["busy"]:
				_reach_fx(who, items[other]["node"].global_position)
				_hold(who, other)
		"place":
			if value is Array and value.size() == 3:
				_place(who, uid, _vec(value, 0))
		"cut":
			_cut(who, uid)
		"bowl":
			_to_bowl(who, uid)
		"wave":
			_reach_fx(who, _player_pos(who) + Vector3(0, 1.9, 0))


func held_by(who: int) -> int:
	for uid in items:
		if items[uid]["holder"] == who:
			return uid
	return 0


func _take(who: int, id: String) -> void:
	if not Ing.ITEMS.has(id):
		return
	if held_by(who):
		_tell(who, "Κρατάς ήδη κάτι. Άφησε πρώτα αυτό που κρατάς.", "")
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


func _hold(who: int, uid: int) -> void:
	var it: Dictionary = items[uid]
	it["holder"] = who
	_set_loose(it, false)


func _place(who: int, uid: int, point: Vector3) -> void:
	if not uid:
		_tell(who, "Δεν κρατάς τίποτα.", "")
		return
	var it: Dictionary = items[uid]
	if it["busy"] or not point.is_finite() or absf(point.x) > 4.1 or absf(point.z) > 4.1 \
			or point.distance_to(_player_pos(who) + Vector3(0, 1.4, 0)) > 3.6:
		return
	var node: RigidBody3D = it["node"]
	node.global_position = _hand_anchor(who)
	it["busy"] = true
	_reach_fx(who, point)
	# Die Hand trägt das Ding bis knapp über die Stelle, dann übernimmt die Schwerkraft
	var tw := node.create_tween()
	_arc(tw, node, node.global_position, point + Vector3(0, 0.07, 0), 0.45, 0.12)
	tw.tween_callback(func():
		it["holder"] = 0
		it["busy"] = false
		_set_loose(it, true)
		node.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	)


func _cut(who: int, uid: int) -> void:
	if not uid:
		_tell(who, "Πρώτα πάρε ένα υλικό.", "")
		return
	var it: Dictionary = items[uid]
	var d: Dictionary = Ing.ITEMS[it["id"]]
	if it["busy"]:
		return
	if not d["cut"]:
		_tell(who, "Δεν χρειάζεται να κόψεις αυτό το υλικό.", "")
		return
	if it["cut"]:
		_tell(who, "Είναι ήδη κομμένο!", "Είναι ήδη κομμένο!")
		return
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
		_tell(who, "Μπράβο! Τώρα βάλε το στο μπολ.", ""))


func _chop() -> void:
	var knife: Node3D = world.knife
	var rest := Vector3(0.5, World.COUNTER_Y + 0.025, -3.3)
	var tw := knife.create_tween()
	tw.tween_property(knife, "position", World.BOARD_POS + Vector3(0.04, 0.2, 0), 0.12)
	tw.tween_property(knife, "position", World.BOARD_POS + Vector3(0.04, 0.03, 0), 0.08)
	tw.tween_property(knife, "position", rest, 0.1)


func _to_bowl(who: int, uid: int) -> void:
	if not uid:
		_tell(who, "Πρώτα πάρε ένα υλικό.", "")
		return
	var it: Dictionary = items[uid]
	if it["busy"]:
		return
	var id: String = it["id"]
	var d: Dictionary = Ing.ITEMS[id]
	if not RECIPE.has(id):
		_tell(who, "Αυτό το υλικό δεν ταιριάζει στη συνταγή.", "")
		return
	if done.has(id) or _on_the_way(id):
		_tell(who, "Το έχουμε ήδη προσθέσει!", "")
		return
	if d["cut"] and not it["cut"]:
		_tell(who, "Πρώτα κόψε το στο ξύλο!", "")
		return
	var node: RigidBody3D = it["node"]
	node.global_position = _hand_anchor(who)
	it["busy"] = true
	it["to_bowl"] = true
	_reach_fx(who, World.BOWL_POS + Vector3(0, 0.2, 0))
	var tw := node.create_tween()
	_arc(tw, node, node.global_position, World.BOWL_POS + Vector3(0, 0.03, 0), 0.5, 0.3)
	tw.tween_callback(func():
		_remove_item(uid)
		done[id] = true
		_refresh_bowl()
		if done.size() == RECIPE.size():
			_tell(0, "Μπράβο! %s" % _recipe_success_subject(str(Ing.RECIPES[recipe_index]["name"])), "")
			hud.show_recipe_success()
			_confetti()
			if online_role == "host":
				net.send({"party": true})
		else:
			_tell(who, "Μπράβο! Πρόσθεσες %s. Μένουν %d υλικά!" % [d["gr"], RECIPE.size() - done.size()], "")
	)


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


func _recipe_success_subject(recipe_name: String) -> String:
	match recipe_name:
		"Τοστ":
			return "Το τοστ σου είναι έτοιμο!"
		"Πίτσα":
			return "Η πίτσα σου είναι έτοιμη!"
		"Φρουτοσαλάτα":
			return "Η φρουτοσαλάτα σου είναι έτοιμη!"
		"Πατάτες τηγανητές":
			return "Οι πατάτες τηγανητές είναι έτοιμες!"
		"Τζατζίκι":
			return "Το τζατζίκι σου είναι έτοιμο!"
		_:
			return "Η χωριάτικη σαλάτα σου είναι έτοιμη!"


func _select_recipe(index: int) -> void:
	if index < 0 or index >= Ing.RECIPES.size():
		return
	recipe_index = index
	RECIPE = Ing.RECIPES[index]["ids"].duplicate()
	hud.recipe = RECIPE
	hud.recipe_name = Ing.RECIPES[index]["name"]
	hud.rebuild_recipe()
	reset()


func reset() -> void:
	_clear_items()
	done.clear()
	_refresh_bowl()
	for i in world.doors.size():
		world.set_door(i, false)
	if world.fixtures.has("tap"):
		world.fixtures["tap"]["on"] = false
		world.fixtures["tap"]["water"].visible = false


func _drop_items_of(who: int) -> void:
	var uid := held_by(who)
	if uid:
		var it: Dictionary = items[uid]
		it["holder"] = 0
		if not it["busy"]:
			_set_loose(it, true)


func _tell(who: int, greek: String, english: String) -> void:
	if who == my_id or who == 0:
		hud.say(greek, english)
	if online_role == "host" and who != my_id:
		net.send({"say": [greek, english]}, who)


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
	items[uid] = {"node": body, "id": id, "cut": cut, "holder": 0, "busy": false, "visual": visual}


func _set_cut(it: Dictionary, cut: bool) -> void:
	it["cut"] = cut
	it["visual"].queue_free()
	it["visual"] = Items.visual(it["id"], cut)
	it["node"].add_child(it["visual"])


func _set_loose(it: Dictionary, loose: bool) -> void:
	var node: RigidBody3D = it["node"]
	node.freeze = not loose or online_role == "client"
	node.collision_layer = 2 if loose else 0
	node.sleeping = false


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
	for id in done:
		var piece := Items.visual(id, Ing.ITEMS[id]["cut"])
		var angle := TAU * bowl_contents.get_child_count() / RECIPE.size()
		piece.scale = Vector3.ONE * 0.7
		piece.position = Vector3(cos(angle) * 0.12, 0.0, sin(angle) * 0.12)
		bowl_contents.add_child(piece)
	hud.refresh(done)


func _confetti() -> void:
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
		var scout := Scout.new({"hat": 1, "outfit": 2, "pants": [1, 6, 4, 0][id % 4], "sash": 7 if id == 1 else (id * 5) % 12,
			"scarf": 2, "skin": [10, 1, 9, 0, 5, 7, 3, 4][i], "extra": 1 if id == 1 else 0, "face": id % 3})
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
		return player.hands[1].global_position + Vector3(0, -0.04, 0)
	var scout: Scout = peers[who]["scout"]
	return (scout._arms[1][2] as Node3D).global_position + Vector3(0, -0.1, 0)


func _process(delta: float) -> void:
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
	for uid in items:
		var it: Dictionary = items[uid]
		if it["holder"] != 0 and not it["busy"]:
			var node: RigidBody3D = it["node"]
			node.global_position = _hand_anchor(it["holder"])
			node.global_rotation = Vector3(0, _yaw_of(it["holder"]), 0)
			if it["holder"] == my_id:
				held_label.text = Ing.ITEMS[it["id"]]["gr"]
				held_label.position = node.global_position + Vector3(0, 0.2, 0)
				held_label.visible = true

	_sync(delta)


func _yaw_of(who: int) -> float:
	return peers[who]["yaw"] if peers.has(who) and who != my_id else player.rotation.y


## Nur das angeschaute Ding zeigt sein Wort (nur Griechisch).
func _physics_process(_delta: float) -> void:
	var hit: Dictionary = player.look_hit()
	var word := ""
	if not hit.is_empty():
		word = str(hit.collider.get_meta("label", ""))
	hover_label.visible = word != ""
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
	return {"d": world.doors.map(func(d): return d["is_open"]), "i": list, "done": done.keys(), "p": people}


func _apply_snapshot(s: Dictionary) -> void:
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
			done[str(id)] = true
		_refresh_bowl()


func _vec(a: Array, from: int) -> Vector3:
	return Vector3(float(a[from]), float(a[from + 1]), float(a[from + 2]))
