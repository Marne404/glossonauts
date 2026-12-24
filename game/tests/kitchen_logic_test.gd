extends SceneTree
## Headless-Logiktest: spielt alle sechs Rezepte und die Küchen-Aktionen ohne Maus durch.
## Aufruf: godot --headless --path . -s res://tests/kitchen_logic_test.gd

const Ing := preload("res://scripts/ingredients.gd")
const Cook := preload("res://tests/cook.gd")
const World := preload("res://scripts/world.gd")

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


## Von `at` aus in Richtung `aim` werfen; Ergebnis: was danach unten steht.
func throw_at(at: Vector3, aim: Array, wait: float) -> String:
	kitchen.player.position = at
	await act("throw", aim, wait)
	return said()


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
		if not (gr.begins_with("ο ") or gr.begins_with("η ") or gr.begins_with("το ") or gr.begins_with("οι ") or gr.begins_with("τα ")):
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
	kitchen.cook_seconds = {"hob": 1.0, "oven": 1.2}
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
	# Herdschalter: „Ανάβω το μάτι“ / „Σβήνω τον φούρνο“
	for sw in [["hob", "το μάτι"], ["oven", "τον φούρνο"]]:
		var si: int = kitchen.world.switches[sw[0]]
		await act("door", si, 0.1)
		check("„Ανάβω %s“ (war: %s)" % [sw[1], said()], said() == "Ανάβω " + sw[1] and kitchen.world.is_on(sw[0]))
		check("Glühen sichtbar", (kitchen.world.doors[si]["show"][0] as Node3D).visible)
		await act("door", si, 0.1)
		check("„Σβήνω %s“" % sw[1], said() == "Σβήνω " + sw[1] and not kitchen.world.is_on(sw[0]))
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
	check("Karte zeigt die Schritte", kitchen.hud.step_rows.size() == Ing.RECIPES[0]["steps"].size()
		and kitchen.hud.step_rows[0]["items"].visible and not kitchen.hud.step_rows[1]["items"].visible)
	await act("take", "ntomata", 0.1)
	check("„Παίρνω την ντομάτα.“ mit Hinweis aufs Waschen", said() == "Παίρνω την ντομάτα."
		and kitchen.hud.feedback_sub.text == "Πλύνε την ντομάτα.")
	await act("cut", null, 0.2)
	check("ungewaschen schneiden abgelehnt", held().get("cut") == false and said() == "Πρώτα πλύνε την ντομάτα!")
	await act("bowl")
	check("ungewaschen ins μπολ abgelehnt", not kitchen.done.has("ntomata") and said() == "Πρώτα πλύνε την ντομάτα!")
	await act("wash", null, 0.2)
	check("Waschen ohne Wasser abgelehnt", held().get("washed") == false and said() == "Άνοιξε πρώτα τη βρύση!")
	await act("door", tap, 0.1)
	await act("wash", null, 1.9)
	check("gewaschen, wieder in der Hand (%s)" % kitchen.items[kitchen.held_by(1)]["node"].get_meta("label"),
		held().get("washed") == true and kitchen.steps.has("0:ntomata")
		and kitchen.items[kitchen.held_by(1)]["node"].get_meta("label") == "η ντομάτα · πλυμένη")
	await act("wash", null, 0.2)
	check("„Είναι ήδη πλυμένη!“", said() == "Είναι ήδη πλυμένη!")
	await act("door", tap, 0.1)
	await act("bowl")
	check("ohne Schneiden abgelehnt", not kitchen.done.has("ntomata") and said() == "Πρώτα κόψε την ντομάτα!")
	await act("cut", null, 1.6)
	check("geschnitten, wieder in der Hand", held().get("cut") == true and kitchen.steps.has("1:ntomata"))
	await act("cut", null, 0.2)
	check("„Είναι ήδη κομμένη!“", said() == "Είναι ήδη κομμένη!")
	await act("bowl")
	check("Tomate im μπολ", kitchen.done.has("ntomata") and held().is_empty() and kitchen.steps.has("2:ntomata"))
	# Reihenfolge: die Feta kommt erst, wenn das Gemüse drin ist
	await act("take", "feta", 0.1)
	await act("bowl")
	check("Feta zu früh: „Όχι ακόμα!“ (%s)" % kitchen.hud.feedback_sub.text, not kitchen.done.has("feta")
		and said() == "Όχι ακόμα!" and kitchen.hud.feedback_sub.text == "Πρώτα: Βάζω τα λαχανικά στο μπολ.")
	await act("wash", null, 0.2)
	check("Feta wäscht man nicht", said() == "Αυτό δεν το πλένουμε.")
	await act("place", [0.6, 0.0, 2.6], 0.9)
	await act("pick", kitchen.held_by(1), 0.1)
	for uid0 in kitchen.items.keys():
		kitchen._remove_item(uid0)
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

	# --- Pfanne: aus dem Schrank, aufs Kochfeld, falsche Reihenfolge wird abgelehnt
	kitchen.reset()
	await act("recipe", 4, 0.1)   # τηγανητές πατάτες
	await act("take", "ladi", 0.1)
	check("Hinweis sagt, wo die Pfanne ist (%s)" % kitchen.hud.feedback_sub.text,
		kitchen.hud.feedback_sub.text == "Βάλε το λάδι στο τηγάνι. Το τηγάνι είναι στο ντουλάπι.")
	await act("place", [0.6, 0.0, 2.6], 0.9)
	kitchen.player.position = Cook.AT_STOVE
	await act("take", "tigani", 0.1)
	check("„Παίρνω το τηγάνι.“", said() == "Παίρνω το τηγάνι." and held().get("id") == "tigani")
	check("Schrankfach der Pfanne ist jetzt leer", not kitchen.source_looks["tigani"].visible
		and kitchen.sources["tigani"].collision_layer == 0)
	var pan: int = kitchen.held_by(1)
	await act("bowl", null, 0.2)
	check("leere Pfanne anrichten abgelehnt", said() == "Δεν είναι έτοιμο ακόμα!")
	await act("place", [World.BURNERS[1].x + 0.05, 0.93, World.BURNERS[1].z + 0.04], 1.2)
	var pan_node: Node3D = kitchen.items[pan]["node"]
	check("Pfanne rückt auf die Kochplatte %s („%s“)" % [pan_node.global_position, said()],
		pan_node.global_position.distance_to(World.BURNERS[1]) < 0.01 and said() == "Βάζω το τηγάνι στο μάτι.")
	check("Schritt „Βάζω το τηγάνι στο μάτι“ abgehakt", kitchen._step_done(2))
	await act("take", "tigani", 0.1)
	check("zweite Pfanne gibt es nicht", kitchen.held_by(1) == 0 and said() == "Το τηγάνι είναι ήδη έξω.")
	await act("take", "patata", 0.1)
	await act("into", pan, 0.2)
	check("ungewaschene Kartoffel in die Pfanne abgelehnt", said() == "Πρώτα πλύνε την πατάτα!")
	await act("door", tap, 0.1)
	await act("wash", null, 1.9)
	await act("door", tap, 0.1)
	await act("cut", null, 1.6)
	await act("into", pan, 0.2)
	check("Kartoffel vor dem Öl: „Όχι ακόμα!“ (%s)" % kitchen.hud.feedback_sub.text, said() == "Όχι ακόμα!"
		and kitchen.hud.feedback_sub.text == "Πρώτα: Βάζω λάδι στο τηγάνι.")
	await act("bowl", null, 0.2)
	check("Kartoffel gehört nicht direkt in die Schüssel (%s)" % kitchen.hud.feedback_sub.text,
		said() == "Η πατάτα δεν πάει στο μπολ." and kitchen.hud.feedback_sub.text == "Βάλε την πατάτα στο τηγάνι.")
	await act("place", [3.0, 0.0, -1.9], 0.9)
	await act("door", kitchen.world.switches["hob"], 0.4)
	await create_timer(1.5).timeout
	check("leere Pfanne brät nicht", not kitchen.items[pan]["cooked"] and float(kitchen.items[pan]["cook"]) == 0.0)
	await act("door", kitchen.world.switches["hob"], 0.4)
	kitchen.reset()
	check("Neustart räumt auch die Pfanne weg", Cook.find(kitchen, "tigani") == 0)
	await create_timer(0.1).timeout
	check("Pfanne liegt wieder im Schrank", kitchen.source_looks["tigani"].visible)

	# --- Alle sechs Rezepte vollständig, Schritt für Schritt
	for r in Ing.RECIPES.size():
		await act("recipe", r, 0.1)
		var rec: Dictionary = Ing.RECIPES[r]
		check("Rezeptkarte: %s" % rec["name"], kitchen.hud.recipe_title.text == rec["name"]
			and kitchen.hud.step_rows.size() == rec["steps"].size()
			and kitchen.hud.checklist_rows.size() == Ing.all_keys(rec).size())
		check("richtiges Gefäß (%s)" % rec["dish"], kitchen.world.dishes[rec["dish"]]["node"].visible)
		var bad: Array = await Cook.play(kitchen)
		check("%s: alle Schritte der Reihe nach %s" % [rec["name"], bad], bad.is_empty())
		check("%s: %d von %d Häkchen, alle Zutaten im Gericht (%d von %d)" % [rec["name"], kitchen.steps.size(),
			Ing.all_keys(rec).size(), kitchen.done.size(), rec["items"].size()],
			kitchen.steps.size() == Ing.all_keys(rec).size() and kitchen.done.size() == rec["items"].size())
		check("Erfolg: %s" % kitchen.hud.celebrate_text.text, kitchen.hud.celebrate_text.text == rec["done"])
		check("Fertiges Gericht zu sehen", kitchen.bowl_contents.get_child_count() > 0
			and kitchen.bowl_contents.get_child(0).get_child_count() > 0)
		check("Weiter-Knopf erscheint", kitchen.hud.next_button.visible)
		await create_timer(0.8).timeout
		var leftover: Array = kitchen.items.values().filter(func(it): return it.get("to_bowl", false))
		check("Flaschen und Streuer zurückgestellt", leftover.is_empty())
		for v in ["tigani", "tapsi"]:
			var vu := Cook.find(kitchen, v)
			if vu:
				check("%s ist nach dem Anrichten leer" % v, kitchen.items[vu]["in"].is_empty() and not kitchen.items[vu]["cooked"])
	kitchen.reset()
	check("Neustart leert alles", kitchen.done.is_empty() and kitchen.items.is_empty() and kitchen.steps.is_empty())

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

	# --- Wettkampf allein: wer die meisten Zutaten hineingibt, gewinnt
	await act("recipe", 4, 0.1)   # Pommes
	await act("mode", true, 0.2)
	check("Wettkampf an", kitchen.competitive and kitchen.hud.competitive and kitchen.hud.score_label.visible)
	var bad_fries: Array = await Cook.play(kitchen)
	check("Pommes im Wettkampf gekocht %s" % [bad_fries], bad_fries.is_empty())
	var me: String = P.nom(kitchen._name_i(1))
	var n_items: int = Ing.RECIPES[4]["items"].size()
	check("Sieger steht im Ergebnis: %s" % kitchen.hud.celebrate_sub.text,
		kitchen.hud.celebrate_sub.text == "Κερδίζει %s με %d υλικά!" % [me, n_items])
	check("Name an jedem Häkchen", kitchen.hud.checklist_rows.values().all(func(r): return r["who"].visible))
	await act("mode", false, 0.2)
	check("wieder gemeinsam", not kitchen.competitive and not kitchen.hud.score_label.visible)
	await act("emote", "clap", 0.1)
	check("Emote: „Μπράβο!“", said() == "Μπράβο!")
	await act("emote", "evil", 0.1)
	check("unbekanntes Emote ignoriert", said() == "Μπράβο!")
	await act("player", 99, 0.1)
	check("unbekannte Figur ignoriert", said() == "Μπράβο!")
	# --- Teller aus dem Abtropfgestell; werfen; zerbrechen
	kitchen.reset()
	await create_timer(0.6).timeout
	var k = kitchen
	k.player.rotation.y = 0.0
	check("vier Teller im Gestell", k.world.rack_plates.size() == 4 and k.rack == [0, 0, 0, 0])
	check("werfen mit leeren Händen: Meldung", await throw_at(Vector3(0.5, 0, -2.0), [0.0, -0.3, 1.0], 0.1) == "Δεν κρατάς τίποτα.")
	k.player.position = Vector3(0.5, 0, -2.4)
	await act("take", "piato@rack", 0.3)
	check("Teller aus dem Gestell in der Hand", held().get("id", "") == "piato" and k.rack[0] != 0 and not k.world.rack_plates[0].visible
		and k.world.rack_plates[1].visible)
	check("Wurf auf den Boden: „Ωχ! Έσπασε το πιάτο!“ (war: %s)" % await throw_at(Vector3(0.5, 0, -2.0), [0.0, -0.3, 1.0], 1.6),
		said() == "Ωχ! Έσπασε το πιάτο!" and Cook.find(k, "piato") == 0)
	check("zerbrochener Teller fehlt im Gestell", k.rack[0] == -1 and not k.world.rack_plates[0].visible)
	await act("take", "piato@rack", 0.3)
	await throw_at(Vector3(-0.6, 0, -2.5), [0.0, -0.55, -0.84], 1.6)
	var plate: int = Cook.find(k, "piato")
	check("sanft auf die Arbeitsplatte geworfen: heil (%s)" % said(), plate != 0 and not k.items[plate]["busy"]
		and absf(k.items[plate]["node"].global_position.y - World.COUNTER_Y) < 0.03)
	await act("take", "piato@rack", 0.3)
	await throw_at(Vector3(-1.0, 0, 0.0), [-1.0, 0.0, 0.0], 1.8)
	check("Wurf an die Wand: zerbrochen", said() == "Ωχ! Έσπασε το πιάτο!" and k.rack[2] == -1)
	await act("take", "piato@rack", 0.3)
	await act("place", [-1.0, World.COUNTER_Y, -3.4], 0.9)
	await act("take", "piato@rack", 0.3)
	check("Gestell leer: „Δεν έχει άλλα πιάτα εδώ.“ (war: %s)" % said(), said() == "Δεν έχει άλλα πιάτα εδώ." and held().is_empty())
	await act("take", "piato", 0.3)
	check("aus dem Schrank gibt es weiter Teller", held().get("id", "") == "piato")
	await act("place", [-1.3, World.COUNTER_Y, -3.4], 0.9)
	await act("take", "ntomata", 0.3)
	await throw_at(Vector3(0, 0, 2.2), [0.0, -0.4, -1.0], 1.8)
	var tom: int = Cook.find(k, "ntomata")
	check("Tomate werfen: landet und bleibt ganz", tom != 0 and not k.items[tom]["busy"] and k.items[tom]["holder"] == 0)
	await act("take", "tigani", 0.3)
	check("Pfanne wirft man nicht (war: %s)" % await throw_at(Vector3(0, 0, 2.2), [0.0, -0.4, -1.0], 0.2),
		said() == "Αυτό δεν το πετάμε!" and held().get("id", "") == "tigani")
	kitchen.reset()
	await create_timer(0.6).timeout
	check("von vorn: alle Teller wieder im Gestell", k.rack == [0, 0, 0, 0] and k.world.rack_plates.all(func(p): return p.visible))

	# --- Spüle: Strahl läuft, endet auf dem Ding darunter; Gewaschenes hat keine Tropfen-Teilchen
	var floor_y: float = World.COUNTER_Y - World.SINK_DEPTH
	await act("door", door_named("η βρύση"), 0.6)
	check("Wasserstrahl sichtbar und bis zum Beckenboden", k.world.tap._jet.visible and absf(k.world.stream_stop - floor_y) < 0.005
		and k.world.tap._splash.emitting)
	k.player.position = Cook.AT_SINK
	await act("take", "ntomata", 0.3)
	await act("wash", null, 0.9)
	check("beim Waschen endet der Strahl auf der Tomate", k.world.stream_stop > floor_y + 0.03)
	await create_timer(1.2).timeout
	check("gewaschen, ohne Tropfen-Teilchen am Ding", held().get("washed", false)
		and (held()["visual"] as Node3D).find_children("*", "MultiMeshInstance3D", true, false).is_empty())
	await act("door", door_named("η βρύση"), 0.7)
	check("zugedreht: Strahl weg", not k.world.tap._jet.visible and not k.world.tap._splash.emitting)
	kitchen.reset()
	await create_timer(0.6).timeout

	# --- Gießen: die Öffnung der Flasche steht über der Mitte der Schüssel
	await act("recipe", 0, 0.1)
	for i in 4:
		for key in Ing.step_keys(k.recipe(), i):
			k.steps[key] = 1
	k.player.position = Cook.AT_TABLE
	await act("take", "ladi", 0.2)
	kitchen.request("bowl")
	await create_timer(0.95).timeout
	var bottle: int = Cook.find(k, "ladi")
	var mouth: Vector3 = k.items[bottle]["node"].global_transform * Vector3(0, k.items[bottle]["h"], 0)
	check("Öl: Flaschenöffnung über der Schüsselmitte (%.3f daneben)" % Vector2(mouth.x - World.BOWL_POS.x, mouth.z - World.BOWL_POS.z).length(),
		Vector2(mouth.x - World.BOWL_POS.x, mouth.z - World.BOWL_POS.z).length() < 0.02 and mouth.y > World.BOWL_POS.y + 0.1)
	await create_timer(2.0).timeout
	check("Öl ist im Salat angekommen", k.done.has("ladi"))
	print("RESULT: %s" % ("OK" if failed == 0 else "%d FEHLER" % failed))
	quit(failed)
