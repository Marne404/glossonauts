extends RefCounted
## Alle Dinge der Küche und die sechs Rezepte.
## gr  = Wort mit Artikel (Nominativ), so wie es im Spiel angezeigt wird
## acc = mit Artikel im Akkusativ, für Sätze wie „Παίρνω την ντομάτα.“
## g   = Genus für Adjektive: "m", "f", "n", "fp" (weiblich Plural)
## model = Modellpfad oder Name eines selbst gebauten Modells, size = längste Seite in Metern
## cut = muss vor dem Verwenden geschnitten werden, cut_model = Aussehen danach
## color = Farbpunkt auf der Rezeptkarte
## style = wie es ins Gericht kommt: "pour" (gießen), "shake" (streuen), "scoop" (aus dem Glas löffeln);
##         ohne style legt man das Ding selbst hinein. Flaschen, Streuer und Gläser kommen danach zurück an ihren Platz.
## vessel = Kochgefäß (Pfanne, Blech): man legt Zutaten hinein und stellt es aufs μάτι bzw. in den φούρνο;
##          in = „στο τηγάνι“ für die Sätze
## Die Texte stammen aus den Vorgaben der Lehrkraft (Trail 1: The Kitchen).

const K := "res://assets/kenney/"
const R := "res://assets/restaurant/"
const F := "res://assets/furniture/"
const H := "res://assets/house/"

const ITEMS := {
	# Φρούτα
	"milo": {"gr": "το μήλο", "acc": "το μήλο", "g": "n", "color": Color(0.9, 0.25, 0.2), "model": K + "apple.glb", "size": 0.12, "cut": true, "cut_model": "apple_halves"},
	"karpouzi": {"gr": "το καρπούζι", "acc": "το καρπούζι", "g": "n", "color": Color(0.2, 0.6, 0.3), "model": K + "watermelon.glb", "size": 0.28, "cut": true, "cut_model": "melon_wedges"},
	"fraoula": {"gr": "η φράουλα", "acc": "τη φράουλα", "g": "f", "color": Color(0.9, 0.15, 0.2), "model": K + "strawberry.glb", "size": 0.09},
	"banana": {"gr": "η μπανάνα", "acc": "την μπανάνα", "g": "f", "color": Color(0.98, 0.85, 0.25), "model": K + "banana.glb", "size": 0.2, "cut": true, "cut_model": "banana_slices"},
	"kerasi": {"gr": "το κεράσι", "acc": "το κεράσι", "g": "n", "color": Color(0.7, 0.05, 0.12), "model": K + "cherries.glb", "size": 0.1},
	"portokali": {"gr": "το πορτοκάλι", "acc": "το πορτοκάλι", "g": "n", "color": Color(0.98, 0.55, 0.1), "model": K + "orange.glb", "size": 0.12, "cut": true, "cut_model": "orange_halves"},
	# Λαχανικά
	"ntomata": {"gr": "η ντομάτα", "acc": "την ντομάτα", "g": "f", "color": Color(0.85, 0.12, 0.1), "model": R + "food_ingredient_tomato.gltf", "size": 0.14, "cut": true, "cut_model": R + "food_ingredient_tomato_slices.gltf"},
	"angouri": {"gr": "το αγγούρι", "acc": "το αγγούρι", "g": "n", "color": Color(0.25, 0.6, 0.22), "model": "res://assets/extra/cucumber.glb", "size": 0.22, "cut": true, "cut_model": "slices"},
	"kremmydi": {"gr": "το κρεμμύδι", "acc": "το κρεμμύδι", "g": "n", "color": Color(0.88, 0.66, 0.4), "model": R + "food_ingredient_onion.gltf", "size": 0.13, "cut": true, "cut_model": R + "food_ingredient_onion_chopped.gltf"},
	"patata": {"gr": "η πατάτα", "acc": "την πατάτα", "g": "f", "color": Color(0.8, 0.62, 0.3), "model": R + "food_ingredient_potato.gltf", "size": 0.13, "cut": true, "cut_model": R + "food_ingredient_potato_chopped.gltf"},
	"skordo": {"gr": "το σκόρδο", "acc": "το σκόρδο", "g": "n", "color": Color(0.95, 0.92, 0.82), "model": "res://assets/extra/garlic.glb", "size": 0.09, "cut": true, "cut_model": "garlic_bits"},
	"piperia": {"gr": "η πιπεριά", "acc": "την πιπεριά", "g": "f", "color": Color(0.95, 0.38, 0.22), "model": K + "paprika.glb", "size": 0.15, "cut": true, "cut_model": K + "paprika-slice.glb"},
	# Kühlschrank
	"feta": {"gr": "η φέτα", "acc": "τη φέτα", "g": "f", "color": Color(0.98, 0.98, 0.94), "model": "feta", "size": 0.15},
	"elies": {"gr": "οι ελιές", "acc": "τις ελιές", "g": "fp", "color": Color(0.12, 0.14, 0.08), "model": "olive_jar", "size": 0.15, "style": "scoop"},
	"salami": {"gr": "το σαλάμι", "acc": "το σαλάμι", "g": "n", "color": Color(0.85, 0.45, 0.4), "model": "salami", "size": 0.19, "cut": true, "cut_model": "salami_slices"},
	"tyri": {"gr": "το τυρί", "acc": "το τυρί", "g": "n", "color": Color(1.0, 0.82, 0.25), "model": R + "food_ingredient_cheese.gltf", "size": 0.15, "cut": true, "cut_model": "cheese_slices"},
	"zymi": {"gr": "η ζύμη", "acc": "τη ζύμη", "g": "f", "color": Color(0.96, 0.88, 0.7), "model": "dough", "size": 0.19},
	"giaourti": {"gr": "το γιαούρτι", "acc": "το γιαούρτι", "g": "n", "color": Color(0.97, 0.97, 1.0), "model": R + "jar_A_medium.gltf", "size": 0.13, "style": "scoop"},
	# Kühlschranktür (in keinem Rezept, aber zum Nehmen und Benennen)
	"gala": {"gr": "το γάλα", "acc": "το γάλα", "g": "n", "color": Color(0.96, 0.96, 0.98), "model": K + "carton.glb", "size": 0.22},
	"chymos": {"gr": "ο χυμός", "acc": "τον χυμό", "g": "m", "color": Color(0.98, 0.6, 0.15), "model": K + "soda-bottle.glb", "size": 0.26},
	"avgo": {"gr": "το αυγό", "acc": "το αυγό", "g": "n", "color": Color(0.96, 0.9, 0.8), "model": K + "egg.glb", "size": 0.065},
	"ketsap": {"gr": "η κέτσαπ", "acc": "την κέτσαπ", "g": "f", "color": Color(0.8, 0.1, 0.08), "model": K + "bottle-ketchup.glb", "size": 0.17},
	# Vorrat und Gewürze
	"saltsa": {"gr": "η σάλτσα ντομάτας", "acc": "τη σάλτσα ντομάτας", "g": "f", "color": Color(0.8, 0.15, 0.1), "model": K + "can.glb", "size": 0.14, "style": "pour"},
	"psomi": {"gr": "το ψωμί", "acc": "το ψωμί", "g": "n", "color": Color(0.85, 0.55, 0.3), "model": K + "loaf.glb", "size": 0.26, "cut": true, "cut_model": "bread_slices"},
	"ladi": {"gr": "το λάδι", "acc": "το λάδι", "g": "n", "color": Color(0.95, 0.74, 0.12), "model": "oil", "size": 0.36, "style": "pour"},
	"ksidi": {"gr": "το ξίδι", "acc": "το ξίδι", "g": "n", "color": Color(0.45, 0.1, 0.15), "model": K + "wine-red.glb", "size": 0.27, "style": "pour"},
	# Bei Kenney ist der „Pfefferstreuer“ weiß und der „Salzstreuer“ braun, deshalb vertauscht
	"alati": {"gr": "το αλάτι", "acc": "το αλάτι", "g": "n", "color": Color(0.95, 0.95, 0.95), "model": K + "shaker-pepper.glb", "size": 0.11, "style": "shake"},
	"piperi": {"gr": "το πιπέρι", "acc": "το πιπέρι", "g": "n", "color": Color(0.3, 0.22, 0.18), "model": K + "shaker-salt.glb", "size": 0.11, "style": "shake"},
	"rigani": {"gr": "η ρίγανη", "acc": "τη ρίγανη", "g": "f", "color": Color(0.3, 0.55, 0.25), "model": "oregano", "size": 0.15, "style": "shake"},
	# Σκεύη
	"maxairi": {"gr": "το μαχαίρι", "acc": "το μαχαίρι", "g": "n", "color": Color(0.7, 0.72, 0.78), "model": K + "utensil-knife.glb", "size": 0.2},
	"koutali": {"gr": "το κουτάλι", "acc": "το κουτάλι", "g": "n", "color": Color(0.7, 0.72, 0.78), "model": K + "utensil-spoon.glb", "size": 0.18},
	"pirouni": {"gr": "το πιρούνι", "acc": "το πιρούνι", "g": "n", "color": Color(0.7, 0.72, 0.78), "model": K + "utensil-fork.glb", "size": 0.18},
	"piato": {"gr": "το πιάτο", "acc": "το πιάτο", "g": "n", "color": Color(0.97, 0.97, 0.97), "model": K + "plate.glb", "size": 0.22},
	"bol": {"gr": "το μπολ", "acc": "το μπολ", "g": "n", "color": Color(0.97, 0.97, 0.97), "model": K + "bowl.glb", "size": 0.17},
	# Zum Kochen: je eines in den Unterschränken
	"tigani": {"gr": "το τηγάνι", "acc": "το τηγάνι", "g": "n", "color": Color(0.3, 0.3, 0.33), "model": "pan", "size": 0.42,
		"vessel": true, "in": "στο τηγάνι"},
	"tapsi": {"gr": "το ταψί", "acc": "το ταψί", "g": "n", "color": Color(0.45, 0.47, 0.5), "model": "tray", "size": 0.35,
		"vessel": true, "in": "στο ταψί"},

	# ------------------------------------------------ Das Haus (Räume und Aufträge stehen in rooms.gd)
	# single = gibt es nur einmal: ist es draußen, ist sein Platz leer. room = dorthin gehört es.
	# Το σαλόνι
	"tilekontrol": {"gr": "το τηλεκοντρόλ", "acc": "το τηλεκοντρόλ", "g": "n", "color": Color(0.3, 0.3, 0.34), "model": H + "tilekontrol.glb", "size": 0.2, "single": true, "room": "living"},
	"maxilari": {"gr": "το μαξιλάρι", "acc": "το μαξιλάρι", "g": "n", "color": Color(0.95, 0.8, 0.4), "model": F + "pillow_A.gltf", "size": 0.48, "single": true, "room": "living"},
	"kouverta": {"gr": "η κουβέρτα", "acc": "την κουβέρτα", "g": "f", "color": Color(0.85, 0.35, 0.3), "model": "blanket_red", "size": 0.46, "single": true, "room": "living"},
	"vivlio": {"gr": "το βιβλίο", "acc": "το βιβλίο", "g": "n", "color": Color(0.3, 0.5, 0.8), "model": F + "book_single.gltf", "size": 0.3, "single": true, "room": "living"},
	"xeiristirio": {"gr": "το χειριστήριο", "acc": "το χειριστήριο", "g": "n", "color": Color(0.9, 0.9, 0.92), "model": H + "xeiristirio.glb", "size": 0.2, "single": true, "room": "living"},
	# Το υπνοδωμάτιο (Kissen und Decke gibt es auch hier: gleiche Wörter, eigene Dinge)
	"maxilari_y": {"gr": "το μαξιλάρι", "acc": "το μαξιλάρι", "g": "n", "color": Color(0.6, 0.75, 0.95), "model": F + "pillow_B.gltf", "size": 0.5, "single": true, "room": "bedroom"},
	"kouverta_y": {"gr": "η κουβέρτα", "acc": "την κουβέρτα", "g": "f", "color": Color(0.35, 0.5, 0.85), "model": "blanket_blue", "size": 0.5, "single": true, "room": "bedroom"},
	"pitzames": {"gr": "οι πιτζάμες", "acc": "τις πιτζάμες", "g": "fp", "color": Color(0.54, 0.38, 0.77), "model": "clothes", "size": 0.34, "single": true, "room": "bedroom"},
	"roucha_kokkina": {"gr": "τα κόκκινα ρούχα", "acc": "τα κόκκινα ρούχα", "g": "np", "color": Color(0.82, 0.29, 0.25), "model": "clothes", "size": 0.34, "single": true, "room": "bedroom"},
	"roucha_prasina": {"gr": "τα πράσινα ρούχα", "acc": "τα πράσινα ρούχα", "g": "np", "color": Color(0.31, 0.56, 0.29), "model": "clothes", "size": 0.34, "single": true, "room": "bedroom"},
	"roucha_kitrina": {"gr": "τα κίτρινα ρούχα", "acc": "τα κίτρινα ρούχα", "g": "np", "color": Color(0.95, 0.77, 0.24), "model": "clothes", "size": 0.34, "single": true, "room": "bedroom"},
	# Το μπάνιο
	"sapouni": {"gr": "το σαπούνι", "acc": "το σαπούνι", "g": "n", "color": Color(0.95, 0.7, 0.65), "model": H + "sapouni.glb", "size": 0.13, "single": true, "room": "bathroom"},
	"odontovourtsa": {"gr": "η οδοντόβουρτσα", "acc": "την οδοντόβουρτσα", "g": "f", "color": Color(0.45, 0.7, 0.95), "model": H + "odontovourtsa.glb", "size": 0.21, "single": true, "room": "bathroom"},
	"odontokrema": {"gr": "η οδοντόκρεμα", "acc": "την οδοντόκρεμα", "g": "f", "color": Color(0.95, 0.3, 0.3), "model": "toothpaste", "size": 0.19, "single": true, "room": "bathroom"},
	"petseta": {"gr": "η πετσέτα", "acc": "την πετσέτα", "g": "f", "color": Color(0.6, 0.8, 0.95), "model": H + "petseta.glb", "size": 0.32, "single": true, "room": "bathroom"},
	"sampouan": {"gr": "το σαμπουάν", "acc": "το σαμπουάν", "g": "n", "color": Color(0.93, 0.55, 0.7), "model": H + "dispenser.glb", "size": 0.24, "single": true, "room": "bathroom"},
	"xtena": {"gr": "η χτένα", "acc": "τη χτένα", "g": "f", "color": Color(0.85, 0.5, 0.35), "model": H + "xtena.glb", "size": 0.2, "single": true, "room": "bathroom"},
	# Ο κήπος
	"potistiri": {"gr": "το ποτιστήρι", "acc": "το ποτιστήρι", "g": "n", "color": Color(0.95, 0.8, 0.35), "model": H + "potistiri.glb", "size": 0.42, "single": true, "room": "garden"},
	"sporoi": {"gr": "οι σπόροι", "acc": "τους σπόρους", "g": "mp", "color": Color(0.85, 0.75, 0.55), "model": H + "sporoi.glb", "size": 0.2, "single": true, "room": "garden"},
	"bala": {"gr": "η μπάλα", "acc": "την μπάλα", "g": "f", "color": Color(0.95, 0.95, 0.95), "model": H + "bala.glb", "size": 0.26, "single": true, "room": "garden"},
	"kalathi": {"gr": "το καλάθι", "acc": "το καλάθι", "g": "n", "color": Color(0.85, 0.6, 0.45), "model": H + "kalathi.glb", "size": 0.38, "single": true, "room": "garden"},
	"trofi": {"gr": "η σκυλοτροφή", "acc": "τη σκυλοτροφή", "g": "f", "color": Color(0.35, 0.6, 0.7), "model": "dogfood", "size": 0.17, "single": true, "room": "garden"},
}

## Obst und Gemüse kann man unter der βρύση waschen (nötig nur, wo das Rezept es verlangt)
const WASHABLE := ["milo", "karpouzi", "fraoula", "banana", "kerasi", "portokali",
	"ntomata", "angouri", "kremmydi", "patata", "skordo", "piperia"]

## key: wie das Gericht aufgebaut wird (dish.gd)
## dish: worin auf dem Tisch angerichtet wird ("bowl" = το μπολ, "plate" = το πιάτο)
## items: was am Ende im Gericht ist
## steps: die Schritte der Reihe nach, so wie sie auf der Rezeptkarte stehen (text = Satz in der Ich-Form).
##   wash  – items unter der βρύση waschen
##   cut   – items auf der σανίδα κοπής schneiden
##   put   – items hineingeben; to = "dish" (Gefäß auf dem Tisch) oder ein Kochgefäß ("tigani", "tapsi")
##   set   – Kochgefäß tool aufs μάτι (at = "hob") oder in den φούρνο (at = "oven") stellen
##   cook  – tool dort garen: Herd bzw. Ofen anschalten und warten; ready = Meldung, wenn es fertig ist
##   serve – Inhalt von tool auf dem Tisch anrichten
##   mix   – mit dem κουτάλι umrühren
## Was zuerst kommt: Schritte mit demselben Gefäß (to/tool; serve und mix auch "dish") gehen nur der Reihe nach.
## Waschen kommt vor Schneiden, Schneiden vor Hineingeben. Alles andere darf gleichzeitig geschehen –
## in der Klasse wäscht eine, während der andere schon die Pfanne holt.
const RECIPES := [
	{"key": "salad", "name": "Χωριάτικη σαλάτα", "items": ["ntomata", "angouri", "kremmydi", "feta", "elies", "ladi", "alati", "rigani"],
		"dish": "bowl", "done": "Μπράβο! Η χωριάτικη σαλάτα σου είναι έτοιμη!", "steps": [
			{"do": "wash", "items": ["ntomata", "angouri"], "text": "Πλένω την ντομάτα και το αγγούρι"},
			{"do": "cut", "items": ["ntomata", "angouri", "kremmydi"], "text": "Κόβω τα λαχανικά"},
			{"do": "put", "to": "dish", "items": ["ntomata", "angouri", "kremmydi"], "text": "Βάζω τα λαχανικά στο μπολ"},
			{"do": "put", "to": "dish", "items": ["feta", "elies"], "text": "Βάζω τη φέτα και τις ελιές"},
			{"do": "put", "to": "dish", "items": ["ladi", "alati", "rigani"], "text": "Ρίχνω λάδι, αλάτι και ρίγανη"},
		]},
	{"key": "toast", "name": "Τοστ", "items": ["psomi", "tyri", "salami"],
		"dish": "plate", "done": "Μπράβο! Το τοστ σου είναι έτοιμο!", "steps": [
			{"do": "cut", "items": ["psomi", "tyri", "salami"], "text": "Κόβω το ψωμί, το τυρί και το σαλάμι"},
			{"do": "set", "tool": "tigani", "at": "hob", "text": "Βάζω το τηγάνι στο μάτι"},
			{"do": "put", "to": "tigani", "items": ["psomi", "tyri", "salami"], "text": "Βάζω το ψωμί, το τυρί και το σαλάμι στο τηγάνι"},
			{"do": "cook", "tool": "tigani", "at": "hob", "text": "Ανάβω το μάτι και ψήνω το τοστ", "ready": "Το τοστ είναι έτοιμο!"},
			{"do": "serve", "tool": "tigani", "text": "Βάζω το τοστ στο πιάτο"},
		]},
	{"key": "pizza", "name": "Πίτσα", "items": ["zymi", "saltsa", "tyri", "salami", "elies"],
		"dish": "plate", "done": "Μπράβο! Η πίτσα σου είναι έτοιμη!", "steps": [
			{"do": "cut", "items": ["tyri", "salami"], "text": "Κόβω το τυρί και το σαλάμι"},
			{"do": "put", "to": "tapsi", "items": ["zymi"], "text": "Βάζω τη ζύμη στο ταψί"},
			{"do": "put", "to": "tapsi", "items": ["saltsa"], "text": "Βάζω τη σάλτσα ντομάτας"},
			{"do": "put", "to": "tapsi", "items": ["tyri", "salami", "elies"], "text": "Βάζω το τυρί, το σαλάμι και τις ελιές"},
			{"do": "set", "tool": "tapsi", "at": "oven", "text": "Βάζω το ταψί στον φούρνο"},
			{"do": "cook", "tool": "tapsi", "at": "oven", "text": "Ανάβω τον φούρνο και ψήνω την πίτσα", "ready": "Η πίτσα είναι έτοιμη!"},
			{"do": "serve", "tool": "tapsi", "text": "Βάζω την πίτσα στο πιάτο"},
		]},
	{"key": "fruit", "name": "Φρουτοσαλάτα", "items": ["milo", "karpouzi", "fraoula", "banana", "kerasi", "portokali"],
		"dish": "bowl", "done": "Μπράβο! Η φρουτοσαλάτα σου είναι έτοιμη!", "steps": [
			{"do": "wash", "items": ["milo", "fraoula", "kerasi"], "text": "Πλένω το μήλο, τη φράουλα και το κεράσι"},
			{"do": "cut", "items": ["milo", "karpouzi", "banana", "portokali"], "text": "Κόβω τα φρούτα"},
			{"do": "put", "to": "dish", "items": ["milo", "karpouzi", "fraoula", "banana", "kerasi", "portokali"], "text": "Βάζω τα φρούτα στο μπολ"},
			{"do": "mix", "text": "Ανακατεύω με το κουτάλι"},
		]},
	{"key": "fries", "name": "Πατάτες τηγανητές", "items": ["patata", "ladi", "alati", "piperi", "rigani"], "names": {"patata": "οι πατάτες"},
		"dish": "bowl", "done": "Μπράβο! Οι τηγανητές πατάτες σου είναι έτοιμες!", "steps": [
			{"do": "wash", "items": ["patata"], "text": "Πλένω τις πατάτες"},
			{"do": "cut", "items": ["patata"], "text": "Κόβω τις πατάτες"},
			{"do": "set", "tool": "tigani", "at": "hob", "text": "Βάζω το τηγάνι στο μάτι"},
			{"do": "put", "to": "tigani", "items": ["ladi"], "text": "Βάζω λάδι στο τηγάνι"},
			{"do": "put", "to": "tigani", "items": ["patata"], "text": "Βάζω τις πατάτες στο τηγάνι"},
			{"do": "cook", "tool": "tigani", "at": "hob", "text": "Ανάβω το μάτι και τηγανίζω τις πατάτες", "ready": "Οι πατάτες είναι έτοιμες!"},
			{"do": "serve", "tool": "tigani", "text": "Βάζω τις πατάτες στο μπολ"},
			{"do": "put", "to": "dish", "items": ["alati", "piperi", "rigani"], "text": "Ρίχνω αλάτι, πιπέρι και ρίγανη"},
		]},
	{"key": "tzatziki", "name": "Τζατζίκι", "items": ["giaourti", "angouri", "skordo", "alati", "piperi"],
		"dish": "bowl", "done": "Μπράβο! Το τζατζίκι σου είναι έτοιμο!", "steps": [
			{"do": "wash", "items": ["angouri"], "text": "Πλένω το αγγούρι"},
			{"do": "cut", "items": ["angouri", "skordo"], "text": "Κόβω το αγγούρι και το σκόρδο"},
			{"do": "put", "to": "dish", "items": ["giaourti"], "text": "Βάζω το γιαούρτι στο μπολ"},
			{"do": "put", "to": "dish", "items": ["angouri", "skordo"], "text": "Βάζω το αγγούρι και το σκόρδο"},
			{"do": "put", "to": "dish", "items": ["alati", "piperi"], "text": "Ρίχνω αλάτι και πιπέρι"},
			{"do": "mix", "text": "Ανακατεύω με το κουτάλι"},
		]},
]

const DISH := {"bowl": {"gr": "το μπολ", "in": "στο μπολ"}, "plate": {"gr": "το πιάτο", "in": "στο πιάτο"}}


static func style(id: String) -> String:
	return ITEMS[id].get("style", "")


static func needs_cut(id: String) -> bool:
	return ITEMS[id].get("cut", false)


## „κομμένο“ passend zum Genus
static func cut_word(id: String) -> String:
	return {"m": "κομμένος", "f": "κομμένη", "n": "κομμένο", "fp": "κομμένες"}[ITEMS[id]["g"]]


static func card_name(recipe: Dictionary, id: String) -> String:
	return recipe.get("names", {}).get(id, ITEMS[id]["gr"])


## Gibt es dieses Ding nur einmal (Pfanne, Blech und alles aus den anderen Räumen)?
static func is_single(id: String) -> bool:
	return is_vessel(id) or (ITEMS.has(id) and ITEMS[id].get("single", false))


static func is_vessel(id: String) -> bool:
	return ITEMS.has(id) and ITEMS[id].get("vessel", false)


## „πλυμένο“ passend zum Genus
static func washed_word(id: String) -> String:
	return {"m": "πλυμένος", "f": "πλυμένη", "n": "πλυμένο", "fp": "πλυμένες"}[ITEMS[id]["g"]]


# ---------------------------------------------------------------- Schritte

## Was man in einem Schritt einzeln abhakt: je Zutat ein Schlüssel "3:patata", sonst einer für den Schritt "3".
static func step_keys(rec: Dictionary, i: int) -> Array:
	var step: Dictionary = rec["steps"][i]
	if step.has("items"):
		return (step["items"] as Array).map(func(id): return "%d:%s" % [i, id])
	return [str(i)]


static func all_keys(rec: Dictionary) -> Array:
	var out := []
	for i in rec["steps"].size():
		out.append_array(step_keys(rec, i))
	return out


## Welche Gefäße ein Schritt betrifft (danach richtet sich die Reihenfolge).
static func targets(step: Dictionary) -> Array:
	match str(step["do"]):
		"put":
			return [step["to"]]
		"set", "cook":
			return [step["tool"]]
		"serve":
			return [step["tool"], "dish"]
		"mix":
			return ["dish"]
	return []


## Erster Schritt dieser Art (für diese Zutat bzw. dieses Gefäß), oder -1.
static func find_step(rec: Dictionary, what: String, item := "", target := "") -> int:
	for i in rec["steps"].size():
		var step: Dictionary = rec["steps"][i]
		if step["do"] != what:
			continue
		if item != "" and not (step.get("items", []) as Array).has(item):
			continue
		if target != "" and not targets(step).has(target):
			continue
		return i
	return -1


## Muss die Zutat in diesem Rezept gewaschen werden?
static func wash_needed(rec: Dictionary, id: String) -> bool:
	return find_step(rec, "wash", id) >= 0


## Wohin die Zutat in diesem Rezept kommt: "dish", ein Kochgefäß oder "" (gehört nicht dazu).
static func goes_to(rec: Dictionary, id: String) -> String:
	var i := find_step(rec, "put", id)
	return str(rec["steps"][i]["to"]) if i >= 0 else ""


## „στο μπολ“, „στο τηγάνι“ …
static func in_phrase(rec: Dictionary, target: String) -> String:
	return DISH[rec["dish"]]["in"] if target == "dish" else ITEMS[target]["in"]

