extends "res://tests/house_test.gd"
## Eine Klasse voller ungeduldiger Kinder: Lehrkraft, eine Mitspielerin auf einem zweiten Gerät (eigene Küche, Nachrichten wie über
## das Relay, mit Laufzeit) und erfundene Kinder tun in allen Räumen zu zufälligen Zeiten alles Mögliche: den richtigen nächsten
## Schritt, Unsinn, mittendrin anderer Auftrag, anderes Rezept, von vorn, hinausgehen, Klasse verlassen, lange Bilder (iPad).
## Nach jeder Runde wird es ruhig; dann darf nichts hängen geblieben sein (busy, Hände, Haltungen, Nodes), beide Geräte zeigen
## dasselbe, und ein Auftrag und ein Rezept lassen sich noch schaffen.
##   tools/test.sh chaos_test        SEED=3 ROUNDS=1 LONG=60 VERBOSE=1 für eine einzelne Runde (LONG = Spielsekunden)

const Cook := preload("res://tests/cook.gd")
const Net := preload("res://scripts/net.gd")

## Fängt jeden Skriptfehler ab und merkt sich, was gerade getan wurde.
class Watch extends Logger:
	var seen := {}
	var lately: Array[String] = []
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, trace: Array[ScriptBacktrace]) -> void:
		# (der Motor räumt ein Material vor dem Ding weg, das es trug: nur ein Hinweis)
		if type == ERROR_TYPE_WARNING or file.ends_with("material_storage.cpp"):
			return
		var where := "%s:%d" % [file, line]
		for b in trace:
			if b.get_frame_count() > 0:
				where = " < ".join(PackedStringArray(range(mini(b.get_frame_count(), 4)).map(func(n): return "%s:%d %s" % [b.get_frame_file(n).get_file(), b.get_frame_line(n), b.get_frame_function(n)])))
		var id := "%s | %s" % [where, rationale if rationale != "" else code]
		if not seen.has(id):
			seen[id] = [0, lately.slice(-14)]
		seen[id][0] += 1


## Statt net.gd: reicht Nachrichten als JSON an das andere Gerät weiter, etwas später und immer der Reihe nach.
class Wire extends Node:
	signal joined(my_id: int)
	signal peer_left(id: int)
	signal message(from: int, data: Dictionary)
	signal failed(reason: String)
	var my_id := 0
	var socket = null
	var mates := {}          # Nummer -> Wire
	var _in: Array = []
	var _t := 0.0
	func online() -> bool:
		return my_id != 0
	func open(_code: String, _host: bool) -> void:
		pass
	func close() -> void:
		my_id = 0
		mates.clear()
		_in.clear()
	func send(data: Dictionary, to := 0) -> void:
		if my_id == 0:
			return
		for id in mates:
			if to == 0 or to == id:
				var w: Wire = mates[id]
				var at: float = w._t + randf_range(0.02, 0.15)
				if not w._in.is_empty():
					at = maxf(at, w._in[-1][0])
				w._in.append([at, my_id, JSON.stringify(data)])
	func _process(delta: float) -> void:
		_t += delta
		while not _in.is_empty() and _in[0][0] <= _t:
			var m: Array = _in.pop_front()
			message.emit(m[1], JSON.parse_string(m[2]))

var rng := RandomNumberGenerator.new()
var watch := Watch.new()
var c: Node3D                 # die Küche der Mitspielerin
var next_id := 2
var fakes := {}               # erfundene Kinder (nur beim Host): Nummer -> Raum
var verbose := OS.get_environment("VERBOSE") != ""
var arms := {}                # Scout -> Ruhelage der Arme
var wild := false


func _init() -> void:
	OS.add_logger(watch)
	k = await _kitchen(root)
	h = k.house
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(64, 64)
	root.add_child(view)
	c = await _kitchen(view)
	k.cook_seconds = {"hob": 2.0, "oven": 2.0}
	c.cook_seconds = {"hob": 2.0, "oven": 2.0}
	process_frame.connect(_frame)
	k.online_role = "host"
	k.net.my_id = 1
	k._on_joined(1)
	h.open_all = true
	for r in Rooms.ROOMS:
		h.unlocked[r] = true
	var first := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 1
	var rounds := int(OS.get_environment("ROUNDS")) if OS.get_environment("ROUNDS") != "" else 5
	var long := float(OS.get_environment("LONG")) if OS.get_environment("LONG") != "" else 45.0
	join()
	var before := -1
	var orphans := -1
	for n in rounds:
		var s := first + n
		rng.seed = s
		seed(s)
		await _wild(long)
		await _calm(s)
		var count := await _tidy()
		if before < 0:
			before = count      # nach der ersten Runde sind alle Vorräte angelegt
		check("Runde %d: keine Nodes übrig (%d, anfangs %d)" % [s, count, before], count - before < 40)
		var lost := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		if orphans < 0:
			orphans = lost
		check("Runde %d: keine verwaisten Nodes (%d, anfangs %d)" % [s, lost, orphans], lost - orphans < 5)
		if verbose:
			_who_is_lost()
		await _can_finish(s)
	for id in watch.seen:
		print("FAIL  Fehler im Spiel (%d×): %s" % [watch.seen[id][0], id])
		print("      davor: ", " · ".join(PackedStringArray(watch.seen[id][1])))
		failed += 1
	check("%d Runden ohne Skriptfehler" % rounds, watch.seen.is_empty())
	print("RESULT: ", "OK" if failed == 0 else "%d FAIL" % failed)
	OS.remove_logger(watch)
	quit(1 if failed else 0)


func _kitchen(parent: Node) -> Node3D:
	await process_frame
	var one: Node3D = load("res://scenes/kitchen.tscn").instantiate()
	one.no_save = true
	parent.add_child(one)
	await process_frame
	var wire := Wire.new()
	one.net.queue_free()
	one.net = wire
	one.add_child(wire)
	wire.joined.connect(one._on_joined)
	wire.peer_left.connect(one._on_peer_left)
	wire.message.connect(one._on_message)
	wire.failed.connect(one._on_net_failed)
	one._start_playing()
	for key in one.house.npcs:
		var sc: Scout = one.house.npcs[key]["scout"]
		arms[sc] = _arm_pose(sc)
	return one


## Lange und kurze Bilder durcheinander (höchstens 0,13 s: mehr gibt Godot nie weiter).
func _frame() -> void:
	if not wild:
		Engine.time_scale = 2.0
	elif rng.randf() < 0.08:
		Engine.time_scale = [0.3, 1.0, 4.0, 4.0][rng.randi() % 4]


# ---------------------------------------------------------------- Klasse

func join() -> void:
	var id := next_id
	next_id += 1
	c.online_role = "client"
	c.net.my_id = id
	c.net.mates = {1: k.net}
	k.net.mates = {id: c.net}
	c._on_joined(id)
	_log("Schülerin %d kommt" % id)


## how: 0 = die Schülerin geht, 1 = ihr bricht die Verbindung ab, sie spielt allein weiter
func leave() -> void:
	var id: int = c.my_id
	_log("Schülerin %d geht" % id)
	k.net.mates.clear()
	c.net.close()
	c._on_net_failed(["host left", "connect"][rng.randi() % 2])
	c._start_playing()
	k._on_peer_left(id)


func _log(text: String) -> void:
	watch.lately.append(text)
	if watch.lately.size() > 60:
		watch.lately = watch.lately.slice(-30)
	if verbose:
		print("   ", text)


# ---------------------------------------------------------------- toben

func _wild(seconds: float) -> void:
	wild = true
	var t := 0.0
	var next := {1: 0.0, 2: 0.3}
	while t < seconds:
		await process_frame
		t += root.get_process_delta_time()
		for who in next.keys():
			if t < next[who]:
				continue
			next[who] = t + ([0.0, 0.05, 0.3, 0.6, 1.0, 1.7, 2.5][rng.randi() % 7])
			if who == 1:
				_teacher()
			elif who == 2:
				if c.online_role == "" and rng.randf() < 0.15:
					join()
				else:
					_child(c, c.my_id, false)
			elif fakes.has(who):
				_child(k, who, true)
			else:
				next.erase(who)
		if rng.randf() < 0.004 and fakes.size() < 3:
			var id := 50 + rng.randi() % 4
			if not fakes.has(id):
				fakes[id] = true
				k._peer(id)
				k.house_changed("")
				next[id] = t
				_log("Kind %d kommt" % id)
		elif rng.randf() < 0.003 and not fakes.is_empty():
			_fake_leaves(fakes.keys()[0])
	wild = false


func _fake_leaves(id: int) -> void:
	fakes.erase(id)
	k._on_peer_left(id)
	_log("Kind %d geht" % id)


func _teacher() -> void:
	var r := rng.randf()
	if r < 0.045:
		var i := rng.randi() % Ing.RECIPES.size()
		_log("Rezept %s" % Ing.RECIPES[i]["key"])
		k.request("recipe", i)
	elif r < 0.11:
		var key: String = h.here if h.here != "kitchen" and rng.randf() < 0.6 else h.rooms.keys()[rng.randi() % h.rooms.size()]
		var i := rng.randi() % Rooms.missions(key).size() if rng.randf() < 0.7 else int(h.mission[key])
		_log("Auftrag %s/%s" % [key, Rooms.missions(key)[i]["key"]])
		k.request("mission", [key, i])
	elif r < 0.122:
		_log("von vorn")
		k.reset()
	elif r < 0.13:
		_log("Wettkampf")
		k.request("mode", not k.competitive)
	elif r < 0.145:
		k.request("hide", h.hide_game.is_empty())
	elif r < 0.155 and c.online_role == "client":
		leave()
	else:
		_child(k, k.my_id, false)


## Ein Kind tut etwas: an seinem Gerät (kk), oder erfunden beim Host (fake).
func _child(kk: Node3D, who: int, fake: bool) -> void:
	var act := func(what: String, value: Variant = null) -> void:
		if what == "take" and kk.sources.has(value) and kk.sources[value].global_position.y < -5.0:
			return   # gerade nicht da (im Schrank fehlt, was sie anhat): das lässt sich nicht anklicken
		_log("%d %s %s" % [who, what, "" if value == null else str(value)])
		if fake:
			kk.perform(who, what, value)
		else:
			kk.request(what, value)
	var hh: Node3D = kk.house
	var here := Rooms.room_at(kk._player_pos(who))
	var uid: int = kk.held_by(who)
	var r := rng.randf()
	if r < 0.05:
		here = Rooms.ROOMS.keys()[rng.randi() % Rooms.ROOMS.size()]
		var rect: Rect2 = Rooms.ROOMS[here]["rect"]
		_go(kk, who, Vector3(rng.randf_range(rect.position.x + 0.5, rect.end.x - 0.5), 0, rng.randf_range(rect.position.y + 0.5, rect.end.y - 0.5)))
		_log("%d geht: %s" % [who, here])
	elif r < 0.6:
		if here == "kitchen":
			_cook_step(kk, who, act)
		else:
			_mission_step(kk, who, here, act)
	elif r < 0.65:
		act.call("throw", [rng.randf_range(-1, 1), rng.randf_range(-0.3, 0.6), rng.randf_range(-1, 1)])
	elif r < 0.71:
		var at: Vector3 = kk._player_pos(who) + Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(0.0, 1.6), rng.randf_range(-1.6, 1.6))
		act.call("place", [at.x, at.y, at.z])
	elif r < 0.76:
		var ids: Array = Ing.ITEMS.keys().filter(func(id): return str(Ing.ITEMS[id].get("room", "kitchen")) == here)
		act.call("take", ids[rng.randi() % ids.size()])
	elif r < 0.8:
		var loose: Array = kk.items.keys().filter(func(u): return kk.items[u]["holder"] == 0)
		if not loose.is_empty():
			act.call("pick", loose[rng.randi() % loose.size()])
	elif r < 0.83 and here == "kitchen":
		act.call(["cut", "wash", "bowl"][rng.randi() % 3])
	elif r < 0.87:
		var i: int = rng.randi() % kk.world.doors.size()
		if not fake:
			kk.holding.open_door(who, i)
		act.call("door", i)
	elif r < 0.91 and hh.rooms.has(here):
		var things: Array = hh.rooms[here].things.keys() + ["npc"]
		var what: String = things[rng.randi() % things.size()]
		_near(kk, who, hh._place_of(here, what), here)
		act.call("use", here + "/" + what)
	elif r < 0.94:
		var others: Array = ([kk.my_id] + kk.peers.keys()).filter(func(o): return o != who)
		if not others.is_empty():
			var o: int = others[rng.randi() % others.size()]
			_go(kk, who, kk._player_pos(o) + Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9)))
			act.call("player", o)
			for n in rng.randi() % 9:
				act.call("pull")
	elif r < 0.96:
		act.call("emote", kk.EMOTES[rng.randi() % kk.EMOTES.size()][0])
	elif r < 0.975:
		var a := rng.randi() % 12
		act.call("puzzle", [a, rng.randi() % 12, hh.puzzle["order"][a]])
	elif r < 0.98:
		act.call("puzzle_pick", rng.randi() % Rooms.PUZZLES.size())
	elif not fake:
		_windows(kk, who)


## Fenster auf und zu, Tasten, Blick
func _windows(kk: Node3D, _who: int) -> void:
	match rng.randi() % 6:
		0:
			kk.books.open_puzzle(kk.house.puzzle)
		1:
			kk.books.open_grammar()
		2:
			kk.books.close()
			kk.wardrobe.close()
		3:
			kk.open_wardrobe()
		4:
			kk.player.key_mode = not kk.player.key_mode
			kk._key_put_down()
		5:
			kk.player.rotation.y = rng.randf() * TAU
			kk.player.pitch = rng.randf_range(-1.1, 1.1)
			kk._touch_interact()


func _go(kk: Node3D, who: int, at: Vector3) -> void:
	at = Rooms.clamp_to_room(Vector3(at.x, 0, at.z), Rooms.room_at(at), 0.4)
	if who == kk.my_id:
		kk.player.global_position = at
	elif kk.peers.has(who):
		kk.peers[who]["pos"] = at
		kk.peers[who]["yaw"] = rng.randf() * TAU


func _near(kk: Node3D, who: int, at: Vector3, room: String) -> void:
	var to := Rooms.center(room)
	_go(kk, who, Vector3(at.x, 0, at.z).move_toward(Vector3(to.x, 0, to.z), 1.0))


func _mission_step(kk: Node3D, who: int, key: String, act: Callable) -> void:
	var hh: Node3D = kk.house
	if hh.finished[key]:
		if rng.randf() < 0.4:
			_near(kk, who, hh._place_of(key, "npc"), key)
			act.call("use", key + "/npc")
		return
	var i: int = hh._current_step(key)
	var s: Dictionary = hh.current(key)["steps"][i]
	var uid: int = kk.held_by(who)
	var got: String = kk.items[uid]["id"] if uid else ""
	var things := Rooms.step_things(s)
	var want := Rooms.step_items(s)
	if s.has("items"):
		want = want.filter(func(id): return not hh.steps[key].has("%d:%s" % [i, id]))
	if not things.is_empty() and things[0] == "tv" or things.has("movie2"):
		want = ["tilekontrol"]
	var thing: String = "" if things.is_empty() else things[rng.randi() % things.size()]
	if thing == "apples":
		thing = "tree"
		want = ["kalathi"]
	if not want.is_empty() and not want.has(got):
		if got != "":
			act.call("place", [kk._player_pos(who).x, 0.02, kk._player_pos(who).z])
		else:
			for u in kk.items:
				if want.has(kk.items[u]["id"]):
					act.call("pick", u)
					return
			act.call("take", want[rng.randi() % want.size()])
		return
	if s["do"] == "throw":
		act.call("throw", [rng.randf_range(-1, 1), 0.3, rng.randf_range(-1, 1)])
	elif Ing.ITEMS.has(thing):
		act.call("take", thing)
	elif thing != "":
		if thing == "tv" and hh.state[key]["tv"] == 1:
			thing = "movie%d" % (1 + rng.randi() % 3)
		_near(kk, who, hh._place_of(key, thing), key)
		act.call("use", key + "/" + thing)


func _cook_step(kk: Node3D, who: int, act: Callable) -> void:
	var rec: Dictionary = kk.recipe()
	var i: int = kk._current_step()
	if i < 0:
		return
	var s: Dictionary = rec["steps"][i]
	var uid: int = kk.held_by(who)
	var got: String = kk.items[uid]["id"] if uid else ""
	var tool: String = s.get("tool", "")
	if s["do"] in ["wash", "cut", "put"]:
		var id := got
		if id == "" or Ing.goes_to(rec, id) == "" or kk.steps.has("%d:%s" % [Ing.find_step(rec, "put", id), id]):
			if id != "":
				act.call("place", [0.7, 0.8, 0.7])
				return
			var open: Array = (s["items"] as Array).filter(func(x): return not kk.steps.has("%d:%s" % [i, x]))
			act.call("take", open[rng.randi() % open.size()])
			return
		if Ing.wash_needed(rec, id) and not kk.items[uid]["washed"]:
			_go(kk, who, Cook.AT_SINK)
			if not kk.world.water_running():
				act.call("door", Cook.door(kk, "η βρύση"))
			act.call("wash")
		elif Ing.needs_cut(id) and not kk.items[uid]["cut"]:
			_go(kk, who, Vector3(0.1, 0, -2.4))
			act.call("cut")
		else:
			var to := Ing.goes_to(rec, id)
			if to == "dish":
				_go(kk, who, Vector3(rng.randf_range(-0.5, 0.5), 0, 1.7))
				act.call("bowl")
			else:
				var v: int = Cook.find(kk, to)
				if v == 0:
					act.call("place", [0.7, 0.8, 0.7])
				else:
					_go(kk, who, Cook.AT_STOVE)
					act.call("into", v)
	elif s["do"] == "mix":
		if got == "koutali":
			_go(kk, who, Vector3(rng.randf_range(-0.5, 0.5), 0, 1.7))
			act.call("bowl")
		else:
			act.call("take" if got == "" else "place", "koutali" if got == "" else [0.7, 0.8, 0.7])
	elif s["do"] == "cook":
		if s["at"] == "oven" and not kk.world.oven_closed():
			act.call("door", kk.world.oven_flap)
		elif not kk.world.is_on(s["at"]):
			act.call("door", kk.world.switches[s["at"]])
	elif got != tool:
		if got != "":
			act.call("place", [0.7, 0.8, 0.7])
		elif Cook.find(kk, tool):
			act.call("pick", Cook.find(kk, tool))
		else:
			act.call("take", tool)
	elif s["do"] == "set":
		_go(kk, who, Cook.AT_STOVE)
		if s["at"] == "oven" and kk.world.oven_closed():
			act.call("door", kk.world.oven_flap)
		else:
			var spot: Vector3 = World.OVEN_SPOT if s["at"] == "oven" else World.BURNERS[rng.randi() % 3]
			act.call("place", [spot.x, spot.y, spot.z])
	else:
		_go(kk, who, Vector3(rng.randf_range(-0.5, 0.5), 0, 1.7))
		act.call("bowl")


# ---------------------------------------------------------------- danach

func _calm(s: int) -> void:
	for one in [k, c]:
		one.books.close()
		one.wardrobe.close()
	if c.online_role == "":
		join()
	for id in fakes.keys():
		_fake_leaves(id)
	# jeden Raum einmal ansehen, damit dort alles zu Ende läuft
	for key in Rooms.ROOMS:
		k.player.global_position = Rooms.center(key)
		c.player.global_position = Rooms.center(key) + Vector3(1.2, 0, 0.8)
		await wait(4.0)
	k.player.global_position = Vector3(0, 0, 2.2)
	c.player.global_position = Vector3(1.5, 0, 2.4)
	await wait(12.0)
	for bad in [_stuck(k, "Host"), _stuck(c, "Gast"), _apart()]:
		for b in bad:
			check("Runde %d: %s" % [s, b], false)
	check("Runde %d: alles ist zur Ruhe gekommen" % s, true)


## Was nach dem Toben noch hängt
func _stuck(kk: Node3D, name_: String) -> Array:
	var out := []
	var say := func(ok: bool, text: String) -> void:
		if not ok:
			out.append("%s: %s" % [name_, text])
	for uid in kk.items:
		var it: Dictionary = kk.items[uid]
		var what := "%s (%d)" % [it["id"], uid]
		say.call(not it["busy"], what + " bleibt beschäftigt")
		say.call(it["holder"] == 0 or kk._present(it["holder"]), what + " gehört niemandem mehr")
		for f in ["led", "below", "grow", "fly"]:
			say.call(not it.has(f), "%s hat noch „%s“" % [what, f])
		say.call(not it.get("cutting", false) and it.get("wind", 0) == 0, what + ": Schneiden/Werfen nicht zu Ende")
		var at: Vector3 = it["node"].global_position
		say.call(at.is_finite() and at.y > -0.1 and at.y < 3.0 and Rooms.inside(at), "%s liegt bei %s" % [what, at])
		var v: Node3D = it["visual"]
		say.call(is_instance_valid(v) and v.scale.is_equal_approx(Vector3.ONE * float(it.get("vs", 1.0))), what + ": Größe %s" % v.scale)
		say.call(v.position.length() < 0.01, what + ": Aussehen neben dem Ding %s" % v.position)
	say.call(kk.tug.is_empty() and kk.geben.tug.is_empty() and kk.geben.gives.is_empty() and kk.geben.wins.is_empty(), "Geben/Tauziehen nicht zu Ende")
	say.call(kk.holding.guides.is_empty() and kk.holding.swings.is_empty(), "Hände noch geführt: %s" % [kk.holding.guides.keys()])
	say.call(not kk.mixing.running() and not kk.serving.active() and kk.wash_fx.jobs.is_empty() and kk.chopping.jobs.is_empty(), "Handgriff in der Küche nicht zu Ende")
	for kn in kk.chopping._knives:
		say.call(kn["job"] == null and (kn["node"].transform as Transform3D).is_equal_approx(kn["rest"]), "Messer nicht an seinem Platz")
	say.call(kk.bowl_contents.visible and kk.bowl_contents.scale.is_equal_approx(Vector3.ONE), "Gericht unsichtbar oder verzerrt")
	say.call(absf(kk.world.dish_label.modulate.a - 1.0) < 0.01, "Schild am Gericht bleibt ausgeblendet")
	var ware: Node3D = kk.world.dishes["bowl"]["node"]
	say.call(ware.rotation.length() < 0.01 and ware.scale.is_equal_approx(Vector3.ONE), "Schüssel steht schief")
	say.call(kk.player.lean == Vector3.ZERO and absf(kk.player.nod) < 0.001, "Blick bleibt vorgebeugt (%s, %s)" % [kk.player.lean, kk.player.nod])
	var hh: Node3D = kk.house
	say.call(hh._acts.is_empty(), "Handgriffe der Figuren laufen noch")
	for id in hh.fx_hides:
		say.call(kk.items.values().all(func(it): return it["id"] != id or it["holder"] != 0), id + " bleibt unsichtbar")
	for key in hh.npcs:
		var sc: Scout = hh.npcs[key]["scout"]
		var now := _arm_pose(sc)
		for i in now.size():
			say.call((now[i] as Vector3).distance_to(arms[sc][i]) < 0.01, "%s: Arm verschoben (%s statt %s)" % [key, now[i], arms[sc][i]])
			break
		say.call(sc.global_position.is_finite() and sc.global_basis.is_finite(), key + ": Figur im Nirgendwo")
	for l in kk.doors_fx.leaves:
		say.call(l.kind == "room" or absf(l.x - (1.0 if kk.world.doors[l.i]["is_open"] else 0.0)) < 0.02, "Tür %d steht bei %.2f" % [l.i, l.x])
	return out


func _arm_pose(sc: Scout) -> Array:
	var out := []
	for a in sc._arms:
		for n in a:
			if n is Node3D:
				out.append((n as Node3D).position)
				out.append((n as Node3D).scale)
	return out


## Zeigen beide Geräte dasselbe?
func _apart() -> Array:
	var out := []
	var differ := func(what: String, a: Variant, b: Variant) -> void:
		if str(a) != str(b):
			out.append("Gast sieht etwas anderes: %s %s statt %s" % [what, b, a])
	differ.call("Rezept", k.recipe_i, c.recipe_i)
	differ.call("Schritte", _sorted(k.steps), _sorted(c.steps))
	differ.call("Gericht", _sorted(k.done), _sorted(c.done))
	differ.call("Türen", k.world.doors.map(func(d): return d["is_open"]), c.world.doors.map(func(d): return d["is_open"]))
	for key in h.rooms:
		differ.call(key, [h.mission[key], h.finished[key], _sorted(h.steps[key]), _sorted(h.state[key])],
			[c.house.mission[key], c.house.finished[key], _sorted(c.house.steps[key]), _sorted(c.house.state[key])])
		differ.call(key + " Figur", h.npcs[key]["motion"].posture, c.house.npcs[key]["motion"].posture)
	differ.call("Dinge", _sorted(k.items), _sorted(c.items))
	for uid in k.items:
		if c.items.has(uid):
			var a: Dictionary = k.items[uid]
			var b: Dictionary = c.items[uid]
			differ.call(a["id"], [a["holder"], a["cut"], a["washed"], a["cooked"]], [b["holder"], b["cut"], b["washed"], b["cooked"]])
			if a["holder"] == 0:
				var d: float = a["node"].global_position.distance_to(b["node"].global_position)
				if d > 0.05:
					out.append("Gast sieht %s %.2f m daneben" % [a["id"], d])
				if a["node"].visible != b["node"].visible and k.house.here == c.house.here:
					out.append("%s nur auf einem Gerät zu sehen" % a["id"])
	return out


func _sorted(d: Dictionary) -> Array:
	var keys := d.keys()
	keys.sort()
	if not keys.is_empty() and d[keys[0]] is Dictionary:
		return keys
	return keys.map(func(q): return [q, int(d[q])])


## Aufgeräumt und bei denselben Aufträgen: So viele Nodes gibt es.
func _tidy() -> int:
	k.competitive = false
	k.request("hide", false)
	k.request("recipe", 0)
	k.reset()
	for key in h.rooms:
		k.request("mission", [key, 0])
	k.player.global_position = Rooms.center("living")
	await wait(3.0)
	k.player.global_position = Vector3(0, 0, 2.2)
	await wait(12.0)
	var n := 0
	for one in [k, c]:
		n += one.find_children("*", "", true, false).filter(func(q): return not str(one.get_path_to(q)).contains("/Bubbles/")).size()
	return n


## Verwaiste Nodes (angelegt, nie eingehängt oder herausgenommen und vergessen) nach Art und Inhalt
func _who_is_lost() -> void:
	var kinds := {}
	for id in Node.get_orphan_node_ids():
		var n := instance_from_id(id) as Node
		if n == null or n.get_parent() != null:
			continue
		var what := "%s „%s“ %s [%s]" % [n.get_class(), n.name, n.get_script().resource_path if n.get_script() else "",
			", ".join(PackedStringArray(n.get_children().slice(0, 4).map(func(q): return str(q.name))))]
		kinds[what] = int(kinds.get(what, 0)) + 1
	print("      verwaist: ", kinds)


## Danach lässt sich noch alles schaffen: je Runde ein Auftrag je Raum und ein Rezept.
func _can_finish(s: int) -> void:
	Engine.time_scale = 1.0
	for key in h.rooms:
		var i: int = (s + key.length()) % Rooms.missions(key).size()
		_log("spielt %s/%s" % [key, Rooms.missions(key)[i]["key"]])
		check("Runde %d: %s/%s geht noch" % [s, key, Rooms.missions(key)[i]["key"]], await play(key, i))
	await hold("")
	k.player.global_position = Cook.AT_TABLE
	_log("kocht")
	k.request("recipe", s % Ing.RECIPES.size())
	await wait(0.3)
	var bad: Array = await Cook.play(k)
	check("Runde %d: Rezept %s geht noch %s" % [s, k.recipe()["key"], bad], bad.is_empty())
