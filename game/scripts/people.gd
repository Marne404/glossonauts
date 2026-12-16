extends RefCounted
## Wer mitspielt: Tiernamen (mit Artikel und den Formen, die die Sätze brauchen) und das Aussehen der Figur.
## Das eigene Aussehen wird auf dem Gerät gespeichert (user://look.cfg) und an alle geschickt.

## [Name, Geschlecht]: m = ο/τον, f = η/τη, n = το/το
const NAMES := [
	["Σεφ", "m"], ["Γάτα", "f"], ["Δελφίνι", "n"], ["Λιοντάρι", "n"], ["Κουκουβάγια", "f"], ["Χελώνα", "f"],
	["Αλεπού", "f"], ["Πάντα", "n"], ["Σκύλος", "m"], ["Κουνέλι", "n"], ["Αρκούδα", "f"], ["Πιγκουίνος", "m"],
	["Ελέφαντας", "m"], ["Μέλισσα", "f"], ["Βάτραχος", "m"], ["Ζέβρα", "f"], ["Τίγρη", "f"], ["Χταπόδι", "n"],
	["Σκίουρος", "m"], ["Πεταλούδα", "f"],
]
## Emotes: Bewegung der Figur (Scout.EMOTES) und der Satz, der dabei über ihrem Kopf steht
const EMOTES := [["wave", "Γεια!"], ["clap", "Μπράβο!"], ["thumbs", "Τέλεια!"], ["laugh", "Χα χα!"],
	["bow", "Ευχαριστώ!"], ["hungry", "Πεινάω!"]]
## Hautfarbe der Figur je Spieler-Nummer, solange niemand etwas anderes wählt (Index in Scout.SKIN_COLORS)
const SKINS := [10, 1, 9, 0, 5, 7, 3, 4]

## Was man an der Figur einstellen kann: Schlüssel in Scout.look, Überschrift, Art
## colors: Farbfelder aus der Liste; names: Wörter zum Durchblättern
const PARTS := [
	["skin", "Το χρώμα μου", "colors"],
	["outfit", "Το σακάκι", "colors"],
	["pants", "Το σορτσάκι", "colors"],
	["hat", "Το καπέλο", "names"],
	["hat_color", "Το χρώμα του καπέλου", "colors"],
	["extra", "Τα αξεσουάρ", "names"],
	["scarf", "Το μαντήλι", "colors"],
	["face", "Το πρόσωπο", "names"],
]
const HAT_WORDS := ["χωρίς καπέλο", "το καπέλο του σεφ", "το καπέλο του ψαρά", "ο σκούφος", "το τζόκεϊ",
	"το κράνος", "το καπέλο με έλικα", "το ναυτικό καπέλο"]
const EXTRA_WORDS := ["τίποτα", "τα γυαλιά", "το κάλυμμα ματιού", "το μαντήλι", "τα γυαλιά και το μαντήλι"]
const FACE_WORDS := ["χαρούμενο", "με μεγάλα μάτια", "ήρεμο", "πονηρό", "αποφασισμένο"]

## Wo das eigene Aussehen liegt (Tests nehmen eine eigene Datei)
static var save_path := "user://look.cfg"


static func word(i: int) -> String:
	return NAMES[posmod(i, NAMES.size())][0]


static func _gender(i: int) -> String:
	return NAMES[posmod(i, NAMES.size())][1]


## „η Γάτα“, „ο Σκύλος“, „το Δελφίνι“
static func nom(i: int) -> String:
	return {"m": "ο", "f": "η", "n": "το"}[_gender(i)] + " " + word(i)


## „τη Γάτα“, „τον Σκύλο“, „το Δελφίνι“ (nach από)
static func acc(i: int) -> String:
	return {"m": "τον", "f": "τη", "n": "το"}[_gender(i)] + " " + _acc_word(i)


## „στη Γάτα“, „στον Σκύλο“, „στο Δελφίνι“
static func to(i: int) -> String:
	return {"m": "στον", "f": "στη", "n": "στο"}[_gender(i)] + " " + _acc_word(i)


## Anrede: „Σκύλε“, „Ελέφαντα“, „Γάτα“
static func voc(i: int) -> String:
	var w := word(i)
	if _gender(i) == "m" and w.ends_with("ος"):
		return w.left(-2) + "ε"
	if _gender(i) == "m" and w.ends_with("ας"):
		return w.left(-2) + "α"
	return w


static func _acc_word(i: int) -> String:
	var w := word(i)
	if _gender(i) == "m" and (w.ends_with("ος") or w.ends_with("ας")):
		return w.left(-1)
	return w


static func cap(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


## Aussehen, wenn noch nichts gewählt ist: Kochjacke, Kochmütze, Farbe je Spieler-Nummer
static func default_look(id: int) -> Dictionary:
	return {"skin": SKINS[(id - 1) % SKINS.size()], "outfit": 2, "pants": [1, 6, 4, 0][id % 4], "sash": 7,
		"scarf": 2, "hat": 1, "hat_color": 10, "face": id % 3, "extra": 0, "name": (id - 1) % 8}


## Nur bekannte Schlüssel mit gültigen Zahlen (kommt auch von Mitspielenden über das Netz).
static func clean(d: Variant, id: int) -> Dictionary:
	var out := default_look(id)
	if not d is Dictionary:
		return out
	var limits := {"skin": Scout.SKIN_COLORS.size(), "outfit": Scout.OUTFIT_COLORS.size(), "pants": Scout.PANTS_COLORS.size(),
		"sash": Scout.ACCENT_COLORS.size(), "scarf": Scout.ACCENT_COLORS.size(), "hat": Scout.HAT_NAMES.size(),
		"hat_color": Scout.ACCENT_COLORS.size(), "face": Scout.FACE_NAMES.size(), "extra": Scout.EXTRA_NAMES.size(),
		"name": NAMES.size()}
	for k in limits:
		if d.has(k) and typeof(d[k]) in [TYPE_INT, TYPE_FLOAT]:
			out[k] = posmod(int(d[k]), limits[k])
	return out


static func load_mine() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return {}
	var d := {}
	for k in cfg.get_section_keys("look") if cfg.has_section("look") else PackedStringArray():
		d[k] = cfg.get_value("look", k)
	return d


static func save_mine(look: Dictionary) -> void:
	var cfg := ConfigFile.new()
	for k in look:
		cfg.set_value("look", k, look[k])
	cfg.save(save_path)


## Die Farbe, mit der ein Spieler auf der Rezeptkarte markiert wird (seine Figur)
static func color_of(look: Dictionary) -> Color:
	return Scout.SKIN_COLORS[int(look.get("skin", 0)) % Scout.SKIN_COLORS.size()]
