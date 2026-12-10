extends RefCounted
## Zutaten-Daten für die Küche.
## gr = griechisches Wort, en = englisch, color = Farbpunkt auf der Rezeptkarte,
## model = Modell-Pfad oder Name eines selbst gebauten Modells, size = längste Seite in Metern,
## cut_model = Modell nach dem Schneiden, cut = muss vor dem Verwenden geschnitten werden.
## Start-Liste: Die griechischen Begriffe sollten von den Glossonauts geprüft werden.

const ITEMS := {
	"tomate": {"gr": "ντομάτα", "en": "tomato", "color": Color(0.85, 0.12, 0.1), "model": "res://assets/restaurant/food_ingredient_tomato.gltf", "size": 0.16, "cut_model": "res://assets/restaurant/food_ingredient_tomato_slices.gltf", "cut": true},
	"gurke": {"gr": "αγγούρι", "en": "cucumber", "color": Color(0.25, 0.6, 0.22), "model": "res://assets/extra/pickle.gltf", "size": 0.24, "cut_model": "slices", "cut": true},
	"paprika": {"gr": "πιπεριά", "en": "pepper", "color": Color(0.95, 0.38, 0.22), "model": "res://assets/kenney/paprika.glb", "size": 0.17, "cut_model": "res://assets/kenney/paprika-slice.glb", "cut": true},
	"zwiebel": {"gr": "κρεμμύδι", "en": "onion", "color": Color(0.88, 0.66, 0.4), "model": "res://assets/restaurant/food_ingredient_onion.gltf", "size": 0.15, "cut_model": "res://assets/restaurant/food_ingredient_onion_chopped.gltf", "cut": true},
	"karotte": {"gr": "καρότο", "en": "carrot", "color": Color(0.95, 0.5, 0.1), "model": "res://assets/restaurant/food_ingredient_carrot.gltf", "size": 0.23, "cut_model": "", "cut": false},
	"salat": {"gr": "μαρούλι", "en": "lettuce", "color": Color(0.55, 0.85, 0.4), "model": "res://assets/restaurant/food_ingredient_lettuce.gltf", "size": 0.2, "cut_model": "", "cut": false},
	"milch": {"gr": "γάλα", "en": "milk", "color": Color(0.97, 0.97, 1.0), "model": "res://assets/kenney/carton.glb", "size": 0.24, "cut_model": "", "cut": false},
	"ei": {"gr": "αυγό", "en": "egg", "color": Color(0.96, 0.92, 0.82), "model": "res://assets/kenney/egg.glb", "size": 0.11, "cut_model": "", "cut": false},
	"huhn": {"gr": "κοτόπουλο", "en": "chicken", "color": Color(0.95, 0.7, 0.65), "model": "res://assets/extra/ChickenLeg.fbx", "size": 0.22, "cut_model": "", "cut": false},
	"feta": {"gr": "φέτα", "en": "feta", "color": Color(0.98, 0.98, 0.94), "model": "feta", "size": 0.16, "cut_model": "", "cut": false},
	"oliven": {"gr": "ελιές", "en": "olives", "color": Color(0.12, 0.14, 0.08), "model": "olives", "size": 0.17, "cut_model": "", "cut": false},
	"olivenoel": {"gr": "ελαιόλαδο", "en": "olive oil", "color": Color(0.7, 0.72, 0.25), "model": "res://assets/kenney/bottle-oil.glb", "size": 0.3, "cut_model": "", "cut": false},
	"oregano": {"gr": "ρίγανη", "en": "oregano", "color": Color(0.3, 0.55, 0.25), "model": "oregano", "size": 0.16, "cut_model": "", "cut": false},
}
