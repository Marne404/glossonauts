# Glossonauts Kitchen (Arbeitstitel) – Konzept

> Ein gemütlicher Social-Hub für Kinder, in dem man zusammen kocht, isst und dabei nebenbei Griechisch lernt.
> Die Glossonauts-Lehrkräfte sind die Gastgeber – der Unterricht bleibt die Hauptsache, das Spiel ist die Umgebung, in der man sich wiedertrifft.

---

## 1. Pitch in einem Satz

**Kinder treffen sich in einer virtuellen Küche, holen Zutaten aus dem Kühlschrank, kochen gemeinsam griechische Gerichte und lernen dabei die Wörter für alles, was sie anfassen.**

---

## 2. Ausgangsbasis: Fern

Das Projekt `environment/nature_scene` ist das Godot-Projekt **Fern** (Godot 4.7, Forward Plus). Fern ist ein Wandergame mit Designpfeilern, die sehr gut passen:

| Fern-Prinzip | Übertragung auf Glossonauts Kitchen |
|---|---|
| **Cozy first** | Kein Druck, kein Score, kein Game Over – man kocht einfach |
| **Teamwork ist diegetisch** | Der große Topf braucht zwei Hände, der Teig muss zu zweit geknetet werden |
| **Friends are the tools** | Freunde sind die Hilfe beim Lernen (man fragt sich gegenseitig nach Wörtern) |
| **Kleine Geschichten** | Die Küche erzählt etwas: Rezepte aus Griechenland, Familienrezepte, Gäste |
| **Physik erzeugt Stories** | Umgefallenes Olivenöl, verbrannte Zwiebeln → Lacher und Gesprächsstoff |

### Wiederverwendbare Bausteine aus Fern (geprüft im Code)

- **`scripts/player/scout.gd`, `scout_gear.gd`, `scout_emotes.gd`, `scout_bubbles.gd`** – Figur, Ausrüstung, Emotes und Sprechblasen (Avatar für die Kinder)
- **`scripts/ui/emote_wheel.gd`** – Emote-Rad (Winken, Freude, „Hä?“ usw.), ideal für nicht-sprachliche Kommunikation
- **`scripts/items/item_defs.gd`, `inventory.gd`, `world_item.gd`** – Item-System mit Eigenschaften. Schon vorhanden: `verderblich` (= verderblich) → passt perfekt zum Kühlschrank
- ~~`scripts/audio/voice.gd`~~ – entfällt: Die Kommunikation läuft über einen externen Videocall-Anbieter, nicht im Spiel
- **`scripts/ui/ui_theme.gd`, `menus.gd`, `settings.gd`** – UI-Grundlage
- **Hinweis:** Fern ist aktuell **Single-Player**. Multiplayer/Co-op steht im Design, ist aber im Code noch nicht umgesetzt. Das muss für Glossonauts Kitchen neu gebaut werden (Netzwerk, Synchronisation, Server).

---

## 3. Zielgruppe und Lernziele

- **Alter:** variiert. Inhalte und Texte in Altersstufen aufteilen (z. B. 6–8, 9–11, 12+), Stufe pro Schülerkonto einstellbar.
- **Sprachniveau:** Anfänger (A1) bis Fortgeschritten, Wortschatz pro Stufe
- **Plattform:** Desktop-PC (Windows, Linux, macOS)
- **Einsatz:** ausschließlich im Glossonauts-Unterricht, kein öffentlicher Zugang
- **Lehrkräfte:** Die Lehrkraft hostet eine Lobby, die Schüler treten bei. Sie sieht im Dashboard, wer was gelernt hat.
- **Lernziele (MVP):**
  1. Zutaten benennen (Griechisch lesen, hören, aussprechen)
  2. Einfache Kochbefehle verstehen (Imperativ: *schneide*, *rühre um*, *brate*)
  3. Gemeinsam ein Gericht zubereiten und darüber sprechen (Sprechanlässe)

---

## 4. Der Hub: Küche, Kühlschrank, Tisch

### Küche (Startraum)
- Arbeitsfläche mit Schneidebrett, Messer, Schüssel
- Herd mit Topf, Pfanne, Backofen
- Gewürzregal
- Schild mit Griechisch, Lehrkraft-Tafel („Heute: Tomaten“)

### Kühlschrank
- Öffnet sich mit Griff, Fächer: **Gemüse · Obst · Fleisch & Fisch · Milchprodukte · Vorrat**
- Jede Zutat hat: **Bild, griechisches Wort (mit Akzent), Lautsprecher-Button (Aussprache), Umschrift (ein-/ausschaltbar)**
- Verderbliches (Milch, Fleisch, Salat) wird mit der Zeit schlecht, wenn es nicht gekühlt wird → direkter Bezug zu Fern (`verderblich`)

### Tisch
- Hier wird gegessen, und hier passiert der Social-Teil: Gäste setzen sich dazu, man zeigt sich Gerichte per Emote
- Gedeck, Teller, Glas, Tischdecke (freischaltbar durch Kochen)
- Kann später als Spielfläche für Wortspiele dienen (Wortkarten legen)

---

## 5. Kernmechaniken

1. **Holen** – Zutat aus dem Kühlschrank nehmen, auf die Arbeitsfläche legen.
2. **Vorbereiten** – schneiden, schälen, waschen (Gesten, kein Zeitdruck)
3. **Garen** – in Topf, Pfanne oder Ofen geben, Temperatur einstellen, umrühren
4. **Würzen** – Gewürze aus dem Regal dosieren (Salz, Oregano, Zitrone)
5. **Anrichten** – auf Teller, auf Tisch bringen
6. **Essen & Reden** – am Tisch, mit Emotes und Sprachchat (optional, siehe Kinderschutz)

**Teamwork-Momente (diegetisch):**
- Der große Topf (Suppe, Bohnen) braucht zwei Kinder, die gemeinsam anheben und rühren
- Teig kneten: eine Person hält die Schüssel, die andere knetet
- Ein Kind holt die Zutaten, das andere schneidet → nur zusammen geht es schnell

**Kleine Überraschungen (Fern-Vibe, sehr selten):**
- Olivenöl kippt um → Küche wird rutschig, man wischt zusammen
- Zwiebeln brennen an → Rauchmelder-Gag, alle husten
- Eine Katze klaut ein Stück Feta (rein kosmetisch)

---

## 6. Lernsystem

### Wörter
- Jede Zutat und jedes Werkzeug hat ein griechisches Wort, Aussprache und Bild.
- **Lernkarten im Spiel:** Das Spiel fragt beiläufig („Gib mir den *κρεμμύδι*!“), das Kind reagiert durch Anklicken.
- **Wiederholung:** Wörter, die falsch waren, tauchen später wieder auf (einfacher Spaced-Repetition-Ansatz).

### Rezepte
- Rezepte sind **Lektionen**: jede Karte zeigt die Schritte auf Griechisch mit Bild.
- Die Glossonauts sprechen die Schritte vor. Der Hub speichert, welche Rezepte schon gekocht wurden.
- Beispiel-Anweisungen: *Κόψε* (schneide), *Ανακάτεψε* (rühre um), *Ρίξε* (gib hinein), *Βάλε* (lege hinein)

### Fortschritt
- **Lernjournal** für das Kind (z. B. „Heute 12 neue Wörter“) – auch für Eltern einsehbar
- Keine Punkte, keine Gegner – Fortschritt zeigt sich durch freigeschaltete Dinge (Tischdecke, neue Rezepte, Gäste)

---

## 7. Die Zutatenliste (Vorschlag, alle Lebensmittel zum Kochen)

Die Liste ist eine **Startliste**. Die griechischen Begriffe sollten vor Veröffentlichung von den Glossonauts geprüft werden.

### Gemüse (λαχανικά)
Tomate (ντομάτα) · Gurke (αγγούρι) · Paprika (πιπεριά) · Zwiebel (κρεμμύδι) · Knoblauch (σκόρδο) · Kartoffel (πατάτα) · Karotte (καρότο) · Zucchini (κολοκυθάκι) · Aubergine (μελιτζάνα) · Spinat (σπανάκι) · Brokkoli (μπρόκολο) · Blumenkohl (κουνουπίδι) · Salat (μαρούλι) · Weißkohl (λάχανο) · Erbsen (αρακάς) · Bohnen (φασόλια) · Linsen (φακές) · Kichererbsen (ρεβίθια) · Mais (καλαμπόκι) · Pilze (μανιτάρια) · Kürbis (κολοκύθα) · Lauch (πράσο) · Sellerie (σέλινο) · Rote Bete (παντζάρι) · Fenchel (μάραθο) · Okra (μπάμιες) · Rucola (ρόκα)

### Obst (φρούτα)
Apfel (μήλο) · Birne (αχλάδι) · Banane (μπανάνα) · Orange (πορτοκάλι) · Zitrone (λεμόνι) · Erdbeere (φράουλα) · Traube (σταφύλι) · Wassermelone (καρπούζι) · Melone (πεπόνι) · Feige (σύκο) · Kiwi (κιουί) · Mango (μάνγκο) · Ananas (ανανάς) · Pfirsich (ροδάκινο) · Kirsche (κεράσι) · Granatapfel (ρόδι) · Heidelbeere (μύρτιλο) · Avocado (αβοκάντο) · Quitte (κυδώνι) · Olive (ελιά)

### Fleisch & Fisch (κρέας & ψάρι)
Hähnchen (κοτόπουλο) · Rindfleisch (βοδινό) · Schweinefleisch (χοιρινό) · Lammfleisch (αρνί) · Hackfleisch (κιμάς) · Wurst (λουκάνικο) · Speck (μπέικον) · Fisch (ψάρι) · Lachs (σολομός) · Garnelen (γαρίδες) · Thunfisch (τόνος) · Tintenfisch (καλαμάρι) · Oktopus (χταπόδι) · Ei (αυγό)

### Milchprodukte (γαλακτοκομικά)
Milch (γάλα) · Butter (βούτυρο) · Käse (τυρί) · Feta (φέτα) · Joghurt (γιαούρτι) · Sahne (κρέμα γάλακτος) · Mozzarella (μοτσαρέλα) · Halloumi (χαλλούμι) · Kefalotyri (κεφαλοτύρι) · Myzithra (μυζήθρα) · Ziegenkäse (κατσικίσιο τυρί)

### Getreide & Teig (δημητριακά & ζυμαρικά)
Mehl (αλεύρι) · Reis (ρύζι) · Nudeln (μακαρόνια) · Brot (ψωμί) · Fladenbrot (πίτα) · Yufka/Filoteig (φύλλο) · Haferflocken (βρώμη) · Bulgur (πλιγούρι) · Couscous (κουσκούς) · Grieß (σιμιγδάλι) · Hefe (μαγιά) · Backpulver (μπέικιν πάουντερ)

### Süßes & Vorrat (γλυκά & τρόφιμα)
Zucker (ζάχαρη) · Honig (μέλι) · Vanille (βανίλια) · Schokolade (σοκολάτα) · Olivenöl (ελαιόλαδο) · Essig (ξίδι) · Senf (μουστάρδα) · Tahini (ταχίνι) · Sesam (σουσάμι) · Walnuss (καρύδι) · Mandel (αμύγδαλο) · Pistazie (φιστίκι) · Kokosnuss (καρύδα)

### Gewürze & Kräuter (μπαχαρικά & αρωματικά)
Salz (αλάτι) · Pfeffer (πιπέρι) · Oregano (ρίγανη) · Thymian (θυμάρι) · Basilikum (βασιλικός) · Minze (δυόσμος) · Dill (άνηθος) · Petersilie (μαϊντανός) · Rosmarin (δεντρολίβανο) · Lorbeer (δάφνη) · Zimt (κανέλα) · Paprikapulver (πάπρικα) · Kreuzkümmel (κύμινο) · Muskat (μοσχοκάρυδο)

---

## 8. Erste Rezepte (MVP)

1. **Χωριάτικη – Griechischer Bauernsalat:** Tomate, Gurke, Paprika, Zwiebel, Feta, Oliven, Olivenöl, Oregano *(Schneiden + Anrichten, keine Hitze → einfacher Einstieg)*
2. **Τζατζίκι – Tzatziki:** Joghurt, Gurke, Knoblauch, Dill, Zitrone, Olivenöl *(Reiben + Mischen, zu zweit)*
3. **Ομελέτα – Omelette:** Ei, Tomate, Zwiebel, Paprika, Feta *(Pfanne, erste Hitze-Mechanik)*

Spätere Rezepte: Σπανακόπιτα (Spinatpastete), Φασολάδα (Bohnensuppe), Μουσακάς (nur als „Großprojekt“ mit mehreren Schritten), Γλυκό κουτάλι (Süßspeise).

---

## 9. Zugang, Lobby & Kinderschutz (wichtig!)

- **Geschlossenes System:** Nur Schüler mit Konto, das die Lehrkraft angelegt hat, können spielen.
- **Accounts:** Die Lehrkraft erstellt, verwaltet und sperrt Schülerkonten im **Dashboard** (Web). Zugangsdaten werden vergeben, Passwörter können zurückgesetzt werden. Ein Login ohne gültige Zugangsdaten ist nicht möglich.
- **Lobby:** Die Lehrkraft öffnet eine Lobby für ihre Gruppe, die Schüler treten dort bei. Kein Matchmaking, keine fremden Spieler.
- **Kein Textchat im Spiel.** Kommunikation: Emotes, vorgegebene Sätze, Wortkarten. Gesprochen wird im **externen Videocall** (z. B. Zoom, Jitsi, Google Meet), der parallel läuft.
- **Keine echten Namen oder Fotos im Spiel.** Avatare und Anzeigenamen, die die Lehrkraft vergibt.
- **Datenschutz:** Datensparsam arbeiten. Für Schüler unter 16 gelten in Deutschland DSGVO-Regeln (Art. 8). Glossonauts ist für die Verarbeitung verantwortlich bzw. Auftraggeber, daher ist eine Auftragsverarbeitung nötig. Vor dem Launch rechtlich prüfen lassen.
- **Keine Echtpersonen:** Glossonauts als Gastgeber nur mit ausdrücklicher Zustimmung und nur als eigene Figur bzw. mit Lizenz für Name und Aussehen.

## 9a. Monetarisierung

- **Keine.** Keine Käufe, keine Werbung, keine Tracking-Werbung im Spiel. Die Unterrichtsstunden sind bereits bezahlt.

## 9b. Architektur & kostenloses Hosting

Drei Teile:

| Teil | Aufgabe | Vorschlag (kostenlos) |
|---|---|---|
| **Dashboard + Accounts** | Lehrkräfte verwalten Schüler, Login | Kleine Web-App mit Auth (z. B. Supabase Free Tier oder eigenes Mini-Backend) |
| **Game-Server** | Lobby und Spielzustand synchronisieren | Godot als **headless Dedicated Server** auf einem Gratis-VPS (z. B. Oracle Cloud Always Free) |
| **Spiel-Client** | Desktop-Build | Godot-Export für Windows, Linux, macOS |

- **Netzwerk:** Godot Multiplayer (ENet). Auf einem Server mit öffentlicher IP funktioniert das ohne Sonderkonfiguration.
- **Alternative:** Die Lehrkraft hostet selbst (Peer-to-Peer). Kostenlos, aber Probleme bei Heim-Routern und Firewalls, daher für den Unterricht nicht zuverlässig genug.
- **Hinweis:** Gratis-Tarife ändern sich häufig. Vor der Entscheidung Konditionen und Datenstandort prüfen (DSGVO: EU-Region bevorzugen).

---

## 10. Art & Stil

- Warm, handgemalt wirkend (passt zur Fern-Optik)
- Kleine runde Figuren wie die Scouts, aber als Küchen-Avatare (Schürze, Kochmütze)
- Griechische Farben als Akzent (Blau/Weiß), sonst warme Küchenfarben
- Lesbare Schrift, große Buttons, Symbole für Nicht-Leser

---

## 11. Scope: Erster spielbarer Prototyp (MVP)

**Ziel:** In 4–6 Wochen spielbar, zwei Kinder können zusammen eine Tomaten-Gurken-Salat-Lektion machen.

- [ ] Küche mit Kühlschrank (ca. 30 Zutaten aus der Liste), Arbeitsfläche, Schneidebrett
- [ ] Tisch mit Gedeck und Emote-Rad (Fern-Code übernehmen)
- [ ] Zutat greifen, schneiden, auf den Tisch stellen
- [ ] Aussprache-Audio pro Zutat (zunächst TTS, später echte Glossonauts-Aufnahmen)
- [ ] 1 Rezept (Χωριάτικη) als Lektion
- [ ] Dashboard: Lehrkraft legt Schülerkonten an, Login mit Zugangsdaten
- [ ] Lobby: Lehrkraft hostet, 2 Schüler treten bei (headless Server, lokal getestet)

**Bewusst nicht im MVP:** Sprachchat (läuft über Videocall), Herd/Ofen, Physik-Überraschungen, Lernjournal, Live-Events.

---

## 12. Roadmap (grob)

1. **Phase 1 – Prototyp:** Küche, Kühlschrank, Schneiden, 1 Rezept, Einzelspieler
2. **Phase 2 – Multiplayer:** 2–4 Kinder, Synchronisation, Emotes, Gäste am Tisch
3. **Phase 3 – Lernsystem:** Wortkarten, Spaced Repetition, Lernjournal, Fortschritt für Eltern
4. **Phase 4 – Lehrkräfte:** Live-Kochstunden, Hub-Gastgeber, Rezept-Editor für Glossonauts
5. **Phase 5 – Erweiterung:** Garten (Kräuter), Markt, Wohnzimmer; Inhalte nach Rezept-Paketen

---

## 13. Offene Fragen

1. **Altersstufen** – Wie viele Stufen, und welche Inhalte pro Stufe?
2. **Glossonauts-Beteiligung** – Stimmen, Rezepte, Wortlisten: wer liefert was, und gibt es Aufnahmen?
3. **Server-Standort & Anbieter** – EU-Region für DSGVO, welcher Gratis-Anbieter?
4. **Auftragsverarbeitung** – Wer ist verantwortlich, und welche Verträge brauchen wir für Schülerdaten?
5. **Sprache der Oberfläche** – Deutsch (für Lehrkräfte), Griechisch (für Schüler) oder umschaltbar?
6. **Dashboard-Umfang** – Reicht Konto-Verwaltung, oder soll es Lernstände und Auswertungen zeigen?
