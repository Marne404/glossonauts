# Animationen: wie sie gebaut und geprüft werden

## Aufbau
- **Aufträge** (Wohnzimmer, Schlafzimmer, Bad, Garten): je Auftrag eine Datei `scripts/missions/<raum>_<auftrag>.gd`, die
  `mission_fx.gd` erweitert (dort steht jeder Einstiegspunkt: `begin, step_done, act, tick, hands, finish, end` und das Werkzeug
  `take_prop, hand, burst, bell`). Gibt es keine Datei, gilt die Standardanimation aus `house.gd`.
- **Küche:** Handgriffe in `kitchen.gd` (`_wash, _cut, _pour, _serve, _mix, _cook_fx` …), Aussehen der Gerichte in `dish.gd`.
- **Figur:** `scripts/scout/` (Haltung, Laufen, Gesicht, Emotes). Hände über `scout.hand_goal`, Handgriffe `play_action`, Gesicht `mood`/`face_override`.
- **Körper der Hausfiguren:** `scripts/npc_motion.gd` (gehen um die Möbel, hinsetzen, hinlegen, aufstehen, umdrehen, grüßen, Schilder; alle Zeiten als
  Konstanten oben) und `scripts/scout/scout_moods.gd` (cold, hot, scared, tired, joy, dance, asleep mit dem ganzen Körper). Plätze: `POSES` in `house.gd`.
  Der Zustand (`npcs[..]["at"]`) gilt sofort, der Körper kommt nach: bis zu ~3 s vom Stehen bis zum Liegen. In Aufträgen deshalb `settled()`/`posture()`
  fragen, Orte am Körper über `body_point()` holen (gehen im Sitzen und Liegen mit; `at_scout()` stimmt nur im Stehen und ungefähr im Sitzen),
  Blick `look_to()`, Gesicht `face_for()`, eigene Begrüßung oder eigener Jubel: `quiet()`.
- **Gehaltenes führen:** `house.fx_pose["potistiri"] = Callable(lage, ding) -> lage` bewegt ein Ding, während es jemand in der Hand hält (kippen, hinhalten);
  die Hand folgt ihm. Beispiel: `missions/garden_can.gd` (Kanne füllen und gießen, für alle Garten-Aufträge; Aufruf steht oben in der Datei).
- **Blumenbeet:** `scripts/flower_bed.gd` (jede Blume welkt und richtet sich für sich auf: `perk(i)`, `nod(i, …)`, `head(i)`), Shader `flower.gdshader`.
- **Eigene Hände** (Ego-Sicht): `player.gd`. **Räume:** `room.gd`. **Dinge:** `items.gd`, `ingredients.gd`;
  selbst gebaute Formen im BloxBits-Stil (geschnittene Stücke, Flaschen, Dosen) `shapes.gd`; `Items.bake()` macht aus vielen Teilen ein Mesh. **Texte und Schritte:** `rooms.gd`.

## Regeln
- Der Host entscheidet, alle anderen bekommen nur den Zustand. Eine Animation läuft auf jedem Gerät und ändert nie den Spielstand.
  Was die Klasse sehen soll, muss aus dem Zustand (`block()`) oder einem Ereignis (`_event_all`, `_act_all`) folgen.
- Jede Animation kann jederzeit abgebrochen werden (anderer Auftrag, von vorn, Raum verlassen, Spieler weg): alles aufräumen,
  keine Zugriffe auf freigegebene Nodes (in der Release-Version ein stiller Absturz): Tweens an den Node binden, `is_instance_valid`.
- Läuft auf dem iPad im Browser (Compatibility-Renderer, keine Threads): je Bild nichts neu anlegen (keine Meshes, Materialien, Nodes),
  CPUParticles3D statt GPU, höchstens ~60 Teilchen auf einmal, keine neuen Lichter mit Schatten, Durchsichtiges sparsam.
- Schritte dürfen nicht spürbar langsamer werden: Der Spieler kann weitermachen, während die Animation ausklingt.
- Text im Spiel nur Griechisch, in Unterrichtssprache; vorhandene Sätze (Vorgaben der Lehrkraft) nicht ändern. Keine Sprachausgabe.
- Kommentare und Commits deutsch, knapp. Modelle nur aus lizenzierten Paketen; BloxBits nur über `Items.pick("farm/watering_can", altes_modell)`.
- Stil: weich, rund, freundlich, mit Gewicht: Ausholen, Nachschwingen, Kontakt (Dinge liegen wirklich in der Hand, Füße auf dem Boden,
  nichts schwebt oder steckt ineinander). Keine Blitze, kein Weißblenden, keine harten Striche.

## Prüfen (immer unsichtbar, nie ein Fenster öffnen)
- `tools/film.sh living/nap [ordner]` filmt einen Auftrag, `tools/film.sh cut` ein Drehbuch aus `tests/films/cut.gd`. Danach die PNG-Bögen ansehen
  (`VIEW=player|close|side`, `FROM=3 TO=6 FPS=12` für schnelle Stellen, `HUD=1`). Der Spieler sieht die Ansicht `player` – die zählt am meisten.
- `SHOW="items dishes room" SHOTS=/ordner tools/film.sh kitchen_models`: alle Küchendinge ganz und geschnitten, jedes Gericht Schritt für Schritt,
  die Küche aus jedem Blickwinkel, dazu Zeichenaufrufe. Kartenbilder neu machen: `tools/icons.gd` (Aufruf steht oben in der Datei).
- `PART=sofa tools/film.sh figur` filmt nur den Körper (sofa, bed, shower, moods, sitmoods, greet, round; `CAM=…` für eine eigene Kamera).
- `tools/test.sh house_test abbruch_test …` (Warteschlange, zeigt nur Fehler; `ONLY=living/nap` für einen einzigen Auftrag). `abbruch_test` reißt Aufträge
  mittendrin ab und prüft, dass nichts liegen bleibt.
- Tests: `house_test.gd` (Aufträge), `figur_test.gd` (Körper: kommt an, geht um Möbel, nichts springt; mit `--fixed-fps 30`), `kitchen_logic_test.gd`, `kitchen_click_test.gd`, `hitbox_test.gd`, `input_test.gd`,
  `net_test.gd` (Mehrspieler, Aufruf steht oben in der Datei). Neue Dateien mit `class_name` oder neue Assets: vorher `godot --headless --path . --import`.
- Modelle und Räume: `tools/film.sh haus_raeume` (Rundblick und Messung), `haus_nah` (jedes Ding, jeder Zustand; `ROOMS=garden SHOTS="Baum,Korb"`),
  `haus_teddy` (Verstecke), `standfest_test.gd` (nichts schwebt). Kartenbilder ohne Web-Build: `tools/icons.gd`.
- Nach jedem Umwandeln der BloxBits-Pakete einmal `tools/bloxbits_teile.gd` laufen lassen (Baum ohne Äpfel, Kanne mit eigenem Wasser).
