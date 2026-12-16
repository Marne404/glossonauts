extends SceneTree
## Headless-Logiktest: spielt alle sechs Rezepte und die Küchen-Aktionen ohne Maus durch.
## Aufruf: godot --headless --path . -s res://tests/kitchen_logic_test.gd

const Ing := preload("res://scripts/ingredients.gd")

var kitchen: Node3D
var failed := 0


func check(label: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + label)
	if not ok:
		failed += 1


func act(action: String, value: Variant = null, wait := 0.8) -> void:
	kitchen.request(action, value)
	await create_timer(wait).timeout


func held() -> Dictionary:
	var uid: int = kitchen.held_by(1)
	return kitchen.items[uid] if uid else {}


func said() -> String:
	return kitchen.hud.feedback.text


func door_named(word: String) -> int:
	for i in kitchen.world.doors.size():
		if kitchen.world.doors[i]["name"] == word:
			return i
	return -1


## Spieler läuft per Touch-Joystick `seconds` lang geradeaus (Blick nach -z).
func walk_forward(from: Vector3, seconds: float) -> Vector3:
	var p = kitchen.player
	p.position = from
	p.rotation.y = 0.0
	p.velocity = Vector3.ZERO
	kitchen.touch.enabled = true
	kitchen.touch.shown = true
	kitchen.touch.move = Vector2(0, -1)
	await create_timer(seconds).timeout
	kitchen.touch.move = Vector2.ZERO
	kitchen.touch.shown = false
	kitchen.touch.enabled = false
	return p.position


func _init() -> void:
	kitchen = load("res://scenes/kitchen.tscn").instantiate()
	root.add_child(kitchen)
	await process_frame

	# --- Texte: Artikel überall, nichts Englisches
	var no_article := []
	for id in Ing.ITEMS:
		var gr: String = Ing.ITEMS[id]["gr"]
		if not (gr.begins_with("ο ") or gr.begins_with("η ") or gr.begins_with("το ") or gr.begins_with("οι ")):
			no_article.append(gr)
	check("alle Wörter mit Artikel %s" % [no_article], no_article.is_empty())
	var latin := RegEx.create_from_string("[A-Za-z]{3,}")
	var english := []
	for r in Ing.RECIPES:
		for t in [r["name"], r["done"]]:
			if latin.search(t):
				english.append(t)
	for id in Ing.ITEMS:
		if latin.search(Ing.ITEMS[id]["gr"]) or latin.search(Ing.ITEMS[id]["acc"]):
			english.append(id)
	check("keine lateinischen Wörter in Rezepten/Zutaten", english.is_empty())
	check("6 Rezeptkarten", Ing.RECIPES.size() == 6)

	# --- Türen, Schubladen, Kühlschrank, Ofen, Wasserhahn: Satz und Zustand
	var expected := {"το ψυγείο": "το ψυγείο", "ο φούρνος": "τον φούρνο", "η βρύση": "τη βρύση",
		"το ντουλάπι": "το ντουλάπι", "το συρτάρι": "το συρτάρι"}
	for word in expected:
		var i := door_named(word)
		check("gibt es: " + word, i >= 0)
		if i < 0:
			continue
		await act("door", i, 0.1)
		check("„Ανοίγω %s“ (war: %s)" % [expected[word], said()], said() == "Ανοίγω " + expected[word] and kitchen.world.doors[i]["is_open"])
		await act("door", i, 0.1)
		check("„Κλείνω %s“" % expected[word], said() == "Κλείνω " + expected[word] and not kitchen.world.doors[i]["is_open"])
	var tap := door_named("η βρύση")
	await act("door", tap, 0.1)
	check("Wasser läuft bei offener βρύση", kitchen.world._water.visible)
	await act("door", tap, 0.1)
	check("Wasser aus bei geschlossener βρύση", not kitchen.world._water.visible)
	var fridge := door_named("το ψυγείο")
	await act("door", fridge, 0.1)
	check("Licht im ψυγείο an", (kitchen.world.doors[fridge]["show"][0] as Node3D).visible)
	await act("door", fridge, 0.6)

	# --- Offene Schublade ist fest: man läuft nicht hindurch
	var drawer: Node3D = kitchen.world.drawers[1]
	var di := -1
	for i in kitchen.world.doors.size():
		if kitchen.world.doors[i]["nodes"][0]["node"] == drawer:
			di = i
	var closed_z := (await walk_forward(Vector3(0.0, 0, -1.5), 1.5)).z
	await act("door", di, 0.7)
	var open_z := (await walk_forward(Vector3(0.0, 0, -1.5), 1.5)).z
	check("geschlossen bis an die Theke (z=%.2f)" % closed_z, closed_z < -2.6)
	check("offene Schublade stoppt den Spieler (z=%.2f)" % open_z, open_z > -2.35)
	await act("door", di, 0.6)
	# Schranktür, die gegen den Spieler aufgeht, schiebt ihn weg statt ihn einzuklemmen
	var cup := door_named("το ντουλάπι")
	kitchen.player.position = Vector3(-1.45, 0, -2.75)
	await create_timer(0.2).timeout
	await act("door", cup, 1.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = (kitchen.player.get_child(1) as CollisionShape3D).shape
	q.transform = Transform3D(Basis(), kitchen.player.position + Vector3(0, 0.9, 0))
	q.collision_mask = 8
	q.margin = -0.02
	var stuck: Array = kitchen.player.get_world_3d().direct_space_state.intersect_shape(q)
	check("Tür klemmt den Spieler nicht ein (pos %s)" % kitchen.player.position, stuck.is_empty())
	await act("door", cup, 0.6)
	kitchen.player.position = Vector3(0, 0, 2.2)
	await create_timer(0.2).timeout

	# --- Fehler, die das Spiel freundlich ablehnt
	await act("recipe", 0, 0.1)
	await act("take", "ntomata", 0.1)
	check("„Παίρνω την ντομάτα.“", said() == "Παίρνω την ντομάτα.")
	await act("bowl")
	check("ohne Schneiden abgelehnt", not kitchen.done.has("ntomata") and said() == "Πρώτα κόψε την ντομάτα!")
	await act("cut", null, 1.6)
	check("geschnitten, wieder in der Hand", held().get("cut") == true)
	await act("cut", null, 0.2)
	check("„Είναι ήδη κομμένη!“", said() == "Είναι ήδη κομμένη!")
	await act("bowl")
	check("Tomate im μπολ", kitchen.done.has("ntomata") and held().is_empty())
	await act("take", "milo", 0.1)
	await act("bowl")
	check("Apfel gehört nicht in den Salat", not kitchen.done.has("milo") and said() == "Το μήλο δεν είναι στη συνταγή.")
	var uid: int = kitchen.held_by(1)
	await act("place", [0.3, 0.76, 0.95], 2.0)
	var node: RigidBody3D = kitchen.items[uid]["node"]
	check("„Αφήνω το μήλο.“ und es liegt auf dem Tisch (y=%.2f)" % node.global_position.y,
		kitchen.items[uid]["holder"] == 0 and node.global_position.y > 0.7 and node.global_position.y < 0.85)
	await act("pick", uid, 0.1)
	check("wieder aufgehoben", kitchen.held_by(1) == uid)
	await act("place", [0.8, 0.9, -3.4], 0.1)
	check("zu weit weg wird abgelehnt", kitchen.held_by(1) == uid)
	await act("place", [0.2, 0.0, 2.6], 2.0)
	check("auf dem Boden (y=%.2f)" % node.global_position.y, absf(node.global_position.y) < 0.02)
	var still := node.global_position
	await create_timer(1.0).timeout
	check("liegt still, kein Zittern", node.global_position.is_equal_approx(still))
	# Auf den Teller am Tisch: liegt darauf, nicht darin
	await act("pick", uid, 0.4)
	kitchen.player.position = Vector3(0.5, 0, 1.6)
	await act("place", [0.52, 0.78, 0.5], 1.0)
	check("auf dem Teller (y=%.3f)" % node.global_position.y, node.global_position.y > 0.775 and node.global_position.y < 0.8)
	# gegen die Wand: wird davor auf den Boden gestellt, nicht in die Wand
	await act("pick", uid, 0.4)
	kitchen.player.position = Vector3(0, 0, 2.8)
	await act("place", [0.0, 1.0, 4.0], 1.0)
	check("vor der Wand abgestellt (z=%.2f, y=%.2f)" % [node.global_position.z, node.global_position.y],
		node.global_position.z < 3.98 and absf(node.global_position.y) < 0.02)
	kitchen.player.position = Vector3(0, 0, 2.2)

	# --- Alle sechs Rezepte vollständig
	for r in Ing.RECIPES.size():
		await act("recipe", r, 0.1)
		var rec: Dictionary = Ing.RECIPES[r]
		check("Rezeptkarte: %s" % rec["name"], kitchen.hud.recipe_title.text == rec["name"]
			and kitchen.hud.checklist_rows.size() == rec["items"].size())
		check("richtiges Gefäß (%s)" % rec["dish"], kitchen.world.dishes[rec["dish"]]["node"].visible)
		for id in rec["items"]:
			await act("take", id, 0.1)
			if Ing.needs_cut(id):
				await act("cut", null, 1.6)
			# Gießen und Streuen dauert länger als Hineinlegen
			await act("bowl", null, 2.2 if Ing.style(id) != "" else 0.8)
		check("%s: alle %d Zutaten" % [rec["name"], rec["items"].size()], kitchen.done.size() == rec["items"].size())
		check("Erfolg: %s" % said(), said() == rec["done"])
		check("Fertiges Gericht zu sehen", kitchen.bowl_contents.get_child_count() > 0
			and kitchen.bowl_contents.get_child(0).get_child_count() > 0)
		await create_timer(0.8).timeout
		var leftover: Array = kitchen.items.values().filter(func(it): return it.get("to_bowl", false))
		check("Flaschen und Streuer zurückgestellt", leftover.is_empty())
	kitchen.reset()
	check("Neustart leert alles", kitchen.done.is_empty() and kitchen.items.is_empty())

	# --- Namen: Artikel und Formen für die Sätze
	var P = kitchen.People
	var forms := []
	for i in P.NAMES.size():
		forms.append("%s|%s|%s|%s" % [P.nom(i), P.acc(i), P.to(i), P.voc(i)])
	check("η Γάτα / τη Γάτα / στη Γάτα", forms[1] == "η Γάτα|τη Γάτα|στη Γάτα|Γάτα")
	check("ο Σκύλος / τον Σκύλο / στον Σκύλο / Σκύλε", forms[8] == "ο Σκύλος|τον Σκύλο|στον Σκύλο|Σκύλε")
	check("ο Ελέφαντας / Ελέφαντα", forms[12] == "ο Ελέφαντας|τον Ελέφαντα|στον Ελέφαντα|Ελέφαντα")
	check("το Δελφίνι / στο Δελφίνι", forms[2] == "το Δελφίνι|το Δελφίνι|στο Δελφίνι|Δελφίνι")
	check("Aussehen vom Netz wird bereinigt", P.clean({"skin": 999, "hat": "x", "evil": 1}, 3)["skin"] == 999 % Scout.SKIN_COLORS.size()
		and P.clean({"hat": "x"}, 3)["hat"] == 1 and not P.clean({"evil": 1}, 3).has("evil"))

	# --- Wettkampf allein: wer am meisten hineinlegt, gewinnt
	await act("recipe", 4, 0.1)   # Pommes: 4 Zutaten
	await act("mode", true, 0.2)
	check("Wettkampf an", kitchen.competitive and kitchen.hud.competitive and kitchen.hud.score_label.visible)
	for id in Ing.RECIPES[4]["items"]:
		await act("take", id, 0.1)
		if Ing.needs_cut(id):
			await act("cut", null, 1.6)
		await act("bowl", null, 2.2 if Ing.style(id) != "" else 0.8)
	var me: String = P.nom(kitchen._name_i(1))
	check("Sieger steht im Ergebnis: %s" % kitchen.hud.celebrate_sub.text,
		kitchen.hud.celebrate_sub.text == "Κερδίζει %s με 4 υλικά!" % me)
	check("Name an jeder Zutat", kitchen.hud.checklist_rows.values().all(func(r): return r["who"].visible))
	await act("mode", false, 0.2)
	check("wieder gemeinsam", not kitchen.competitive and not kitchen.hud.score_label.visible)
	await act("emote", "clap", 0.1)
	check("Emote: „Μπράβο!“", said() == "Μπράβο!")
	await act("emote", "evil", 0.1)
	check("unbekanntes Emote ignoriert", said() == "Μπράβο!")
	await act("player", 99, 0.1)
	check("unbekannte Figur ignoriert", said() == "Μπράβο!")
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)
