extends RefCounted
## Das Haus: Räume, Wörter und Aufträge – alles, was die Lehrkraft ändern möchte, steht hier als Text.
## Die Aufträge stammen aus den Vorgaben der Lehrkraft (Level 2–5).
##
## Ein Auftrag (MISSIONS):
##   key    – Kennwort (auch für das Bild auf der Karte: assets/icons/<icon>.png)
##   name   – der Wunsch, den die Figur sagt
##   setup  – so sieht der Raum zu Beginn aus (Zustände, siehe STATES)
##   npc    – wo die Figur zu Beginn steht (POSES in house.gd), mood – wie sie sich fühlt
##   steps  – die Schritte der Reihe nach; text = Satz in der Ich-Form
##     do = take   – das Ding item nehmen
##     do = set    – thing hat einen der Werte in "is" (z. B. Fernseher an)
##     do = use    – thing anklicken, dabei item in der Hand ("" = egal was); items = mehrere Dinge, jedes einmal
##     do = throw  – item werfen
##     danach: set = Zustände danach, npc = wohin die Figur geht, mood, act = was sie tut (seconds lang),
##             item_to = was mit dem Ding geschieht: "home" (zurück an seinen Platz), "keep" (bleibt in der Hand),
##             "npc" (die Figur nimmt es)
##   done   – Lob am Ende

## Reihenfolge im Haus. need = so viele Aufträge muss man in from geschafft haben, damit die Tür aufgeht
## (die Lehrkraft kann jede Tür sofort öffnen).
const ROOMS := {
	"kitchen": {"gr": "η κουζίνα", "acc": "την κουζίνα", "in": "στην κουζίνα", "rect": Rect2(-4, -4, 8, 8)},
	"living": {"gr": "το σαλόνι", "acc": "το σαλόνι", "in": "στο σαλόνι", "rect": Rect2(-4, 4.5, 8, 8), "from": "kitchen", "need": 1,
		"locked": "Πρώτα φτιάξε μία συνταγή."},
	"bedroom": {"gr": "το υπνοδωμάτιο", "acc": "το υπνοδωμάτιο", "in": "στο υπνοδωμάτιο", "rect": Rect2(-12.5, 4.5, 8, 8), "from": "living", "need": 2,
		"locked": "Πρώτα κάνε δύο αποστολές στο σαλόνι."},
	"bathroom": {"gr": "το μπάνιο", "acc": "το μπάνιο", "in": "στο μπάνιο", "rect": Rect2(4.5, 5.5, 6, 6), "from": "bedroom", "need": 2,
		"locked": "Πρώτα κάνε δύο αποστολές στο υπνοδωμάτιο."},
	"garden": {"gr": "ο κήπος", "acc": "τον κήπο", "in": "στον κήπο", "rect": Rect2(-8, 13, 16, 11), "from": "bathroom", "need": 2,
		"locked": "Πρώτα κάνε δύο αποστολές στο μπάνιο."},
}

## In jedem Raum wartet jemand, der etwas braucht (name = steht über dem Kopf; look = Aussehen, siehe Scout)
const PEOPLE := {
	"living": {"gr": "ο Νίκος", "acc": "τον Νίκο", "name": "Νίκος", "look": {"skin": 0, "outfit": 7, "pants": 0, "hat": 0, "extra": 1, "face": 0, "pack": 0}},
	"bedroom": {"gr": "η Ελένη", "acc": "την Ελένη", "name": "Ελένη", "look": {"skin": 3, "outfit": 3, "pants": 1, "hat": 0, "extra": 0, "face": 1, "pack": 0}},
	"bathroom": {"gr": "ο Γιάννης", "acc": "τον Γιάννη", "name": "Γιάννης", "hair": Color("743d1e"), "look": {"skin": 5, "outfit": 5, "pants": 2, "hat": 0, "extra": 0, "face": 2, "pack": 0}},
	"garden": {"gr": "η Σοφία", "acc": "τη Σοφία", "name": "Σοφία", "look": {"skin": 1, "outfit": 1, "pants": 3, "hat": 2, "extra": 3, "face": 0, "pack": 0}},
}

## Loben (abwechselnd)
const PRAISE := ["Μπράβο!", "Τέλεια!", "Τα κατάφερες!"]

## Dinge, die man nicht mitnimmt: Wort (gr) und Akkusativ (acc); on/off = Verben zum An- und Ausschalten
const THINGS := {
	# Το σαλόνι
	"sofa": {"gr": "ο καναπές", "acc": "τον καναπέ"},
	"tv": {"gr": "η τηλεόραση", "acc": "την τηλεόραση", "on": "Ανοίγω", "off": "Κλείνω", "needs": "tilekontrol"},
	"movie1": {"gr": "τα κινούμενα σχέδια", "acc": "τα κινούμενα σχέδια"},
	"movie2": {"gr": "η κωμωδία", "acc": "την κωμωδία"},
	"movie3": {"gr": "η περιπέτεια", "acc": "την περιπέτεια"},
	"bookcase": {"gr": "η βιβλιοθήκη", "acc": "τη βιβλιοθήκη"},
	"window": {"gr": "το παράθυρο", "acc": "το παράθυρο", "on": "Ανοίγω", "off": "Κλείνω"},
	"light": {"gr": "το φως", "acc": "το φως", "on": "Ανάβω", "off": "Σβήνω"},
	"radio": {"gr": "το ραδιόφωνο", "acc": "το ραδιόφωνο", "on": "Ανοίγω", "off": "Κλείνω"},
	"console": {"gr": "η κονσόλα", "acc": "την κονσόλα", "on": "Ανοίγω", "off": "Κλείνω"},
	"npc": {"gr": "", "acc": ""},
	"grammar": {"gr": "το βιβλίο της γραμματικής", "acc": "το βιβλίο της γραμματικής"},
	"puzzle": {"gr": "το παζλ", "acc": "το παζλ"},
	# Το υπνοδωμάτιο
	"bed": {"gr": "το κρεβάτι", "acc": "το κρεβάτι"},
	"wardrobe": {"gr": "η ντουλάπα", "acc": "την ντουλάπα", "on": "Ανοίγω", "off": "Κλείνω"},
	"alarm": {"gr": "το ξυπνητήρι", "acc": "το ξυπνητήρι"},
	"nightstand": {"gr": "το κομοδίνο", "acc": "το κομοδίνο"},
	"lamp": {"gr": "το φωτιστικό", "acc": "το φωτιστικό", "on": "Ανάβω", "off": "Σβήνω"},
	# Το μπάνιο
	"basin": {"gr": "ο νιπτήρας", "acc": "τον νιπτήρα"},
	"tap": {"gr": "η βρύση", "acc": "τη βρύση", "on": "Ανοίγω", "off": "Κλείνω"},
	"mirror": {"gr": "ο καθρέφτης", "acc": "τον καθρέφτη"},
	"shower": {"gr": "το ντους", "acc": "το ντους", "on": "Ανοίγω", "off": "Κλείνω"},
	# Ο κήπος
	"flowers": {"gr": "τα λουλούδια", "acc": "τα λουλούδια"},
	"soil": {"gr": "το χώμα", "acc": "το χώμα"},
	"tree": {"gr": "το δέντρο", "acc": "το δέντρο"},
	"hose": {"gr": "η βρύση", "acc": "τη βρύση"},
	"dog": {"gr": "ο σκύλος", "acc": "τον σκύλο"},
	"dogbowl": {"gr": "το μπολ του σκύλου", "acc": "το μπολ του σκύλου"},
}

## Welche Dinge (THINGS und Zustände) zu welchem Raum gehören, mit dem Zustand am Anfang
const STATES := {
	"living": {"tv": 0, "window": 0, "light": 1, "radio": 0, "console": 0, "cushion": 0, "blanket": 0},
	"bedroom": {"wardrobe": 0, "alarm": 4, "lamp": 1, "bed": 3, "wear": 0},
	"bathroom": {"tap": 0, "shower": 0, "curtain": 0, "paste": 0},
	"garden": {"flowers": 0, "soil": 0, "apples": 0, "dogbowl": 0, "can": 0},
}

const MISSIONS := {
	"living": [
		{"key": "movie", "icon": "tilekontrol", "name": "Θέλω να δω μια ταινία.", "setup": {"tv": 0, "console": 0}, "done": "Μπράβο! Τώρα βλέπω μια ταινία!", "steps": [
			{"do": "take", "item": "tilekontrol", "text": "Παίρνω το τηλεκοντρόλ"},
			{"do": "set", "thing": "tv", "is": [1, 2, 3, 4], "text": "Ανοίγω την τηλεόραση"},
			{"do": "set", "thing": "tv", "is": [2, 3, 4], "text": "Διαλέγω μια ταινία", "npc": "sofa_sit"},
		]},
		{"key": "nap", "icon": "maxilari", "name": "Θέλω να κοιμηθώ στον καναπέ.", "setup": {"cushion": 0, "tv": 0, "radio": 0, "console": 0}, "mood": "tired", "done": "Τέλεια! Τώρα κοιμάμαι στον καναπέ.", "steps": [
			{"do": "take", "item": "maxilari", "text": "Παίρνω ένα μαξιλάρι"},
			{"do": "use", "thing": "sofa", "item": "maxilari", "text": "Βάζω το μαξιλάρι στον καναπέ", "item_to": "home", "set": {"cushion": 1}},
			{"do": "use", "thing": "sofa", "item": "", "text": "Ξαπλώνω στον καναπέ", "npc": "sofa_lie", "mood": "asleep"},
		]},
		{"key": "read", "icon": "vivlio", "name": "Θέλω να διαβάσω ένα βιβλίο.", "setup": {"light": 1, "cushion": 0}, "done": "Τα κατάφερες! Τώρα διαβάζω ένα βιβλίο.", "steps": [
			{"do": "take", "item": "vivlio", "text": "Παίρνω ένα βιβλίο από τη βιβλιοθήκη"},
			{"do": "use", "thing": ["sofa", "npc"], "item": "vivlio", "text": "Κάθομαι στον καναπέ", "item_to": "npc", "npc": "sofa_sit"},
		]},
		{"key": "music", "icon": "radio", "name": "Θέλω να ακούσω μουσική.", "setup": {"radio": 0, "tv": 0, "console": 0}, "done": "Μπράβο! Τι ωραία μουσική!", "steps": [
			{"do": "set", "thing": "radio", "is": [1], "text": "Ανοίγω το ραδιόφωνο", "mood": "dance"},
		]},
		{"key": "games", "icon": "xeiristirio", "name": "Θέλω να παίξω βιντεοπαιχνίδια.", "setup": {"console": 0, "tv": 0, "cushion": 0, "blanket": 0, "radio": 0}, "done": "Τέλεια! Τώρα παίζω βιντεοπαιχνίδια!", "steps": [
			{"do": "set", "thing": "console", "is": [1], "text": "Ανοίγω την κονσόλα"},
			{"do": "take", "item": "xeiristirio", "text": "Παίρνω το χειριστήριο"},
			{"do": "use", "thing": ["sofa", "npc"], "item": "xeiristirio", "text": "Κάθομαι στον καναπέ και παίζω", "item_to": "npc", "npc": "sofa_sit"},
		]},
		{"key": "cold", "icon": "kouverta", "name": "Κρυώνω!", "setup": {"window": 1, "blanket": 0, "cushion": 0}, "mood": "cold", "npc": "sofa_sit", "done": "Ευχαριστώ! Τώρα δεν κρυώνω.", "steps": [
			{"do": "set", "thing": "window", "is": [0], "text": "Κλείνω το παράθυρο"},
			{"do": "take", "item": "kouverta", "text": "Παίρνω μια κουβέρτα"},
			{"do": "use", "thing": ["sofa", "npc"], "item": "kouverta", "text": "Βάζω την κουβέρτα επάνω μου", "item_to": "home", "set": {"blanket": 1}, "mood": ""},
		]},
		{"key": "hot", "icon": "window", "name": "Ζεσταίνομαι!", "setup": {"window": 0, "blanket": 0}, "mood": "hot", "done": "Αχ, τι ωραία! Τώρα έχει δροσιά.", "steps": [
			{"do": "set", "thing": "window", "is": [1], "text": "Ανοίγω το παράθυρο", "mood": ""},
		]},
		{"key": "dark", "icon": "light", "name": "Είναι σκοτεινά εδώ!", "setup": {"light": 0, "tv": 0, "console": 0}, "mood": "scared", "done": "Τα κατάφερες! Τώρα βλέπω καλά.", "steps": [
			{"do": "set", "thing": "light", "is": [1], "text": "Ανάβω το φως", "mood": ""},
		]},
	],
	"bedroom": [
		{"key": "sleepy", "icon": "pitzames", "name": "Νυστάζω!", "setup": {"lamp": 1, "bed": 3, "wear": 0, "wardrobe": 0}, "mood": "tired", "done": "Μπράβο! Καληνύχτα!", "steps": [
			{"do": "take", "item": "pitzames", "text": "Παίρνω τις πιτζάμες από την ντουλάπα"},
			{"do": "use", "thing": "npc", "item": "pitzames", "text": "Φοράω τις πιτζάμες", "item_to": "home", "wear": true},
			{"do": "set", "thing": "lamp", "is": [0], "text": "Σβήνω το φωτιστικό"},
			{"do": "use", "thing": "bed", "item": "", "text": "Πάω στο κρεβάτι", "npc": "bed_lie", "mood": "asleep"},
		]},
		{"key": "dress", "icon": "roucha_kokkina", "name": "Θέλω να ντυθώ.", "setup": {"wardrobe": 0, "wear": 1, "lamp": 1}, "done": "Τέλεια! Τι ωραία ρούχα!", "steps": [
			{"do": "set", "thing": "wardrobe", "is": [1], "text": "Ανοίγω την ντουλάπα"},
			{"do": "take", "item": ["roucha_kokkina", "roucha_prasina", "roucha_kitrina"], "text": "Διαλέγω ρούχα"},
			{"do": "use", "thing": "npc", "item": ["roucha_kokkina", "roucha_prasina", "roucha_kitrina"], "text": "Φοράω τα ρούχα", "item_to": "home", "wear": true},
		]},
		{"key": "makebed", "icon": "maxilari_y", "name": "Θέλω να στρώσω το κρεβάτι.", "setup": {"bed": 0, "lamp": 1}, "npc": "makebed", "done": "Τα κατάφερες! Το κρεβάτι είναι έτοιμο.", "steps": [
			{"do": "use", "thing": "bed", "items": ["kouverta_y", "maxilari_y"], "text": "Βάζω την κουβέρτα και το μαξιλάρι στο κρεβάτι", "item_to": "home"},
		]},
		{"key": "wake", "icon": "alarm", "name": "Θέλω να ξυπνήσω στις επτά.", "setup": {"alarm": 4, "lamp": 1}, "npc": "bedside", "done": "Μπράβο! Το ξυπνητήρι χτυπάει στις επτά.", "steps": [
			{"do": "set", "thing": "alarm", "is": [7], "text": "Βάζω το ξυπνητήρι στις επτά"},
		]},
		{"key": "change", "icon": "roucha_prasina", "name": "Θέλω να αλλάξω ρούχα.", "setup": {"wardrobe": 0, "wear": 2, "lamp": 1}, "done": "Τέλεια! Τώρα φοράω άλλα ρούχα.", "steps": [
			{"do": "set", "thing": "wardrobe", "is": [1], "text": "Ανοίγω την ντουλάπα"},
			{"do": "take", "item": ["roucha_prasina", "roucha_kitrina"], "text": "Διαλέγω άλλα ρούχα"},
			{"do": "use", "thing": "npc", "item": ["roucha_prasina", "roucha_kitrina"], "text": "Αλλάζω ρούχα", "item_to": "home", "wear": true},
		]},
	],
	"bathroom": [
		{"key": "hands", "icon": "sapouni", "name": "Θέλω να πλύνω τα χέρια μου.", "setup": {"tap": 0}, "npc": "sink", "done": "Μπράβο! Τα χέρια μου είναι καθαρά!", "steps": [
			{"do": "set", "thing": "tap", "is": [1], "text": "Ανοίγω τη βρύση"},
			{"do": "use", "thing": ["basin", "npc"], "item": "sapouni", "text": "Πλένω τα χέρια μου με σαπούνι", "item_to": "home", "act": "foam", "seconds": 2.4},
			{"do": "use", "thing": ["basin", "npc"], "item": "", "text": "Ξεπλένω τα χέρια μου", "act": "rinse", "seconds": 1.8},
			{"do": "set", "thing": "tap", "is": [0], "text": "Κλείνω τη βρύση"},
			{"do": "use", "thing": "npc", "item": "petseta", "text": "Σκουπίζω τα χέρια μου με την πετσέτα", "item_to": "home", "act": "dry", "seconds": 1.8},
		]},
		{"key": "teeth", "icon": "odontovourtsa", "name": "Θέλω να βουρτσίσω τα δόντια μου.", "setup": {"tap": 0, "paste": 0}, "npc": "sink", "done": "Τέλεια! Τα δόντια μου είναι καθαρά!", "steps": [
			{"do": "take", "item": "odontovourtsa", "text": "Παίρνω την οδοντόβουρτσα"},
			{"do": "use", "thing": "odontokrema", "item": "odontovourtsa", "text": "Βάζω οδοντόκρεμα στην οδοντόβουρτσα", "item_to": "keep", "set": {"paste": 1}},
			{"do": "use", "thing": "npc", "item": "odontovourtsa", "text": "Βουρτσίζω τα δόντια μου", "item_to": "home", "act": "brush", "seconds": 3.0, "set": {"paste": 0}},
		]},
		{"key": "shower", "icon": "sampouan", "name": "Θέλω να κάνω ντους.", "setup": {"shower": 0, "curtain": 1, "tap": 0}, "npc": "shower", "done": "Τα κατάφερες! Τώρα είμαι καθαρός!", "steps": [
			{"do": "set", "thing": "shower", "is": [1], "text": "Ανοίγω το ντους"},
			{"do": "use", "thing": "shower", "item": "sapouni", "text": "Πλένομαι με σαπούνι", "item_to": "home", "act": "foam", "seconds": 2.4},
			{"do": "use", "thing": "shower", "item": "sampouan", "text": "Λούζομαι με σαμπουάν", "item_to": "home", "act": "foam", "seconds": 2.4},
			{"do": "set", "thing": "shower", "is": [0], "text": "Κλείνω το ντους", "set": {"curtain": 0}, "npc": "mat"},
			{"do": "use", "thing": "npc", "item": "petseta", "text": "Σκουπίζομαι με την πετσέτα", "item_to": "home", "act": "dry", "seconds": 1.8},
		]},
		{"key": "comb", "icon": "xtena", "name": "Θέλω να χτενιστώ.", "setup": {"tap": 0}, "npc": "sink", "done": "Μπράβο! Τι ωραία μαλλιά!", "steps": [
			{"do": "take", "item": "xtena", "text": "Παίρνω τη χτένα"},
			{"do": "use", "thing": "npc", "item": "xtena", "text": "Χτενίζομαι", "item_to": "home", "act": "comb", "seconds": 2.6},
		]},
		{"key": "face", "icon": "petseta", "name": "Θέλω να πλύνω το πρόσωπό μου.", "setup": {"tap": 0}, "npc": "sink", "done": "Τέλεια! Το πρόσωπό μου είναι καθαρό!", "steps": [
			{"do": "set", "thing": "tap", "is": [1], "text": "Ανοίγω τη βρύση"},
			{"do": "use", "thing": ["basin", "npc"], "item": "", "text": "Πλένω το πρόσωπό μου", "act": "face", "seconds": 2.2},
			{"do": "set", "thing": "tap", "is": [0], "text": "Κλείνω τη βρύση"},
			{"do": "use", "thing": "npc", "item": "petseta", "text": "Σκουπίζομαι με την πετσέτα", "item_to": "home", "act": "dry", "seconds": 1.8},
		]},
	],
	"garden": [
		{"key": "water", "icon": "potistiri", "name": "Θέλω να ποτίσω τα λουλούδια.", "setup": {"flowers": 0, "can": 0}, "done": "Μπράβο! Τα λουλούδια είναι χαρούμενα!", "steps": [
			{"do": "take", "item": "potistiri", "text": "Παίρνω το ποτιστήρι"},
			{"do": "use", "thing": "hose", "item": "potistiri", "text": "Γεμίζω το ποτιστήρι με νερό", "item_to": "keep", "set": {"can": 1}, "act": "fill", "seconds": 1.4, "npc": "flowers"},
			{"do": "use", "thing": "flowers", "item": "potistiri", "text": "Ποτίζω τα λουλούδια", "item_to": "keep", "set": {"can": 0, "flowers": 1}, "act": "water", "seconds": 1.8},
		]},
		{"key": "plant", "icon": "sporoi", "name": "Θέλω να φυτέψω λουλούδια.", "setup": {"soil": 0, "can": 0}, "done": "Τέλεια! Τα λουλούδια μεγαλώνουν!", "steps": [
			{"do": "take", "item": "sporoi", "text": "Παίρνω τους σπόρους"},
			{"do": "use", "thing": "soil", "item": "sporoi", "text": "Φυτεύω τους σπόρους στο χώμα", "item_to": "home", "set": {"soil": 1}},
			{"do": "take", "item": "potistiri", "text": "Παίρνω το ποτιστήρι"},
			{"do": "use", "thing": "hose", "item": "potistiri", "text": "Γεμίζω το ποτιστήρι με νερό", "item_to": "keep", "set": {"can": 1}, "act": "fill", "seconds": 1.4},
			{"do": "use", "thing": "soil", "item": "potistiri", "text": "Ποτίζω τους σπόρους", "item_to": "keep", "set": {"can": 0, "soil": 2}, "act": "water", "seconds": 1.8},
		]},
		{"key": "ball", "icon": "bala", "name": "Θέλω να παίξω μπάλα.", "setup": {}, "done": "Τα κατάφερες! Τι ωραίο παιχνίδι!", "steps": [
			{"do": "take", "item": "bala", "text": "Παίρνω την μπάλα"},
			{"do": "throw", "item": "bala", "text": "Πετάω την μπάλα", "mood": "joy"},
		]},
		{"key": "fruit", "icon": "kalathi", "name": "Θέλω να μαζέψω φρούτα.", "setup": {"apples": 0}, "npc": "tree", "done": "Μπράβο! Έχω τρία μήλα στο καλάθι!", "steps": [
			{"do": "take", "item": "kalathi", "text": "Παίρνω το καλάθι"},
			{"do": "set", "thing": "apples", "is": [3], "text": "Μαζεύω τρία μήλα από το δέντρο"},
		]},
		{"key": "dog", "icon": "trofi", "name": "Ο σκύλος πεινάει!", "setup": {"dogbowl": 0}, "npc": "dog", "done": "Τέλεια! Ο σκύλος τρώει!", "steps": [
			{"do": "take", "item": "trofi", "text": "Παίρνω τη σκυλοτροφή"},
			{"do": "use", "thing": ["dogbowl", "dog"], "item": "trofi", "text": "Βάζω φαγητό στο μπολ του σκύλου", "item_to": "home", "set": {"dogbowl": 1}},
		]},
	],
}

## Uhrzeiten für den Wecker
const HOURS := ["", "μία", "δύο", "τρεις", "τέσσερις", "πέντε", "έξι", "επτά", "οκτώ", "εννέα", "δέκα", "έντεκα", "δώδεκα"]
const APPLES := ["", "Ένα μήλο!", "Δύο μήλα!", "Τρία μήλα!"]

## Kleidung der Figur: wear -> Ding, das gerade getragen wird (0 = das, womit sie kommt)
const WEAR := ["", "pitzames", "roucha_kokkina", "roucha_prasina", "roucha_kitrina"]

## Suchspiel „Πού είναι το αρκουδάκι;“: Verstecke je Raum (Ort in Raumkoordinaten, Drehung, wo es ist, dazu für teddy.gd:
## peek = so weit rutscht es beim Hervorlinsen (turn = und dreht sich dabei), out = freie Plätze für den Freudentanz ([] = gleich
## dort, z. B. auf dem Tisch: da schaut man ohnehin hin), arc = wie hoch es dorthin springt, via = im Bogen um diese Stelle herum, low = kein Platz zum Aufstehen, up = so hoch springt es am Ende, big = so groß wird es dabei, in = steckt hinter Türen)
const HIDE_ASK := "Πού είναι το αρκουδάκι;"
const HIDE := {"gr": "το αρκουδάκι", "acc": "το αρκουδάκι"}
const HIDES := {
	"kitchen": [
		[Vector3(0.3, 0.75, 0.06), 0.2, "Είναι πάνω στο τραπέζι.", {"peek": Vector3(0.1, 0, 0), "out": []}],
		[Vector3(-1.05, 0.36, 0.5), 1.6, "Είναι πάνω στην καρέκλα.", {"out": []}],
		[Vector3(-3.68, 0.0, -3.5), 0.5, "Είναι δίπλα στο ψυγείο.", {"peek": Vector3(0.1, 0, 0.85), "via": Vector3(-3.7, 0, -2.2), "out": [Vector3(-2.85, 0, -2.1), Vector3(-2.3, 0, -2.0)], "arc": 0.18}],
		[Vector3(-3.1, 0.0, 3.75), 2.6, "Είναι δίπλα στη γλάστρα.", {"out": [Vector3(-2.7, 0, 2.95), Vector3(-2.2, 0, 3.4)], "arc": 0.2}],
	],
	"living": [
		[Vector3(-1.5, 0.032, -1.25), 0.3, "Είναι κάτω από το τραπέζι.", {"peek": Vector3(0.1, 0, 0.42), "out": [Vector3(-1.4, 0.03, -0.4), Vector3(-0.1, 0.03, -1.3)], "arc": 0.02, "low": true}],
		[Vector3(-0.35, 0.0, 1.8), 2.6, "Είναι πίσω από τον καναπέ.", {"peek": Vector3(0.45, 0, 0), "turn": 0.0, "out": [Vector3(0.75, 0, 2.0), Vector3(-0.8, 0, 2.5)], "arc": 0.2}],
		[Vector3(-0.17, 0.0, -3.68), 0.2, "Είναι δίπλα στην τηλεόραση.", {"peek": Vector3(0.05, 0, 0.3), "out": [Vector3(0.1, 0, -2.75), Vector3(-0.2, 0, -2.4)], "arc": 0.2}],
		[Vector3(3.7, 0.0, 1.95), -1.4, "Είναι δίπλα στο ραδιόφωνο.", {"peek": Vector3(-0.3, 0, 0.05), "out": [Vector3(2.8, 0, 2.0), Vector3(2.9, 0, 2.8)], "arc": 0.2}],
	],
	"bedroom": [
		[Vector3(-1.75, 0.0, 1.36), 3.0, "Είναι μπροστά στο κρεβάτι.", {"out": [Vector3(-1.5, 0, 0.6), Vector3(-0.6, 0, 0.75)], "arc": 0.2}],
		[Vector3(-1.05, 1.649, -3.55), 0.0, "Είναι μέσα στην ντουλάπα.", {"out": [], "arc": 0.03, "in": "wardrobe", "up": 0.03, "big": 1.0}],
		[Vector3(-0.3, 0.0, -3.7), 0.3, "Είναι δίπλα στην ντουλάπα.", {"peek": Vector3(0.1, 0, 0.3), "out": [Vector3(0.2, 0, -2.7), Vector3(0.6, 0, -3.2)], "arc": 0.2}],
		[Vector3(-3.2, 0.362, -2.2), 1.2, "Είναι πάνω στην πολυθρόνα.", {"out": []}],
	],
	"bathroom": [
		[Vector3(0.0, 0.0, -2.72), 0.0, "Είναι κάτω από τον νιπτήρα.", {"peek": Vector3(0.38, 0, 0.45), "out": [Vector3(0.0, 0, -1.7), Vector3(0.6, 0, -1.6)], "arc": 0.05}],
		[Vector3(-2.4, 0.88, 2.55), 2.9, "Είναι πάνω στο πλυντήριο.", {"out": []}],
		[Vector3(1.55, 0.0, 2.7), -2.6, "Είναι δίπλα στο ντους.", {"peek": Vector3(0, 0, -0.25), "out": [Vector3(0.9, 0, 2.5), Vector3(0.4, 0, 1.7)], "arc": 0.2}],
	],
	"garden": [
		[Vector3(4.9, 0.0, 1.6), 2.8, "Είναι πίσω από το δέντρο.", {"peek": Vector3(-0.42, 0, 0), "out": [Vector3(4.0, 0, 1.3), Vector3(5.4, 0, 2.2)], "arc": 0.2}],
		[Vector3(-2.0, 0.0, -4.35), 0.2, "Είναι κάτω από το τραπέζι.", {"peek": Vector3(0.05, 0, 0.4), "out": [Vector3(-1.9, 0, -3.2), Vector3(-0.8, 0, -4.2)], "arc": 0.05}],
		[Vector3(-2.84, 0.0, 0.2), 1.3, "Είναι δίπλα στα λουλούδια.", {"out": [Vector3(-2.1, 0, 0.3), Vector3(-2.2, 0, -0.6)], "arc": 0.2}],
		[Vector3(5.7, 0.0, -3.38), -0.3, "Είναι δίπλα στον σκύλο.", {"peek": Vector3(0.55, 0, 0.2), "out": [Vector3(6.6, 0, -3.1), Vector3(4.9, 0, -3.8)], "arc": 0.2}],
	],
}

## Das Puzzle: vier Bilder aus Griechenland (photo = Fotografin/Fotograf und Lizenz, steht unter dem Bild)
const PUZZLES := [
	{"key": "akropoli", "gr": "η Ακρόπολη", "where": "Είναι στην Αθήνα.", "photo": "A.Savin, CC BY-SA 3.0"},
	{"key": "pyrgos", "gr": "ο Λευκός Πύργος", "where": "Είναι στη Θεσσαλονίκη.", "photo": "Mariam Labadze, CC BY-SA 4.0"},
	{"key": "meteora", "gr": "τα Μετέωρα", "where": "Είναι στη Θεσσαλία.", "photo": "Holger Uwe Schmitt, CC BY-SA 4.0"},
	{"key": "knossos", "gr": "το Παλάτι της Κνωσού", "where": "Είναι στην Κρήτη.", "photo": "Victor Ochieng, CC BY-SA 2.0"},
]

## Das Grammatikbuch: je Seite eine Überschrift und Zeilen [Person, Form, Beispiel]
const GRAMMAR := [
	{"title": "είμαι", "rows": [
		["εγώ", "είμαι", "Είμαι στο σαλόνι."],
		["εσύ", "είσαι", "Είσαι στην κουζίνα."],
		["αυτός / αυτή / αυτό", "είναι", "Το βιβλίο είναι στη βιβλιοθήκη."],
		["εμείς", "είμαστε", "Είμαστε στον κήπο."],
		["εσείς", "είστε / είσαστε", "Είστε μαζί."],
		["αυτοί / αυτές / αυτά", "είναι", "Τα λουλούδια είναι στον κήπο."],
	]},
	{"title": "έχω", "rows": [
		["εγώ", "έχω", "Έχω ένα βιβλίο."],
		["εσύ", "έχεις", "Έχεις μια μπάλα."],
		["αυτός / αυτή / αυτό", "έχει", "Ο Νίκος έχει μια κουβέρτα."],
		["εμείς", "έχουμε", "Έχουμε τρία μήλα."],
		["εσείς", "έχετε", "Έχετε ένα παζλ."],
		["αυτοί / αυτές / αυτά", "έχουν / έχουνε", "Τα παιδιά έχουν έναν σκύλο."],
	]},
]


static func missions(room: String) -> Array:
	return MISSIONS.get(room, [])


static func center(room: String) -> Vector3:
	var c: Vector2 = (ROOMS[room]["rect"] as Rect2).get_center()
	return Vector3(c.x, 0, c.y)


## In welchem Raum liegt dieser Punkt? In den Türöffnungen dazwischen: der nächste.
static func room_at(p: Vector3) -> String:
	var best := "kitchen"
	var near := INF
	for key in ROOMS:
		var r: Rect2 = ROOMS[key]["rect"]
		var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.z, r.position.y, r.end.y))
		var d := q.distance_to(Vector2(p.x, p.z))
		if d < near:
			near = d
			best = key
	return best


## Punkt in seinen Raum zurückholen (margin Abstand zur Wand).
static func clamp_to_room(p: Vector3, room: String, margin := 0.1) -> Vector3:
	var r: Rect2 = (ROOMS[room]["rect"] as Rect2).grow(-margin)
	return Vector3(clampf(p.x, r.position.x, r.end.x), p.y, clampf(p.z, r.position.y, r.end.y))


## Liegt der Punkt irgendwo im Haus (Räume mit etwas Rand für die Türöffnungen)?
static func inside(p: Vector3) -> bool:
	for key in ROOMS:
		if (ROOMS[key]["rect"] as Rect2).grow(0.55).has_point(Vector2(p.x, p.z)):
			return true
	return false


# ---------------------------------------------------------------- Schritte (für die Karte wie bei den Rezepten)

## Alle Dinge, die in diesem Schritt gemeint sein können
static func step_items(step: Dictionary) -> Array:
	if step.has("items"):
		return step["items"]
	var it = step.get("item", "")
	return it if it is Array else ([it] if str(it) != "" else [])


static func step_things(step: Dictionary) -> Array:
	var t = step.get("thing", "")
	return t if t is Array else ([t] if str(t) != "" else [])


## Alles, was in diesem Auftrag geschieht, in Wörtern (für Prüfungen in den Tests)
static func texts(m: Dictionary) -> Array:
	var out := [m["name"], m["done"]]
	for s in m["steps"]:
		out.append(s["text"])
	return out
