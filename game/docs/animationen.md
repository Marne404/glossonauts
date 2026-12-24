# Animationen: wie sie gebaut und geprüft werden

## Aufbau
- **Aufträge** (Wohnzimmer, Schlafzimmer, Bad, Garten): je Auftrag eine Datei `scripts/missions/<raum>_<auftrag>.gd`, die
  `mission_fx.gd` erweitert (dort steht jeder Einstiegspunkt: `begin, step_done, act, tick, hands, finish, end` und das Werkzeug
  `take_prop, hand, burst, bell`). Gibt es keine Datei, gilt die Standardanimation aus `house.gd`.
- **Küche:** Handgriffe in `kitchen.gd` (`_wash, _cut, _pour, _serve, _mix, _cook_fx` …), Aussehen der Gerichte in `dish.gd`.
  Festes hineingeben: `kitchen_fx/hineingeben.gd` (kippen, Stück für Stück fallen, liegen bleiben; je Zutat eine Zeile in `LOOK`). Die Stücke kommen
  aus `Dish.loose()`: neue Zutat im Gericht → in `dish.gd` danach `_tag(p, "id")`. Prüfen: `tools/film.sh k_hineingeben`, `tools/test.sh hineingeben_test`.
  Schneiden: `kitchen_fx/schneiden.gd` (Tabelle `PLAN`: Stücke, Takt, Lage, Schnittfläche je Zutat; neue Zutat mit `cut` = eine Zeile).
  Film: `ONLY=angouri,psomi tools/film.sh k_schneiden` (`CAM=close`, `PEER=1`, `CLIENT=2` = Gerät einer Mitspielerin, `TWO=1`, `MESS=1`).
  Streuen und Schütten aus dem Glas: `kitchen_fx/streuen.gd` (läuft auf jedem Gerät selbst, der Host zählt nur `ARRIVE` und `GONE`). Wo Körner und
  Oliven liegen, steht in `dish.gd` (`sprinkle`, `olive_spots`), dorthin fallen sie. Ansehen: `tools/film.sh k_streuen`, prüfen: `tools/test.sh streuen_test`.
- **Anrichten:** `scripts/kitchen_fx/anrichten.gd` (Ereignis „serve“; führt Gefäß und Essen auf jedem Gerät selbst, der Abgleich lässt es solange in Ruhe).
  Film: `PART=toast,fries,pizza,quatsch tools/film.sh k_anrichten` (`PEER=1` andere Figur, `CLIENT=1|2` Bild einer Mitspielerin über eine gedachte Leitung).
- **Backofen:** `kitchen_fx/ofen.gd` (Klappe, Licht, Blech hinein/heraus, Küchenuhr, Dampf) und `ofen_pizza.gd` + `shaders/pizza.gdshader` (ein Mesh kennt
  roh und gebacken, `bake` 0…1). Alles folgt auf jedem Gerät aus Schalter, Klappe, `cook` und `cooked`. Film: `PART="full early empty careless leave" tools/film.sh k_ofen`.
- **Uhr mit Ring und Sekunden** (Herd und Ofen): `kitchen_fx/garuhr.gd`.
- **Herd:** `kitchen_fx/herd.gd` (Pfanne, Platten, Garen, Uhr) folgt nur dem Zustand; den Inhalt der Pfanne baut `herd.food()` statt `Dish.in_vessel`,
  weil er stufenlos gar wird (`shaders/cooking.gdshader`). Film: `PART=toast|fries|early|wild|client tools/film.sh k_herd`.
  Waschen: `scripts/kitchen_fx/waschen.gd` – jedes Gerät rechnet die Bewegung selbst (Ereignis „wash“ mit wer|uid, der Abgleich lässt das Ding solange
  in Ruhe), am Ende ruft der Host `_wash_done`. Nasser Glanz und laufendes Wasser: `shaders/wet.gdshader` als `material_overlay`, passt auf jede Form
  (`it["wet"]` 0–1, trocknet von selbst). `it["below"] = true`: die Hand hält das Ding auch in Arbeit von unten, `it["grow"]`: so groß wird es dabei gezeigt.
- **Figur:** `scripts/scout/` (Haltung, Laufen, Gesicht, Emotes). Hände über `scout.hand_goal`, Handgriffe `play_action`, Gesicht `mood`/`face_override`.
- **Körper der Hausfiguren:** `scripts/npc_motion.gd` (gehen um die Möbel, hinsetzen, hinlegen, aufstehen, umdrehen, grüßen, Schilder; alle Zeiten als
  Konstanten oben) und `scripts/scout/scout_moods.gd` (cold, hot, scared, tired, joy, dance, asleep mit dem ganzen Körper). Plätze: `POSES` in `house.gd`.
  Der Zustand (`npcs[..]["at"]`) gilt sofort, der Körper kommt nach: bis zu ~3 s vom Stehen bis zum Liegen. In Aufträgen deshalb `settled()`/`posture()`
  fragen, Orte am Körper über `body_point()` holen (gehen im Sitzen und Liegen mit; `at_scout()` stimmt nur im Stehen und ungefähr im Sitzen),
  Blick `look_to()`, Gesicht `face_for()`, eigene Begrüßung oder eigener Jubel: `quiet()`.
- **Gehaltenes führen:** `house.fx_pose["potistiri"] = Callable(lage, ding) -> lage` bewegt ein Ding, während es jemand in der Hand hält (kippen, hinhalten);
  die Hand folgt ihm. Beispiel: `missions/garden_can.gd` (Kanne füllen und gießen, für alle Garten-Aufträge; Aufruf steht oben in der Datei).
- **Blumenbeet:** `scripts/flower_bed.gd` (jede Blume welkt und richtet sich für sich auf: `perk(i)`, `nod(i, …)`, `head(i)`), Shader `flower.gdshader`.
  im Stehen hindrehen `turn_to()`, Blick `look_to()`, Gesicht `face_for()`, eigene Begrüßung oder eigener Jubel: `quiet()`.
- **Gartenfenster:** `scripts/house_window.gd` (Flügel, Griff, wehende Vorhänge; folgt nur dem Zustand `living/window`).
- **Dusche:** Vorhang (oben klar, unten Stoff mit dem Schatten dessen, der duscht), Wasser und Dampf in `scripts/shower.gd`; `PART=weit|eilig|falsch tools/film.sh shower`.
- **Hände und Gehaltenes:** `holding.gd` (wo Ding und Hand sind, eigene wie die der anderen), `grip.gd` (Tabelle: wie man jedes Ding hält),
  `player.gd` (Aussehen und Bewegung der eigenen Hände, Trägheit). Siehe „Hände führen“. **Räume:** `room.gd`. **Dinge:** `items.gd`, `ingredients.gd`. **Texte und Schritte:** `rooms.gd`.
- **Apfelbaum und Äpfel im Korb:** `missions/garden_tree.gd` (`house.tree`), läuft bei jedem Auftrag; Filme: `CASE=fast|empty|peer|state|walk tools/film.sh garden_fruit`.
- **Formen:** im BloxBits-Stil gebaute Stücke `shapes.gd`; `Items.bake()` macht aus vielen Teilen ein Mesh.
- **Puzzle:** `puzzle_board.gd` = die zwölf Teile auf dem Tisch (zeigt den Stand aus `house.gd` auf jedem Gerät, fliegt, wendet, rahmt),
  `puzzle_view.gd` = Nahansicht (Kamera, Maus, Finger, Tasten, Knöpfe), `books.gd` öffnet sie. Film: `PART=play|touch|keys|wild|peer|far tools/film.sh k_puzzle`,
  Test: `puzzle_test`. Neues Bild: Foto 4:3 nach `assets/puzzle/`, Zeile in `rooms.gd` (`PUZZLES`).
- **Türen:** `kitchen_fx/tueren.gd` bewegt Kühlschrank, Schubladen, Schränke und Zimmertüren (Federn, je Art eine Zeile in `MOVES`); Zustand weiter über
  `world.set_door`. Das Blatt hält vor Figuren an, wer klickt, macht weich Platz; Schlösser und das Winken frisch aufgeschlossener Türen stehen auch dort.
  **Wort am Fadenkreuz und Schein auf dem Angeschauten:** `kitchen_fx/wort.gd`. Film `PART=fridge,rooms,key… tools/film.sh k_tueren`, Prüfung `tools/test.sh tueren_test`.
- Teilchen mit `BILLBOARD_PARTICLES` brauchen `billboard_keep_scale = true`, sonst steht für noch nicht gestartete ein schwarzer Fleck da.
- **Feier und Lob:** `kitchen_fx/feier.gd` (Karte, Schnipsel, stolzes Gericht), Karte und Häkchen in `hud.gd`. Der Stand gilt sofort, gefeiert wird im
  schönsten Moment: von selbst, sobald die Figur an ihrem Platz ist. Hat dein Auftrag eine eigene Auflösung (Kuckuck, neues Kleid, Buch offen),
  überschreibe `party_delay()` aus `mission_fx.gd`: Sekunden bis dahin, 0 = jetzt. Prüfen: `HUD=1 PART=rooms ROOM=living/read tools/film.sh k_feier`,
  `tools/test.sh feier_test`.
- **Teddy (Suchspiel):** `scripts/kitchen_fx/teddy.gd` (Skelett, Handgriffe im Versteck, Freudentanz); Verstecke, Hervorlinsen und Tanzplätze stehen in
  `HIDES` (`rooms.gd`). Möbel verschoben? `PART=spots FPS=1 COLS=6 W=420 tools/film.sh k_teddy` und `tools/test.sh standfest_test teddy_test`.

## Hände führen (Küche und überall sonst)
**Das Ding führt, die Hand folgt.** Bewegt nur den Node des Dings (Tween, `_process` …); die Hand sitzt von selbst an seinem Griffpunkt, bei einem
selbst in der Ego-Sicht, bei anderen am Scout, auf jedem Gerät und ohne Aufruf
- solange `it["holder"]` jemand ist (auch während `it["busy"]`, also beim Waschen, Schneiden, Umrühren, Anrichten),
- nach dem Loslassen (`holder = 0`, `busy = true`) noch 0,4 s: die Hand bringt das Ding auf den Weg und lässt dann los.
Nur für alles andere gibt es einen Aufruf:
```gdscript
guide_all(who, uid, 2.0)                       # kitchen.gd, Host: Hand bleibt am schon losgelassenen Ding – bei allen (Beispiel: _pour)
holding.guide(who, world.knife, 0.4, {"grip": "maxairi"})   # beliebiger Node, nur auf diesem Gerät: in _event()/_chop_fx aufrufen
holding.guide(who, node, 0.5, {"hand": 0, "at": Vector3(0, 0.1, 0)})   # linke Hand (0) an einen Punkt des Nodes, z. B. den Schüsselrand
holding.release(who)                           # früher loslassen
```
- `grip`: Name aus `grip.gd` (so wird das Ding gehalten). `pose`: `"grip"` wie beim Halten, `"over"` von oben gefasst; ohne Angabe passend.
- Führt die rechte Hand etwas anderes (Messer), hält die linke von selbst das Ding fest, das gerade in Arbeit ist.
- `{"step": 0.6}`: so weit darf eine andere Figur dafür herantreten (kurze Arme). Beispiel für einen ganzen Ablauf auf jedem Gerät: `scripts/kitchen_fx/giessen.gd`
  (`it["led"] = true`: der Zustand vom Host verschiebt das Ding so lange nicht).
- Wer in der Zeit etwas Neues nimmt, hat Vorrang: die Hand gleitet hinüber, das alte Ding macht allein weiter. Nichts muss aufgeräumt werden.
- Nicht springen lassen: Ein Handgriff beginnt bei der Lage, die der Node gerade hat (`node.global_transform`), auch die Drehung.
  `_hand_anchor(who)` liefert dazu die Mitte des Gehaltenen. Danach `busy = false`: das Ding kehrt weich in die Haltung zurück.
- Das Ding steht aufrecht mit dem Ursprung in der Mitte seiner Unterseite; Flaschen dürfen kippen, die Faust kippt mit.
- Neues Ding: meist genügt nichts (liegt auf der Hand); sonst eine Zeile in `grip.gd`. Ansehen: `ONLY=bala,piato FPS=1 tools/film.sh hold_items`,
  Abläufe `PART=take_put|throw|shards|doors|big|walk tools/film.sh hold_moves`, Handgriffe `tools/film.sh hold_actions` (`PEER=1`: eine andere Figur).
  Küche: BloxBits, dann KayKit/Kenney, in Farbe angeglichen
  (`tools/kitchen_packs.gd` → `assets/kitchen/`); selbst gebaut (`shapes.gd`) nur, was kein Paket zeigt. Umschalten: `OWN`/`OWN_ONLY` in `items.gd`. `Items.bake()` macht aus vielen Teilen ein Mesh. **Texte und Schritte:** `rooms.gd`.

## Zwischen den Spielern (`kitchen_fx/geben.gd`)
- Geben, Tauziehen, Sieg, eigene Emotes, Gehen/Drehen/Schauen der anderen, Namen und Sätze über dem Kopf. Der Spielstand wechselt sofort
  (`holder`), das Bild holt es nach: `item()` bewegt das Ding zwischen beiden, `hand()` sagt `holding.gd`, wohin jede Hand fasst. Fängt jemand
  mit dem Ding etwas anderes an (busy, ablegen, werfen, weg), endet es von selbst.
- Ereignisse `give` und `tugwin` („wer|wem|uid“); jeder Zug steckt im Zähler `tug["n"]` (im Zustand `tn`).
- Andere Figuren: `peers[id]["pos"/"yaw"/"pitch"]` ist die letzte Meldung (Spielregeln), `["at"]` der geglättete Ort 0,13 s dahinter. Nie `scout.position`
  setzen. `scout.extra` neigt den Körper zusätzlich, `hand_goal["keep"]` lässt das Gehaltene bei Emotes in Ruhe, `["tight"]` = Hand ohne Nachfedern am Ziel.
- Ansehen: `PART=give,tug,away,peers,emotes,mine,walk,careless ITEMS=ladi tools/film.sh k_geben` (`HOLD=ladi`: Emotes mit etwas in der Hand).

## Oberfläche
- **Eine Bewegung für alle Fenster:** `ui_motion.gd` (`arrive(control, woher)`, `leave(control, wohin, danach)`, `fade`). Bewegt nur das Aussehen
  (`offset_transform`, `modulate`), nie Lage oder Größe, und lässt sich mittendrin umkehren.
- **Offen heißt `is_open`** (Buch/Puzzle, Garderobe), nicht `visible`: Beim Schließen darf man sofort weiterspielen, die Bewegung läuft noch aus.
  `hud.menu.visible` ist der Schalter fürs Startmenü; Aussehen (`menu_look`) und Kameraflug (`menu_view.gd`) folgen ihm von selbst.
- **Grammatikbuch:** `grammar_book.gd` (Bewegung, Finger), `book_page.gd` (Seiten, gezeichnet), `page.gdshader` (gebogenes Blatt). Weitere Verben: nur
  eine Zeile in `Rooms.GRAMMAR`.
- Film: `HUD=1 PART=menu|book|card|wardrobe|pause|all TOUCH=1 SIZE=1024x768 tools/film.sh k_buch`, Test: `tools/test.sh buch_test`.

## Regeln
- Der Host entscheidet, alle anderen bekommen nur den Zustand. Eine Animation läuft auf jedem Gerät und ändert nie den Spielstand.
  Was die Klasse sehen soll, muss aus dem Zustand (`block()`) oder einem Ereignis (`_event_all`, `_act_all`) folgen.
- Jede Animation kann jederzeit abgebrochen werden (anderer Auftrag, von vorn, Raum verlassen, Spieler weg): alles aufräumen,
  keine Zugriffe auf freigegebene Nodes (in der Release-Version ein stiller Absturz): Tweens an den Node binden, `is_instance_valid`.
- Läuft auf dem iPad im Browser (Compatibility-Renderer, keine Threads): je Bild nichts neu anlegen (keine Meshes, Materialien, Nodes),
  CPUParticles3D statt GPU, höchstens ~60 Teilchen auf einmal, keine neuen Lichter mit Schatten, Durchsichtiges sparsam.
- Schritte dürfen nicht spürbar langsamer werden: Der Spieler kann weitermachen, während die Animation ausklingt.
- **Shader im Browser:** Jede neue Art Material bleibt beim ersten Zeigen 0,1–1 s stehen. Neue Shader und Material-Arten deshalb in `scripts/warm.gd` eintragen
  (wird hinter dem Menü übersetzt). Funktionen setzt der Treiber an jeder Stelle ganz ein: große Funktionen im Shader nur einmal aufrufen (Beispiel
  `tv.gdshader`: 24 Aufrufe = 20 s Stillstand). `addons/schlank` lässt beim Export ungenutzte Modelle weg und übersetzt im Browser nur Shader, mit
  denen gezeichnet wird (`web_shader.js`, zum Vergleich `?lazy=0`); Modellnamen deshalb ganz ausschreiben, nicht aus Teilen zusammensetzen.
- Text im Spiel nur Griechisch, in Unterrichtssprache; vorhandene Sätze (Vorgaben der Lehrkraft) nicht ändern. Keine Sprachausgabe.
- Kommentare und Commits deutsch, knapp. Modelle nur aus lizenzierten Paketen; BloxBits nur über `Items.pick("farm/watering_can", altes_modell)`.
- Stil: weich, rund, freundlich, mit Gewicht: Ausholen, Nachschwingen, Kontakt (Dinge liegen wirklich in der Hand, Füße auf dem Boden,
  nichts schwebt oder steckt ineinander). Keine Blitze, kein Weißblenden, keine harten Striche.

## Prüfen (immer unsichtbar, nie ein Fenster öffnen)
- `tools/film.sh living/nap [ordner]` filmt einen Auftrag, `tools/film.sh cut` ein Drehbuch aus `tests/films/cut.gd`. Danach die PNG-Bögen ansehen
  (`VIEW=player|close|side`, `FROM=3 TO=6 FPS=12` für schnelle Stellen, `HUD=1`, `SIZE=1024x768` Tablet, `SIZE=1600x740` Handy). Der Spieler sieht die Ansicht `player` – die zählt am meisten.
- `SHOW="items dishes room" SHOTS=/ordner tools/film.sh kitchen_models`: alle Küchendinge ganz und geschnitten, jedes Gericht Schritt für Schritt,
- `SHOW="items dishes room compare" SHOTS=/ordner tools/film.sh kitchen_models`: alle Küchendinge ganz und geschnitten, jedes Gericht Schritt für Schritt,
  die Küche aus jedem Blickwinkel, dazu Zeichenaufrufe. Kartenbilder neu machen: `tools/icons.gd` (Aufruf steht oben in der Datei).
- `PART=sofa tools/film.sh figur` filmt nur den Körper (sofa, bed, shower, moods, sitmoods, greet, round; `CAM=…` für eine eigene Kamera).
- `tools/test.sh house_test abbruch_test …` (Warteschlange, zeigt nur Fehler; `ONLY=living/nap` für einen einzigen Auftrag). `abbruch_test` reißt Aufträge
  mittendrin ab und prüft, dass nichts liegen bleibt.
- **Unterbrechungen:** `tools/test.sh spuren_test` (gezielte Fälle) und `chaos_test` (Zufall: zwei Geräte und erfundene Kinder; `SEED=3 ROUNDS=1 LONG=60 VERBOSE=1`).
  Übergeben oder nur hingelegt? `given("petseta")` in `mission_fx.gd` fragen, nicht nur `busy` und `holder == 0`.
- Tests: `house_test.gd` (Aufträge), `figur_test.gd` (Körper: kommt an, geht um Möbel, nichts springt; mit `--fixed-fps 30`), `kitchen_logic_test.gd`, `kitchen_click_test.gd`, `hitbox_test.gd`, `input_test.gd`,
  `net_test.gd` (Mehrspieler, Aufruf steht oben in der Datei). Neue Dateien mit `class_name` oder neue Assets: vorher `godot --headless --path . --import`.
- Modelle und Räume: `tools/film.sh haus_raeume` (Rundblick und Messung), `haus_nah` (jedes Ding, jeder Zustand; `ROOMS=garden SHOTS="Baum,Korb"`),
  `haus_teddy` (Verstecke), `standfest_test.gd` (nichts schwebt). Kartenbilder ohne Web-Build: `tools/icons.gd`.
- Nach jedem Umwandeln der BloxBits-Pakete einmal `tools/bloxbits_teile.gd` laufen lassen (Baum ohne Äpfel, Kanne mit eigenem Wasser).
- **Umrühren:** `scripts/kitchen_fx/umruehren.gd` (Löffel, Hände, Klang) und `ruehrbahn.gd` (Weg, Spuren, Joghurtfläche mit `shaders/yogurt.gdshader`).
  Wohin Obst und Krümel purzeln, ist vorher ausgerechnet: ändern sich in `dish.gd` Anzahl oder Reihenfolge der Stücke von Obstsalat oder Tzatziki oder
  der Weg des Löffels, einmal `tools/ruehren_backen.gd` laufen lassen (Aufruf steht oben in der Datei). Film: `PART=tour tools/film.sh k_umruehren`,
  Test: `tools/test.sh umruehren_test`. `player.lean` beugt den eigenen Blick kurz vor (jedes Bild neu setzen, dazu `player.leaning = true`; danach richtet er sich von selbst auf).
